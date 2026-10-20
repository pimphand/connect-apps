package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
)

func TestChannelKindForPath(t *testing.T) {
	cases := []struct {
		path string
		kind string
		ok   bool
	}{
		{"/api/v1/orders/abc-123/channel", "order", true},
		{"/api/v1/admin/simulation/requests/channel", "staff-requests", true},
		{"/api/v1/driver/orders/channel", "driver-offers", true},
		{"/api/v1/orders//channel", "", false},
		{"/api/v1/orders/a/b/channel", "", false},
		{"/api/v1/driver/orders/available", "", false},
		{"/api/v1/admin/simulation/requests/channel-ticket", "", false},
		{"/simulasi", "", false},
	}

	for _, tc := range cases {
		kind, ok := channelKindForPath(tc.path)
		if ok != tc.ok || kind != tc.kind {
			t.Errorf("channelKindForPath(%q) = (%q, %v), mau (%q, %v)", tc.path, kind, ok, tc.kind, tc.ok)
		}
	}
}

func TestReadSecret(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "secrets.env")

	content := "# komentar\nWS_INTERNAL_TOKEN=abc123\nJWT_SECRET='kutip-satu'\n"
	if err := os.WriteFile(path, []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}

	if got, err := readSecret(path, "WS_INTERNAL_TOKEN"); err != nil || got != "abc123" {
		t.Fatalf("readSecret token = (%q, %v), mau abc123", got, err)
	}
	if got, err := readSecret(path, "JWT_SECRET"); err != nil || got != "kutip-satu" {
		t.Fatalf("readSecret kutipan = (%q, %v), mau kutip-satu", got, err)
	}
	if _, err := readSecret(path, "TIDAK_ADA"); err == nil {
		t.Fatal("readSecret harus gagal untuk key yang tidak ada")
	}
}

// fakeAdminAPI meniru endpoint otorisasi admin_api.
func fakeAdminAPI(t *testing.T) *httptest.Server {
	t.Helper()

	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/internal/channel/authorize" {
			w.WriteHeader(http.StatusNotFound)
			return
		}
		if r.Header.Get("x-internal-token") != "rahasia" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}

		var body authorizeRequestBody
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			w.WriteHeader(http.StatusBadRequest)
			return
		}

		w.Header().Set("content-type", "application/json")
		if body.Ticket != "tiket-sah" {
			w.WriteHeader(http.StatusUnauthorized)
			_, _ = w.Write([]byte(`{"error":{"code":"CHANNEL_TICKET_INVALID","message":"Tiket kanal tidak valid atau kedaluwarsa."}}`))
			return
		}

		_, _ = w.Write([]byte(`{"ok":true,"kind":"staff-requests","key":"staff:requests","role":"staff"}`))
	}))
}

func newTestGateway(t *testing.T) (*httptest.Server, *gateway) {
	t.Helper()

	admin := fakeAdminAPI(t)
	t.Cleanup(admin.Close)

	gw := newGateway(config{Port: "0", AdminAPIURL: admin.URL, InternalToken: "rahasia"})
	server := httptest.NewServer(gw.routes())
	t.Cleanup(server.Close)

	return server, gw
}

func wsURL(server *httptest.Server, path string) string {
	return "ws" + strings.TrimPrefix(server.URL, "http") + path
}

func readJSON(t *testing.T, conn *websocket.Conn) map[string]any {
	t.Helper()

	_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
	_, data, err := conn.ReadMessage()
	if err != nil {
		t.Fatalf("gagal membaca pesan: %v", err)
	}

	var event map[string]any
	if err := json.Unmarshal(data, &event); err != nil {
		t.Fatalf("pesan bukan JSON: %v", err)
	}
	return event
}

