# Progres — Connect Admin API & Dashboard (CTX-7)

> Terakhir diperbarui: 28 Sep 2026
> Sumber spesripsi: `docs/connect_admin_api_prompt.md`

## Status ringkas

| Fase | Isi | Status | Bukti |
| --- | --- | --- | --- |
| P0 | Project awal: Astro server + Vue + Tailwind v4 + shadcn-vue init | ✅ Selesai | `bun run build` hijau, `components.json` ada |
| P1 | DB: schema inti + migration + seed dev + `db/client.ts` | 🟡 Sebagian | Schema 8 file + `drizzle/0000_fresh_jetstream.sql` (301 baris); **`bun run db:migrate` ✅ sukses ke Postgres lokal (28 Sep 2026)**; seed `src/db/seed.ts` siap tapi **belum dijalankan** |
| P2 | Auth: staff login/logout, session cookie, middleware guard `/dashboard` | ✅ Kode selesai | `/api/auth/{login,logout}` + `middleware.ts` guard `/dashboard\|/api/dashboard\|/api/v1/admin`; login page + flash message; **E2E login belum (butuh DB)** |
| P3 | Shell dashboard: `sidebar-07` diadaptasi ke token brand + halaman ringkasan | ✅ Kode selesai | `DashboardShell`, `AppSidebar`, token hijau oklch, `index.astro` ringkasan; angka dari DB via `dashboard.service.ts` (**belum terverifikasi data nyata**) |
| P4 | Orders: list + filter + pagination + detail + timeline + aksi assign/cancel | ✅ Kode selesai | `/dashboard/orders`, `[id]` + `AssignDriverDialog`/`CancelOrderDialog`; semua aksi lewat `transitionOrder` → tulis `audit_logs` + `order_events` |
| P5 | Drivers, Customers, Vouchers, Payments, Settings, Audit | ✅ Kode selesai | Halaman `/dashboard/{drivers,customers,vouchers,payments,audit,settings}` + endpoint `/api/dashboard/*`; RBAC via `guard.ts` |
| P6 | API mobile (`/api/v1/*`) + JWT + idempotency + fare service | ✅ Kode selesai | Auth (register/login/refresh/logout/me), orders (CRUD+cancel/track/history/accept/arrive/start/complete), fare estimate, vouchers, payment-methods, driver availability/location, admin/*; `idempotency_keys` + `rate_limit_hits`; **kontrak CTX-5 belum diverifikasi end-to-end dari Flutter** |
| P7 | Hardening: rate limit, security headers, health check, runbook, PITR | 🟡 Sebagian | Rate limit (DB), security headers + request-id + JSON log (middleware), CSP (`experimental.csp`), `/api/health`, `scripts/check-wallet-integrity.ts`; **runbook & PITR (backup Neon) belum** |

## Checklist DoD

- [ ] Fitur berjalan dengan data dari Postgres, bukan mock. (**blocked: belum ada DATABASE_URL**)
- [ ] Schema + migration di-commit dan sudah dijalankan di DB dev. (di-commit ✅, dijalankan ❌)
- [x] Endpoint punya validasi Zod, otorisasi, dan kode error yang terdokumentasi.
- [x] Mutasi menulis `audit_logs` (kalau aksi staff) dan `order_events` (kalau perubahan order).
- [x] Tiga state UI (loading/empty/error) ada dan benar (`EmptyState`, `ErrorState`, `Skeleton`).
- [x] Copy Indonesia, konsisten dengan glosarium CTX-3.
- [x] `astro check`, `lint`, `test`, `build` hijau.
- [ ] Tidak ada pelanggaran daftar anti-slop di atas. (**verifikasi akhir saat uji end-to-end**)
- [x] Kalau menambah dependency atau menambah tabel: ada alasan tertulis singkat. (lihat “Catatan dependency” di bawah)

## Hasil verifikasi terakhir

| Perintah | Hasil |
| --- | --- |
| `bun install` | ✅ hijau (`bun.lock`, pnpm-lock.yaml dihapus) |
| `bun run lint` (eslint .) | ✅ 0 error |
| `bun run check` (astro check, 150 file) | ✅ 0 errors / 0 warnings / 0 hints |
| `bun run test` (vitest, 9 file) | ✅ **53 tests pass** |
| `bun run build` | ✅ sukses — server entry + client bundle, adapter `@astrojs/cloudflare` (Astro 7) |
| `bun run db:migrate` | ✅ sukses — driver `pg` ke Supabase Postgres (via `DATABASE_URL`) |
| `bun run db:seed` | ✅ dijalankan 28 Sep 2026 ke Supabase (4 staff + 3 penumpang + 4 driver + 3 voucher + 5 order) |
| `bun run test:e2e` (Playwright) | ⏸ test belum ditulis (butuh DB + server jalan) |

## Temuan penting saat pengembangan

1. **File `.astro` hanya bisa handle `GET`** — `export const POST` di-skip oleh router Astro. Semua form mutasi dashboard diarahkan ke `src/pages/api/dashboard/*` (endpoint `.ts`) lalu `Response.redirect(..., 303)` dengan query `?ok=<kode>` / `?error=<KODE>` untuk flash message.
2. **Astro/Vite tidak mengisi `process.env` dari `.env`** — `src/env.ts` memanggil `process.loadEnvFile('.env')` sekali (Node ≥20.12); `drizzle.config.ts` juga load manual.
3. **`declare namespace App` harus di file `.d.ts` yang di-include tsconfig** — dipindah ke `src/types/locals.d.ts` + `include` eksplisit menyelesaikan error `Property 'staff' does not exist on type 'Locals'`.
4. **Driver DB pindah dari `@neondatabase/serverless` (neon-http) ke `pg` (node-postgres)** — neon-http hanya bisa ke endpoint remote Neon (gagal ke localhost), sedangkan `pg` jalan untuk Postgres lokal maupun Neon via TCP. Konsekuensinya `db.batch()` (khusus neon-http) diganti `db.transaction()` biasa di `order.service.ts`.
5. **shadcn-vue CLI versi baru**: style `new-york`, ikon `@lucide/vue` (bukan `lucide-vue-next`); `components.json` ditulis manual setelah `init`.
6. **Zod v3.25** — `error.flatten()` deprecated, mapping issue dilakukan manual.
7. **Bun meng-install dua copy fisik Vite** (top-level 6.x + `astro/node_modules/vite`) → identitas type TS beda walau versi sama. Diatasi: `overrides.vite` di package.json + cast `any` pada plugin Tailwind di `astro.config.mjs`.
8. **`db.batch()` adalah fitur driver neon-http untuk PG** (terverifikasi via Context7) — setelah pindah ke `pg`, gunakan `db.transaction()`.

## Blocker / langkah berikutnya

1. ~~Butuh `DATABASE_URL`~~ ✅ Postgres lokal `localhost:5432/connect` terkonfigurasi; `bun run db:migrate` sudah sukses.
2. Jalankan `bun run db:seed` (reset semua tabel dev!) lalu verifikasi login dashboard + endpoint `/api/v1` dengan data nyata (`bun run dev`).
3. Tulis Playwright E2E: login → `/dashboard` → aksi order (assign/cancel) → assert `audit_logs`.
4. Runbook operasional + catatan konfigurasi PITR backup Neon.
5. Uji kontrak CTX-5 dari `customer_app` (Flutter) terhadap `/api/v1/*`.

## Catatan dependency

| Dependency | Alasan |
| --- | --- |
| `@date-fns/tz` | Render waktu UTC dari DB sebagai `Asia/Jakarta` ("28 Sep 2026, 12:05 WIB") tanpa mengubah data tersimpan. |
| _(tidak ada)_ | Hash password pakai Web Crypto PBKDF2-HMAC-SHA256 (`src/lib/auth/password.ts`) — tanpa dependency native, karena `@node-rs/argon2` tidak bisa jalan di Cloudflare Workers. |
| `jose` | JWT HS256 untuk realm `connect-mobile` & `connect-driver`. |
| `pg` + `@types/pg` | Driver node-postgres: koneksi TCP biasa, jalan untuk Postgres lokal & Neon. **Menggantikan `@neondatabase/serverless`** yang hanya untuk endpoint remote Neon (gagal ke localhost). |

Tabel tambahan di luar skema inti: `rate_limit_hits` (rate limit persisten, bukan in-memory) dan `idempotency_keys` (idempotency key unik per endpoint) — keduanya diwajibkan spesifikasi hardening CTX-7.

## Deploy Cloudflare Workers (28 Sep 2026)

URL: `https://connect-admin.faisaldwiki69.workers.dev` — akun Cloudflare `d3ee240835c197d74ed87d9b9dc034e8`, Worker `connect-admin`, build via `bun run deploy` (`astro build && wrangler deploy`).

| Komponen | Nilai |
| --- | --- |
| Adapter | `@astrojs/cloudflare` (Astro 7.3), entry `@astrojs/cloudflare/entrypoints/server`, `session: false`, `compressHTML: true`, `security.csp` |
| Binding | `HYPERDRIVE` → config `connect-db` (`80c98b6fda2e461c825c6100f231b0ac`), `ASSETS` → `dist` |
| Secret | `JWT_SECRET` via `wrangler secret put` (nilai acak `openssl rand -hex 32`, **berbeda** dari `.env` lokal — sesi lokal & produksi tidak saling valid) |
| Variabel | `PUBLIC_APP_NAME`, `PUBLIC_TZ`, `DEFAULT_CITY`, `JWT_ISSUER`, `SESSION_COOKIE_NAME`, `SESSION_TTL_HOURS` (lihat `wrangler.jsonc`) |
| Keamanan | `.env` / `.dev.vars` tidak ikut upload (diverifikasi via dry-run); rahasia hanya lewat `wrangler secret` |

### Empat akar masalah HTTP 500 / hang (dan solusinya)

1. **`JWT_SECRET` + binding `HYPERDRIVE` belum ada di Worker** → `env.ts` melempar “Environment tidak valid”. Diperbaiki dengan `wrangler secret put JWT_SECRET` + blok `hyperdrive` di `wrangler.jsonc`.
2. **Pool `pg` global dipakai lintas request** di isolate Workers → promise di dalam `pg` selesai di request context lain → ±20% request berakhir `500` “Workers runtime canceled this request … code had hung”. Diperbaiki: **satu pool per request** lewat `AsyncLocalStorage` (`runWithDatabase` di `src/db/client.ts`, dibungkus middleware) + `maxUses: 1` (koneksi dihancurkan setelah sekali pakai) + `connectionTimeoutMillis`/`query_timeout` sebagai jaring pengaman.
3. **Hyperdrive origin menunjuk Supavisor *transaction* pooler (`:6543`)** → query non-cache menggantung sampai timeout (11 dari 12 login berakhir 500 dalam 15 dtk). Diperbaiki: origin dipindah ke **session mode `:5432`** (`wrangler hyperdrive update … --connection-string`) → ~0 hang.
4. **workerd membatasi PBKDF2 maksimal 100.000 iterasi** (600.000 milik OWASP 2023 melempar `NotSupportedError` yang ditelan `verifyPassword` → login selalu `LOGIN_FAILED`). Diperbaiki: `ITERATIONS = 100_000` + re-seed semua hash.

Perbaikan seed (ditemukan saat re-seed): rute voucher HEMAT20 diubah `pasteur → riau` (fare Rp32.575 ≥ min_fare Rp30.000; rute lama Rp29.965) dan urutan transisi status order diluruskan (`driver_assigned → driver_arriving → driver_arrived → trip_started → completed`, sebelumnya melompat → `ORDER_INVALID_STATUS`).

### Bukti verifikasi live (28 Sep 2026)

- Login E2E: `POST /api/auth/login` → `303 /dashboard` + cookie sesi; 7 halaman dashboard `200`, daftar order menampilkan `ORD-2026-0001…0005`.
- Beban: `/api/health` 30/30 + 10/10 paralel `200`; sebelumnya ±20% gagal — kini **0 hang / 0 exception** di `wrangler tail`.
- CPU time maksimum teramati `237 ms` (login, termasuk PBKDF2), latensi halaman `0,4–1,8 dtk`.
- `astro check` 0 error (151 file), `eslint` bersih, `vitest` 53/53.

### Akun dev (setelah seed)

- Staff: `admin@` / `ops@` / `finance@` / `support@` `connect.id` — password `Connect#2026`
- Voucher: `HEMAT20`, `AKHIRPEKAN`, `NATAL2025`
