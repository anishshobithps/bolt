package ytdlp

import (
	"context"
	"fmt"
	"log/slog"
	"net/url"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"time"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source"
)

const audioFormat = "bestaudio[acodec=opus][asr=48000]/bestaudio[acodec=opus]/bestaudio"

type Source struct {
	bin           string
	playlistLimit int
	logger        *slog.Logger
	planner       *routeplanner.Planner
	slots         chan struct{}
	mu            sync.Mutex
	groups        map[int]struct{}
	closed        bool
}

func New(bin string, playlistLimit int, logger *slog.Logger, planner *routeplanner.Planner) *Source {
	return &Source{
		bin:           bin,
		playlistLimit: playlistLimit,
		logger:        logger.With("source", "ytdlp"),
		planner:       planner,
		slots:         make(chan struct{}, maxProcesses),
		groups:        make(map[int]struct{}),
	}
}

func (s *Source) Version(ctx context.Context) (string, error) {
	out, err := exec.CommandContext(ctx, s.bin, "--version").Output()
	if err != nil {
		return "", fmt.Errorf("yt-dlp at %q is not runnable: %w", s.bin, err)
	}
	return strings.TrimSpace(string(out)), nil
}

func (s *Source) Name() string {
	return "ytdlp"
}

func (s *Source) SearchPrefixes() []string {
	return []string{"ytsearch", "scsearch"}
}

func (s *Source) Matches(*url.URL) bool {
	return true
}

func (s *Source) Search(ctx context.Context, prefix, terms string, limit uint32) (*boltv1.ResolveResponse, error) {
	return s.list(ctx, "search", limit, fmt.Sprintf("%s%d:%s", prefix, limit, terms))
}

func (s *Source) Load(ctx context.Context, link string, limit uint32) (*boltv1.ResolveResponse, error) {
	return s.list(ctx, "load", limit, "--playlist-end", strconv.Itoa(s.playlistLimit), link)
}

func (s *Source) Stream(ctx context.Context, link string) (*source.Stream, error) {
	found, addr, err := s.dump(ctx, "stream", "--no-playlist", "-f", audioFormat, link)
	if err != nil {
		return nil, err
	}
	if err := waitUntil(ctx, time.Unix(found.AvailableAt, 0)); err != nil {
		return nil, err
	}
	stream := toStream(found)
	if addr.IsValid() {
		stream.SourceAddress = addr.String()
	}
	return &source.Stream{Stream: stream, ExpiresAt: expiryOf(found.URL)}, nil
}

func (s *Source) list(ctx context.Context, op string, limit uint32, args ...string) (*boltv1.ResolveResponse, error) {
	found, _, err := s.dump(ctx, op, append([]string{"--flat-playlist"}, args...)...)
	if err != nil {
		return nil, err
	}
	return toResponse(found, limit), nil
}
