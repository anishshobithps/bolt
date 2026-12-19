package cache

import (
	"context"
	"time"
)

type Shared interface {
	Get(ctx context.Context, key string) ([]byte, bool)
	Set(ctx context.Context, key string, value []byte, ttl time.Duration)
}

type None struct{}

func (None) Get(context.Context, string) ([]byte, bool) { return nil, false }

func (None) Set(context.Context, string, []byte, time.Duration) {}
