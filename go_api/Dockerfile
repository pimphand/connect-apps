# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# Connect API — backend Go (REST + WebSocket) untuk recode F1.
#
#   - Build:   `go build ./cmd/connect-api` dengan Go 1.27 (CGO mati → binari statis).
#   - Runtime: satu proses, tiga listener (lihat docs/recode_api_golang.md §2):
#               8080  REST      (sekarang: GET /api/health)
#               8090  WebSocket (sekarang: GET /healthz)
#               8088  internal  (GET /internal/health, tidak di-publish compose)
#   - Database: tidak ada di dalam image; DATABASE_URL menunjuk service `db` di
#     compose atau Postgres eksternal. Tanpa DATABASE_URL server tetap start,
#     tetapi /api/health menjawab 503 (sama seperti image Node).
#   - Rahasia: belum dipakai kerangka ini; nanti diambil dari environment /
#     volume `admin-config` seperti container Node (JANGAN di-bake ke image).
#   - Berkas gambar: volume `uploads`, path /app/data/uploads.
#
# Build dari root repo:
#   docker build -f go_api/Dockerfile -t connect-go-api go_api
# ---------------------------------------------------------------------------

FROM golang:1.27-alpine AS build
WORKDIR /src

# Layer dependensi terpisah: go.mod/go.sum jarang berubah, source sering.
COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build \
    -trimpath -ldflags="-s -w" \
    -o /out/connect-api ./cmd/connect-api

FROM alpine:3.21 AS runtime

# ca-certificates: panggilan HTTPS (Midtrans, FCM, OSRM, JWKS Google) nanti.
# tzdata: PUBLIC_TZ/Asia/Jakarta dipakai untuk tampilan, bukan penyimpanan.
RUN apk add --no-cache ca-certificates tzdata \
  && addgroup -S -g 10001 app \
  && adduser -S -D -H -u 10001 -G app app

WORKDIR /app

COPY --from=build /out/connect-api /usr/local/bin/connect-api

# Lokasi unggahan harus ada dan milik user non-root; volume `uploads` di-mount
# di sini oleh compose (volume yang sama dengan container Node saat transisi).
RUN mkdir -p /app/data/uploads && chown -R app:app /app

USER app

ENV PORT=8080 \
    WS_PORT=8090 \
    INTERNAL_HOST=0.0.0.0 \
    INTERNAL_PORT=8088 \
    UPLOAD_DIR=/app/data/uploads

EXPOSE 8080 8090 8088

# Sama seperti image Node: health butuh database, jadi 503 saat DB mati memang
# membuat container terlihat tidak sehat. /healthz khusus listener WebSocket.
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/api/health >/dev/null 2>&1 || exit 1

ENTRYPOINT ["/usr/local/bin/connect-api"]
