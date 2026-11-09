// Perintah connect-api — kerangka fase F1 dari docs/recode_api_golang.md.
//
// Satu proses, tiga listener (lihat §2 dokumen):
//
//	:8080  REST API      — untuk sekarang hanya GET /api/health
//	:8090  WebSocket     — untuk sekarang hanya GET /healthz
//	:8088  internal      — GET /internal/health (loopback di local, 0.0.0.0 di compose)
//
// Isi kerangka ini sengaja kecil: tujuannya membuat image Docker punya sesuatu
// yang benar-benar hidup dan bisa di-healthcheck. Handler bisnis, hub WebSocket
// (F6), dan httpx envelope ditambahkan pada fase berikutnya — lihat §9 dokumen.
package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"sync"
	"syscall"
	"time"
	"uuid"

	_ "github.com/jackc/pgx/v5/stdlib"
)

const (
	defaultPort             = "8080"
	defaultWSPort           = "8090"
	defaultInternalHost     = "127.0.0.1"
	defaultInternalPort     = "8088"
	shutdownTimeout         = 10 * time.Second
	databasePingTimeout     = 2 * time.Second
	healthTimestampLayout   = "2006-01-02T15:04:05.000Z"
	securityHeaderFrame     = "DENY"
	securityHeaderPerms     = "camera=(), microphone=(), geolocation=()"
	securityHeaderReferrer  = "strict-origin-when-cross-origin"
	internalRequestIDHeader = "x-request-id"
)

type config struct {
	port         string
	wsPort       string
	internalHost string
	internalPort string
	databaseURL  string
	version      string
	production   bool
}

func loadConfig() config {
	return config{
		port:         envOr("PORT", defaultPort),
		wsPort:       envOr("WS_PORT", defaultWSPort),
		internalHost: envOr("INTERNAL_HOST", defaultInternalHost),
		internalPort: envOr("INTERNAL_PORT", defaultInternalPort),
		databaseURL:  strings.TrimSpace(os.Getenv("DATABASE_URL")),
		version:      envOr("BUILD_VERSION", "dev"),
		production:   envOr("NODE_ENV", "development") == "production",
	}
}

func envOr(key, fallback string) string {
	if value := strings.TrimSpace(os.Getenv(key)); value != "" {
		return value
	}
	return fallback
}

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	slog.SetDefault(logger)

	if err := run(logger); err != nil {
		logger.Error("server berhenti", "error", err)
		os.Exit(1)
	}
}

func run(logger *slog.Logger) error {
	cfg := loadConfig()

	db, err := openDatabase(cfg.databaseURL, logger)
	if err != nil {
		return err
	}
	if db != nil {
		defer func() {
			if closeErr := db.Close(); closeErr != nil {
				logger.Warn("database_close_failed", "error", closeErr)
			}
		}()
	}

	servers := []*http.Server{
		{
			Addr:              ":" + cfg.port,
			Handler:           withSecurityHeaders(cfg, withRequestID(apiRoutes(db, cfg, logger))),
			ReadHeaderTimeout: 10 * time.Second,
		},
		{
			Addr:              ":" + cfg.wsPort,
			Handler:           wsRoutes(),
			ReadHeaderTimeout: 10 * time.Second,
			// Tanpa WriteTimeout: koneksi WebSocket berumur panjang (§8.3 dokumen).
		},
		{
			Addr:              cfg.internalHost + ":" + cfg.internalPort,
			Handler:           internalRoutes(),
			ReadHeaderTimeout: 10 * time.Second,
		},
	}

	return serveUntilSignal(logger, cfg, servers)
}

// openDatabase menyiapkan pool. DATABASE_URL kosong bukan alasan gagal start:
// health akan menjawab 503 selama database belum bisa dihubungi, sehingga
// container terlihat tidak sehat tanpa membuat proses crash-loop.
func openDatabase(dsn string, logger *slog.Logger) (*sql.DB, error) {
	if dsn == "" {
		logger.Warn("database_url_empty", "pesan", "DATABASE_URL kosong — health akan menjawab 503")
		return nil, nil
	}

	db, err := sql.Open("pgx", dsn)
	if err != nil {
		return nil, err
	}

	db.SetMaxOpenConns(10)
	db.SetMaxIdleConns(5)
	db.SetConnMaxLifetime(30 * time.Minute)

	return db, nil
}

func apiRoutes(db *sql.DB, cfg config, logger *slog.Logger) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/api/health", healthHandler(db, cfg.version, logger))
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		writeError(w, http.StatusNotFound, "NOT_FOUND", "Endpoint tidak dikenal.")
	})
	return mux
}

