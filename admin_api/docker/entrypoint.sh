#!/bin/sh
# ---------------------------------------------------------------------------
# Jalur masuk container Connect Admin API.
#
# Konfigurasi otomatis — `docker compose up -d --build` cukup, tanpa menyiapkan
# .env lebih dulu:
#
#   1. Rahasia wajib (JWT_SECRET, WS_TOKEN_SECRET) digenerate sekali kalau
#      kosong/pendek, lalu disimpan di $CONFIG_DIR/secrets.env (volume
#      `admin-config`) supaya sesi login tetap valid setelah container dibuat
#      ulang. Nilai yang diisi eksplisit lewat environment SELALU menang.
#   2. .env ditulis ulang dari environment container supaya perintah manual di
#      dalam kontainer (`bun run db:seed`, skrip tsx) menemukan nilai yang sama.
#   3. Koneksi Hyperdrive lokal diturunkan dari DATABASE_URL.
#   4. Migrasi drizzle otomatis (AUTO_MIGRATE, bawaan true) dengan retry sampai
#      database menerima koneksi.
#   5. Seed data contoh opsional (AUTO_SEED, bawaan false — seed menghapus isi
#      tabel, jadi tidak pernah aktif tanpa diminta).
#   6. Perintah tambahan: `docker compose run --rm admin_api <perintah>`
#      menjalankan <perintah> itu SETELAH langkah config/migrasi di atas,
#      bukan menyalakan server.
#
# Container menjalankan semua komponen aplikasi dengan Miniflare (docker/serve.mjs):
# HTTP + aset, Durable Object WebSocket OrderChannel, R2 lokal (gambar chat),
# binding Hyperdrive/DATABASE_URL, dan Cron Trigger offer-scheduler. Satu-satunya
# yang TIDAK ditangani container adalah database: compose menjalankan Postgres
# lokal (service `db`, host port 5433) dan DATABASE_URL menunjuk ke sana; tanpa
# compose, DATABASE_URL boleh menunjuk Postgres eksternal (Supabase/Neon).
#
# Catatan: `wrangler dev` SENGAJA tidak dipakai di container. Lapisan
# ProxyWorker-nya menggantung di dalam Docker (workerd-core menerima koneksi TCP
# tapi tidak pernah memprosesnya — mereproduksi bahkan dengan worker polos;
# issue upstream cloudflare/workers-sdk#6280). Miniflare adalah mesin lokal yang
# sama dengan yang dipakai wrangler dev, hanya lapisan proxy-nya yang dilewati.
#
# Variabel:
#   PORT          port server di dalam container (bawaan 8787)
#   CONFIG_DIR    tempat secrets.env disimpan (bawaan /app/.config)
#   AUTO_MIGRATE  "true" (bawaan) → jalankan `drizzle-kit migrate` sebelum server
#   AUTO_SEED     "false" (bawaan) → isi data contoh sekali setelah migrasi;
#                 menghapus isi tabel, jadi nyalakan hanya untuk database dev
#   AUTO_CRON     "false" (bawaan) → picu Cron Trigger lokal tiap menit; aktifkan
#                 hanya kalau container ini pengganti deploy Worker, karena
#                 offer-scheduler bisa berjalan dua kali bila Worker produksi
#                 juga masih menjalankan cron terhadap database yang sama.
# ---------------------------------------------------------------------------
set -eu

PORT="${PORT:-8787}"
CONFIG_DIR="${CONFIG_DIR:-/app/.config}"
AUTO_MIGRATE="${AUTO_MIGRATE:-true}"
AUTO_SEED="${AUTO_SEED:-false}"
AUTO_CRON="${AUTO_CRON:-false}"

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
GOOGLE_CLIENT_IDS
"

# ---------------------------------------------------------------------------
# 1) Konfigurasi otomatis.
# ---------------------------------------------------------------------------

# Image ini menjalankan hasil `astro build`, jadi mode produksi adalah bawaan.
NODE_ENV="${NODE_ENV:-production}"
export NODE_ENV

# Direktori tempat rahasia hasil generate disimpan. Kalau tidak tertulis (mis.
# volume dengan ownership salah), pindah ke /tmp — rahasia baru digenerate saat
# itu juga, hanya sesi lama yang tidak berlaku.
if ! mkdir -p "$CONFIG_DIR" 2>/dev/null ||
  ! touch "$CONFIG_DIR/.write-test" 2>/dev/null; then
  echo "==> $CONFIG_DIR tidak tertulis; rahasia disimpan sementara di /tmp/connect-config" >&2
  CONFIG_DIR="/tmp/connect-config"
  mkdir -p "$CONFIG_DIR"
else
  rm -f "$CONFIG_DIR/.write-test"
fi
SECRETS_FILE="$CONFIG_DIR/secrets.env"

# Rahasia acak 48 byte (base64 → 64 karakter, melewati batas minimal 32 byte
# JWT_SECRET). openssl dipakai bila ada; selain itu lewat Bun (selalu ada di image).
new_secret() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -base64 48 | tr -d '\n'
  else
    bun -e "const { randomBytes } = require('node:crypto'); console.log(randomBytes(48).toString('base64'))"
  fi
}

