package source

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"
)

const (
	backupAfter = 1500 * time.Millisecond
	maxBackups  = 2
)

type race struct {
	backups chan struct{}
	logger  *slog.Logger
}

type outcome[T any] struct {
	src    Source
	result T
	err    error
}

func newRace(logger *slog.Logger) *race {
	return &race{backups: make(chan struct{}, maxBackups), logger: logger}
}

func firstSuccess[T any](ctx context.Context, r *race, candidates []Source, call func(context.Context, Source) (T, error)) (T, error) {
	var zero T
	var failures []error
	calls, cancel := context.WithCancel(ctx)
	defer cancel()
	outcomes := make(chan outcome[T], len(candidates))
	run := func(src Source) {
		result, err := call(calls, src)
		outcomes <- outcome[T]{src: src, result: result, err: err}
	}
	slow := time.NewTimer(backupAfter)
	defer slow.Stop()
	waiting := candidates
	for running := 0; running > 0 || len(waiting) > 0; {
		if running == 0 {
			go run(waiting[0])
			waiting, running = waiting[1:], 1
			slow.Reset(backupAfter)
		}
		select {
		case done := <-outcomes:
			running--
			if done.err == nil {
				return done.result, nil
			}
			if ctx.Err() != nil {
				return zero, done.err
			}
			if !errors.Is(done.err, ErrUnsupported) {
				r.logger.Warn("source failed", "source", done.src.Name(), "error", done.err)
				failures = append(failures, fmt.Errorf("%s: %w", done.src.Name(), done.err))
			}
		case <-slow.C:
			if len(waiting) > 0 && r.acquire() {
				backup := waiting[0]
				waiting = waiting[1:]
				running++
				r.logger.Info("source is slow, asking the next one too", "backup", backup.Name())
				go func() {
					defer r.release()
					run(backup)
				}()
			}
		}
	}
	if len(failures) == 0 {
		return zero, ErrUnsupported
	}
	return zero, errors.Join(failures...)
}

func (r *race) acquire() bool {
	select {
	case r.backups <- struct{}{}:
		return true
	default:
		return false
	}
}

func (r *race) release() {
	<-r.backups
}
