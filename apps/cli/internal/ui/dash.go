package ui

import (
	"context"
	"strings"
	"time"

	"github.com/charmbracelet/bubbles/spinner"
	"github.com/charmbracelet/bubbles/textinput"
	tea "github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/lipgloss"

	"github.com/anishshobithps/bolt/apps/cli/internal/client"
	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

const searchLimit = 5

type mode int

const (
	watching mode = iota
	searching
	confirming
)

type snapshotMsg client.Snapshot

type tickMsg struct{}

type searchMsg struct {
	query  string
	tracks []*boltv1.Track
	err    error
}

type freedMsg struct {
	count uint32
	err   error
}

type Dash struct {
	backend  client.Backend
	every    time.Duration
	timeout  time.Duration
	mode     mode
	snapshot *client.Snapshot
	search   *searchMsg
	notice   string
	input    textinput.Model
	spinner  spinner.Model
	busy     bool
}

func NewDash(backend client.Backend, every, timeout time.Duration) Dash {
	input := textinput.New()
	input.Placeholder = "song name or link"
	input.Prompt = "search › "
	return Dash{backend: backend, every: every, timeout: timeout, input: input, spinner: spinner.New(spinner.WithSpinner(spinner.Dot))}
}

func (d Dash) Init() tea.Cmd { return tea.Batch(d.refresh(), d.spinner.Tick) }

func (d Dash) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch msg := msg.(type) {
	case tea.KeyMsg:
		return d.key(msg)
	case snapshotMsg:
		snapshot := client.Snapshot(msg)
		d.snapshot, d.busy = &snapshot, false
		return d, tea.Tick(d.every, func(time.Time) tea.Msg { return tickMsg{} })
	case tickMsg:
		return d, d.refresh()
	case searchMsg:
		d.search, d.busy = &msg, false
		return d, nil
	case freedMsg:
		d.notice, d.busy = freedNotice(msg), false
		return d, d.refresh()
	case spinner.TickMsg:
		var cmd tea.Cmd
		d.spinner, cmd = d.spinner.Update(msg)
		return d, cmd
	}
	return d, nil
}

func (d Dash) View() string {
	sections := []string{d.heading(), Panel("Engines", d.engines()), Panel("Resolver", d.routes())}
	if d.search != nil {
		sections = append(sections, Panel("Search · "+d.search.query, d.results()))
	}
	return strings.Join(append(sections, d.footer()), "\n")
}

func (d Dash) key(msg tea.KeyMsg) (tea.Model, tea.Cmd) {
	if msg.Type == tea.KeyCtrlC {
		return d, tea.Quit
	}
	switch d.mode {
	case searching:
		return d.searchKey(msg)
	case confirming:
		return d.confirmKey(msg)
	}
	switch msg.String() {
	case "q":
		return d, tea.Quit
	case "r":
		d.busy = true
		return d, d.refresh()
	case "/":
		d.mode, d.notice = searching, ""
		return d, d.input.Focus()
	case "f":
		d.mode, d.notice = confirming, ""
	}
	return d, nil
}

func (d Dash) searchKey(msg tea.KeyMsg) (tea.Model, tea.Cmd) {
	switch msg.Type {
	case tea.KeyEsc:
		d.mode = watching
		d.input.Blur()
		return d, nil
	case tea.KeyEnter:
		query := strings.TrimSpace(d.input.Value())
		d.mode, d.busy = watching, query != ""
		d.input.Blur()
		d.input.SetValue("")
		if query == "" {
			return d, nil
		}
		return d, d.find(query)
	}
	var cmd tea.Cmd
	d.input, cmd = d.input.Update(msg)
	return d, cmd
}

func (d Dash) confirmKey(msg tea.KeyMsg) (tea.Model, tea.Cmd) {
	d.mode = watching
	if msg.String() != "y" {
		return d, nil
	}
	d.busy = true
	return d, d.free()
}

func (d Dash) refresh() tea.Cmd {
	return func() tea.Msg {
		ctx, cancel := context.WithTimeout(context.Background(), d.timeout)
		defer cancel()
		return snapshotMsg(d.backend.Snapshot(ctx))
	}
}

func (d Dash) find(query string) tea.Cmd {
	return func() tea.Msg {
		ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
		defer cancel()
		tracks, err := d.backend.Search(ctx, query, searchLimit)
		return searchMsg{query: query, tracks: tracks, err: err}
	}
}

func (d Dash) free() tea.Cmd {
	return func() tea.Msg {
		ctx, cancel := context.WithTimeout(context.Background(), d.timeout)
		defer cancel()
		count, err := d.backend.Free(ctx, nil)
		return freedMsg{count: count, err: err}
	}
}

func (d Dash) heading() string {
	right := label.Render("connecting…")
	if d.snapshot != nil {
		right = label.Render("updated " + d.snapshot.TakenAt.Format("15:04:05"))
	}
	if d.busy {
		right = d.spinner.View() + " " + right
	}
	return lipgloss.JoinHorizontal(lipgloss.Center, Logo(), "  ", right)
}

func (d Dash) engines() string {
	if d.snapshot == nil {
		return label.Render("…")
	}
	return Engines(d.snapshot.Engines)
}

func (d Dash) routes() string {
	if d.snapshot == nil {
		return label.Render("…")
	}
	return Routes(d.snapshot.Routes, d.snapshot.RoutesErr)
}

func (d Dash) results() string {
	if d.search.err != nil {
		return Failure(Reason(d.search.err))
	}
	return Tracks(d.search.tracks)
}

func (d Dash) footer() string {
	switch d.mode {
	case searching:
		return d.input.View() + label.Render("  enter search · esc cancel")
	case confirming:
		return lipgloss.NewStyle().Foreground(warn).Render("Free every banned address? y/n")
	}
	keys := label.Render("/ search · f free banned · r refresh · q quit")
	if d.notice != "" {
		return d.notice + "\n" + keys
	}
	return keys
}

func freedNotice(msg freedMsg) string {
	if msg.err != nil {
		return Failure("Free failed: " + Reason(msg.err))
	}
	return Freed(msg.count)
}
