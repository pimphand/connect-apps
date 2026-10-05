#!/bin/sh
# ---------------------------------------------------------------------------
# Jalur masuk container Connect Admin API.
#
# Container menjalankan semua komponen aplikasi dengan Miniflare (docker/serve.mjs):
# HTTP + aset, Durable Object WebSocket OrderChannel, R2 lokal (gambar chat),
# binding Hyperdrive/DATABASE_URL, dan Cron Trigger offer-scheduler. Satu-satunya
# yang TIDAK ditangani container adalah database — Postgres tetap di Supabase
# dan diakses lewat DATABASE_URL.
#
# Catatan: `wrangler dev` SENGAJA tidak dipakai di container. Lapisan
# ProxyWorker-nya menggantung di dalam Docker (workerd-core menerima koneksi TCP
# tapi tidak pernah memprosesnya — mereproduksi bahkan dengan worker polos;
# issue upstream cloudflare/workers-sdk#6280). Miniflare adalah mesin lokal yang
# sama dengan yang dipakai wrangler dev, hanya lapisan proxy-nya yang dilewati.
#
# Variabel:
#   PORT          port server di dalam container (bawaan 8787)
#   AUTO_MIGRATE  "true" (bawaan) → jalankan `drizzle-kit migrate` sebelum server
#   AUTO_CRON     "false" (bawaan) → picu Cron Trigger lokal tiap menit; aktifkan
#                 hanya kalau container ini pengganti deploy Worker, karena
#                 offer-scheduler bisa berjalan dua kali bila Worker produksi
#                 juga masih menjalankan cron terhadap database yang sama.
# ---------------------------------------------------------------------------
set -eu

PORT="${PORT:-8787}"
AUTO_MIGRATE="${AUTO_MIGRATE:-true}"
AUTO_CRON="${AUTO_CRON:-false}"

# ---------------------------------------------------------------------------
# 1) Konfigurasi & rahasia.
#    Nilainya datang dari environment container (compose: env_file ./.env, atau
#    `docker run -e ...`). Tetap tulis ulang berkas .env dari environment supaya
#    perintah manual di dalam kontainer (mis. `bun run preview`, skrip tsx)
#    menemukan nilai yang sama seperti di host. Kalau .env sudah dipasang
#    read-only dari luar, biarkan apa adanya.
# ---------------------------------------------------------------------------
ENV_KEYS="
NODE_ENV
DATABASE_URL
CLOUDFLARE_HYPERDRIVE_LOCAL_CONNECTION_STRING_HYPERDRIVE
JWT_SECRET
JWT_ISSUER
SESSION_COOKIE_NAME
SESSION_TTL_HOURS
COOKIE_DOMAIN
PUBLIC_APP_NAME
PUBLIC_TZ
DEFAULT_CITY
WS_TOKEN_SECRET
CORS_ALLOWED_ORIGINS
CHAT_IMAGE_PUBLIC_BASE_URL
MIDTRANS_SERVER_KEY
MIDTRANS_CLIENT_KEY
MIDTRANS_IS_PRODUCTION
FCM_SERVICE_ACCOUNT
FCM_PROJECT_ID
"

if [ ! -f .env ] || [ -w .env ]; then
  env_tmp=".env.docker.tmp"
  : > "$env_tmp"
  for key in $ENV_KEYS; do
    # printenv: aman untuk nilai berisi kutipan/spasi (JSON FCM satu baris).
    value="$(printenv "$key" || true)"
    [ -n "$value" ] || continue
    printf '%s=%s\n' "$key" "$value" >> "$env_tmp"
  done
  mv "$env_tmp" .env
fi

# ---------------------------------------------------------------------------
# 2) Koneksi Hyperdrive lokal: diturunkan dari DATABASE_URL bila tidak diset
#    eksplisit. Ini yang membuat runtime terhubung ke Supabase tanpa database
#    apa pun di dalam container (DATABASE_URL ikut terbaca sebagai fallback).
# ---------------------------------------------------------------------------
if [ -z "${CLOUDFLARE_HYPERDRIVE_LOCAL_CONNECTION_STRING_HYPERDRIVE:-}" ] &&
  [ -n "${DATABASE_URL:-}" ]; then
  export CLOUDFLARE_HYPERDRIVE_LOCAL_CONNECTION_STRING_HYPERDRIVE="$DATABASE_URL"
fi

# ---------------------------------------------------------------------------
# 3) Migrasi skema otomatis sebelum server mulai — tetap ke Supabase.
# ---------------------------------------------------------------------------
if [ "$AUTO_MIGRATE" = "true" ]; then
  if [ -n "${DATABASE_URL:-}" ]; then
    echo "==> drizzle-kit migrate (target: Supabase via DATABASE_URL)"
    bun run db:migrate
  else
    echo "==> DATABASE_URL tidak tersedia — migrasi dilewati" >&2
  fi
fi

# ---------------------------------------------------------------------------
# 4) State lokal (objek R2 + SQLite Durable Object) ada di .wrangler/state.
#    Kalau direktori tidak tertulis (mis. volume dengan ownership salah),
#    pindahkan ke /tmp — hanya state yang hilang saat kontainer dibuat ulang.
# ---------------------------------------------------------------------------
if ! mkdir -p .wrangler 2>/dev/null || ! touch .wrangler/.write-test 2>/dev/null; then
  echo "==> .wrangler tidak tertulis; state dipindah ke /tmp/wrangler-state" >&2
  mkdir -p /tmp/wrangler-state
  export PERSIST_PATH="/tmp/wrangler-state"
else
  rm -f .wrangler/.write-test
fi

# ---------------------------------------------------------------------------
# 5) Cron Trigger: Miniflare (dan wrangler dev) tidak menembak `scheduled()`
#    otomatis. Kalau AUTO_CRON=true, picu handler terjadwal (offer-scheduler)
#    tiap menit lewat endpoint bawaan Miniflare.
# ---------------------------------------------------------------------------
if [ "$AUTO_CRON" = "true" ]; then
  echo "==> AUTO_CRON aktif: handler terjadwal dipicu tiap 60 detik"
  (
    while sleep 60; do
      bun -e "fetch('http://127.0.0.1:${PORT}/cdn-cgi/local/scheduled').catch(() => {})"
    done
  ) &
fi

echo "==> Miniflare (workerd) di 0.0.0.0:${PORT}"
exec bun docker/serve.mjs
