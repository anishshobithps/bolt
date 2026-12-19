package server

import (
	"context"
	"net/netip"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
)

func (s *Server) GetRoutePlanner(context.Context, *boltv1.GetRoutePlannerRequest) (*boltv1.GetRoutePlannerResponse, error) {
	current, enabled := s.planner.Status()
	if !enabled {
		return &boltv1.GetRoutePlannerResponse{}, nil
	}
	return plannerResponse(current), nil
}

func (s *Server) FreeAddresses(_ context.Context, req *boltv1.FreeAddressesRequest) (*boltv1.FreeAddressesResponse, error) {
	addrs := make([]netip.Addr, 0, len(req.GetAddresses()))
	for _, value := range req.GetAddresses() {
		addr, err := netip.ParseAddr(value)
		if err != nil {
			return nil, status.Errorf(codes.InvalidArgument, "address %q: %v", value, err)
		}
		addrs = append(addrs, addr)
	}
	freed := s.planner.Free(addrs...)
	s.logger.Info("route planner addresses freed", "requested", len(addrs), "freed", freed)
	return &boltv1.FreeAddressesResponse{Freed: uint32(freed)}, nil
}

func plannerResponse(current routeplanner.Status) *boltv1.GetRoutePlannerResponse {
	response := &boltv1.GetRoutePlannerResponse{
		Enabled:   true,
		Strategy:  string(current.Strategy),
		BlockSize: current.Size.String(),
		Rotations: current.Rotations,
	}
	for _, block := range current.Blocks {
		response.IpBlocks = append(response.IpBlocks, block.String())
	}
	if current.Current.IsValid() {
		response.CurrentAddress = current.Current.String()
	}
	for _, failure := range current.Failing {
		response.FailingAddresses = append(response.FailingAddresses, &boltv1.FailingAddress{
			Address:        failure.Address.String(),
			FailingSinceMs: failure.Since.UnixMilli(),
		})
	}
	return response
}
