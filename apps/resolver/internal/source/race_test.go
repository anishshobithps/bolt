package source

import (
	"context"
	"errors"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"
)

func answers(name string, after time.Duration, err error) (Source, func(context.Context) (string, error)) {
	return &fakeSource{name: name}, func(ctx context.Context) (string, error) {
		select {
		case <-time.After(after):
			return name, err
		case <-ctx.Done():
			return "", ctx.Err()
		}
	}
}

func raced(r *race, first, second func(context.Context) (string, error), sources ...Source) (string, error) {
	return firstSuccess(context.Background(), r, sources, func(ctx context.Context, src Source) (string, error) {
		if src == sources[0] {
			return first(ctx)
		}
		return second(ctx)
	})
}

func TestAFastSourceNeverStartsABackup(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		native, first := answers("native", backupAfter-time.Millisecond, nil)
		fallback := &fakeSource{name: "fallback"}
		winner, err := raced(newRace(quietLogger()), first, func(context.Context) (string, error) {
			t.Error("the fallback was asked")
			return "", nil
		}, native, fallback)
		if err != nil || winner != "native" {
			t.Fatalf("got %q, %v", winner, err)
		}
	})
}

func TestASlowSourceIsOvertakenByItsBackupAndCancelled(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		var cancelled atomic.Bool
		native, slow := answers("native", 10*time.Second, nil)
		fallback, second := answers("fallback", time.Second, nil)
		started := time.Now()
		winner, err := raced(newRace(quietLogger()), func(ctx context.Context) (string, error) {
			result, err := slow(ctx)
			cancelled.Store(errors.Is(err, context.Canceled))
			return result, err
		}, second, native, fallback)
		if err != nil || winner != "fallback" {
			t.Fatalf("got %q, %v", winner, err)
		}
		if took := time.Since(started); took != backupAfter+time.Second {
			t.Fatalf("took %v", took)
		}
		synctest.Wait()
		if !cancelled.Load() {
			t.Fatal("the slow source kept running")
		}
	})
}

func TestASlowSourceStillWinsWhenItsBackupFails(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		native, first := answers("native", 4*time.Second, nil)
		fallback, second := answers("fallback", time.Second, errBroken)
		winner, err := raced(newRace(quietLogger()), first, second, native, fallback)
		if err != nil || winner != "native" {
			t.Fatalf("got %q, %v", winner, err)
		}
	})
}

func TestBackupsAreCappedAndReleased(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r := newRace(quietLogger())
		for range maxBackups {
			r.acquire()
		}
		native, first := answers("native", 4*time.Second, nil)
		fallback, second := answers("fallback", 0, nil)
		if winner, err := raced(r, first, second, native, fallback); err != nil || winner != "native" {
			t.Fatalf("at the cap: got %q, %v", winner, err)
		}
		for range maxBackups {
			r.release()
		}
		for range maxBackups + 1 {
			if winner, err := raced(r, first, second, native, fallback); err != nil || winner != "fallback" {
				t.Fatalf("below the cap: got %q, %v", winner, err)
			}
			synctest.Wait()
		}
		if len(r.backups) != 0 {
			t.Fatalf("%d backups were never released", len(r.backups))
		}
	})
}
