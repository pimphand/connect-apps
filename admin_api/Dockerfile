# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# Connect Admin API — image untuk VPS. Satu proses Node, tanpa Cloudflare.
#
#   - Build:    bun install (frozen lockfile) → `astro build` (adapter @astrojs/node,
#               mode `middleware`) → dist/client (aset) + dist/server/entry.mjs.
#   - Runtime:  `node --import tsx src/server/main.ts` — server HTTP sendiri yang
#     memasang handler Astro, melayani aset dari dist/client, menyediakan API internal
#     untuk gateway WebSocket, dan menjalankan penjadwal tawaran tiap menit.
#   - Realtime:  container terpisah `ws_gateway` (Go, lihat ws_gateway/) memegang
#     koneksi WebSocket; image ini tidak menerima upgrade sendiri. Setelah cutover
#     recode, kanal realtime pindah ke `go_api` (docs/recode_api_golang.md).
#   - Database: TIDAK ada di dalam image. Postgres adalah service terpisah:
#     `docker-compose.yml` menjalankan Postgres lokal (service `db`) dan mengarahkan
#     DATABASE_URL ke sana; di VPS produksi, DATABASE_URL boleh menunjuk Postgres
#     eksternal (atau service `db` yang sama dengan volume persisten).
#   - Berkas gambar: disk lokal di UPLOAD_DIR (volume `uploads`), bukan R2/object storage.
#
# Konfigurasi otomatis: rahasia wajib (JWT_SECRET, WS_TOKEN_SECRET) digenerate
# sekali oleh docker/entrypoint.sh bila tidak disediakan dan disimpan di
# /app/.config (volume `admin-config`). .env OPSIONAL dan tidak pernah ter-bake.
# ---------------------------------------------------------------------------

FROM oven/bun:1-slim AS deps
WORKDIR /app
# package.json punya patchedDependencies (@vue/runtime-core), jadi patches/ ikut
# disalin sebelum install supaya `bun install --frozen-lockfile` tidak gagal.
COPY package.json bun.lock ./
COPY patches ./patches
RUN bun install --frozen-lockfile

FROM deps AS build
COPY . .
# Tidak ada .env di konteks build (lihat .dockerignore). Nilai build-time hanya
# PUBLIC_APP_NAME (punya fallback 'Connect' di src/layouts/BaseLayout.astro), jadi
# build tetap deterministik tanpa rahasia.
RUN bun run build

FROM node:22-bookworm-slim AS runtime
WORKDIR /app

# Metrik/telemetri tidak diperlukan; mode produksi untuk hasil build.
ENV NODE_ENV=production
ENV PORT=8787
# Berkas gambar chat + aset driver. Dipasang sebagai volume oleh docker-compose.
ENV UPLOAD_DIR=/app/data/uploads

# Dependensi penuh: selain runtime, dipakai entrypoint untuk `drizzle-kit migrate`
# dan `tsx` (server berjalan sebagai TypeScript langsung, tanpa langkah build JS).
COPY --from=deps /app/node_modules ./node_modules
COPY package.json bun.lock tsconfig.json drizzle.config.ts ./
# drizzle.config.ts + drizzle/ dibutuhkan langkah migrasi otomatis di entrypoint.
COPY drizzle ./drizzle
COPY src ./src
# dist/ berisi hasil `astro build`: server/entry.mjs (handler Astro) dan client/ (aset).
COPY --from=build /app/dist ./dist
COPY docker/ ./docker/

# Kontainer berjalan sebagai user non-root `node`; semua yang perlu ditulis
# (.env hasil generate, .config/secrets.env, data/uploads) ada di /app.
RUN chmod +x docker/entrypoint.sh \
  && mkdir -p /app/.config /app/data/uploads \
  && chown -R node:node /app

USER node

EXPOSE 8787

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=5 \
  CMD node -e "fetch('http://127.0.0.1:8787/api/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

ENTRYPOINT ["./docker/entrypoint.sh"]
