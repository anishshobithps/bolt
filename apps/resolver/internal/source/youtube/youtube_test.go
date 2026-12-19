package youtube

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source"
)

const searchFixture = `{"contents":{"twoColumnSearchResultsRenderer":{"primaryContents":{"sectionListRenderer":{"contents":[
{"itemSectionRenderer":{"contents":[
  {"videoRenderer":{"videoId":"K0HSD_i2DvA","title":{"runs":[{"text":"Around "},{"text":"The World"}]},
    "ownerText":{"runs":[{"text":"Daft Punk"}]},"lengthText":{"simpleText":"1:04:02"},
    "thumbnail":{"thumbnails":[{"url":"small","width":360,"height":202},{"url":"large","width":720,"height":404}]}}},
  {"lockupViewModel":{}},
  {"videoRenderer":{"videoId":"K0HSD_i2DvA","title":{"simpleText":"duplicate"}}},
  {"videoRenderer":{"videoId":"jfKfPfyJRdk","title":{"simpleText":"lofi radio"},
    "badges":[{"metadataBadgeRenderer":{"style":"BADGE_STYLE_TYPE_LIVE_NOW"}}]}},
  {"videoRenderer":{"videoId":"dwDns8x3Jb4","title":{"simpleText":"third"}}}
]}},
{"continuationItemRenderer":{}}
]}}}}}`

const playerFixture = `{"playabilityStatus":{"status":"UNPLAYABLE"},"videoDetails":{"videoId":"kJQP7kiw5Fk",
"title":"Despacito","author":"LuisFonsiVEVO","lengthSeconds":"282",
"thumbnail":{"thumbnails":[{"url":"hq","width":480,"height":360}]}}}`

func fakeInnertube(t *testing.T, replies map[string]string) (*Source, *[]request) {
	t.Helper()
	var seen []request
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var body request
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			t.Error(err)
		}
		seen = append(seen, body)
		reply, ok := replies[strings.TrimPrefix(r.URL.Path, "/")]
		if !ok {
			http.NotFound(w, r)
			return
		}
		_, _ = w.Write([]byte(reply))
	}))
	t.Cleanup(server.Close)
	return &Source{endpoint: server.URL + "/", clients: newClients()}, &seen
}

func TestRateLimitedAddressesAreBannedAndRotated(t *testing.T) {
	var remotes []string
	var calls atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		host, _, _ := net.SplitHostPort(r.RemoteAddr)
		remotes = append(remotes, host)
		if calls.Add(1) == 1 {
			w.WriteHeader(http.StatusTooManyRequests)
			return
		}
		_, _ = w.Write([]byte(playerFixture))
	}))
	t.Cleanup(server.Close)
	planner, err := routeplanner.New(routeplanner.Config{
		Blocks:   []string{"127.0.0.1/32"},
		Cooldown: time.Nanosecond,
		Retries:  1,
	}, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	src := &Source{endpoint: server.URL + "/", planner: planner, clients: newClients()}
	if _, err := src.Load(context.Background(), "https://youtu.be/kJQP7kiw5Fk", 1); err != nil {
		t.Fatal(err)
	}
	if len(remotes) != 2 || remotes[0] != "127.0.0.1" || remotes[1] != "127.0.0.1" {
		t.Fatalf("requests came from %v, want two from the planner's address", remotes)
	}
}

func TestRateLimitsWithoutAPlannerFailSoTheRegistryFallsBack(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusTooManyRequests)
	}))
	t.Cleanup(server.Close)
	src := &Source{endpoint: server.URL + "/", clients: newClients()}
	if _, err := src.Search(context.Background(), "ytsearch", "song", 1); !errors.Is(err, errRateLimited) {
		t.Fatalf("got %v, want errRateLimited", err)
	}
}

