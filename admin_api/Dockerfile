# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# Connect Admin API — container menjalankan SELURUH runtime kecuali database.
#
#   - Build:    bun install (frozen lockfile) → `astro build` → dist/
#   - Runtime:  Miniflare (docker/serve.mjs) menjalankan worker hasil build —
#     HTTP + aset, Durable Object WebSocket OrderChannel, R2 lokal, binding
#     Hyperdrive, dan Cron Trigger semuanya jalan, persis seperti produksi di
#     Cloudflare. `wrangler dev` sengaja tidak dipakai: lapisan ProxyWorker-nya
#     menggantung di dalam Docker (lihat catatan di docker/entrypoint.sh).
#   - Database: TIDAK ada di container. Postgres tetap di Supabase, diakses
#     lewat DATABASE_URL (dan binding Hyperdrive yang diturunkan darinya).
#
# Rahasia TIDAK ikut ter-bake: .env dan kunci service account dikecualikan oleh
# .dockerignore; nilainya masuk lewat environment saat runtime
# (lihat docker/entrypoint.sh dan docker-compose.yml).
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
# Tidak ada .env di konteks build (lihat .dockerignore). Aman: nilai build-time
# hanya PUBLIC_APP_NAME dan itu punya fallback 'Connect' di src/layouts/BaseLayout.astro.
# `astro build` juga menulis dist/server/.dev.vars yang BERISI RAHASIA dari .env —
# langsung dihapus (runtime mengambil rahasia dari environment container).
RUN bun run build && rm -f dist/server/.dev.vars

FROM oven/bun:1-slim AS runtime
WORKDIR /app

# Metrik wrangler dimatikan (dipakai bila menjalankan `bun run preview` manual
# di dalam kontainer); tanpa TTY semua berjalan non-interaktif.
ENV WRANGLER_SEND_METRICS=false

# Dependensi penuh (termasuk devDependency `miniflare`/`wrangler`) — Miniflare
# adalah runtime yang dijalankan entrypoint.
COPY --from=deps /app/node_modules ./node_modules
COPY package.json bun.lock tsconfig.json wrangler.jsonc drizzle.config.ts ./
# drizzle.config.ts + drizzle/ dibutuhkan langkah migrasi otomatis di entrypoint.
COPY drizzle ./drizzle
COPY src ./src
# dist/ berisi hasil `astro build`: server/entry.mjs (worker), client/ (aset),
# dan server/wrangler.json (sumber kebenaran binding untuk docker/serve.mjs).
COPY --from=build /app/dist ./dist
COPY docker/ ./docker/

# Kontainer berjalan sebagai user non-root (bun); semua yang perlu ditulis
# (.env hasil generate, .wrangler/state untuk R2 & Durable Object lokal) ada di /app.
# Direktori .wrangler dibuat di sini supaya Docker menyalin ownership-nya ke named
# volume `wrangler-state` saat pertama dipasang (kalau tidak, hasilnya root:root
# dan state tidak bisa ditulis).
RUN chmod +x docker/entrypoint.sh \
  && mkdir -p /app/.wrangler \
  && chown -R bun:bun /app

# Catatan: kalau compose memasang named volume di /app/.wrangler, Docker menyalin
# isi direktori ini (termasuk deploy/config.json di atas, ownership bun:bun) ke
# volume saat pertama dibuat. Entrypoint juga menulis ulang file redirect kalau
# hilang, jadi volume lama yang kosong tetap aman.
USER bun

EXPOSE 8787

# Miniflare mengikat 0.0.0.0:8787 lewat entrypoint (docker/serve.mjs).
HEALTHCHECK --interval=30s --timeout=10s --start-period=45s --retries=5 \
  CMD bun -e "fetch('http://127.0.0.1:8787/api/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

ENTRYPOINT ["./docker/entrypoint.sh"]
