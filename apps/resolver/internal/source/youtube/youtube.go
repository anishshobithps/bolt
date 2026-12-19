package youtube

import (
	"context"
	"errors"
	"net/url"
	"time"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source"
)

const (
	endpoint       = "https://www.youtube.com/youtubei/v1/"
	requestTimeout = 10 * time.Second
)

var (
	errNoResults   = errors.New("youtube search returned no videos")
	errRateLimited = errors.New("youtube rate limited this address (http 429)")
)

type Source struct {
	endpoint string
	planner  *routeplanner.Planner
	clients  *clients
}

func New(planner *routeplanner.Planner) *Source {
	return &Source{endpoint: endpoint, planner: planner, clients: newClients()}
}

func (s *Source) Name() string {
	return "youtube"
}

func (s *Source) SearchPrefixes() []string {
	return []string{"ytsearch"}
}

func (s *Source) Matches(link *url.URL) bool {
	return videoID(link) != ""
}

func (s *Source) Search(ctx context.Context, _, terms string, limit uint32) (*boltv1.ResolveResponse, error) {
	var reply searchReply
	if err := s.call(ctx, "search", request{Query: terms, Params: videosOnly}, &reply); err != nil {
		return nil, err
	}
	tracks := reply.tracks(limit)
	if len(tracks) == 0 {
		return nil, errNoResults
	}
	return &boltv1.ResolveResponse{Tracks: tracks}, nil
}

func (s *Source) Load(ctx context.Context, link string, _ uint32) (*boltv1.ResolveResponse, error) {
	parsed, err := url.Parse(link)
	if err != nil || videoID(parsed) == "" {
		return nil, source.ErrUnsupported
	}
	var reply playerReply
	if err := s.call(ctx, "player", request{VideoID: videoID(parsed)}, &reply); err != nil {
		return nil, err
	}
	track, err := reply.track()
	if err != nil {
		return nil, err
	}
	return &boltv1.ResolveResponse{Tracks: []*boltv1.Track{track}}, nil
}

func (s *Source) Stream(context.Context, string) (*source.Stream, error) {
	return nil, source.ErrUnsupported
}
