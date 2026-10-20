package main

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"time"

	"github.com/gorilla/websocket"
)

const (
	// Kontrak protokol kanal — sama dengan `src/types/realtime.ts`.
	channelProtocolVersion  = 1
	channelHeartbeatSeconds = 30

	// Klien mengirim ping tiap 30 detik; 90 detik memberi ruang dua ping terlewat
	// sebelum koneksi setengah mati dilepas.
	channelReadTimeout = 90 * time.Second
	channelReadLimit   = 4 * 1024

	maxPublishBodyBytes = 1 << 20
)

var upgrader = websocket.Upgrader{
	ReadBufferSize:  1024,
	WriteBufferSize: 4096,
	// Origin sudah diperiksa di admin_api (satu sumber aturan, ikut allowlist CORS).
	CheckOrigin: func(*http.Request) bool { return true },
}

func (g *gateway) routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", g.handleHealth)
	mux.HandleFunc("/internal/publish", g.handlePublish)
	mux.HandleFunc("/internal/stats", g.handleStats)
	mux.HandleFunc("/", g.handleChannel)

	return mux
}

func (g *gateway) handleHealth(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeError(w, http.StatusMethodNotAllowed, "METHOD_NOT_ALLOWED", "Metode tidak didukung.")
		return
	}

	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

// channelKindForPath mengenali tiga kanal yang ada. Sama persis dengan pola di
// `src/realtime/channels.ts`; gateway hanya perlu tahu apakah path ini kanal atau bukan.
func channelKindForPath(path string) (string, bool) {
	switch path {
	case "/api/v1/admin/simulation/requests/channel":
		return "staff-requests", true
	case "/api/v1/driver/orders/channel":
		return "driver-offers", true
	}

	const prefix = "/api/v1/orders/"
	const suffix = "/channel"

	if strings.HasPrefix(path, prefix) && strings.HasSuffix(path, suffix) {
		orderID := strings.TrimSuffix(strings.TrimPrefix(path, prefix), suffix)
		if orderID != "" && !strings.Contains(orderID, "/") {
			return "order", true
		}
	}

	return "", false
}

// handleChannel menerima upgrade. Urutannya penting: tiket & kepemilikan order
// diverifikasi **sebelum** socket dibuka, supaya penolakan tetap berupa respons HTTP
// dengan kode yang jelas (401/403/404), bukan socket yang langsung tertutup.
func (g *gateway) handleChannel(w http.ResponseWriter, r *http.Request) {
	if _, ok := channelKindForPath(r.URL.Path); !ok {
		writeError(w, http.StatusNotFound, "CHANNEL_NOT_FOUND", "Kanal realtime ini tidak dikenal.")
		return
	}

	if r.Method != http.MethodGet {
		writeError(w, http.StatusMethodNotAllowed, "METHOD_NOT_ALLOWED", "Kanal hanya menerima GET.")
		return
	}

	if !strings.EqualFold(r.Header.Get("Upgrade"), "websocket") {
		writeError(w, http.StatusUpgradeRequired, "UPGRADE_REQUIRED", "Endpoint ini hanya melayani koneksi WebSocket.")
		return
	}

	ticket := r.URL.Query().Get("ticket")
	if ticket == "" {
		ticket = r.Header.Get("x-channel-ticket")
	}

	ctx, cancel := context.WithTimeout(r.Context(), authorizeTimeout)
	defer cancel()

	result, apiErr := g.authorize(ctx, r.URL.Path, ticket, r.Header.Get("Origin"), r.Host)
	if apiErr != nil {
		writeError(w, apiErr.Status, apiErr.Code, apiErr.Message)
		return
	}

	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		// Upgrader sudah menulis respons penolakan.
		return
	}

	client := &client{ws: conn, key: result.Key, role: result.Role}
	g.hub.add(client)

	defer func() {
		g.hub.remove(client)
		_ = conn.Close()
	}()

	ready, err := json.Marshal(newReadyEvent(result.Key, result.Role))
	if err != nil {
		return
	}
	if err := client.send(ready); err != nil {
		return
	}

	conn.SetReadLimit(channelReadLimit)
	_ = conn.SetReadDeadline(time.Now().Add(channelReadTimeout))

	for {
		_, data, err := conn.ReadMessage()
		if err != nil {
			return
		}

		_ = conn.SetReadDeadline(time.Now().Add(channelReadTimeout))
		handleClientMessage(client, data)
	}
}

