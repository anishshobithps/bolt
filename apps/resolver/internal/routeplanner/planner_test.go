package routeplanner

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/netip"
	"testing"
	"time"
)

var errBanned = errors.New("http 429")

func isBanned(err error) bool { return errors.Is(err, errBanned) }

func newPlanner(t *testing.T, cfg Config) *Planner {
	t.Helper()
	planner, err := New(cfg, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	return planner
}

func next(t *testing.T, p *Planner) netip.Addr {
	t.Helper()
	addr, err := p.Next()
	if err != nil {
		t.Fatal(err)
	}
	return addr
}

func TestNoBlocksMeansNoPlanner(t *testing.T) {
	planner := newPlanner(t, Config{})
	if planner != nil {
		t.Fatal("got a planner without ip blocks")
	}
	if addr := next(t, planner); addr.IsValid() {
		t.Fatalf("disabled planner picked %v", addr)
	}
	if _, enabled := planner.Status(); enabled {
		t.Fatal("disabled planner reports enabled")
	}
}

func TestRotateOnBanStepsThroughIPv4AndSkipsReservedAddresses(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"192.0.2.0/30"}, Excluded: []string{"192.0.2.2"}})
	first := next(t, planner)
	if first != netip.MustParseAddr("192.0.2.1") || next(t, planner) != first {
		t.Fatalf("got %v, want 192.0.2.1 until it is banned", first)
	}
	planner.MarkFailing(first)
	if _, err := planner.Next(); !errors.Is(err, ErrExhausted) {
		t.Fatalf("got %v, want ErrExhausted with .0 and .3 reserved and .2 excluded", err)
	}
}

func TestRotateOnBanMovesToTheNextSlash64ForIPv6(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"2001:db8::/48"}})
	first := next(t, planner)
	planner.MarkFailing(first)
	second := next(t, planner)
	if first != netip.MustParseAddr("2001:db8::1") || second != netip.MustParseAddr("2001:db8:0:1::1") {
		t.Fatalf("got %v then %v", first, second)
	}
	status, _ := planner.Status()
	if status.Current != second || status.Rotations != 1 || len(status.Failing) != 1 {
		t.Fatalf("unexpected status %+v", status)
	}
}

func TestLoadBalanceStaysInsideCombinedBlocks(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"2001:db8:1::/64", "2001:db8:2::/64"}, Strategy: "LoadBalance"})
	blocks := []netip.Prefix{netip.MustParsePrefix("2001:db8:1::/64"), netip.MustParsePrefix("2001:db8:2::/64")}
	seen := map[netip.Prefix]bool{}
	for range 200 {
		addr := next(t, planner)
		for _, block := range blocks {
			if block.Contains(addr) {
				seen[block] = true
			}
		}
	}
	if len(seen) != 2 {
		t.Fatalf("load balance used %d of 2 blocks", len(seen))
	}
}

func TestNanoSwitchChangesAddressEveryPick(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"2001:db8::/64"}, Strategy: "NanoSwitch"})
	if first, second := next(t, planner), next(t, planner); first == second {
		t.Fatalf("nano switch reused %v", first)
	}
}

func TestRotatingNanoSwitchMovesSlash64OnBan(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"2001:db8::/63"}, Strategy: "rotating-nano-switch"})
	low, high := netip.MustParsePrefix("2001:db8::/64"), netip.MustParsePrefix("2001:db8:0:1::/64")
	first := next(t, planner)
	planner.MarkFailing(first)
	second := next(t, planner)
	planner.MarkFailing(second)
	third := next(t, planner)
	if !low.Contains(first) || !high.Contains(second) || !low.Contains(third) {
		t.Fatalf("got %v, %v, %v; want low, high, low", first, second, third)
	}
}

func TestNanoStrategiesRejectSmallBlocks(t *testing.T) {
	for _, cfg := range []Config{
		{Blocks: []string{"2001:db8::/80"}, Strategy: "nano-switch"},
		{Blocks: []string{"192.0.2.0/24"}, Strategy: "rotating-nano-switch"},
		{Blocks: []string{"192.0.2.0/24", "2001:db8::/64"}},
		{Blocks: []string{"192.0.2.0/24"}, Strategy: "fastest"},
	} {
		if _, err := New(cfg, slog.New(slog.NewTextHandler(io.Discard, nil))); err == nil {
			t.Errorf("accepted %+v", cfg)
		}
	}
}

func TestBansExpireAfterTheCooldownAndCanBeFreed(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"192.0.2.1/32", "192.0.2.9/32"}, Cooldown: time.Hour})
	clock := time.Now()
	planner.now = func() time.Time { return clock }
	first := next(t, planner)
	planner.MarkFailing(first)
	second := next(t, planner)
	planner.MarkFailing(second)
	if freed := planner.Free(second); freed != 1 || next(t, planner) != second {
		t.Fatalf("freeing %v did not make it usable again", second)
	}
	planner.MarkFailing(second)
	clock = clock.Add(time.Hour)
	if addr := next(t, planner); addr != first && addr != second {
		t.Fatalf("got %v after the cooldown", addr)
	}
	if status, _ := planner.Status(); len(status.Failing) != 0 {
		t.Fatalf("bans survived the cooldown: %v", status.Failing)
	}
}

func TestAttemptRotatesOnBansUpToTheRetryLimit(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"2001:db8::/48"}, Retries: 2})
	var used []netip.Addr
	_, err := Attempt(context.Background(), planner, isBanned, func(addr netip.Addr) (int, error) {
		used = append(used, addr)
		return 0, errBanned
	})
	if !errors.Is(err, errBanned) || len(used) != 3 || used[0] == used[1] || used[1] == used[2] {
		t.Fatalf("got %v after %v", err, used)
	}
}

func TestAttemptDoesNotRetryOtherErrors(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"2001:db8::/48"}, Retries: 3})
	calls := 0
	_, err := Attempt(context.Background(), planner, isBanned, func(netip.Addr) (int, error) {
		calls++
		return 0, io.ErrUnexpectedEOF
	})
	if !errors.Is(err, io.ErrUnexpectedEOF) || calls != 1 {
		t.Fatalf("got %v after %d calls", err, calls)
	}
	if status, _ := planner.Status(); len(status.Failing) != 0 {
		t.Fatal("a non-ban error marked an address as failing")
	}
}

func TestAttemptKeepsTheBanWhenThePoolRunsOut(t *testing.T) {
	planner := newPlanner(t, Config{Blocks: []string{"192.0.2.1/32"}, Retries: 3})
	_, err := Attempt(context.Background(), planner, isBanned, func(netip.Addr) (int, error) {
		return 0, errBanned
	})
	if !errors.Is(err, errBanned) || !errors.Is(err, ErrExhausted) {
		t.Fatalf("got %v, want the ban and ErrExhausted", err)
	}
}
