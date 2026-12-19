package ui

import (
	"context"
	"errors"
	"strings"
	"testing"

	tea "github.com/charmbracelet/bubbletea"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/anishshobithps/bolt/apps/cli/internal/client"
	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

type fakeBackend struct {
	freed   [][]string
	queries []string
}

func (f *fakeBackend) Snapshot(context.Context) client.Snapshot {
	return client.Snapshot{
		Engines: []client.Engine{{Address: "10.0.0.1:50051", Stats: &boltv1.EngineStats{Players: 3, PlayingPlayers: 2, UptimeMs: 3_900_000}}},
		Routes:  &boltv1.GetRoutePlannerResponse{},
	}
}

func (f *fakeBackend) Search(_ context.Context, query string, _ uint32) ([]*boltv1.Track, error) {
	f.queries = append(f.queries, query)
	return []*boltv1.Track{{Title: "Around The World", Author: "Daft Punk", DurationMs: 429_000}}, nil
}

func (f *fakeBackend) Free(_ context.Context, addresses []string) (uint32, error) {
	f.freed = append(f.freed, addresses)
	return 2, nil
}

func press(t *testing.T, d Dash, keys ...tea.KeyMsg) Dash {
	t.Helper()
	for _, key := range keys {
		model, cmd := d.Update(key)
		d = model.(Dash)
		for cmd != nil {
			msg := cmd()
			if _, ok := msg.(tea.BatchMsg); ok || msg == nil {
				break
			}
			model, cmd = d.Update(msg)
			d = model.(Dash)
			if _, ok := msg.(snapshotMsg); ok {
				break
			}
		}
	}
	return d
}

func runes(text string) tea.KeyMsg { return tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune(text)} }

func TestFreeNeedsConfirmation(t *testing.T) {
	backend := &fakeBackend{}
	d := press(t, NewDash(backend, 0, 0), runes("f"), runes("n"))
	if len(backend.freed) != 0 {
		t.Fatal("freed without a yes")
	}
	d = press(t, d, runes("f"), runes("y"))
	if len(backend.freed) != 1 || backend.freed[0] != nil {
		t.Fatalf("freed %v, want one call freeing all", backend.freed)
	}
	if !strings.Contains(d.View(), "Freed 2 banned addresses.") {
		t.Fatalf("view lacks the notice:\n%s", d.View())
	}
}

func TestSearchFromTheDashboard(t *testing.T) {
	backend := &fakeBackend{}
	d := press(t, NewDash(backend, 0, 0), runes("/"), runes("daft punk"), tea.KeyMsg{Type: tea.KeyEnter})
	if len(backend.queries) != 1 || backend.queries[0] != "daft punk" {
		t.Fatalf("searched %v", backend.queries)
	}
	if view := d.View(); !strings.Contains(view, "Around The World") || !strings.Contains(view, "7:09") {
		t.Fatalf("view lacks the result:\n%s", view)
	}
}

func TestEnginesShowStatsAndFailures(t *testing.T) {
	view := Engines([]client.Engine{
		{Address: "10.0.0.1:50051", Stats: &boltv1.EngineStats{Players: 3, PlayingPlayers: 2, UptimeMs: 90_000_000}},
		{Address: "10.0.0.2:50051", Err: status.Error(codes.Unavailable, "transport: dial tcp: refused")},
	})
	for _, want := range []string{"10.0.0.1:50051", "● up", "1d 1h", "● down", "unreachable"} {
		if !strings.Contains(view, want) {
			t.Errorf("engines view lacks %q:\n%s", want, view)
		}
	}
}

func TestRoutesShowBansAndOutages(t *testing.T) {
	failing := make([]*boltv1.FailingAddress, 10)
	for i := range failing {
		failing[i] = &boltv1.FailingAddress{Address: "2001:db8::1"}
	}
	view := Routes(&boltv1.GetRoutePlannerResponse{Enabled: true, Strategy: "rotate-on-ban", FailingAddresses: failing}, nil)
	if !strings.Contains(view, "Banned: 10") || !strings.Contains(view, "and 2 more") {
		t.Fatalf("routes view:\n%s", view)
	}
	if !strings.Contains(Routes(nil, errors.New("dial tcp: refused")), "Resolver unreachable") {
		t.Fatal("an outage isn't shown")
	}
}

func TestDurations(t *testing.T) {
	cases := map[string]*boltv1.Track{"LIVE": {IsLive: true}, "3:05": {DurationMs: 185_000}, "1:01:01": {DurationMs: 3_661_000}}
	for want, track := range cases {
		if got := Duration(track); got != want {
			t.Errorf("Duration = %q, want %q", got, want)
		}
	}
}
