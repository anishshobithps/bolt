package client

import (
	"context"
	"net"
	"slices"
	"sync"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
)

type Engine struct {
	Address string
	Stats   *boltv1.EngineStats
	Err     error
}

type Snapshot struct {
	Engines   []Engine
	Routes    *boltv1.GetRoutePlannerResponse
	RoutesErr error
	TakenAt   time.Time
}

type Backend interface {
	Snapshot(ctx context.Context) Snapshot
	Search(ctx context.Context, query string, limit uint32) ([]*boltv1.Track, error)
	Free(ctx context.Context, addresses []string) (uint32, error)
}

type Client struct {
	engines  []string
	resolver boltv1.ResolverServiceClient
	mu       sync.Mutex
	conns    map[string]*grpc.ClientConn
}

func New(engines []string, resolver string) (*Client, error) {
	conn, err := dial(resolver)
	if err != nil {
		return nil, err
	}
	return &Client{
		engines:  engines,
		resolver: boltv1.NewResolverServiceClient(conn),
		conns:    map[string]*grpc.ClientConn{resolver: conn},
	}, nil
}

func (c *Client) Close() {
	c.mu.Lock()
	defer c.mu.Unlock()
	for _, conn := range c.conns {
		_ = conn.Close()
	}
}

func (c *Client) Snapshot(ctx context.Context) Snapshot {
	addresses := Expand(ctx, c.engines, net.DefaultResolver.LookupHost)
	engines := make([]Engine, len(addresses))
	var wg sync.WaitGroup
	for i, address := range addresses {
		wg.Go(func() { engines[i] = c.engineStats(ctx, address) })
	}
	routes, routesErr := c.resolver.GetRoutePlanner(ctx, &boltv1.GetRoutePlannerRequest{})
	wg.Wait()
	return Snapshot{Engines: engines, Routes: routes, RoutesErr: routesErr, TakenAt: time.Now()}
}

func (c *Client) Search(ctx context.Context, query string, limit uint32) ([]*boltv1.Track, error) {
	response, err := c.resolver.Resolve(ctx, &boltv1.ResolveRequest{Query: query, Limit: limit})
	if err != nil {
		return nil, err
	}
	return response.GetTracks(), nil
}

func (c *Client) Free(ctx context.Context, addresses []string) (uint32, error) {
	response, err := c.resolver.FreeAddresses(ctx, &boltv1.FreeAddressesRequest{Addresses: addresses})
	if err != nil {
		return 0, err
	}
	return response.GetFreed(), nil
}

func (c *Client) engineStats(ctx context.Context, address string) Engine {
	conn, err := c.conn(address)
	if err != nil {
		return Engine{Address: address, Err: err}
	}
	response, err := boltv1.NewEngineServiceClient(conn).GetStats(ctx, &boltv1.GetStatsRequest{})
	return Engine{Address: address, Stats: response.GetStats(), Err: err}
}

func (c *Client) conn(address string) (*grpc.ClientConn, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if conn, ok := c.conns[address]; ok {
		return conn, nil
	}
	conn, err := dial(address)
	if err != nil {
		return nil, err
	}
	c.conns[address] = conn
	return conn, nil
}

func dial(address string) (*grpc.ClientConn, error) {
	return grpc.NewClient(address, grpc.WithTransportCredentials(insecure.NewCredentials()))
}

type Lookup func(ctx context.Context, host string) ([]string, error)

func Expand(ctx context.Context, targets []string, lookup Lookup) []string {
	var addresses []string
	for _, target := range targets {
		addresses = append(addresses, expandOne(ctx, target, lookup)...)
	}
	slices.Sort(addresses)
	return slices.Compact(addresses)
}

func expandOne(ctx context.Context, target string, lookup Lookup) []string {
	host, port, err := net.SplitHostPort(target)
	if err != nil || net.ParseIP(host) != nil {
		return []string{target}
	}
	ips, err := lookup(ctx, host)
	if err != nil || len(ips) == 0 {
		return []string{target}
	}
	addresses := make([]string, 0, len(ips))
	for _, ip := range ips {
		addresses = append(addresses, net.JoinHostPort(ip, port))
	}
	return addresses
}