// wsRoutes sengaja hanya punya /healthz. Kanal realtime (§8) ditambahkan pada F6;
// sebelum itu semua jalur lain dijawab 404 dengan kode yang sama seperti gateway
// sekarang supaya healthcheck Docker tidak menyesatkan.
func wsRoutes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet {
			writeError(w, http.StatusMethodNotAllowed, "METHOD_NOT_ALLOWED", "Metode tidak didukung.")
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		writeError(w, http.StatusNotFound, "CHANNEL_NOT_FOUND", "Kanal realtime ini tidak dikenal.")
	})
	return mux
}

func internalRoutes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/internal/health", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet {
			writeError(w, http.StatusMethodNotAllowed, "METHOD_NOT_ALLOWED", "Metode tidak didukung.")
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		writeError(w, http.StatusNotFound, "NOT_FOUND", "Endpoint internal tidak dikenal.")
	})
	return mux
}

type healthResponse struct {
	Status    string `json:"status"`
	Database  string `json:"database"`
	Version   string `json:"version"`
	CheckedAt string `json:"checked_at"`
	LatencyMS *int64 `json:"latency_ms,omitempty"`
}

// healthHandler meniru bentuk respons src/pages/api/health.ts: 200 saat query
// database berhasil, 503 "degraded" saat tidak. Bedanya hanya pada field
// latency_ms yang tidak dikirim ketika gagal.
func healthHandler(db *sql.DB, version string, logger *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet {
			writeError(w, http.StatusMethodNotAllowed, "METHOD_NOT_ALLOWED", "Metode tidak didukung.")
			return
		}

		startedAt := time.Now()
		body := healthResponse{
			Status:    "degraded",
			Database:  "down",
			Version:   version,
			CheckedAt: time.Now().UTC().Format(healthTimestampLayout),
		}

		if db != nil {
			ctx, cancel := context.WithTimeout(r.Context(), databasePingTimeout)
			defer cancel()

			if err := db.PingContext(ctx); err != nil {
				logger.Error("health_check_failed", "route", "/api/health", "error", err)
			} else {
				latency := time.Since(startedAt).Milliseconds()
				body.Status = "ok"
				body.Database = "up"
				body.LatencyMS = &latency
				writeJSON(w, http.StatusOK, body)
				return
			}
		}

		writeJSON(w, http.StatusServiceUnavailable, body)
	}
}

func withRequestID(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requestID := r.Header.Get(internalRequestIDHeader)
		if requestID == "" {
			requestID = "req_" + strings.ReplaceAll(uuid.NewV4().String(), "-", "")
		}

		w.Header().Set("X-Request-Id", requestID)
		next.ServeHTTP(w, r)
	})
}

// withSecurityHeaders menyamakan header minimum dengan middleware Node (§5.3).
func withSecurityHeaders(cfg config, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		header := w.Header()
		header.Set("X-Content-Type-Options", "nosniff")
		header.Set("Referrer-Policy", securityHeaderReferrer)
		header.Set("X-Frame-Options", securityHeaderFrame)
		header.Set("Permissions-Policy", securityHeaderPerms)
		if cfg.production {
			header.Set("Strict-Transport-Security", "max-age=31536000; includeSubDomains")
		}

		next.ServeHTTP(w, r)
	})
}

func writeJSON(w http.ResponseWriter, status int, body any) {
	payload, err := json.Marshal(body)
	if err != nil {
		http.Error(w, "internal error", http.StatusInternalServerError)
		return
	}

	w.Header().Set("content-type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_, _ = w.Write(payload)
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, map[string]any{
		"error": map[string]string{"code": code, "message": message},
	})
}

// serveUntilSignal menjalankan semua listener, lalu menutupnya rapi saat
// SIGTERM/SIGINT. Error dari server mana pun menghentikan proses supaya
// container tidak setengah hidup (mis. REST hidup, WebSocket mati).
func serveUntilSignal(logger *slog.Logger, cfg config, servers []*http.Server) error {
	labels := []string{"rest", "websocket", "internal"}
	errCh := make(chan error, len(servers))

	var wg sync.WaitGroup
	for i, server := range servers {
		label := labels[i]

		wg.Add(1)
		go func() {
			defer wg.Done()

			logger.Info("listener_started", "listener", label, "addr", server.Addr)
			if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
				errCh <- err
			}
		}()
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	var runErr error
	select {
	case <-ctx.Done():
		logger.Info("shutdown_diminta", "pesan", "menutup listener")
	case runErr = <-errCh:
		logger.Error("listener_gagal", "error", runErr)
	}

	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()

	for i, server := range servers {
		if err := server.Shutdown(shutdownCtx); err != nil {
			logger.Warn("shutdown_tidak_bersih", "listener", labels[i], "error", err)
		}
	}

	wg.Wait()
	logger.Info("shutdown_selesai", "port", cfg.port, "ws_port", cfg.wsPort)

	return runErr
}
