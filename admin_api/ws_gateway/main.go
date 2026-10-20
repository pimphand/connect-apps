// Gateway WebSocket Connect Admin API.
//
// Satu-satunya tugasnya: memegang koneksi WebSocket klien (penumpang, driver, staf) dan
// menyiarkan event yang dikirim proses Node lewat HTTP internal. Semua keputusan
// "boleh atau tidak" tetap di admin_api:
//
//   - Tiket kanal + kepemilikan order diverifikasi lewat
//     `POST {ADMIN_API_INTERNAL_URL}/internal/channel/authorize` (header `x-internal-token`).
//   - Event masuk lewat `POST /internal/publish` dari proses Node (`src/realtime/publish.ts`).
//
// Dengan begitu aturan akses (dan query database-nya) tidak disalin ke dua bahasa.
package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"
)

const (
	defaultPort        = "8090"
	defaultAdminAPIURL = "http://127.0.0.1:8788"
)

func main() {
	cfg, err := loadConfig()
	if err != nil {
		log.Fatalf("konfigurasi: %v", err)
	}

	gw := newGateway(cfg)

	server := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           gw.routes(),
		ReadHeaderTimeout: 10 * time.Second,
		// Tidak ada WriteTimeout: koneksi WebSocket berumur panjang.
	}

	go func() {
		log.Printf("==> Gateway WebSocket siap di :%s (otorisasi: %s)", cfg.Port, cfg.AdminAPIURL)
		if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("server berhenti: %v", err)
		}
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	if err := server.Shutdown(ctx); err != nil {
		log.Printf("shutdown tidak bersih: %v", err)
	}
	log.Println("==> Gateway WebSocket dihentikan")
}
