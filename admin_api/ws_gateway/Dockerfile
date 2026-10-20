# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# Gateway WebSocket — service Go terpisah di docker-compose.
#
# Tugasnya hanya memegang koneksi WebSocket dan menyiarkan event:
#   - otorisasi tiket/order: POST {ADMIN_API_INTERNAL_URL}/internal/channel/authorize
#   - event masuk:           POST /internal/publish (dari proses Node)
# Token bersama (`WS_INTERNAL_TOKEN`) dibaca dari environment, atau dari volume
# `admin-config` yang ditulis entrypoint admin_api.
# ---------------------------------------------------------------------------

FROM golang:1.24-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/ws_gateway .

FROM alpine:3.21 AS runtime
RUN apk add --no-cache ca-certificates \
  && adduser -D -H -u 10001 app
COPY --from=build /out/ws_gateway /usr/local/bin/ws_gateway

USER app
EXPOSE 8090

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8090/healthz >/dev/null || exit 1

ENTRYPOINT ["/usr/local/bin/ws_gateway"]
