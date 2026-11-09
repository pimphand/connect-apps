package main

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestWSHealthz(t *testing.T) {
	response := serve(wsRoutes(), http.MethodGet, "/healthz")

	if response.Code != http.StatusOK {
		t.Fatalf("status = %d, mau %d", response.Code, http.StatusOK)
	}

	var body map[string]string
	decode(t, response, &body)
	if body["status"] != "ok" {
		t.Fatalf("status body = %q, mau %q", body["status"], "ok")
	}
}

func TestUnknownChannelIs404(t *testing.T) {
	response := serve(wsRoutes(), http.MethodGet, "/api/v1/orders/abc/channel")

	if response.Code != http.StatusNotFound {
		t.Fatalf("status = %d, mau %d", response.Code, http.StatusNotFound)
	}

	var body struct {
		Error struct {
			Code string `json:"code"`
		} `json:"error"`
	}
	decode(t, response, &body)
	if body.Error.Code != "CHANNEL_NOT_FOUND" {
		t.Fatalf("code = %q, mau CHANNEL_NOT_FOUND", body.Error.Code)
	}
}

func TestInternalHealth(t *testing.T) {
	response := serve(internalRoutes(), http.MethodGet, "/internal/health")

	if response.Code != http.StatusOK {
		t.Fatalf("status = %d, mau %d", response.Code, http.StatusOK)
	}
}

func TestHealthWithoutDatabaseIs503(t *testing.T) {
	response := serve(apiRoutes(nil, config{version: "test"}, discardLogger()), http.MethodGet, "/api/health")

	if response.Code != http.StatusServiceUnavailable {
		t.Fatalf("status = %d, mau %d", response.Code, http.StatusServiceUnavailable)
	}

	var body healthResponse
	decode(t, response, &body)
	if body.Status != "degraded" || body.Database != "down" {
		t.Fatalf("body = %+v, mau status degraded & database down", body)
	}
	if body.Version != "test" {
		t.Fatalf("version = %q, mau %q", body.Version, "test")
	}
	if body.LatencyMS != nil {
		t.Fatalf("latency_ms harus kosong saat database down, dapat %d", *body.LatencyMS)
	}
	if !strings.HasSuffix(body.CheckedAt, "Z") || len(body.CheckedAt) != len("2026-10-21T10:00:00.000Z") {
		t.Fatalf("checked_at = %q, mau ISO milidetik UTC", body.CheckedAt)
	}
}

func TestHealthRejectsNonGET(t *testing.T) {
	response := serve(apiRoutes(nil, config{}, discardLogger()), http.MethodPost, "/api/health")

	if response.Code != http.StatusMethodNotAllowed {
		t.Fatalf("status = %d, mau %d", response.Code, http.StatusMethodNotAllowed)
	}
}

func TestRequestIDIsPropagatedOrGenerated(t *testing.T) {
	handler := withRequestID(apiRoutes(nil, config{}, discardLogger()))

	request := httptest.NewRequest(http.MethodGet, "/api/health", nil)
	request.Header.Set("x-request-id", "req_dari_proxy")
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)

	if got := response.Header().Get("X-Request-Id"); got != "req_dari_proxy" {
		t.Fatalf("X-Request-Id = %q, mau req_dari_proxy", got)
	}

	generated := serve(handler, http.MethodGet, "/api/health").Header().Get("X-Request-Id")
	if !strings.HasPrefix(generated, "req_") || len(generated) != len("req_")+32 {
		t.Fatalf("X-Request-Id hasil generate = %q, mau req_<32 hex>", generated)
	}
}

func TestSecurityHeaders(t *testing.T) {
	handler := withSecurityHeaders(config{production: true}, apiRoutes(nil, config{}, discardLogger()))
	response := serve(handler, http.MethodGet, "/api/health")

	expected := map[string]string{
		"X-Content-Type-Options": "nosniff",
		"Referrer-Policy":        "strict-origin-when-cross-origin",
		"X-Frame-Options":        "DENY",
		"Permissions-Policy":     "camera=(), microphone=(), geolocation=()",
	}
	for name, want := range expected {
		if got := response.Header().Get(name); got != want {
			t.Fatalf("%s = %q, mau %q", name, got, want)
		}
	}

	if response.Header().Get("Strict-Transport-Security") == "" {
		t.Fatal("Strict-Transport-Security harus ada saat production")
	}
}

func serve(handler http.Handler, method, target string) *httptest.ResponseRecorder {
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, httptest.NewRequest(method, target, nil))
	return response
}

func decode(t *testing.T, response *httptest.ResponseRecorder, target any) {
	t.Helper()

	if err := json.NewDecoder(response.Body).Decode(target); err != nil {
		t.Fatalf("body bukan JSON yang valid: %v", err)
	}
}

func discardLogger() *slog.Logger {
	return slog.New(slog.NewTextHandler(io.Discard, nil))
}
