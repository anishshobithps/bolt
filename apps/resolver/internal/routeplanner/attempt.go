package routeplanner

import (
	"context"
	"errors"
	"net/netip"
)

func Attempt[T any](ctx context.Context, p *Planner, banned func(error) bool, call func(netip.Addr) (T, error)) (T, error) {
	var zero T
	var lastBan error
	for attempt := 0; ; attempt++ {
		addr, err := p.Next()
		if err != nil {
			return zero, errors.Join(lastBan, err)
		}
		result, err := call(addr)
		if err == nil || !addr.IsValid() || !banned(err) {
			return result, err
		}
		p.MarkFailing(addr)
		lastBan = err
		if attempt >= p.retries || ctx.Err() != nil {
			return result, err
		}
	}
}
