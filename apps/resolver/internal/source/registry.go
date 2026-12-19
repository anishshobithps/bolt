package source

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/url"
	"strings"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

type Registry struct {
	sources       []Source
	searchers     map[string][]Source
	defaultSearch string
	logger        *slog.Logger
}

func NewRegistry(logger *slog.Logger, defaultSearch string, sources ...Source) (*Registry, error) {
	searchers := indexSearchers(sources)
	defaultSearch = strings.ToLower(strings.TrimSpace(defaultSearch))
	if len(searchers[defaultSearch]) == 0 {
		return nil, fmt.Errorf("default search %q is not offered by any source", defaultSearch)
	}
	return &Registry{sources: sources, searchers: searchers, defaultSearch: defaultSearch, logger: logger}, nil
}

func (r *Registry) Names() []string {
	names := make([]string, 0, len(r.sources))
	for _, src := range r.sources {
		names = append(names, src.Name())
	}
	return names
}

func (r *Registry) Resolve(ctx context.Context, query string, limit uint32) (*boltv1.ResolveResponse, error) {
	if link, ok := parseLink(query); ok {
		return firstSuccess(ctx, r.logger, r.forLink(link), func(src Source) (*boltv1.ResolveResponse, error) {
			return src.Load(ctx, query, limit)
		})
	}
	prefix, terms := r.splitSearch(query)
	if terms == "" {
		return nil, ErrEmptyQuery
	}
	return firstSuccess(ctx, r.logger, r.searchers[prefix], func(src Source) (*boltv1.ResolveResponse, error) {
		return src.Search(ctx, prefix, terms, limit)
	})
}

func (r *Registry) Stream(ctx context.Context, uri string) (*Stream, error) {
	link, ok := parseLink(uri)
	if !ok {
		return nil, ErrUnsupported
	}
	return firstSuccess(ctx, r.logger, r.forLink(link), func(src Source) (*Stream, error) {
		return src.Stream(ctx, uri)
	})
}

func (r *Registry) Close() error {
	var failures []error
	for _, src := range r.sources {
		if closer, ok := src.(io.Closer); ok {
			failures = append(failures, closer.Close())
		}
	}
	return errors.Join(failures...)
}

func (r *Registry) forLink(link *url.URL) []Source {
	var matched []Source
	for _, src := range r.sources {
		if src.Matches(link) {
			matched = append(matched, src)
		}
	}
	return matched
}

func (r *Registry) splitSearch(query string) (string, string) {
	prefix, terms, found := strings.Cut(query, ":")
	prefix = strings.ToLower(strings.TrimSpace(prefix))
	if _, known := r.searchers[prefix]; found && known {
		return prefix, strings.TrimSpace(terms)
	}
	return r.defaultSearch, strings.TrimSpace(query)
}

func firstSuccess[T any](ctx context.Context, logger *slog.Logger, candidates []Source, call func(Source) (T, error)) (T, error) {
	var zero T
	var failures []error
	for _, src := range candidates {
		result, err := call(src)
		if err == nil {
			return result, nil
		}
		if ctx.Err() != nil {
			return zero, err
		}
		if !errors.Is(err, ErrUnsupported) {
			logger.Warn("source failed", "source", src.Name(), "error", err)
			failures = append(failures, fmt.Errorf("%s: %w", src.Name(), err))
		}
	}
	if len(failures) == 0 {
		return zero, ErrUnsupported
	}
	return zero, errors.Join(failures...)
}

func indexSearchers(sources []Source) map[string][]Source {
	searchers := make(map[string][]Source)
	for _, src := range sources {
		for _, prefix := range src.SearchPrefixes() {
			searchers[prefix] = append(searchers[prefix], src)
		}
	}
	return searchers
}

func parseLink(query string) (*url.URL, bool) {
	parsed, err := url.Parse(query)
	if err != nil || parsed.Host == "" {
		return nil, false
	}
	return parsed, parsed.Scheme == "http" || parsed.Scheme == "https"
}