# Muat rahasia yang pernah digenerate — hanya untuk key yang belum diisi
# environment, sehingga nilai eksplisit dari compose/`docker run -e` menang.
if [ -f "$SECRETS_FILE" ]; then
  while IFS='=' read -r key value; do
    case "$key" in '' | '#'*) continue ;; esac
    [ -n "$value" ] || continue
    eval "current=\${$key:-}"
    if [ -z "$current" ]; then
      export "$key=$value"
    fi
  done <"$SECRETS_FILE"
fi

# Tulis/perbarui satu key di secrets.env tanpa menyentuh key lain.
save_secret() {
  save_key="$1"
  save_value="$2"
  save_tmp="${SECRETS_FILE}.tmp"
  if [ -f "$SECRETS_FILE" ]; then
    grep -v "^${save_key}=" "$SECRETS_FILE" >"$save_tmp" || true
  else
    : >"$save_tmp"
  fi
  printf '%s=%s\n' "$save_key" "$save_value" >>"$save_tmp"
  mv "$save_tmp" "$SECRETS_FILE"
  chmod 600 "$SECRETS_FILE" 2>/dev/null || true
}

# Generate bila kosong atau terlalu pendek untuk validasi src/env.ts.
ensure_secret() {
  ensure_key="$1"
  eval "ensure_value=\${$ensure_key:-}"
  if [ "${#ensure_value}" -ge 32 ]; then
    return
  fi
  ensure_value="$(new_secret)"
  export "$ensure_key=$ensure_value"
  save_secret "$ensure_key" "$ensure_value"
  echo "==> $ensure_key digenerate otomatis (disimpan di $SECRETS_FILE)"
}

ensure_secret JWT_SECRET
ensure_secret WS_TOKEN_SECRET

# .env ditulis ulang dari environment container supaya perintah manual di dalam
# kontainer menemukan nilai yang sama seperti runtime. Kalau .env dipasang
# read-only dari luar, biarkan apa adanya.
if [ ! -f .env ] || [ -w .env ]; then
  env_tmp=".env.docker.tmp"
  : >"$env_tmp"
  for key in $ENV_KEYS; do
    # printenv: aman untuk nilai berisi kutipan/spasi (JSON FCM satu baris).
    value="$(printenv "$key" || true)"
    [ -n "$value" ] || continue
    printf '%s=%s\n' "$key" "$value" >>"$env_tmp"
  done
  mv "$env_tmp" .env
fi

# ---------------------------------------------------------------------------
# 2) Koneksi Hyperdrive lokal: diturunkan dari DATABASE_URL bila tidak diset
#    eksplisit. Ini yang membuat runtime terhubung ke Postgres tanpa database
#    apa pun di dalam image (DATABASE_URL ikut terbaca sebagai fallback).
# ---------------------------------------------------------------------------
if [ -z "${CLOUDFLARE_HYPERDRIVE_LOCAL_CONNECTION_STRING_HYPERDRIVE:-}" ] &&
  [ -n "${DATABASE_URL:-}" ]; then
  export CLOUDFLARE_HYPERDRIVE_LOCAL_CONNECTION_STRING_HYPERDRIVE="$DATABASE_URL"
fi

# Ringkasan target koneksi tanpa membocorkan kredensial ke log.
if [ -n "${DATABASE_URL:-}" ]; then
  echo "==> Database: $(printf '%s' "$DATABASE_URL" | sed -E 's#//[^@]*@#//***@#')"
else
  echo "==> Database: DATABASE_URL kosong — request yang memakai db akan gagal" >&2
fi

# ---------------------------------------------------------------------------
# 3) Migrasi skema otomatis sebelum server mulai — ke database DATABASE_URL
#    (Postgres lokal milik compose atau Postgres eksternal). Retry singkat
#    menutup celah saat Postgres baru saja menerima koneksi pertama.
# ---------------------------------------------------------------------------
if [ "$AUTO_MIGRATE" = "true" ]; then
  if [ -n "${DATABASE_URL:-}" ]; then
    echo "==> drizzle-kit migrate (target: DATABASE_URL)"
    attempt=1
    while ! bun run db:migrate; do
      if [ "$attempt" -ge 10 ]; then
        echo "==> Migrasi gagal setelah $attempt percobaan — container dihentikan" >&2
        exit 1
      fi
      echo "==> Migrasi belum berhasil (percobaan $attempt), ulangi dalam 2 detik..." >&2
      attempt=$((attempt + 1))
      sleep 2
    done
  else
    echo "==> DATABASE_URL tidak tersedia — migrasi dilewati" >&2
  fi
fi

# ---------------------------------------------------------------------------
# 3b) Seed data contoh — hanya kalau diminta. Seed menghapus isi tabel, jadi
#     tidak pernah jalan otomatis.
# ---------------------------------------------------------------------------
if [ "$AUTO_SEED" = "true" ] && [ -n "${DATABASE_URL:-}" ]; then
  echo "==> AUTO_SEED aktif: bun run db:seed"
  bun run db:seed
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
# 5) Perintah manual (`docker compose run --rm admin_api bun run db:seed`)
#    dijalankan setelah config/migrasi, bukan diganti server.
# ---------------------------------------------------------------------------
if [ "$#" -gt 0 ]; then
  echo "==> Menjalankan perintah manual: $*"
  exec "$@"
fi

# ---------------------------------------------------------------------------
# 6) Cron Trigger: Miniflare (dan wrangler dev) tidak menembak `scheduled()`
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
