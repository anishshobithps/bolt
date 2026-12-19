package client

import (
	"context"
	"errors"
	"slices"
	"testing"
)

func fakeLookup(_ context.Context, host string) ([]string, error) {
	switch host {
	case "bolt-engine":
		return []string{"10.0.0.2", "10.0.0.1"}, nil
	case "v6-engine":
		return []string{"fd00::1"}, nil
	}
	return nil, errors.New("no such host")
}

func TestExpandResolvesNamesAndKeepsLiterals(t *testing.T) {
	got := Expand(context.Background(), []string{"bolt-engine:50051", "127.0.0.1:50051", "v6-engine:50051", "10.0.0.1:50051"}, fakeLookup)
	want := []string{"10.0.0.1:50051", "10.0.0.2:50051", "127.0.0.1:50051", "[fd00::1]:50051"}
	if !slices.Equal(got, want) {
		t.Fatalf("got %v, want %v", got, want)
	}
}

func TestExpandKeepsUnresolvableTargetsSoTheyShowAsDown(t *testing.T) {
	got := Expand(context.Background(), []string{"missing:50051", "no-port"}, fakeLookup)
	if !slices.Equal(got, []string{"missing:50051", "no-port"}) {
		t.Fatalf("got %v", got)
	}
}
