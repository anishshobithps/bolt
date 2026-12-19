package resolver

import (
	"context"
	"strconv"
	"strings"
	"time"

	"github.com/hashicorp/golang-lru/v2/expirable"
	"golang.org/x/sync/singleflight"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source"
)

const (
	defaultLimit  = 5
	maxLimit      = 25
	searchTTL     = 10 * time.Minute
	streamTTL     = 2 * time.Hour
	searchEntries = 2048
	streamEntries = 4096
	lookupTimeout = 30 * time.Second
)

type Sources interface {
	Resolve(ctx context.Context, query string, limit uint32) (*boltv1.ResolveResponse, error)
	Stream(ctx context.Context, uri string) (*source.Stream, error)
}

type Service struct {
	sources  Sources
	searches *expirable.LRU[string, *boltv1.ResolveResponse]
	streams  *expirable.LRU[string, *cachedStream]
	flights  singleflight.Group
}

type cachedStream struct {
	stream    *boltv1.Stream
	expiresAt time.Time
}

func New(sources Sources) *Service {
	return &Service{
		sources:  sources,
		searches: expirable.NewLRU[string, *boltv1.ResolveResponse](searchEntries, nil, searchTTL),
		streams:  expirable.NewLRU[string, *cachedStream](streamEntries, nil, streamTTL),
	}
}

func (s *Service) Resolve(ctx context.Context, query string, limit uint32) (*boltv1.ResolveResponse, error) {
	query = strings.TrimSpace(query)
	limit = clampLimit(limit)
	key := "resolve:" + strconv.FormatUint(uint64(limit), 10) + ":" + query
	if cached, ok := s.searches.Get(key); ok {
		return cached, nil
	}
	result, err, _ := s.flights.Do(key, func() (any, error) {
		shared, cancel := detached(ctx)
		defer cancel()
		return s.sources.Resolve(shared, query, limit)
	})
	if err != nil {
		return nil, err
	}
	response := result.(*boltv1.ResolveResponse)
	s.searches.Add(key, response)
	return response, nil
}

func (s *Service) ResolveStream(ctx context.Context, uri string) (*boltv1.Stream, error) {
	if cached, ok := s.streams.Get(uri); ok && time.Now().Before(cached.expiresAt) {
		return cached.stream, nil
	}
	result, err, _ := s.flights.Do("stream:"+uri, func() (any, error) {
		shared, cancel := detached(ctx)
		defer cancel()
		return s.streamFresh(shared, uri)
	})
	if err != nil {
		return nil, err
	}
	cached := result.(*cachedStream)
	s.streams.Add(uri, cached)
	return cached.stream, nil
}

func (s *Service) streamFresh(ctx context.Context, uri string) (*cachedStream, error) {
	stream, err := s.sources.Stream(ctx, uri)
	if err != nil {
		return nil, err
	}
	return &cachedStream{stream: stream.Stream, expiresAt: expiryOr(stream.ExpiresAt)}, nil
}

func expiryOr(at time.Time) time.Time {
	if at.IsZero() {
		return time.Now().Add(streamTTL)
	}
	return at
}

func detached(ctx context.Context) (context.Context, context.CancelFunc) {
	return context.WithTimeout(context.WithoutCancel(ctx), lookupTimeout)
}

func clampLimit(limit uint32) uint32 {
	if limit == 0 {
		return defaultLimit
	}
	return min(limit, maxLimit)
}
