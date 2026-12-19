package ytdlp

import (
	"context"
	"fmt"
	"net/url"
	"strconv"
	"strings"
	"time"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

const (
	expiryMargin        = 5 * time.Minute
	maxAvailabilityWait = 15 * time.Second
	youtubeArtwork      = "https://i.ytimg.com/vi/%s/hqdefault.jpg"
)

func toResponse(found *info, limit uint32) *boltv1.ResolveResponse {
	if found.Type != "playlist" {
		return &boltv1.ResolveResponse{Tracks: []*boltv1.Track{toTrack(found)}}
	}
	tracks := make([]*boltv1.Track, 0, len(found.Entries))
	for i := range found.Entries {
		tracks = append(tracks, toTrack(&found.Entries[i]))
	}
	if isSearch(found) && uint32(len(tracks)) > limit {
		tracks = tracks[:limit]
	}
	return &boltv1.ResolveResponse{Tracks: tracks, PlaylistTitle: playlistTitle(found)}
}

func toTrack(found *info) *boltv1.Track {
	return &boltv1.Track{
		Id:         found.site() + ":" + found.ID,
		Source:     found.site(),
		Title:      found.Title,
		Author:     found.author(),
		DurationMs: uint64(found.Duration * 1000),
		Uri:        found.link(),
		ArtworkUrl: artworkOf(found),
		IsLive:     found.live(),
	}
}

func artworkOf(found *info) string {
	if artwork := found.artwork(); artwork != "" {
		return artwork
	}
	if found.site() == "youtube" && found.ID != "" {
		return fmt.Sprintf(youtubeArtwork, found.ID)
	}
	return ""
}

func toStream(found *info) *boltv1.Stream {
	return &boltv1.Stream{
		Url:         found.URL,
		Headers:     found.HTTPHeaders,
		Codec:       found.ACodec,
		Container:   found.Ext,
		BitrateKbps: uint32(found.ABR),
		SampleRate:  found.ASR,
	}
}

func isSearch(found *info) bool {
	return strings.Contains(strings.ToLower(found.ExtractorKey), "search")
}

func playlistTitle(found *info) string {
	if isSearch(found) {
		return ""
	}
	return found.Title
}

func waitUntil(ctx context.Context, at time.Time) error {
	wait := min(time.Until(at), maxAvailabilityWait)
	if wait <= 0 {
		return nil
	}
	timer := time.NewTimer(wait)
	defer timer.Stop()
	select {
	case <-timer.C:
		return nil
	case <-ctx.Done():
		return ctx.Err()
	}
}

func expiryOf(streamURL string) time.Time {
	parsed, err := url.Parse(streamURL)
	if err != nil {
		return time.Time{}
	}
	seconds, err := strconv.ParseInt(parsed.Query().Get("expire"), 10, 64)
	if err != nil {
		return time.Time{}
	}
	return time.Unix(seconds, 0).Add(-expiryMargin)
}