func TestSearchReadsVideosInOrderWithoutDuplicates(t *testing.T) {
	src, seen := fakeInnertube(t, map[string]string{"search": searchFixture})
	response, err := src.Search(context.Background(), "ytsearch", "daft punk", 2)
	if err != nil {
		t.Fatal(err)
	}
	tracks := response.GetTracks()
	if len(tracks) != 2 {
		t.Fatalf("got %d tracks, want 2", len(tracks))
	}
	first, second := tracks[0], tracks[1]
	if first.GetId() != "youtube:K0HSD_i2DvA" || first.GetTitle() != "Around The World" ||
		first.GetAuthor() != "Daft Punk" || first.GetDurationMs() != 3842000 ||
		first.GetArtworkUrl() != "large" || first.GetUri() != "https://www.youtube.com/watch?v=K0HSD_i2DvA" {
		t.Fatalf("unexpected first track %v", first)
	}
	if second.GetId() != "youtube:jfKfPfyJRdk" || !second.GetIsLive() || second.GetDurationMs() != 0 {
		t.Fatalf("unexpected second track %v", second)
	}
	sent := (*seen)[0]
	if sent.Query != "daft punk" || sent.Params != videosOnly || sent.Context.Client.Name != clientName {
		t.Fatalf("unexpected request %+v", sent)
	}
}

func TestSearchWithoutVideosFailsSoTheRegistryFallsBack(t *testing.T) {
	src, _ := fakeInnertube(t, map[string]string{"search": `{"contents":{}}`})
	if _, err := src.Search(context.Background(), "ytsearch", "nothing", 5); !errors.Is(err, errNoResults) {
		t.Fatalf("got %v, want errNoResults", err)
	}
}

func TestLoadReadsVideoDetails(t *testing.T) {
	src, seen := fakeInnertube(t, map[string]string{"player": playerFixture})
	response, err := src.Load(context.Background(), "https://youtu.be/kJQP7kiw5Fk", 1)
	if err != nil {
		t.Fatal(err)
	}
	track := response.GetTracks()[0]
	if track.GetTitle() != "Despacito" || track.GetAuthor() != "LuisFonsiVEVO" ||
		track.GetDurationMs() != 282000 || track.GetArtworkUrl() != "hq" {
		t.Fatalf("unexpected track %v", track)
	}
	if (*seen)[0].VideoID != "kJQP7kiw5Fk" {
		t.Fatalf("asked for %q", (*seen)[0].VideoID)
	}
}

func TestLoadReportsVideosWithoutDetails(t *testing.T) {
	reply := `{"playabilityStatus":{"status":"ERROR","reason":"Video unavailable"}}`
	src, _ := fakeInnertube(t, map[string]string{"player": reply})
	_, err := src.Load(context.Background(), "https://www.youtube.com/watch?v=aaaaaaaaaaa", 1)
	if err == nil || !strings.Contains(err.Error(), "Video unavailable") {
		t.Fatalf("got %v, want the playability reason", err)
	}
}

func TestStreamIsLeftToOtherSources(t *testing.T) {
	if _, err := New(nil).Stream(context.Background(), "https://youtu.be/kJQP7kiw5Fk"); !errors.Is(err, source.ErrUnsupported) {
		t.Fatalf("got %v, want ErrUnsupported", err)
	}
}

func TestMatchesOnlySingleVideoLinks(t *testing.T) {
	cases := map[string]bool{
		"https://www.youtube.com/watch?v=kJQP7kiw5Fk":            true,
		"https://m.youtube.com/watch?v=kJQP7kiw5Fk&t=42":         true,
		"https://music.youtube.com/watch?v=kJQP7kiw5Fk":          true,
		"https://youtu.be/kJQP7kiw5Fk?si=abc":                    true,
		"https://www.youtube.com/shorts/kJQP7kiw5Fk":             true,
		"https://www.youtube.com/live/kJQP7kiw5Fk":               true,
		"https://www.youtube.com/watch?v=kJQP7kiw5Fk&list=PL123": false,
		"https://www.youtube.com/playlist?list=PL123":            false,
		"https://www.youtube.com/watch?v=short":                  false,
		"https://soundcloud.com/artist/track":                    false,
		"https://notyoutube.com/watch?v=kJQP7kiw5Fk":             false,
		"https://www.youtube.com/@channel":                       false,
	}
	src := New(nil)
	for link, want := range cases {
		parsed, err := url.Parse(link)
		if err != nil {
			t.Fatal(err)
		}
		if got := src.Matches(parsed); got != want {
			t.Errorf("Matches(%q) = %v, want %v", link, got, want)
		}
	}
}

func TestClockMillis(t *testing.T) {
	cases := map[string]uint64{"4:02": 242000, "1:04:02": 3842000, "": 0, "LIVE": 0}
	for clock, want := range cases {
		if got := clockMillis(clock); got != want {
			t.Errorf("clockMillis(%q) = %d, want %d", clock, got, want)
		}
	}
}
