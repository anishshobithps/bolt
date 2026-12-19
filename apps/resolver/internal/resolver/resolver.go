package resolver

import (
	"context"
	"encoding/binary"
	"strconv"
	"strings"
	"time"

	"github.com/hashicorp/golang-lru/v2/expirable"
	"golang.org/x/sync/singleflight"
	"google.golang.org/protobuf/proto"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
	"github.com/anishshobithps/bolt/apps/resolver/internal/cache"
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
	shared   cache.Shared
	searches *expirable.LRU[string, *boltv1.ResolveResponse]
	streams  *expirable.LRU[string, *cachedStream]
	flights  singleflight.Group
}

type cachedStream struct {
	stream    *boltv1.Stream
	expiresAt time.Time
}

func New(sources Sources, shared cache.Shared) *Service {
	if shared == nil {
		shared = cache.None{}
	}
	return &Service{
		sources:  sources,
		shared:   shared,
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
		return s.searchFresh(shared, key, query, limit)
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
	key := "stream:" + uri
	result, err, _ := s.flights.Do(key, func() (any, error) {
		shared, cancel := detached(ctx)
		defer cancel()
		return s.streamFresh(shared, key, uri)
	})
	if err != nil {
		return nil, err
	}
	cached := result.(*cachedStream)
	s.streams.Add(uri, cached)
	return cached.stream, nil
}

func (s *Service) searchFresh(ctx context.Context, key, query string, limit uint32) (*boltv1.ResolveResponse, error) {
	if response, ok := s.sharedSearch(ctx, key); ok {
		return response, nil
	}
	response, err := s.sources.Resolve(ctx, query, limit)
	if err != nil {
		return nil, err
	}
	if body, err := proto.Marshal(response); err == nil {
		s.shared.Set(ctx, key, body, searchTTL)
	}
	return response, nil
}

func (s *Service) sharedSearch(ctx context.Context, key string) (*boltv1.ResolveResponse, bool) {
	body, ok := s.shared.Get(ctx, key)
	if !ok {
		return nil, false
	}
	response := &boltv1.ResolveResponse{}
	return response, proto.Unmarshal(body, response) == nil
}

func (s *Service) streamFresh(ctx context.Context, key, uri string) (*cachedStream, error) {
	if cached, ok := s.sharedStream(ctx, key); ok && time.Now().Before(cached.expiresAt) {
		return cached, nil
	}
	stream, err := s.sources.Stream(ctx, uri)
	if err != nil {
		return nil, err
	}
	cached := &cachedStream{stream: stream.Stream, expiresAt: expiryOr(stream.ExpiresAt)}
	if body, err := encodeStream(cached); err == nil {
		s.shared.Set(ctx, key, body, time.Until(cached.expiresAt))
	}
	return cached, nil
}

func (s *Service) sharedStream(ctx context.Context, key string) (*cachedStream, bool) {
	body, ok := s.shared.Get(ctx, key)
	if !ok {
		return nil, false
	}
	return decodeStream(body)
}

func encodeStream(cached *cachedStream) ([]byte, error) {
	body, err := proto.Marshal(cached.stream)
	if err != nil {
		return nil, err
	}
	return append(binary.BigEndian.AppendUint64(nil, uint64(cached.expiresAt.UnixMilli())), body...), nil
}

func decodeStream(body []byte) (*cachedStream, bool) {
	if len(body) < 8 {
		return nil, false
	}
	stream := &boltv1.Stream{}
	if proto.Unmarshal(body[8:], stream) != nil {
		return nil, false
	}
	return &cachedStream{stream: stream, expiresAt: time.UnixMilli(int64(binary.BigEndian.Uint64(body[:8])))}, true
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
