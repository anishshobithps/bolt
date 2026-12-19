package server

import (
	"context"
	"errors"
	"log/slog"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	boltv1 "github.com/anishshobithps/bolt/apps/resolver/gen/bolt/v1"
	"github.com/anishshobithps/bolt/apps/resolver/internal/resolver"
	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
	"github.com/anishshobithps/bolt/apps/resolver/internal/source"
)

type Server struct {
	boltv1.UnimplementedResolverServiceServer
	service *resolver.Service
	planner *routeplanner.Planner
	logger  *slog.Logger
}

func New(service *resolver.Service, planner *routeplanner.Planner, logger *slog.Logger) *Server {
	return &Server{service: service, planner: planner, logger: logger}
}

func (s *Server) Resolve(ctx context.Context, req *boltv1.ResolveRequest) (*boltv1.ResolveResponse, error) {
	response, err := s.service.Resolve(ctx, req.GetQuery(), req.GetLimit())
	if err != nil {
		return nil, s.fail("resolve", req.GetQuery(), err)
	}
	return response, nil
}

func (s *Server) ResolveStream(ctx context.Context, req *boltv1.ResolveStreamRequest) (*boltv1.ResolveStreamResponse, error) {
	stream, err := s.service.ResolveStream(ctx, req.GetUri())
	if err != nil {
		return nil, s.fail("resolve stream", req.GetUri(), err)
	}
	return &boltv1.ResolveStreamResponse{Stream: stream}, nil
}

func (s *Server) fail(operation, input string, err error) error {
	if errors.Is(err, source.ErrEmptyQuery) || errors.Is(err, source.ErrUnsupported) {
		return status.Error(codes.InvalidArgument, err.Error())
	}
	if errors.Is(err, routeplanner.ErrExhausted) {
		s.logger.Error(operation+" failed: every address is banned", "input", input, "error", err)
		return status.Error(codes.ResourceExhausted, err.Error())
	}
	if errors.Is(err, context.Canceled) || errors.Is(err, context.DeadlineExceeded) {
		return status.FromContextError(err).Err()
	}
	s.logger.Warn(operation+" failed", "input", input, "error", err)
	return status.Error(codes.NotFound, err.Error())
}
