package youtube

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/netip"

	"github.com/anishshobithps/bolt/apps/resolver/internal/routeplanner"
)

const (
	clientName    = "WEB"
	clientVersion = "2.20261217.11.00"
	userAgent     = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36"
	videosOnly    = "EgIQAQ=="
)

type request struct {
	Context clientContext `json:"context"`
	Query   string        `json:"query,omitempty"`
	Params  string        `json:"params,omitempty"`
	VideoID string        `json:"videoId,omitempty"`
}

type clientContext struct {
	Client client `json:"client"`
}

type client struct {
	Name     string `json:"clientName"`
	Version  string `json:"clientVersion"`
	Language string `json:"hl"`
}

func (s *Source) call(ctx context.Context, method string, body request, reply any) error {
	_, err := routeplanner.Attempt(ctx, s.planner, rateLimited, func(addr netip.Addr) (struct{}, error) {
		return struct{}{}, s.post(ctx, s.clients.get(addr), method, body, reply)
	})
	return err
}

func (s *Source) post(ctx context.Context, httpClient *http.Client, method string, body request, reply any) error {
	body.Context = clientContext{Client: client{Name: clientName, Version: clientVersion, Language: "en"}}
	payload, err := json.Marshal(body)
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, s.endpoint+method+"?prettyPrint=false", bytes.NewReader(payload))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("User-Agent", userAgent)
	resp, err := httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("youtube %s: %w", method, err)
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusTooManyRequests {
		return fmt.Errorf("youtube %s: %w", method, errRateLimited)
	}
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("youtube %s: http %d", method, resp.StatusCode)
	}
	if err := json.NewDecoder(resp.Body).Decode(reply); err != nil {
		return fmt.Errorf("youtube %s json: %w", method, err)
	}
	return nil
}

func rateLimited(err error) bool {
	return errors.Is(err, errRateLimited)
}
