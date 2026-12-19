package ytdlp

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"

	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
)

const spawnsChild = `sleep 30 &
echo $! > "$DIR/child"
wait`

func quietLogger() *slog.Logger {
	return slog.New(slog.NewTextHandler(io.Discard, nil))
}

func fakeYtdlp(t *testing.T, script string) (*Source, string) {
	t.Helper()
	return fakeYtdlpWith(t, nil, script)
}

func fakeYtdlpWith(t *testing.T, planner *routeplanner.Planner, script string) (*Source, string) {
	t.Helper()
	dir := t.TempDir()
	bin := filepath.Join(dir, "yt-dlp")
	body := "#!/bin/sh\nDIR=" + dir + "\necho x >> \"$DIR/calls\"\n" + script + "\n"
	if err := os.WriteFile(bin, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}
	return New(bin, 100, quietLogger(), planner), dir
}

func runs(t *testing.T, dir string) int {
	t.Helper()
	data, err := os.ReadFile(filepath.Join(dir, "calls"))
	if err != nil {
		t.Fatal(err)
	}
	return strings.Count(string(data), "x")
}

func eventually(t *testing.T, what string, check func() bool) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for !check() {
		if time.Now().After(deadline) {
			t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func childPID(t *testing.T, dir string) int {
	t.Helper()
	var pid int
	eventually(t, "the child pid", func() bool {
		data, err := os.ReadFile(filepath.Join(dir, "child"))
		pid, _ = strconv.Atoi(strings.TrimSpace(string(data)))
		return err == nil && pid > 0
	})
	return pid
}

func assertGone(t *testing.T, pid int) {
	t.Helper()
	eventually(t, "the child to exit", func() bool {
		return errors.Is(syscall.Kill(pid, 0), syscall.ESRCH)
	})
}

func TestDumpRetriesAfterACrash(t *testing.T) {
	src, dir := fakeYtdlp(t, `if [ ! -f "$DIR/crashed" ]; then touch "$DIR/crashed"; kill -9 $$; fi
echo '{"id":"a"}'`)
	found, _, err := src.dump(context.Background(), "stream", "x")
	if err != nil {
		t.Fatal(err)
	}
	if found.ID != "a" || runs(t, dir) != 2 {
		t.Fatalf("got id %q after %d runs, want a after 2", found.ID, runs(t, dir))
	}
}

func TestDumpRetriesOnlyTransientFailures(t *testing.T) {
	cases := map[string]int{
		"ERROR: Unable to download API page: HTTP Error 503": 2,
		"ERROR: [youtube] a: Video unavailable":              1,
	}
	for stderr, want := range cases {
		src, dir := fakeYtdlp(t, "echo '"+stderr+"' >&2\nexit 1")
		_, _, err := src.dump(context.Background(), "load", "x")
		if err == nil || !strings.Contains(err.Error(), stderr) {
			t.Fatalf("%q: got error %v", stderr, err)
		}
		if got := runs(t, dir); got != want {
			t.Fatalf("%q: ran %d times, want %d", stderr, got, want)
		}
	}
}

func TestDumpKillsTheProcessGroupWhenCanceled(t *testing.T) {
	src, dir := fakeYtdlp(t, spawnsChild)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	done := make(chan error, 1)
	go func() {
		_, _, err := src.dump(ctx, "stream", "x")
		done <- err
	}()
	child := childPID(t, dir)
	cancel()
	if err := <-done; err == nil {
		t.Fatal("dump succeeded after its context ended")
	}
	assertGone(t, child)
	if got := runs(t, dir); got != 1 {
		t.Fatalf("ran %d times after a cancel, want 1", got)
	}
}

func TestCloseKillsRunningProcessesAndRefusesNewOnes(t *testing.T) {
	src, dir := fakeYtdlp(t, spawnsChild)
	done := make(chan error, 1)
	go func() {
		_, _, err := src.dump(context.Background(), "stream", "x")
		done <- err
	}()
	child := childPID(t, dir)
	if err := src.Close(); err != nil {
		t.Fatal(err)
	}
	select {
	case err := <-done:
		if err == nil {
			t.Fatal("dump succeeded after Close")
		}
	case <-time.After(5 * time.Second):
		t.Fatal("dump still running after Close")
	}
	assertGone(t, child)
	if _, _, err := src.dump(context.Background(), "stream", "x"); !errors.Is(err, errClosed) {
		t.Fatalf("got %v after Close, want errClosed", err)
	}
}

const bansFirstAddress = `ADDR=""
PREV=""
for arg in "$@"; do
  [ "$PREV" = "--source-address" ] && ADDR="$arg"
  PREV="$arg"
done
echo "$ADDR" >> "$DIR/addresses"
if [ ! -f "$DIR/banned" ]; then
  echo "$ADDR" > "$DIR/banned"
  echo "ERROR: [youtube] a: Unable to download API page: HTTP Error 429: Too Many Requests" >&2
  exit 1
fi
echo '{"url":"https://cdn.example/a?expire=4102444800","acodec":"opus","asr":48000}'`

func TestStreamRotatesAwayFromABannedAddressAndReportsIt(t *testing.T) {
	planner, err := routeplanner.New(routeplanner.Config{Blocks: []string{"2001:db8::/48"}, Retries: 2}, quietLogger())
	if err != nil {
		t.Fatal(err)
	}
	src, dir := fakeYtdlpWith(t, planner, bansFirstAddress)
	stream, err := src.Stream(context.Background(), "https://youtu.be/a")
	if err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(filepath.Join(dir, "addresses"))
	if err != nil {
		t.Fatal(err)
	}
	used := strings.Fields(string(data))
	if len(used) != 2 || used[0] == used[1] || stream.Stream.GetSourceAddress() != used[1] {
		t.Fatalf("used %v, stream bound to %q", used, stream.Stream.GetSourceAddress())
	}
	status, _ := planner.Status()
	if len(status.Failing) != 1 || status.Failing[0].Address.String() != used[0] {
		t.Fatalf("failing addresses %v, want only %s", status.Failing, used[0])
	}
}

func TestStreamWithoutAPlannerLeavesTheAddressEmpty(t *testing.T) {
	src, _ := fakeYtdlp(t, `echo '{"url":"https://cdn.example/a","acodec":"opus"}'`)
	stream, err := src.Stream(context.Background(), "https://youtu.be/a")
	if err != nil || stream.Stream.GetSourceAddress() != "" {
		t.Fatalf("got %v, %v", stream, err)
	}
}

func TestLoadCapsPlaylists(t *testing.T) {
	src, dir := fakeYtdlp(t, `echo "$@" > "$DIR/args"
echo '{"_type":"playlist","title":"mix","entries":[{"id":"a","ie_key":"Youtube"}]}'`)
	if _, err := src.Load(context.Background(), "https://www.youtube.com/watch?v=a&list=RDa", 1); err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(filepath.Join(dir, "args"))
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(data), "--flat-playlist --playlist-end 100 https://www.youtube.com/watch?v=a&list=RDa") {
		t.Fatalf("yt-dlp ran with %q", data)
	}
}