func TestGatewayChannelFlow(t *testing.T) {
	server, _ := newTestGateway(t)

	conn, response, err := websocket.DefaultDialer.Dial(
		wsURL(server, "/api/v1/admin/simulation/requests/channel?ticket=tiket-sah"),
		nil,
	)
	if err != nil {
		t.Fatalf("dial gagal: %v", err)
	}
	defer conn.Close()

	if response != nil {
		defer response.Body.Close()
	}

	ready := readJSON(t, conn)
	if ready["type"] != "ready" || ready["order_id"] != "staff:requests" || ready["role"] != "staff" {
		t.Fatalf("ready tidak sesuai: %v", ready)
	}
	if ready["protocol_version"] != float64(channelProtocolVersion) {
		t.Fatalf("protocol_version = %v", ready["protocol_version"])
	}

	// ping → pong (heartbeat protokol v1)
	if err := conn.WriteMessage(websocket.TextMessage, []byte(`{"type":"ping"}`)); err != nil {
		t.Fatalf("gagal mengirim ping: %v", err)
	}
	if pong := readJSON(t, conn); pong["type"] != "pong" {
		t.Fatalf("balasan ping bukan pong: %v", pong)
	}

	// pesan di luar protokol → error, bukan memutus koneksi
	if err := conn.WriteMessage(websocket.TextMessage, []byte(`{"type":"pong"}`)); err != nil {
		t.Fatalf("gagal mengirim pesan tak dikenal: %v", err)
	}
	if failure := readJSON(t, conn); failure["type"] != "error" || failure["code"] != "CHANNEL_UNKNOWN_MESSAGE" {
		t.Fatalf("pesan tak dikenal tidak ditolak sebagaimana mestinya: %v", failure)
	}

	// Siaran dari Node → gateway → klien, payload harus utuh.
	payload := `{"channel_key":"staff:requests","event":{"type":"request.available","request":{"id":"abc"},"at":"2026-10-20T00:00:00.000Z"}}`
	request, _ := http.NewRequest(http.MethodPost, server.URL+"/internal/publish", strings.NewReader(payload))
	request.Header.Set("content-type", "application/json")
	request.Header.Set("x-internal-token", "rahasia")

	publishResponse, err := http.DefaultClient.Do(request)
	if err != nil {
		t.Fatalf("publish gagal: %v", err)
	}
	defer publishResponse.Body.Close()

	if publishResponse.StatusCode != http.StatusOK {
		t.Fatalf("publish status = %d", publishResponse.StatusCode)
	}

	event := readJSON(t, conn)
	if event["type"] != "request.available" {
		t.Fatalf("event siaran tidak diterima: %v", event)
	}
	nested, ok := event["request"].(map[string]any)
	if !ok || nested["id"] != "abc" {
		t.Fatalf("payload event tidak utuh: %v", event)
	}

	// stats untuk dashboard
	statsRequest, _ := http.NewRequest(http.MethodGet, server.URL+"/internal/stats?channel_key=staff:requests", nil)
	statsRequest.Header.Set("x-internal-token", "rahasia")
	statsResponse, err := http.DefaultClient.Do(statsRequest)
	if err != nil {
		t.Fatalf("stats gagal: %v", err)
	}
	defer statsResponse.Body.Close()

	var stats struct {
		Sockets int      `json:"sockets"`
		Roles   []string `json:"roles"`
	}
	if err := json.NewDecoder(statsResponse.Body).Decode(&stats); err != nil {
		t.Fatalf("stats bukan JSON: %v", err)
	}
	if stats.Sockets != 1 || len(stats.Roles) != 1 || stats.Roles[0] != "staff" {
		t.Fatalf("stats tidak sesuai: %+v", stats)
	}
}

func TestGatewayRejections(t *testing.T) {
	server, _ := newTestGateway(t)

	cases := []struct {
		name   string
		url    string
		status int
	}{
		{"tiket tidak sah", "/api/v1/admin/simulation/requests/channel?ticket=palsu", http.StatusUnauthorized},
		{"tanpa tiket", "/api/v1/admin/simulation/requests/channel", http.StatusUnauthorized},
		{"bukan kanal", "/bukan-kanal", http.StatusNotFound},
		{"kanal order tanpa tiket", "/api/v1/orders/abc/channel", http.StatusUnauthorized},
	}

	for _, tc := range cases {
		conn, response, err := websocket.DefaultDialer.Dial(wsURL(server, tc.url), nil)
		if err == nil {
			conn.Close()
			t.Fatalf("%s: koneksi seharusnya ditolak", tc.name)
		}
		if response == nil {
			t.Fatalf("%s: tidak ada respons HTTP", tc.name)
		}
		if response.StatusCode != tc.status {
			t.Errorf("%s: status = %d, mau %d", tc.name, response.StatusCode, tc.status)
		}
		response.Body.Close()
	}
}

func TestInternalEndpointsMemerlukanToken(t *testing.T) {
	server, _ := newTestGateway(t)

	publish, _ := http.NewRequest(http.MethodPost, server.URL+"/internal/publish", strings.NewReader(`{"channel_key":"x","event":{"type":"pong"}}`))
	publishResponse, err := http.DefaultClient.Do(publish)
	if err != nil {
		t.Fatal(err)
	}
	defer publishResponse.Body.Close()
	if publishResponse.StatusCode != http.StatusUnauthorized {
		t.Errorf("publish tanpa token = %d, mau 401", publishResponse.StatusCode)
	}

	statsResponse, err := http.Get(server.URL + "/internal/stats?channel_key=x")
	if err != nil {
		t.Fatal(err)
	}
	defer statsResponse.Body.Close()
	if statsResponse.StatusCode != http.StatusUnauthorized {
		t.Errorf("stats tanpa token = %d, mau 401", statsResponse.StatusCode)
	}
}

func TestPublishMenolakEventBukanObjek(t *testing.T) {
	server, _ := newTestGateway(t)

	payload := `{"channel_key":"staff:requests","event":"bukan objek"}`
	request, _ := http.NewRequest(http.MethodPost, server.URL+"/internal/publish", strings.NewReader(payload))
	request.Header.Set("x-internal-token", "rahasia")

	response, err := http.DefaultClient.Do(request)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()

	if response.StatusCode != http.StatusBadRequest {
		t.Fatalf("event bukan objek = %d, mau 400", response.StatusCode)
	}
}
