package main

import (
	"encoding/json"
	"sort"
	"sync"
	"time"

	"github.com/gorilla/websocket"
)

const writeTimeout = 5 * time.Second

// client adalah satu koneksi WebSocket yang sudah lolos otorisasi.
//
// gorilla/websocket tidak mengizinkan dua penulisan bersamaan pada satu koneksi,
// jadi setiap client membawa mutex-nya sendiri: siaran dari request HTTP dan balasan
// `pong` bisa datang pada saat yang sama.
type client struct {
	ws      *websocket.Conn
	key     string
	role    string
	writeMu sync.Mutex
}

func (c *client) send(payload []byte) error {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()

	_ = c.ws.SetWriteDeadline(time.Now().Add(writeTimeout))
	return c.ws.WriteMessage(websocket.TextMessage, payload)
}

// hub memetakan kunci kanal (id order, `staff:requests`, `driver:{id}:offers`) ke
// koneksi yang menyimaknya.
type hub struct {
	mu       sync.RWMutex
	channels map[string]map[*client]struct{}
}

func newHub() *hub {
	return &hub{channels: make(map[string]map[*client]struct{})}
}

func (h *hub) add(c *client) {
	h.mu.Lock()
	defer h.mu.Unlock()

	conns, ok := h.channels[c.key]
	if !ok {
		conns = make(map[*client]struct{})
		h.channels[c.key] = conns
	}
	conns[c] = struct{}{}
}

func (h *hub) remove(c *client) {
	h.mu.Lock()
	defer h.mu.Unlock()

	conns, ok := h.channels[c.key]
	if !ok {
		return
	}

	delete(conns, c)
	if len(conns) == 0 {
		delete(h.channels, c.key)
	}
}

// broadcast mengirim payload apa adanya ke semua koneksi satu kanal. Event yang gagal
// dikirim (socket sudah mati) dilepas dari registry supaya tidak menumpuk.
func (h *hub) broadcast(key string, payload []byte) int {
	h.mu.RLock()
	snapshot := make([]*client, 0, len(h.channels[key]))
	for c := range h.channels[key] {
		snapshot = append(snapshot, c)
	}
	h.mu.RUnlock()

	delivered := 0
	for _, c := range snapshot {
		if err := c.send(payload); err != nil {
			h.remove(c)
			_ = c.ws.Close()
			continue
		}
		delivered++
	}

	return delivered
}

// stats mengembalikan jumlah socket aktif dan peran yang menyimak satu kanal.
func (h *hub) stats(key string) (int, []string) {
	h.mu.RLock()
	defer h.mu.RUnlock()

	conns := h.channels[key]
	roles := make(map[string]struct{}, len(conns))
	for c := range conns {
		roles[c.role] = struct{}{}
	}

	list := make([]string, 0, len(roles))
	for role := range roles {
		list = append(list, role)
	}
	sort.Strings(list)

	return len(conns), list
}

// readyEvent dikirim sekali setelah koneksi diterima. Bentuknya identik dengan
// `ChannelReadyEvent` di `src/types/realtime.ts` — klien menolak versi protokol lain.
type readyEvent struct {
	Type             string `json:"type"`
	ProtocolVersion  int    `json:"protocol_version"`
	OrderID          string `json:"order_id"`
	Role             string `json:"role"`
	HeartbeatSeconds int    `json:"heartbeat_seconds"`
	At               string `json:"at"`
}

func newReadyEvent(key, role string) readyEvent {
	return readyEvent{
		Type:             "ready",
		ProtocolVersion:  channelProtocolVersion,
		OrderID:          key,
		Role:             role,
		HeartbeatSeconds: channelHeartbeatSeconds,
		At:               nowISO(),
	}
}

func nowISO() string {
	return time.Now().UTC().Format(time.RFC3339Nano)
}

// payloadEvent hanya dipakai untuk membuat event `pong`/`error` yang sederhana.
func payloadEvent(eventType string, fields map[string]string) []byte {
	body := map[string]string{"type": eventType, "at": nowISO()}
	for key, value := range fields {
		body[key] = value
	}

	encoded, _ := json.Marshal(body)
	return encoded
}
