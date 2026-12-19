package cache

import (
	"context"
	"io"
	"log/slog"
	"os"
	"testing"
	"time"
)

func testRedis(t *testing.T, url string) *Redis {
	t.Helper()
	shared, err := NewRedis(url, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = shared.Close() })
	return shared
}

func TestRedisStoresAndExpiresEntries(t *testing.T) {
	url := os.Getenv("BOLT_TEST_REDIS_URL")
	if url == "" {
		t.Skip("set BOLT_TEST_REDIS_URL to run against a real Redis")
	}
	shared := testRedis(t, url)
	ctx := context.Background()
	key := "test:" + t.Name() + ":" + time.Now().String()

	if _, ok := shared.Get(ctx, key); ok {
		t.Fatal("a fresh key was found")
	}
	shared.Set(ctx, key, []byte("value"), 200*time.Millisecond)
	if value, ok := shared.Get(ctx, key); !ok || string(value) != "value" {
		t.Fatalf("got %q, %v", value, ok)
	}
	time.Sleep(400 * time.Millisecond)
	if _, ok := shared.Get(ctx, key); ok {
		t.Fatal("the key outlived its ttl")
	}
	shared.Set(ctx, key, []byte("value"), 0)
	if _, ok := shared.Get(ctx, key); ok {
		t.Fatal("a key without a ttl was stored")
	}
}

func TestUnreachableRedisIsAQuickMiss(t *testing.T) {
	shared := testRedis(t, "redis://127.0.0.1:1/0")
	started := time.Now()
	shared.Set(context.Background(), "key", []byte("value"), time.Minute)
	if _, ok := shared.Get(context.Background(), "key"); ok {
		t.Fatal("an unreachable redis returned a value")
	}
	if elapsed := time.Since(started); elapsed > time.Second {
		t.Fatalf("an unreachable redis took %v", elapsed)
	}
}

func TestBadRedisURLIsRejected(t *testing.T) {
	if _, err := NewRedis("not-a-url", slog.Default()); err == nil {
		t.Fatal("a bad url was accepted")
	}
}
