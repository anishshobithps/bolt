package resolver

import (
	"context"
	"io"
	"log/slog"
	"os"
	"sync"
	"testing"
	"time"

	"github.com/anishshobithps/bolt/apps/resolver/internal/cache"
)

type mapCache struct {
	mu      sync.Mutex
	entries map[string][]byte
	ttls    map[string]time.Duration
}

func newMapCache() *mapCache {
	return &mapCache{entries: map[string][]byte{}, ttls: map[string]time.Duration{}}
}

func (m *mapCache) Get(_ context.Context, key string) ([]byte, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	value, ok := m.entries[key]
	return value, ok
}

func (m *mapCache) Set(_ context.Context, key string, value []byte, ttl time.Duration) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.entries[key] = value
	m.ttls[key] = ttl
}

func openGate() chan struct{} {
	gate := make(chan struct{})
	close(gate)
	return gate
}

func TestReplicasShareSearchResults(t *testing.T) {
	shared := newMapCache()
	sources := &fakeSources{gate: openGate()}
	first, second := New(sources, shared), New(sources, shared)
	if _, err := first.Resolve(context.Background(), "song", 1); err != nil {
		t.Fatal(err)
	}
	response, err := second.Resolve(context.Background(), "song", 1)
	if err != nil {
		t.Fatal(err)
	}
	if got := sources.calls.Load(); got != 1 {
		t.Fatalf("sources called %d times, want 1", got)
	}
	if response.GetTracks()[0].GetId() != "youtube:song" {
		t.Fatalf("shared result decoded as %v", response)
	}
	if ttl := shared.ttls["resolve:1:song"]; ttl != searchTTL {
		t.Fatalf("search stored for %v, want %v", ttl, searchTTL)
	}
}

func TestReplicasShareStreamsUntilTheyExpire(t *testing.T) {
	shared := newMapCache()
	expiresAt := time.Now().Add(time.Hour).Truncate(time.Millisecond)
	sources := &fakeSources{expiresAt: expiresAt}
	if _, err := New(sources, shared).ResolveStream(context.Background(), "https://youtu.be/a"); err != nil {
		t.Fatal(err)
	}
	stream, err := New(sources, shared).ResolveStream(context.Background(), "https://youtu.be/a")
	if err != nil {
		t.Fatal(err)
	}
	if got := sources.calls.Load(); got != 1 {
		t.Fatalf("sources called %d times, want 1", got)
	}
	if stream.GetUrl() != "https://cdn.example/a" {
		t.Fatalf("shared stream decoded as %v", stream)
	}
	ttl := shared.ttls["stream:https://youtu.be/a"]
	if ttl <= 59*time.Minute || ttl > time.Hour {
		t.Fatalf("stream stored for %v, want close to an hour", ttl)
	}
}

func TestExpiredSharedStreamsAreRefetched(t *testing.T) {
	shared := newMapCache()
	stale, err := encodeStream(&cachedStream{stream: nil, expiresAt: time.Now().Add(-time.Minute)})
	if err != nil {
		t.Fatal(err)
	}
	shared.Set(context.Background(), "stream:https://youtu.be/a", stale, time.Hour)
	sources := &fakeSources{expiresAt: time.Now().Add(time.Hour)}
	if _, err := New(sources, shared).ResolveStream(context.Background(), "https://youtu.be/a"); err != nil {
		t.Fatal(err)
	}
	if got := sources.calls.Load(); got != 1 {
		t.Fatalf("sources called %d times, want 1", got)
	}
}

func TestStreamEncodingRoundTrips(t *testing.T) {
	expiresAt := time.UnixMilli(1_800_000_000_000)
	body, err := encodeStream(&cachedStream{stream: (&fakeSources{}).stream(), expiresAt: expiresAt})
	if err != nil {
		t.Fatal(err)
	}
	decoded, ok := decodeStream(body)
	if !ok || !decoded.expiresAt.Equal(expiresAt) || decoded.stream.GetUrl() != "https://cdn.example/a" {
		t.Fatalf("decoded %+v, ok %v", decoded, ok)
	}
	if _, ok := decodeStream(body[:4]); ok {
		t.Fatal("a truncated entry decoded")
	}
}

func TestReplicasShareThroughRedis(t *testing.T) {
	url := os.Getenv("BOLT_TEST_REDIS_URL")
	if url == "" {
		t.Skip("set BOLT_TEST_REDIS_URL to run against a real Redis")
	}
	shared, err := cache.NewRedis(url, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	defer shared.Close()
	uri := "https://youtu.be/" + time.Now().Format(time.RFC3339Nano)
	sources := &fakeSources{gate: openGate(), expiresAt: time.Now().Add(time.Hour)}
	if _, err := New(sources, shared).ResolveStream(context.Background(), uri); err != nil {
		t.Fatal(err)
	}
	stream, err := New(sources, shared).ResolveStream(context.Background(), uri)
	if err != nil {
		t.Fatal(err)
	}
	if got := sources.calls.Load(); got != 1 || stream.GetSourceAddress() != "2001:db8::1" {
		t.Fatalf("sources called %d times, stream %v", got, stream)
	}
}
