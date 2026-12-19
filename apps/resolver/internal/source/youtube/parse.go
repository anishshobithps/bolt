package youtube

import (
	"fmt"
	"strconv"
	"strings"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

const (
	watchURL  = "https://www.youtube.com/watch?v="
	liveBadge = "BADGE_STYLE_TYPE_LIVE_NOW"
)

type text struct {
	SimpleText string `json:"simpleText"`
	Runs       []struct {
		Text string `json:"text"`
	} `json:"runs"`
}

type thumbnails struct {
	Thumbnails []struct {
		URL    string `json:"url"`
		Width  int    `json:"width"`
		Height int    `json:"height"`
	} `json:"thumbnails"`
}

type videoRenderer struct {
	VideoID    string     `json:"videoId"`
	Title      text       `json:"title"`
	OwnerText  text       `json:"ownerText"`
	LengthText text       `json:"lengthText"`
	Thumbnail  thumbnails `json:"thumbnail"`
	Badges     []struct {
		Badge struct {
			Style string `json:"style"`
		} `json:"metadataBadgeRenderer"`
	} `json:"badges"`
}

type searchReply struct {
	Contents struct {
		Results struct {
			Primary struct {
				Sections struct {
					Contents []searchSection `json:"contents"`
				} `json:"sectionListRenderer"`
			} `json:"primaryContents"`
		} `json:"twoColumnSearchResultsRenderer"`
	} `json:"contents"`
}

type searchSection struct {
	Items struct {
		Contents []struct {
			Video *videoRenderer `json:"videoRenderer"`
		} `json:"contents"`
	} `json:"itemSectionRenderer"`
}

type playerReply struct {
	Status struct {
		Status string `json:"status"`
		Reason string `json:"reason"`
	} `json:"playabilityStatus"`
	Details struct {
		VideoID       string     `json:"videoId"`
		Title         string     `json:"title"`
		Author        string     `json:"author"`
		LengthSeconds string     `json:"lengthSeconds"`
		IsLive        bool       `json:"isLive"`
		Thumbnail     thumbnails `json:"thumbnail"`
	} `json:"videoDetails"`
}

func (t text) String() string {
	if t.SimpleText != "" {
		return t.SimpleText
	}
	var joined strings.Builder
	for _, run := range t.Runs {
		joined.WriteString(run.Text)
	}
	return joined.String()
}

func (t thumbnails) best() string {
	best, area := "", -1
	for _, thumb := range t.Thumbnails {
		if thumb.Width*thumb.Height > area {
			best, area = thumb.URL, thumb.Width*thumb.Height
		}
	}
	return best
}

func (r *searchReply) videos() []*videoRenderer {
	var videos []*videoRenderer
	for _, section := range r.Contents.Results.Primary.Sections.Contents {
		for _, item := range section.Items.Contents {
			if item.Video != nil && item.Video.VideoID != "" {
				videos = append(videos, item.Video)
			}
		}
	}
	return videos
}

func (r *searchReply) tracks(limit uint32) []*boltv1.Track {
	tracks := make([]*boltv1.Track, 0, limit)
	seen := make(map[string]bool)
	for _, video := range r.videos() {
		if uint32(len(tracks)) == limit {
			break
		}
		if !seen[video.VideoID] {
			seen[video.VideoID] = true
			tracks = append(tracks, video.track())
		}
	}
	return tracks
}

func (v *videoRenderer) live() bool {
	for _, badge := range v.Badges {
		if badge.Badge.Style == liveBadge {
			return true
		}
	}
	return false
}

func (v *videoRenderer) track() *boltv1.Track {
	track := newTrack(v.VideoID, v.Title.String(), v.Thumbnail.best())
	track.Author = v.OwnerText.String()
	track.DurationMs = clockMillis(v.LengthText.String())
	track.IsLive = v.live()
	return track
}

func (r *playerReply) track() (*boltv1.Track, error) {
	details := r.Details
	if details.VideoID == "" {
		return nil, fmt.Errorf("youtube player: %s %s", r.Status.Status, r.Status.Reason)
	}
	seconds, _ := strconv.ParseUint(details.LengthSeconds, 10, 64)
	track := newTrack(details.VideoID, details.Title, details.Thumbnail.best())
	track.Author = details.Author
	track.DurationMs = seconds * 1000
	track.IsLive = details.IsLive
	return track, nil
}

func newTrack(id, title, artwork string) *boltv1.Track {
	return &boltv1.Track{
		Id:         "youtube:" + id,
		Source:     "youtube",
		Title:      title,
		Uri:        watchURL + id,
		ArtworkUrl: artwork,
	}
}

func clockMillis(clock string) uint64 {
	var seconds uint64
	for _, part := range strings.Split(clock, ":") {
		value, err := strconv.ParseUint(part, 10, 64)
		if err != nil {
			return 0
		}
		seconds = seconds*60 + value
	}
	return seconds * 1000
}
