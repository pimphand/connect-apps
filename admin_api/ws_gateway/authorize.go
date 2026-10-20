package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"time"
)

const authorizeTimeout = 5 * time.Second

type gateway struct {
	cfg        config
	hub        *hub
	httpClient *http.Client
}

func newGateway(cfg config) *gateway {
	return &gateway{
		cfg:        cfg,
		hub:        newHub(),
		httpClient: &http.Client{Timeout: authorizeTimeout},
	}
}

type authorizeResult struct {
	Kind string
	Key  string
	Role string
}

// apiError adalah penolakan yang diteruskan ke klien dengan status & kode yang sama
// seperti yang diputuskan admin_api (401 tiket, 403 origin/peran, 404 order, 426).
type apiError struct {
	Status  int
	Code    string
	Message string
}

func (e *apiError) Error() string {
	return fmt.Sprintf("%d %s: %s", e.Status, e.Code, e.Message)
}

type authorizeRequestBody struct {
	Path   string `json:"path"`
	Ticket string `json:"ticket"`
	Origin string `json:"origin"`
	Host   string `json:"host"`
}

type authorizeResponseBody struct {
	OK   bool   `json:"ok"`
	Kind string `json:"kind"`
	Key  string `json:"key"`
	Role string `json:"role"`
}

// authorize menanyakan admin_api apakah tiket ini boleh membuka kanal tersebut.
//
// Semua aturan (tanda tangan tiket, masa berlaku, peran, origin, kepemilikan order)
// diputuskan di sana; gateway hanya meneruskan hasilnya. Kegagalan jaringan menjadi
// 502 supaya jelas bahwa masalahnya bukan tiket klien.
func (g *gateway) authorize(ctx context.Context, path, ticket, origin, host string) (*authorizeResult, *apiError) {
	payload, err := json.Marshal(authorizeRequestBody{
		Path:   path,
		Ticket: ticket,
		Origin: origin,
		Host:   host,
	})
	if err != nil {
		return nil, &apiError{Status: http.StatusInternalServerError, Code: "AUTHORIZE_FAILED", Message: "Gagal menyiapkan permintaan otorisasi."}
	}

	request, err := http.NewRequestWithContext(
		ctx,
		http.MethodPost,
		g.cfg.AdminAPIURL+"/internal/channel/authorize",
		bytes.NewReader(payload),
	)
	if err != nil {
		return nil, &apiError{Status: http.StatusBadGateway, Code: "AUTHORIZE_UNAVAILABLE", Message: "Layanan otorisasi tidak tersedia."}
	}

	request.Header.Set("content-type", "application/json")
	request.Header.Set("x-internal-token", g.cfg.InternalToken)

	response, err := g.httpClient.Do(request)
	if err != nil {
		return nil, &apiError{Status: http.StatusBadGateway, Code: "AUTHORIZE_UNAVAILABLE", Message: "Layanan otorisasi tidak tersedia."}
	}
	defer response.Body.Close()

	body, err := io.ReadAll(io.LimitReader(response.Body, 16*1024))
	if err != nil {
		return nil, &apiError{Status: http.StatusBadGateway, Code: "AUTHORIZE_UNAVAILABLE", Message: "Balasan otorisasi tidak terbaca."}
	}

	if response.StatusCode != http.StatusOK {
		var failure struct {
			Error struct {
				Code    string `json:"code"`
				Message string `json:"message"`
			} `json:"error"`
		}
		_ = json.Unmarshal(body, &failure)

		code := failure.Error.Code
		if code == "" {
			code = "CHANNEL_UNAVAILABLE"
		}
		message := failure.Error.Message
		if message == "" {
			message = "Kanal realtime ditolak."
		}

		return nil, &apiError{
			Status:  response.StatusCode,
			Code:    code,
			Message: message,
		}
	}

	var parsed authorizeResponseBody
	if err := json.Unmarshal(body, &parsed); err != nil || !parsed.OK || parsed.Key == "" || parsed.Role == "" {
		return nil, &apiError{Status: http.StatusBadGateway, Code: "AUTHORIZE_INVALID", Message: "Balasan otorisasi tidak lengkap."}
	}

	return &authorizeResult{Kind: parsed.Kind, Key: parsed.Key, Role: parsed.Role}, nil
}
