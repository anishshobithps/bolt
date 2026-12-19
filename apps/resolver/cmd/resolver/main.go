package main

import (
	"context"
	"fmt"
	"log/slog"
	"net"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/health"
	healthpb "google.golang.org/grpc/health/grpc_health_v1"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
	"github.com/anishshobithps/bolt/apps/resolver/internal/cache"
	"github.com/anishshobithps/bolt/apps/resolver/internal/resolver"
	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
	"github.com/anishshobithps/bolt/apps/resolver/internal/server"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source/youtube"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source/ytdlp"
)

const probeTimeout = 10 * time.Second

type builder func(*slog.Logger, *routeplanner.Planner) (source.Source, error)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	if err := run(logger); err != nil {
		logger.Error("resolver stopped", "error", err)
		os.Exit(1)
	}
}

func run(logger *slog.Logger) error {
	planner, err := newPlanner(logger)
	if err != nil {
		return err
	}
	sources, err := newSources(logger, planner, envOr("BOLT_SOURCES", "youtube,ytdlp"), envOr("BOLT_DEFAULT_SEARCH", "ytsearch"))
	if err != nil {
		return err
	}
	defer sources.Close()
	shared, closeShared, err := newShared(logger)
	if err != nil {
		return err
	}
	defer closeShared()
	addr := envOr("BOLT_RESOLVER_ADDR", "127.0.0.1:50052")
	listener, err := net.Listen("tcp", addr)
	if err != nil {
		return err
	}
	grpcServer := newGRPCServer(sources, shared, planner, logger)
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	go func() {
		<-ctx.Done()
		_ = sources.Close()
		grpcServer.GracefulStop()
	}()
	logger.Info("bolt resolver listening", "addr", addr, "sources", sources.Names())
	return grpcServer.Serve(listener)
}

func newPlanner(logger *slog.Logger) (*routeplanner.Planner, error) {
	cooldown, err := time.ParseDuration(envOr("BOLT_IP_BAN_COOLDOWN", "168h"))
	if err != nil {
		return nil, fmt.Errorf("BOLT_IP_BAN_COOLDOWN: %w", err)
	}
	var retries int
	if _, err := fmt.Sscan(envOr("BOLT_IP_RETRY_LIMIT", "3"), &retries); err != nil {
		return nil, fmt.Errorf("BOLT_IP_RETRY_LIMIT: %w", err)
	}
	planner, err := routeplanner.New(routeplanner.Config{
		Blocks:   list(os.Getenv("BOLT_IP_BLOCKS")),
		Strategy: os.Getenv("BOLT_IP_STRATEGY"),
		Excluded: list(os.Getenv("BOLT_IP_EXCLUDED")),
		Cooldown: cooldown,
		Retries:  retries,
	}, logger)
	if err != nil {
		return nil, err
	}
	if current, enabled := planner.Status(); enabled {
		logger.Info("route planner enabled", "strategy", current.Strategy, "blocks", current.Blocks, "size", current.Size.String())
	}
	return planner, nil
}

func catalog() map[string]builder {
	return map[string]builder{
		"youtube": func(_ *slog.Logger, planner *routeplanner.Planner) (source.Source, error) {
			return youtube.New(planner), nil
		},
		"ytdlp": newYtdlp,
	}
}

func newYtdlp(logger *slog.Logger, planner *routeplanner.Planner) (source.Source, error) {
	var limit int
	if _, err := fmt.Sscan(envOr("BOLT_PLAYLIST_LIMIT", "100"), &limit); err != nil || limit < 1 {
		return nil, fmt.Errorf("BOLT_PLAYLIST_LIMIT must be a positive number")
	}
	src := ytdlp.New(envOr("BOLT_YTDLP_BIN", "yt-dlp"), limit, logger, planner)
	ctx, cancel := context.WithTimeout(context.Background(), probeTimeout)
	defer cancel()
	version, err := src.Version(ctx)
	if err != nil {
		return nil, err
	}
	logger.Info("ytdlp ready", "version", version)
	return src, nil
}

func newSources(logger *slog.Logger, planner *routeplanner.Planner, enabled, defaultSearch string) (*source.Registry, error) {
	builders := catalog()
	var sources []source.Source
	for _, name := range list(enabled) {
		build, ok := builders[name]
		if !ok {
			return nil, fmt.Errorf("BOLT_SOURCES names unknown source %q", name)
		}
		src, err := build(logger, planner)
		if err != nil {
			return nil, err
		}
		sources = append(sources, src)
	}
	return source.NewRegistry(logger, defaultSearch, sources...)
}

func newShared(logger *slog.Logger) (cache.Shared, func() error, error) {
	url := strings.TrimSpace(os.Getenv("BOLT_REDIS_URL"))
	if url == "" {
		return cache.None{}, func() error { return nil }, nil
	}
	shared, err := cache.NewRedis(url, logger)
	if err != nil {
		return nil, nil, fmt.Errorf("BOLT_REDIS_URL: %w", err)
	}
	logger.Info("sharing the resolver cache through redis")
	return shared, shared.Close, nil
}

func newGRPCServer(sources *source.Registry, shared cache.Shared, planner *routeplanner.Planner, logger *slog.Logger) *grpc.Server {
	grpcServer := grpc.NewServer()
	boltv1.RegisterResolverServiceServer(grpcServer, server.New(resolver.New(sources, shared), planner, logger))
	healthpb.RegisterHealthServer(grpcServer, health.NewServer())
	return grpcServer
}

func list(value string) []string {
	var items []string
	for _, item := range strings.Split(value, ",") {
		if item = strings.TrimSpace(item); item != "" {
			items = append(items, item)
		}
	}
	return items
}

func envOr(key, fallback string) string {
	if value, ok := os.LookupEnv(key); ok && value != "" {
		return value
	}
	return fallback
}
