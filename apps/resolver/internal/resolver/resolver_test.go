package resolver

import (
	"context"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source"
)

type fakeSources struct {
	calls     atomic.Int32
	gate      chan struct{}
	expiresAt time.Time
}

func (f *fakeSources) Resolve(_ context.Context, query string, _ uint32) (*boltv1.ResolveResponse, error) {
	f.calls.Add(1)
	<-f.gate
	return &boltv1.ResolveResponse{Tracks: []*boltv1.Track{{Id: "youtube:" + query}}}, nil
}

func (f *fakeSources) Stream(context.Context, string) (*source.Stream, error) {
	f.calls.Add(1)
	return &source.Stream{Stream: f.stream(), ExpiresAt: f.expiresAt}, nil
}

func (f *fakeSources) stream() *boltv1.Stream {
	return &boltv1.Stream{Url: "https://cdn.example/a", SourceAddress: "2001:db8::1"}
}

func TestResolveDeduplicatesConcurrentLookups(t *testing.T) {
	sources := &fakeSources{gate: make(chan struct{})}
	service := New(sources, nil)
	var wg sync.WaitGroup
	for range 8 {
		wg.Go(func() {
			if _, err := service.Resolve(context.Background(), "song", 1); err != nil {
				t.Error(err)
			}
		})
	}
	time.Sleep(20 * time.Millisecond)
	close(sources.gate)
	wg.Wait()
	if got := sources.calls.Load(); got != 1 {
		t.Fatalf("sources called %d times, want 1", got)
	}
}

func TestResolveStreamCachesWithoutAnExpiry(t *testing.T) {
	sources := &fakeSources{}
	service := New(sources, nil)
	for range 3 {
		if _, err := service.ResolveStream(context.Background(), "https://youtu.be/a"); err != nil {
			t.Fatal(err)
		}
	}
	if got := sources.calls.Load(); got != 1 {
		t.Fatalf("sources called %d times, want 1", got)
	}
}

func TestResolveStreamRefetchesExpiredStreams(t *testing.T) {
	sources := &fakeSources{expiresAt: time.Now().Add(-time.Minute)}
	service := New(sources, nil)
	for range 3 {
		if _, err := service.ResolveStream(context.Background(), "https://youtu.be/a"); err != nil {
			t.Fatal(err)
		}
	}
	if got := sources.calls.Load(); got != 3 {
		t.Fatalf("sources called %d times, want 3", got)
	}
}
