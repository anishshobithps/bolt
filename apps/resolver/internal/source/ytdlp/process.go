package ytdlp

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/netip"
	"os/exec"
	"strings"
	"syscall"
	"time"

	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
)

const (
	maxProcesses = 8
	retryDelay   = 750 * time.Millisecond
	killGrace    = 2 * time.Second
)

var errClosed = errors.New("yt-dlp source is closed")

var transientMarkers = []string{
	"HTTP Error 5",
	"timed out",
	"Connection reset",
	"Remote end closed",
	"Temporary failure",
	"Unable to download API page",
}

var banMarkers = []string{
	"HTTP Error 429",
	"not a bot",
}

type info struct {
	Type          string            `json:"_type"`
	ID            string            `json:"id"`
	Title         string            `json:"title"`
	URL           string            `json:"url"`
	WebpageURL    string            `json:"webpage_url"`
	Channel       string            `json:"channel"`
	Uploader      string            `json:"uploader"`
	Duration      float64           `json:"duration"`
	ExtractorKey  string            `json:"extractor_key"`
	IEKey         string            `json:"ie_key"`
	LiveStatus    string            `json:"live_status"`
	IsLive        bool              `json:"is_live"`
	Thumbnail     string            `json:"thumbnail"`
	Thumbnails    []thumbnail       `json:"thumbnails"`
	Entries       []info            `json:"entries"`
	ACodec        string            `json:"acodec"`
	Ext           string            `json:"ext"`
	ABR           float64           `json:"abr"`
	ASR           uint32            `json:"asr"`
	HTTPHeaders   map[string]string `json:"http_headers"`
	PlaylistTitle string            `json:"playlist_title"`
	AvailableAt   int64             `json:"available_at"`
}

type thumbnail struct {
	URL    string `json:"url"`
	Width  int    `json:"width"`
	Height int    `json:"height"`
}

type processError struct {
	err     error
	stderr  string
	crashed bool
}

func (e *processError) Error() string {
	return fmt.Sprintf("yt-dlp: %v: %s", e.err, lastLine(e.stderr))
}

func (e *processError) Unwrap() error {
	return e.err
}

func (s *Source) dump(ctx context.Context, op string, args ...string) (*info, netip.Addr, error) {
	var used netip.Addr
	found, err := routeplanner.Attempt(ctx, s.planner, banned, func(addr netip.Addr) (*info, error) {
		used = addr
		return s.dumpFrom(ctx, op, addr, args)
	})
	return found, used, err
}

func (s *Source) dumpFrom(ctx context.Context, op string, addr netip.Addr, args []string) (*info, error) {
	args = withSourceAddress(addr, args)
	out, err := s.run(ctx, op, addr, 1, args)
	if retryable(ctx, err) {
		if err := pause(ctx, retryDelay); err != nil {
			return nil, err
		}
		out, err = s.run(ctx, op, addr, 2, args)
	}
	if err != nil {
		return nil, err
	}
	var found info
	if err := json.Unmarshal(out, &found); err != nil {
		return nil, fmt.Errorf("yt-dlp json: %w", err)
	}
	return &found, nil
}

func withSourceAddress(addr netip.Addr, args []string) []string {
	if !addr.IsValid() {
		return args
	}
	return append([]string{"--source-address", addr.String()}, args...)
}

func (s *Source) run(ctx context.Context, op string, addr netip.Addr, attempt int, args []string) ([]byte, error) {
	if err := s.acquire(ctx); err != nil {
		return nil, err
	}
	defer s.release()
	cmd := s.command(ctx, args)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	started := time.Now()
	if err := cmd.Start(); err != nil {
		return nil, fmt.Errorf("yt-dlp start: %w", err)
	}
	if !s.track(cmd.Process.Pid) {
		_ = killGroup(cmd.Process.Pid)
		_ = cmd.Wait()
		return nil, errClosed
	}
	err := cmd.Wait()
	s.untrack(cmd.Process.Pid)
	_ = killGroup(cmd.Process.Pid)
	if !errors.Is(ctx.Err(), context.Canceled) {
		s.record(op, addr, attempt, cmd, started, err, stderr.String())
	}
	if err != nil {
		return nil, &processError{err: err, stderr: strings.TrimSpace(stderr.String()), crashed: crashed(cmd)}
	}
	return stdout.Bytes(), nil
}

