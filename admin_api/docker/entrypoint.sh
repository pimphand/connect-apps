#!/bin/sh
# ---------------------------------------------------------------------------
# Jalur masuk container Connect Admin API (VPS, tanpa Cloudflare/wrangler).
#
# Konfigurasi otomatis — `docker compose up -d --build` cukup, tanpa menyiapkan
# .env lebih dulu:
#
#   1. Rahasia wajib (JWT_SECRET, WS_TOKEN_SECRET, WS_INTERNAL_TOKEN) digenerate
#      sekali kalau kosong/pendek, lalu disimpan di $CONFIG_DIR/secrets.env (volume
#      `admin-config`) supaya sesi login tetap valid setelah container dibuat ulang
#      dan gateway WebSocket memakai token internal yang sama. Nilai yang diisi
#      eksplisit lewat environment SELALU menang.
#   2. .env ditulis ulang dari environment container supaya perintah manual di
#      dalam kontainer (`db:seed`, skrip tsx) menemukan nilai yang sama.
#   3. Migrasi drizzle otomatis (AUTO_MIGRATE, bawaan true) dengan retry sampai
#      database menerima koneksi.
#   4. Seed data contoh opsional (AUTO_SEED, bawaan false — seed menghapus isi
#      tabel, jadi tidak pernah aktif tanpa diminta).
#   5. Perintah tambahan: `docker compose run --rm admin_api <perintah>`
#      menjalankan <perintah> itu SETELAH langkah config/migrasi di atas,
#      bukan menyalakan server.
#
# Proses yang dijalankan: `src/server/main.ts` — server Node yang melayani HTTP +
# aset, API internal untuk gateway (otorisasi kanal), dan penjadwal tawaran.
# Koneksi WebSocket dipegang container terpisah `ws_gateway` (Go). Tidak ada Worker,
# Miniflare, Durable Object, R2, atau Hyperdrive lagi.
#
# Variabel:
#   PORT          port server di dalam container (bawaan 8787)
#   UPLOAD_DIR    direktori berkas gambar (bawaan /app/data/uploads)
#   CONFIG_DIR    tempat secrets.env disimpan (bawaan /app/.config)
#   AUTO_MIGRATE  "true" (bawaan) → jalankan `drizzle-kit migrate` sebelum server
#   AUTO_SEED     "false" (bawaan) → isi data contoh sekali setelah migrasi;
#                 menghapus isi tabel, jadi nyalakan hanya untuk database dev
#   AUTO_CRON     "true" (bawaan) → penjadwal tawaran in-process tiap menit.
#                 Matikan (`false`) hanya kalau proses lain sudah menjalankan
#                 penjadwal terhadap database yang sama.
# ---------------------------------------------------------------------------
set -eu

PORT="${PORT:-8787}"
CONFIG_DIR="${CONFIG_DIR:-/app/.config}"
UPLOAD_DIR="${UPLOAD_DIR:-/app/data/uploads}"
AUTO_MIGRATE="${AUTO_MIGRATE:-true}"
AUTO_SEED="${AUTO_SEED:-false}"
AUTO_CRON="${AUTO_CRON:-true}"

ENV_KEYS="
NODE_ENV
DATABASE_URL
UPLOAD_DIR
JWT_SECRET
JWT_ISSUER
SESSION_COOKIE_NAME
SESSION_TTL_HOURS
COOKIE_DOMAIN
PUBLIC_APP_NAME
PUBLIC_TZ
DEFAULT_CITY
WS_TOKEN_SECRET
WS_GATEWAY_URL
WS_INTERNAL_TOKEN
WS_PUBLIC_BASE_URL
WS_ALLOWED_ORIGINS
INTERNAL_HOST
INTERNAL_PORT
TRUST_PROXY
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
# JWT_SECRET). openssl dipakai bila ada; image runtime juga punya Node.
new_secret() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -base64 48 | tr -d '\n'
  else
    node -e "const { randomBytes } = require('node:crypto'); console.log(randomBytes(48).toString('base64'))"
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
# Token bersama admin_api ↔ gateway WebSocket Go (`ws_gateway`). Gateway membaca
# nilai yang sama dari volume `admin-config` (lihat ws_gateway/config.go).
ensure_secret WS_INTERNAL_TOKEN

# Berkas gambar (chat + aset driver) ditulis ke disk. Volume yang salah ownership
# membuat unggahan gagal 503, jadi diperiksa lebih awal dengan pesan yang jelas.
if ! mkdir -p "$UPLOAD_DIR" 2>/dev/null; then
  echo "==> $UPLOAD_DIR tidak bisa dibuat; unggahan gambar akan gagal (503)" >&2
fi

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
# 2) Ringkasan target koneksi (kredensial disamarkan) + pemeriksaan hasil build.
# ---------------------------------------------------------------------------
if [ -n "${DATABASE_URL:-}" ]; then
  echo "==> Database: $(printf '%s' "$DATABASE_URL" | sed -E 's#//[^@]*@#//***@#')"
else
  echo "==> Database: DATABASE_URL kosong — server tidak akan bisa melayani API" >&2
fi

if [ ! -f dist/server/entry.mjs ]; then
  echo "==> dist/server/entry.mjs tidak ada — image tidak berisi hasil build" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# 3) Migrasi skema otomatis sebelum server mulai. Retry singkat menutup celah
#    saat Postgres baru saja menerima koneksi pertama.
# ---------------------------------------------------------------------------
if [ "$AUTO_MIGRATE" = "true" ]; then
  if [ -n "${DATABASE_URL:-}" ]; then
    echo "==> drizzle-kit migrate (target: DATABASE_URL)"
    attempt=1
    while ! ./node_modules/.bin/drizzle-kit migrate; do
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
  echo "==> AUTO_SEED aktif: tsx src/db/seed.ts"
  ./node_modules/.bin/tsx src/db/seed.ts
fi

# ---------------------------------------------------------------------------
# 4) Perintah manual (`docker compose run --rm admin_api npm run db:seed`)
#    dijalankan setelah config/migrasi, bukan diganti server.
# ---------------------------------------------------------------------------
if [ "$#" -gt 0 ]; then
  echo "==> Menjalankan perintah manual: $*"
  exec "$@"
fi

# ---------------------------------------------------------------------------
# 5) Server aplikasi: HTTP + aset + WebSocket realtime + penjadwal tawaran.
# ---------------------------------------------------------------------------
echo "==> Server Node di 0.0.0.0:${PORT} (AUTO_CRON=${AUTO_CRON})"
export AUTO_CRON
exec node --import tsx src/server/main.ts
