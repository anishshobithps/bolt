package routeplanner

import (
	"errors"
	"fmt"
	"math/big"
	"net/netip"
)

var slash64 = new(big.Int).Lsh(big.NewInt(1), 64)

type pool struct {
	blocks []netip.Prefix
	sizes  []*big.Int
	total  *big.Int
}

func newPool(cidrs []string) (*pool, error) {
	if len(cidrs) == 0 {
		return nil, errors.New("no ip blocks")
	}
	p := &pool{total: new(big.Int)}
	for _, cidr := range cidrs {
		block, err := netip.ParsePrefix(cidr)
		if err != nil {
			return nil, fmt.Errorf("ip block %q: %w", cidr, err)
		}
		block = block.Masked()
		if len(p.blocks) > 0 && block.Addr().Is4() != p.blocks[0].Addr().Is4() {
			return nil, fmt.Errorf("ip block %q mixes IPv4 and IPv6", cidr)
		}
		size := new(big.Int).Lsh(big.NewInt(1), uint(block.Addr().BitLen()-block.Bits()))
		p.blocks = append(p.blocks, block)
		p.sizes = append(p.sizes, size)
		p.total.Add(p.total, size)
	}
	return p, nil
}

func (p *pool) ipv6() bool {
	return p.blocks[0].Addr().Is6()
}

func (p *pool) slash64s() *big.Int {
	return new(big.Int).Div(p.total, slash64)
}

func (p *pool) wholeSlash64s() bool {
	for _, block := range p.blocks {
		if !block.Addr().Is6() || block.Bits() > 64 {
			return false
		}
	}
	return true
}

func (p *pool) at(index *big.Int) netip.Addr {
	rest := new(big.Int).Mod(index, p.total)
	for i, block := range p.blocks {
		if rest.Cmp(p.sizes[i]) < 0 {
			return offset(block.Addr(), rest)
		}
		rest.Sub(rest, p.sizes[i])
	}
	return netip.Addr{}
}

func (p *pool) reserved(addr netip.Addr) bool {
	for _, block := range p.blocks {
		if !block.Contains(addr) {
			continue
		}
		if block.Bits() >= block.Addr().BitLen()-1 {
			return false
		}
		return addr == block.Addr() || (addr.Is4() && addr == last(block))
	}
	return true
}

func offset(base netip.Addr, delta *big.Int) netip.Addr {
	value := new(big.Int).SetBytes(base.AsSlice())
	value.Add(value, delta)
	addr, _ := netip.AddrFromSlice(value.FillBytes(make([]byte, base.BitLen()/8)))
	return addr
}

func last(block netip.Prefix) netip.Addr {
	size := new(big.Int).Lsh(big.NewInt(1), uint(block.Addr().BitLen()-block.Bits()))
	return offset(block.Addr(), size.Sub(size, big.NewInt(1)))
}
