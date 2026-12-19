package youtube

import (
	"net"
	"net/http"
	"net/netip"
	"sync"
)

const maxBoundClients = 64

type clients struct {
	shared *http.Client
	mu     sync.Mutex
	bound  map[netip.Addr]*http.Client
}

func newClients() *clients {
	return &clients{
		shared: &http.Client{Timeout: requestTimeout},
		bound:  make(map[netip.Addr]*http.Client),
	}
}

func (c *clients) get(addr netip.Addr) *http.Client {
	if !addr.IsValid() {
		return c.shared
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if client, ok := c.bound[addr]; ok {
		return client
	}
	if len(c.bound) >= maxBoundClients {
		c.reset()
	}
	client := boundClient(addr)
	c.bound[addr] = client
	return client
}

func (c *clients) reset() {
	for addr, client := range c.bound {
		client.CloseIdleConnections()
		delete(c.bound, addr)
	}
}

func boundClient(addr netip.Addr) *http.Client {
	dialer := &net.Dialer{LocalAddr: &net.TCPAddr{IP: addr.AsSlice()}, Timeout: requestTimeout}
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.DialContext = dialer.DialContext
	return &http.Client{Transport: transport, Timeout: requestTimeout}
}
