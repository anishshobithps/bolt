package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"os"
	"strings"
	"time"

	tea "github.com/charmbracelet/bubbletea"

	"github.com/anishshobithps/bolt/apps/cli/internal/client"
	"github.com/anishshobithps/bolt/apps/cli/internal/ui"
)

const usage = `bolt: watch and run the Bolt services

Usage:
  bolt [flags]                 live dashboard
  bolt [flags] status          engine nodes and the resolver, once
  bolt [flags] search QUERY    resolve a song name or link
  bolt [flags] routes          IP rotation and banned addresses
  bolt [flags] free [ADDR...]  free banned addresses, all of them when none are given

Flags:
`

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, ui.Failure(err.Error()))
		os.Exit(1)
	}
}

func run(args []string) error {
	flags := flag.NewFlagSet("bolt", flag.ContinueOnError)
	flags.Usage = func() {
		fmt.Fprint(flags.Output(), usage)
		flags.PrintDefaults()
	}
	engines := flags.String("engines", defaultEngines(), "engine addresses, comma separated; names expand to every address they resolve to")
	resolver := flags.String("resolver", envOr("BOLT_RESOLVER_ADDR", "127.0.0.1:50052"), "resolver address")
	timeout := flags.Duration("timeout", 3*time.Second, "timeout for each status call")
	every := flags.Duration("every", 2*time.Second, "dashboard refresh interval")
	if err := flags.Parse(args); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return nil
		}
		return err
	}
	backend, err := client.New(list(*engines), *resolver)
	if err != nil {
		return err
	}
	defer backend.Close()
	return command(backend, flags.Args(), *timeout, *every)
}

func command(backend *client.Client, args []string, timeout, every time.Duration) error {
	if len(args) == 0 {
		_, err := tea.NewProgram(ui.NewDash(backend, every, timeout), tea.WithAltScreen()).Run()
		return err
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	switch name, rest := args[0], args[1:]; name {
	case "status":
		snapshot := backend.Snapshot(ctx)
		fmt.Println(ui.Panel("Engines", ui.Engines(snapshot.Engines)))
		fmt.Println(ui.Panel("Resolver", ui.Routes(snapshot.Routes, snapshot.RoutesErr)))
	case "routes":
		snapshot := backend.Snapshot(ctx)
		fmt.Println(ui.Panel("Resolver", ui.Routes(snapshot.Routes, snapshot.RoutesErr)))
	case "search":
		return search(backend, strings.Join(rest, " "))
	case "free":
		freed, err := backend.Free(ctx, rest)
		if err != nil {
			return errors.New(ui.Reason(err))
		}
		fmt.Println(ui.Freed(freed))
	default:
		return fmt.Errorf("unknown command %q, see bolt -h", name)
	}
	return nil
}

func search(backend *client.Client, query string) error {
	if strings.TrimSpace(query) == "" {
		return errors.New("search needs a song name or link")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	tracks, err := backend.Search(ctx, query, 10)
	if err != nil {
		return errors.New(ui.Reason(err))
	}
	fmt.Println(ui.Tracks(tracks))
	return nil
}

func defaultEngines() string {
	targets := append(list(os.Getenv("BOLT_ENGINE_NODES")), list(os.Getenv("BOLT_ENGINE_DNS"))...)
	if len(targets) == 0 {
		return envOr("BOLT_ENGINE_ADDR", "127.0.0.1:50051")
	}
	return strings.Join(targets, ",")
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
	if value := strings.TrimSpace(os.Getenv(key)); value != "" {
		return value
	}
	return fallback
}
