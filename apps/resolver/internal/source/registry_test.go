package source

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/url"
	"slices"
	"testing"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

var errBroken = errors.New("broken")

type fakeSource struct {
	name     string
	prefixes []string
	host     string
	fail     error
	searched []string
	loaded   []string
	streamed []string
	closed   bool
}

func (f *fakeSource) Name() string { return f.name }

func (f *fakeSource) SearchPrefixes() []string { return f.prefixes }

func (f *fakeSource) Matches(link *url.URL) bool { return f.host == "" || link.Host == f.host }

func (f *fakeSource) Search(_ context.Context, prefix, terms string, _ uint32) (*boltv1.ResolveResponse, error) {
	f.searched = append(f.searched, prefix+"|"+terms)
	return &boltv1.ResolveResponse{PlaylistTitle: f.name}, f.fail
}

func (f *fakeSource) Load(_ context.Context, link string, _ uint32) (*boltv1.ResolveResponse, error) {
	f.loaded = append(f.loaded, link)
	return &boltv1.ResolveResponse{PlaylistTitle: f.name}, f.fail
}

func (f *fakeSource) Stream(_ context.Context, link string) (*Stream, error) {
	f.streamed = append(f.streamed, link)
	return &Stream{}, f.fail
}

func (f *fakeSource) Close() error {
	f.closed = true
	return nil
}

func quietLogger() *slog.Logger {
	return slog.New(slog.NewTextHandler(io.Discard, nil))
}

func newRegistry(t *testing.T, defaultSearch string, sources ...Source) *Registry {
	t.Helper()
	registry, err := NewRegistry(quietLogger(), defaultSearch, sources...)
	if err != nil {
		t.Fatal(err)
	}
	return registry
}

func TestResolveRoutesPrefixedSearches(t *testing.T) {
	soundcloud := &fakeSource{name: "soundcloud", host: "soundcloud.com", prefixes: []string{"scsearch"}}
	fallback := &fakeSource{name: "fallback", prefixes: []string{"ytsearch"}}
	registry := newRegistry(t, "ytsearch", soundcloud, fallback)
	if _, err := registry.Resolve(context.Background(), "SCSearch: lofi beats", 5); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(soundcloud.searched, []string{"scsearch|lofi beats"}) || len(fallback.searched) != 0 {
		t.Fatalf("soundcloud searched %v, fallback searched %v", soundcloud.searched, fallback.searched)
	}
}

func TestResolveUsesTheDefaultSearchForPlainText(t *testing.T) {
	fallback := &fakeSource{name: "fallback", prefixes: []string{"ytsearch"}}
	registry := newRegistry(t, "ytsearch", fallback)
	if _, err := registry.Resolve(context.Background(), "re:zero opening", 5); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(fallback.searched, []string{"ytsearch|re:zero opening"}) {
		t.Fatalf("fallback searched %v", fallback.searched)
	}
}

func TestSharedPrefixesGoToTheFirstSourceThenFallBack(t *testing.T) {
	native := &fakeSource{name: "native", prefixes: []string{"ytsearch"}}
	ytdlp := &fakeSource{name: "ytdlp", prefixes: []string{"ytsearch"}}
	registry := newRegistry(t, "ytsearch", native, ytdlp)
	response, err := registry.Resolve(context.Background(), "song", 1)
	if err != nil || response.GetPlaylistTitle() != "native" || len(ytdlp.searched) != 0 {
		t.Fatalf("healthy native: got %v, %v; ytdlp searched %v", response, err, ytdlp.searched)
	}
	native.fail = errBroken
	response, err = registry.Resolve(context.Background(), "song", 1)
	if err != nil || response.GetPlaylistTitle() != "ytdlp" {
		t.Fatalf("broken native: got %v, %v, want the ytdlp result", response, err)
	}
}

