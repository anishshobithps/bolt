package ytdlp

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestToResponseMapsSearchEntries(t *testing.T) {
	found := &info{
		Type:         "playlist",
		ExtractorKey: "YoutubeSearch",
		Entries: []info{
			{ID: "a", Title: "song", IEKey: "Youtube", Duration: 1.5},
			{ID: "b", Title: "other", IEKey: "Youtube"},
		},
	}
	response := toResponse(found, 1)
	if len(response.GetTracks()) != 1 || response.GetPlaylistTitle() != "" {
		t.Fatalf("unexpected response %v", response)
	}
	track := response.GetTracks()[0]
	if track.GetId() != "youtube:a" || track.GetSource() != "youtube" || track.GetDurationMs() != 1500 {
		t.Fatalf("unexpected track %v", track)
	}
}

func TestToResponseKeepsWholePlaylists(t *testing.T) {
	found := &info{
		Type:         "playlist",
		Title:        "mix",
		ExtractorKey: "YoutubeTab",
		Entries:      []info{{ID: "a"}, {ID: "b"}},
	}
	response := toResponse(found, 1)
	if len(response.GetTracks()) != 2 || response.GetPlaylistTitle() != "mix" {
		t.Fatalf("unexpected response %v", response)
	}
}

func TestExpiryOfReadsTheExpireParameter(t *testing.T) {
	got := expiryOf("https://cdn.example/a?expire=4102444800")
	if want := time.Unix(4102444800, 0).Add(-expiryMargin); !got.Equal(want) {
		t.Fatalf("got %v, want %v", got, want)
	}
	if got := expiryOf("https://cdn.example/a"); !got.IsZero() {
		t.Fatalf("got %v for a link without expiry, want zero", got)
	}
}

func TestWaitUntilHoldsUntilAvailable(t *testing.T) {
	start := time.Now()
	if err := waitUntil(context.Background(), start.Add(40*time.Millisecond)); err != nil {
		t.Fatal(err)
	}
	if elapsed := time.Since(start); elapsed < 40*time.Millisecond {
		t.Fatalf("returned after %v, want at least 40ms", elapsed)
	}
}

func TestWaitUntilSkipsPastTimes(t *testing.T) {
	start := time.Now()
	if err := waitUntil(context.Background(), time.Unix(0, 0)); err != nil {
		t.Fatal(err)
	}
	if elapsed := time.Since(start); elapsed > 20*time.Millisecond {
		t.Fatalf("waited %v for a time in the past", elapsed)
	}
}

func TestWaitUntilStopsWhenContextEnds(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if err := waitUntil(ctx, time.Now().Add(time.Minute)); !errors.Is(err, context.Canceled) {
		t.Fatalf("got %v, want context.Canceled", err)
	}
}

func TestYouTubeTracksWithoutArtworkGetTheVideoThumbnail(t *testing.T) {
	bare := toTrack(&info{ID: "kJQP7kiw5Fk", ExtractorKey: "Youtube"})
	if bare.GetArtworkUrl() != "https://i.ytimg.com/vi/kJQP7kiw5Fk/hqdefault.jpg" {
		t.Fatalf("got artwork %q", bare.GetArtworkUrl())
	}
	kept := toTrack(&info{ID: "a", ExtractorKey: "Youtube", Thumbnail: "https://cdn.example/a.jpg"})
	other := toTrack(&info{ID: "a", ExtractorKey: "Soundcloud"})
	if kept.GetArtworkUrl() != "https://cdn.example/a.jpg" || other.GetArtworkUrl() != "" {
		t.Fatalf("got %q and %q", kept.GetArtworkUrl(), other.GetArtworkUrl())
	}
}
