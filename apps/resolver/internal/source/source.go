package source

import (
	"context"
	"errors"
	"net/url"
	"time"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

var (
	ErrEmptyQuery  = errors.New("query is empty")
	ErrUnsupported = errors.New("no source handles this link")
)

type Source interface {
	Name() string
	SearchPrefixes() []string
	Matches(link *url.URL) bool
	Search(ctx context.Context, prefix, terms string, limit uint32) (*boltv1.ResolveResponse, error)
	Load(ctx context.Context, link string, limit uint32) (*boltv1.ResolveResponse, error)
	Stream(ctx context.Context, link string) (*Stream, error)
}

type Stream struct {
	Stream    *boltv1.Stream
	ExpiresAt time.Time
}
