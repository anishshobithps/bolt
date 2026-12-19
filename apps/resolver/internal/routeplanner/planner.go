package routeplanner

import (
	"crypto/rand"
	"errors"
	"fmt"
	"log/slog"
	"math/big"
	"net/netip"
	"slices"
	"strings"
	"sync"
	"time"
)

type Strategy string

const (
	RotateOnBan        Strategy = "rotate-on-ban"
	LoadBalance        Strategy = "load-balance"
	NanoSwitch         Strategy = "nano-switch"
	RotatingNanoSwitch Strategy = "rotating-nano-switch"
)

const maxPicks = 64

var ErrExhausted = errors.New("route planner has no usable address left")

type Config struct {
	Blocks   []string
	Strategy string
	Excluded []string
	Cooldown time.Duration
	Retries  int
}

type Failure struct {
	Address netip.Addr
	Since   time.Time
}

type Status struct {
	Strategy  Strategy
	Blocks    []netip.Prefix
	Size      *big.Int
	Current   netip.Addr
	Rotations uint64
	Failing   []Failure
}

type Planner struct {
	strategy  Strategy
	pool      *pool
	excluded  map[netip.Addr]bool
	cooldown  time.Duration
	retries   int
	logger    *slog.Logger
	now       func() time.Time
	mu        sync.Mutex
	failing   map[netip.Addr]time.Time
	index     *big.Int
	rotations uint64
	sequence  uint64
}

func New(cfg Config, logger *slog.Logger) (*Planner, error) {
	if len(cfg.Blocks) == 0 {
		return nil, nil
	}
	strategy, err := parseStrategy(cfg.Strategy)
	if err != nil {
		return nil, err
	}
	pool, err := newPool(cfg.Blocks)
	if err != nil {
		return nil, err
	}
	if (strategy == NanoSwitch || strategy == RotatingNanoSwitch) && !pool.wholeSlash64s() {
		return nil, fmt.Errorf("%s needs IPv6 blocks of /64 or larger", strategy)
	}
	excluded, err := parseAddrs(cfg.Excluded)
	if err != nil {
		return nil, err
	}
	return &Planner{
		strategy: strategy,
		pool:     pool,
		excluded: excluded,
		cooldown: cfg.Cooldown,
		retries:  cfg.Retries,
		logger:   logger.With("component", "routeplanner"),
		now:      time.Now,
		failing:  make(map[netip.Addr]time.Time),
		index:    startIndex(strategy),
	}, nil
}

func startIndex(strategy Strategy) *big.Int {
	if strategy == RotateOnBan {
		return big.NewInt(1)
	}
	return new(big.Int)
}

func (p *Planner) Next() (netip.Addr, error) {
	if p == nil {
		return netip.Addr{}, nil
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	p.expire()
	for range maxPicks {
		addr := p.pick()
		if p.usable(addr) {
			return addr, nil
		}
		if p.strategy == RotateOnBan {
			p.rotate()
		}
	}
	return netip.Addr{}, ErrExhausted
}

func (p *Planner) MarkFailing(addr netip.Addr) {
	if p == nil || !addr.IsValid() {
		return
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	p.failing[addr] = p.now()
	if p.strategy == RotatingNanoSwitch || (p.strategy == RotateOnBan && addr == p.pool.at(p.index)) {
		p.rotate()
	}
	p.logger.Warn("address banned", "address", addr, "strategy", p.strategy, "rotations", p.rotations)
}

func (p *Planner) Free(addrs ...netip.Addr) int {
	if p == nil {
		return 0
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	if len(addrs) == 0 {
		freed := len(p.failing)
		clear(p.failing)
		return freed
	}
	freed := 0
	for _, addr := range addrs {
		if _, ok := p.failing[addr]; ok {
			delete(p.failing, addr)
			freed++
		}
	}
	return freed
}

func (p *Planner) Status() (Status, bool) {
	if p == nil {
		return Status{}, false
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	p.expire()
	status := Status{
		Strategy:  p.strategy,
		Blocks:    slices.Clone(p.pool.blocks),
		Size:      new(big.Int).Set(p.pool.total),
		Rotations: p.rotations,
		Failing:   p.failures(),
	}
	if p.strategy == RotateOnBan {
		status.Current = p.pool.at(p.index)
	}
	return status, true
}

func (p *Planner) pick() netip.Addr {
	switch p.strategy {
	case LoadBalance:
		return p.pool.at(randomBelow(p.pool.total))
	case NanoSwitch:
		return p.pool.at(p.nanoOffset())
	case RotatingNanoSwitch:
		block := new(big.Int).Mul(p.index, slash64)
		return p.pool.at(block.Add(block, p.nanoOffset()))
	default:
		return p.pool.at(p.index)
	}
}

func (p *Planner) rotate() {
	p.rotations++
	switch {
	case p.strategy == RotatingNanoSwitch:
		p.index.Add(p.index, big.NewInt(1)).Mod(p.index, p.pool.slash64s())
	case p.pool.ipv6() && p.pool.slash64s().Cmp(big.NewInt(1)) > 0:
		p.index.Add(p.index, slash64).Mod(p.index, p.pool.total)
	default:
		p.index.Add(p.index, big.NewInt(1)).Mod(p.index, p.pool.total)
	}
}

func (p *Planner) nanoOffset() *big.Int {
	p.sequence++
	nano := new(big.Int).SetUint64(uint64(p.now().UnixNano()) + p.sequence)
	return nano.Mod(nano, slash64)
}

func (p *Planner) usable(addr netip.Addr) bool {
	if !addr.IsValid() || p.excluded[addr] || p.pool.reserved(addr) {
		return false
	}
	_, failing := p.failing[addr]
	return !failing
}

func (p *Planner) expire() {
	if p.cooldown <= 0 {
		return
	}
	for addr, since := range p.failing {
		if p.now().Sub(since) >= p.cooldown {
			delete(p.failing, addr)
		}
	}
}

func (p *Planner) failures() []Failure {
	failures := make([]Failure, 0, len(p.failing))
	for addr, since := range p.failing {
		failures = append(failures, Failure{Address: addr, Since: since})
	}
	slices.SortFunc(failures, func(a, b Failure) int { return a.Since.Compare(b.Since) })
	return failures
}

func parseStrategy(name string) (Strategy, error) {
	key := strings.NewReplacer("-", "", "_", "", " ", "").Replace(strings.ToLower(name))
	strategies := map[string]Strategy{
		"":                   RotateOnBan,
		"rotateonban":        RotateOnBan,
		"loadbalance":        LoadBalance,
		"nanoswitch":         NanoSwitch,
		"rotatingnanoswitch": RotatingNanoSwitch,
	}
	strategy, ok := strategies[key]
	if !ok {
		return "", fmt.Errorf("unknown route planner strategy %q", name)
	}
	return strategy, nil
}

func parseAddrs(values []string) (map[netip.Addr]bool, error) {
	addrs := make(map[netip.Addr]bool, len(values))
	for _, value := range values {
		addr, err := netip.ParseAddr(value)
		if err != nil {
			return nil, fmt.Errorf("excluded address %q: %w", value, err)
		}
		addrs[addr] = true
	}
	return addrs, nil
}

func randomBelow(limit *big.Int) *big.Int {
	value, err := rand.Int(rand.Reader, limit)
	if err != nil {
		return new(big.Int)
	}
	return value
}