func (s *Source) command(ctx context.Context, args []string) *exec.Cmd {
	base := []string{"-J", "--no-warnings", "--no-progress", "--ignore-config"}
	cmd := exec.CommandContext(ctx, s.bin, append(base, args...)...)
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Cancel = func() error { return killGroup(cmd.Process.Pid) }
	cmd.WaitDelay = killGrace
	return cmd
}

func (s *Source) record(op string, addr netip.Addr, attempt int, cmd *exec.Cmd, started time.Time, err error, stderr string) {
	attrs := []any{
		"op", op,
		"attempt", attempt,
		"pid", cmd.Process.Pid,
		"duration_ms", time.Since(started).Milliseconds(),
		"running", len(s.slots),
	}
	if addr.IsValid() {
		attrs = append(attrs, "address", addr.String())
	}
	if err == nil {
		s.logger.Info("ytdlp process finished", attrs...)
		return
	}
	attrs = append(attrs, "error", err, "crashed", crashed(cmd), "stderr", lastLine(stderr))
	s.logger.Warn("ytdlp process failed", attrs...)
}

func (s *Source) acquire(ctx context.Context) error {
	select {
	case s.slots <- struct{}{}:
		return nil
	case <-ctx.Done():
		return ctx.Err()
	}
}

func (s *Source) release() {
	<-s.slots
}

func (s *Source) track(pid int) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.closed {
		return false
	}
	s.groups[pid] = struct{}{}
	return true
}

func (s *Source) untrack(pid int) {
	s.mu.Lock()
	defer s.mu.Unlock()
	delete(s.groups, pid)
}

func (s *Source) Close() error {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.closed = true
	for pid := range s.groups {
		_ = killGroup(pid)
	}
	return nil
}

func killGroup(pid int) error {
	err := syscall.Kill(-pid, syscall.SIGKILL)
	if errors.Is(err, syscall.ESRCH) {
		return nil
	}
	return err
}

func crashed(cmd *exec.Cmd) bool {
	return cmd.ProcessState != nil && !cmd.ProcessState.Exited()
}

func retryable(ctx context.Context, err error) bool {
	var failed *processError
	if err == nil || ctx.Err() != nil || !errors.As(err, &failed) || banned(err) {
		return false
	}
	return failed.crashed || containsAny(failed.stderr, transientMarkers)
}

func banned(err error) bool {
	var failed *processError
	return errors.As(err, &failed) && containsAny(failed.stderr, banMarkers)
}

func containsAny(text string, markers []string) bool {
	for _, marker := range markers {
		if strings.Contains(text, marker) {
			return true
		}
	}
	return false
}

func lastLine(text string) string {
	lines := strings.Split(strings.TrimSpace(text), "\n")
	return lines[len(lines)-1]
}

func pause(ctx context.Context, wait time.Duration) error {
	timer := time.NewTimer(wait)
	defer timer.Stop()
	select {
	case <-timer.C:
		return nil
	case <-ctx.Done():
		return ctx.Err()
	}
}

func (i *info) link() string {
	if i.WebpageURL != "" {
		return i.WebpageURL
	}
	return i.URL
}

func (i *info) author() string {
	if i.Channel != "" {
		return i.Channel
	}
	return i.Uploader
}

func (i *info) site() string {
	if i.ExtractorKey != "" {
		return strings.ToLower(i.ExtractorKey)
	}
	return strings.ToLower(i.IEKey)
}

func (i *info) live() bool {
	return i.IsLive || i.LiveStatus == "is_live"
}

func (i *info) artwork() string {
	if i.Thumbnail != "" {
		return i.Thumbnail
	}
	best := thumbnail{}
	for _, thumb := range i.Thumbnails {
		if thumb.Width*thumb.Height >= best.Width*best.Height {
			best = thumb
		}
	}
	return best.URL
}