// Protokol v1 satu arah: klien hanya boleh mengirim ping. Perintah tulis (lokasi,
// status order) tetap lewat endpoint HTTP yang punya guard.
func handleClientMessage(c *client, data []byte) {
	var message struct {
		Type string `json:"type"`
	}

	if err := json.Unmarshal(data, &message); err != nil {
		return
	}

	if message.Type == "ping" {
		_ = c.send(payloadEvent("pong", nil))
		return
	}

	_ = c.send(payloadEvent("error", map[string]string{"code": "CHANNEL_UNKNOWN_MESSAGE"}))
}

type publishRequest struct {
	ChannelKey string          `json:"channel_key"`
	Event      json.RawMessage `json:"event"`
}

// handlePublish dipanggil proses Node untuk setiap event realtime.
func (g *gateway) handlePublish(w http.ResponseWriter, r *http.Request) {
	if !g.internalAuthorized(r) {
		writeError(w, http.StatusUnauthorized, "INTERNAL_TOKEN_INVALID", "Token internal tidak valid.")
		return
	}

	if r.Method != http.MethodPost {
		writeError(w, http.StatusMethodNotAllowed, "METHOD_NOT_ALLOWED", "Gunakan POST.")
		return
	}

	body, err := io.ReadAll(io.LimitReader(r.Body, maxPublishBodyBytes))
	if err != nil {
		writeError(w, http.StatusBadRequest, "INVALID_BODY", "Body tidak terbaca.")
		return
	}

	var request publishRequest
	if err := json.Unmarshal(body, &request); err != nil {
		writeError(w, http.StatusBadRequest, "INVALID_BODY", "Body JSON tidak valid.")
		return
	}

	if strings.TrimSpace(request.ChannelKey) == "" || !isJSONObject(request.Event) {
		writeError(w, http.StatusBadRequest, "INVALID_EVENT", "channel_key dan event wajib diisi.")
		return
	}

	delivered := g.hub.broadcast(request.ChannelKey, request.Event)
	writeJSON(w, http.StatusOK, map[string]int{"delivered": delivered})
}

// handleStats menjawab `…/channel-stats` di dashboard: berapa socket aktif & peran apa.
func (g *gateway) handleStats(w http.ResponseWriter, r *http.Request) {
	if !g.internalAuthorized(r) {
		writeError(w, http.StatusUnauthorized, "INTERNAL_TOKEN_INVALID", "Token internal tidak valid.")
		return
	}

	if r.Method != http.MethodGet {
		writeError(w, http.StatusMethodNotAllowed, "METHOD_NOT_ALLOWED", "Gunakan GET.")
		return
	}

	key := strings.TrimSpace(r.URL.Query().Get("channel_key"))
	if key == "" {
		writeError(w, http.StatusBadRequest, "INVALID_CHANNEL_KEY", "channel_key wajib diisi.")
		return
	}

	sockets, roles := g.hub.stats(key)
	writeJSON(w, http.StatusOK, map[string]any{"sockets": sockets, "roles": roles})
}

func (g *gateway) internalAuthorized(r *http.Request) bool {
	if g.cfg.InternalToken == "" {
		return false
	}

	provided := r.Header.Get("x-internal-token")
	if provided == "" {
		return false
	}

	return subtle.ConstantTimeCompare([]byte(provided), []byte(g.cfg.InternalToken)) == 1
}

func isJSONObject(raw json.RawMessage) bool {
	trimmed := strings.TrimSpace(string(raw))
	if !strings.HasPrefix(trimmed, "{") || !json.Valid(raw) {
		return false
	}

	var probe map[string]any
	return json.Unmarshal(raw, &probe) == nil
}

func writeJSON(w http.ResponseWriter, status int, body any) {
	payload, err := json.Marshal(body)
	if err != nil {
		http.Error(w, "internal error", http.StatusInternalServerError)
		return
	}

	w.Header().Set("content-type", "application/json; charset=utf-8")
	w.Header().Set("cache-control", "no-store")
	w.WriteHeader(status)
	_, _ = w.Write(payload)
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, map[string]any{
		"error": map[string]string{"code": code, "message": message},
	})
}