func TestLinksTryEveryMatchingSourceInOrder(t *testing.T) {
	native := &fakeSource{name: "native", host: "youtu.be", fail: ErrUnsupported}
	soundcloud := &fakeSource{name: "soundcloud", host: "soundcloud.com", prefixes: []string{"scsearch"}}
	ytdlp := &fakeSource{name: "ytdlp", prefixes: []string{"ytsearch"}}
	registry := newRegistry(t, "ytsearch", native, soundcloud, ytdlp)
	ctx := context.Background()
	for _, link := range []string{"https://soundcloud.com/a/b", "https://youtu.be/c"} {
		if _, err := registry.Resolve(ctx, link, 5); err != nil {
			t.Fatal(err)
		}
		if _, err := registry.Stream(ctx, link); err != nil {
			t.Fatal(err)
		}
	}
	if !slices.Equal(soundcloud.loaded, []string{"https://soundcloud.com/a/b"}) ||
		!slices.Equal(native.streamed, []string{"https://youtu.be/c"}) ||
		!slices.Equal(ytdlp.streamed, []string{"https://youtu.be/c"}) {
		t.Fatalf("soundcloud loaded %v, native streamed %v, ytdlp streamed %v",
			soundcloud.loaded, native.streamed, ytdlp.streamed)
	}
}

func TestEveryFailureIsReportedWhenNoSourceSucceeds(t *testing.T) {
	native := &fakeSource{name: "native", prefixes: []string{"ytsearch"}, fail: errBroken}
	ytdlp := &fakeSource{name: "ytdlp", prefixes: []string{"ytsearch"}, fail: errors.New("also broken")}
	registry := newRegistry(t, "ytsearch", native, ytdlp)
	_, err := registry.Resolve(context.Background(), "song", 1)
	if !errors.Is(err, errBroken) || errors.Is(err, ErrUnsupported) {
		t.Fatalf("got %v, want both failures and not ErrUnsupported", err)
	}
}

func TestFallbackStopsWhenTheContextEnds(t *testing.T) {
	native := &fakeSource{name: "native", prefixes: []string{"ytsearch"}, fail: context.Canceled}
	ytdlp := &fakeSource{name: "ytdlp", prefixes: []string{"ytsearch"}}
	registry := newRegistry(t, "ytsearch", native, ytdlp)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := registry.Resolve(ctx, "song", 1); !errors.Is(err, context.Canceled) || len(ytdlp.searched) != 0 {
		t.Fatalf("got %v, ytdlp searched %v", err, ytdlp.searched)
	}
}

func TestResolveRejectsEmptySearches(t *testing.T) {
	registry := newRegistry(t, "ytsearch", &fakeSource{name: "fallback", prefixes: []string{"ytsearch"}})
	for _, query := range []string{"", "  ", "ytsearch:  "} {
		if _, err := registry.Resolve(context.Background(), query, 5); !errors.Is(err, ErrEmptyQuery) {
			t.Fatalf("query %q: got %v, want ErrEmptyQuery", query, err)
		}
	}
}

func TestStreamRejectsLinksNoSourceHandles(t *testing.T) {
	registry := newRegistry(t, "scsearch", &fakeSource{name: "soundcloud", host: "soundcloud.com", prefixes: []string{"scsearch"}})
	for _, uri := range []string{"https://youtu.be/c", "not a link"} {
		if _, err := registry.Stream(context.Background(), uri); !errors.Is(err, ErrUnsupported) {
			t.Fatalf("uri %q: got %v, want ErrUnsupported", uri, err)
		}
	}
}

func TestNewRegistryRejectsADefaultSearchNoSourceOffers(t *testing.T) {
	if _, err := NewRegistry(quietLogger(), "scsearch", &fakeSource{name: "only", prefixes: []string{"ytsearch"}}); err == nil {
		t.Fatal("accepted a default search no source offers")
	}
}

func TestCloseClosesEverySource(t *testing.T) {
	first := &fakeSource{name: "first", prefixes: []string{"ytsearch"}}
	second := &fakeSource{name: "second"}
	if err := newRegistry(t, "ytsearch", first, second).Close(); err != nil || !first.closed || !second.closed {
		t.Fatalf("close returned %v, closed %v %v", err, first.closed, second.closed)
	}
}
