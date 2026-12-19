package ui

import (
	"fmt"
	"strings"
	"time"

	"github.com/charmbracelet/lipgloss"
	"github.com/charmbracelet/lipgloss/table"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/anishshobithps/bolt/apps/cli/internal/client"
	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

const bannedShown = 8

var (
	brand   = lipgloss.Color("#5865F2")
	good    = lipgloss.Color("#57F287")
	warn    = lipgloss.Color("#FEE75C")
	bad     = lipgloss.Color("#ED4245")
	muted   = lipgloss.Color("#8E9297")
	title   = lipgloss.NewStyle().Bold(true).Foreground(brand)
	label   = lipgloss.NewStyle().Foreground(muted)
	panel   = lipgloss.NewStyle().Border(lipgloss.RoundedBorder()).BorderForeground(brand).Padding(0, 1)
	header  = lipgloss.NewStyle().Bold(true).Foreground(brand).Padding(0, 1)
	cell    = lipgloss.NewStyle().Padding(0, 1)
	failure = lipgloss.NewStyle().Foreground(bad)
	success = lipgloss.NewStyle().Foreground(good)
)

func Logo() string { return title.Render("⚡ bolt") }

func Panel(heading, body string) string {
	return panel.Render(title.Render(heading) + "\n" + body)
}

func Engines(engines []client.Engine) string {
	if len(engines) == 0 {
		return label.Render("No engine addresses. Set BOLT_ENGINE_NODES or pass -engines.")
	}
	rows := make([][]string, 0, len(engines))
	for _, engine := range engines {
		rows = append(rows, engineRow(engine))
	}
	return grid([]string{"Address", "Status", "Players", "Playing", "Uptime"}, rows)
}

func Routes(routes *boltv1.GetRoutePlannerResponse, err error) string {
	if err != nil {
		return failure.Render("Resolver unreachable: " + Reason(err))
	}
	if !routes.GetEnabled() {
		return success.Render("● Resolver up") + label.Render(" · IP rotation off")
	}
	lines := []string{
		success.Render("● Resolver up"),
		field("Strategy", routes.GetStrategy()),
		field("Blocks", strings.Join(routes.GetIpBlocks(), ", ")),
		field("Current", or(routes.GetCurrentAddress(), "none")),
		field("Rotations", fmt.Sprint(routes.GetRotations())),
		field("Banned", fmt.Sprint(len(routes.GetFailingAddresses()))),
	}
	return strings.Join(append(lines, banned(routes.GetFailingAddresses())...), "\n")
}

func Tracks(tracks []*boltv1.Track) string {
	if len(tracks) == 0 {
		return label.Render("Nothing found.")
	}
	rows := make([][]string, 0, len(tracks))
	for i, track := range tracks {
		rows = append(rows, []string{fmt.Sprint(i + 1), truncate(track.GetTitle(), 48), truncate(track.GetAuthor(), 24), Duration(track), track.GetUri()})
	}
	return grid([]string{"#", "Title", "Author", "Length", "Link"}, rows)
}

func Freed(count uint32) string {
	if count == 1 {
		return success.Render("Freed 1 banned address.")
	}
	return success.Render(fmt.Sprintf("Freed %d banned addresses.", count))
}

func Failure(text string) string { return failure.Render(text) }

func Reason(err error) string {
	s, ok := status.FromError(err)
	switch {
	case !ok:
		return err.Error()
	case s.Code() == codes.Unavailable:
		return "unreachable"
	case s.Code() == codes.DeadlineExceeded:
		return "timed out"
	default:
		return s.Message()
	}
}

func Uptime(ms uint64) string {
	d := time.Duration(ms) * time.Millisecond
	days, hours, minutes := int(d.Hours())/24, int(d.Hours())%24, int(d.Minutes())%60
	switch {
	case days > 0:
		return fmt.Sprintf("%dd %dh", days, hours)
	case hours > 0:
		return fmt.Sprintf("%dh %dm", hours, minutes)
	default:
		return fmt.Sprintf("%dm", minutes)
	}
}

func Duration(track *boltv1.Track) string {
	if track.GetIsLive() {
		return "LIVE"
	}
	seconds := track.GetDurationMs() / 1000
	if seconds >= 3600 {
		return fmt.Sprintf("%d:%02d:%02d", seconds/3600, seconds/60%60, seconds%60)
	}
	return fmt.Sprintf("%d:%02d", seconds/60, seconds%60)
}

func engineRow(engine client.Engine) []string {
	switch {
	case engine.Err != nil:
		return []string{engine.Address, failure.Render("● down"), "-", "-", label.Render(truncate(Reason(engine.Err), 40))}
	case engine.Stats.GetDraining():
		return statsRow(engine, lipgloss.NewStyle().Foreground(warn).Render("● draining"))
	default:
		return statsRow(engine, success.Render("● up"))
	}
}

func statsRow(engine client.Engine, state string) []string {
	stats := engine.Stats
	return []string{engine.Address, state, fmt.Sprint(stats.GetPlayers()), fmt.Sprint(stats.GetPlayingPlayers()), Uptime(stats.GetUptimeMs())}
}

func banned(failing []*boltv1.FailingAddress) []string {
	lines := make([]string, 0, bannedShown+1)
	for _, address := range failing[:min(len(failing), bannedShown)] {
		since := time.UnixMilli(address.GetFailingSinceMs()).Format("Jan 2 15:04")
		lines = append(lines, "  "+failure.Render(address.GetAddress())+label.Render(" since "+since))
	}
	if more := len(failing) - bannedShown; more > 0 {
		lines = append(lines, label.Render(fmt.Sprintf("  and %d more", more)))
	}
	return lines
}

func grid(headers []string, rows [][]string) string {
	return table.New().
		Border(lipgloss.RoundedBorder()).
		BorderStyle(lipgloss.NewStyle().Foreground(muted)).
		Headers(headers...).
		Rows(rows...).
		StyleFunc(func(row, _ int) lipgloss.Style {
			if row == table.HeaderRow {
				return header
			}
			return cell
		}).
		Render()
}

func field(name, value string) string { return label.Render(name+": ") + value }

func or(value, fallback string) string {
	if value == "" {
		return fallback
	}
	return value
}

func truncate(text string, max int) string {
	runes := []rune(text)
	if len(runes) <= max {
		return text
	}
	return string(runes[:max-1]) + "…"
}
