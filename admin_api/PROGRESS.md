# Progres — Connect Admin API & Dashboard (CTX-7)

> Terakhir diperbarui: 8 Okt 2026
> Sumber spesripsi: `docs/connect_admin_api_prompt.md`

## Status ringkas

| Fase | Isi | Status | Bukti |
| --- | --- | --- | --- |
| P0 | Project awal: Astro server + Vue + Tailwind v4 + shadcn-vue init | ✅ Selesai | `bun run build` hijau, `components.json` ada |
| P1 | DB: schema inti + migration + seed dev + `db/client.ts` | 🟡 Sebagian | Schema 8 file + `drizzle/0000_initial_schema.sql` (301 baris); **`bun run db:migrate` ✅ sukses ke Postgres lokal (28 Sep 2026)**; seed `src/db/seed.ts` siap tapi **belum dijalankan** |
| P2 | Auth: staff login/logout, session cookie, middleware guard `/dashboard` | ✅ Kode selesai | `/api/auth/{login,logout}` + `middleware.ts` guard `/dashboard\|/api/dashboard\|/api/v1/admin`; login page + flash message; **E2E login belum (butuh DB)** |
| P3 | Shell dashboard: `sidebar-07` diadaptasi ke token brand + halaman ringkasan | ✅ Kode selesai | `DashboardShell`, `AppSidebar`, token hijau oklch, `index.astro` ringkasan; angka dari DB via `dashboard.service.ts` (**belum terverifikasi data nyata**) |
| P4 | Orders: list + filter + pagination + detail + timeline + aksi assign/cancel | ✅ Kode selesai | `/dashboard/orders`, `[id]` + `AssignDriverDialog`/`CancelOrderDialog`; semua aksi lewat `transitionOrder` → tulis `audit_logs` + `order_events` |
| P5 | Drivers, Customers, Vouchers, Payments, Settings, Audit | ✅ Kode selesai | Halaman `/dashboard/{drivers,customers,vouchers,payments,audit,settings}` + endpoint `/api/dashboard/*`; RBAC via `guard.ts` |
| P6 | API mobile (`/api/v1/*`) + JWT + idempotency + fare service | ✅ Kode selesai | Auth (register/login/refresh/logout/me), orders (CRUD+cancel/track/history/accept/arrive/start/complete), fare estimate, vouchers, payment-methods, driver availability/location, admin/*; `idempotency_keys` + `rate_limit_hits`; **kontrak CTX-5 belum diverifikasi end-to-end dari Flutter** |
| P7b | CORS untuk klien web (aplikasi customer/driver versi browser) | ✅ Selesai | `src/lib/http/cors.ts` + middleware + pemeriksaan origin kanal WS; `scripts/check-cors.ts` **19 PASS** live; `tests/unit/cors.test.ts` (9 test) |
| P8 | Saldo driver + halaman simulasi perjalanan (`/simulasi`) | ✅ Selesai | `driver_wallets`/`driver_ledger` (migrasi `0003`), `driver-wallet.service.ts`, `/api/v1/admin/simulation/*`, kanal realtime peran `staff`, halaman `/simulasi`; `scripts/check-simulation-flow.sh` semua lolos live; **160/160 test** |
| P9 | Tanpa polling: kanal feed (permintaan staf + tawaran driver) & aturan snapshot | ✅ Selesai | `src/realtime/channels.ts` + `src/server/request-feed.service.ts` + 2 endpoint tiket feed; `/simulasi` & `customer_app` tanpa timer pembaca; `scripts/check-realtime-channel.ts` semua lolos live (termasuk kanal feed) |
| P10 | **Pesan otomatis driver saat order di-ACC** (pesan pertama di percakapan order) | ✅ Selesai | `src/server/driver-greeting.service.ts` + pemanggilan di `assignDriverToOrder` & `driverAcceptOrder`; `tests/unit/driver-greeting.test.ts` (3 test); kontrak chat: `docs/chat_api.md` §8 |
| P12 | **Chat penumpang dari halaman `/simulasi`** (dikirim atas nama driver yang di-ACC) | ✅ Selesai | `src/pages/api/v1/admin/simulation/orders/[id]/messages.ts` + `listSimulationMessages`/`sendSimulationMessage`; panel chat di `SimulationRunner.vue` (snapshot per sambungan + `chat.message`/`chat.read`); audit `order.simulate_message`; `docs/chat_api.md` §8b |
| P11 | Pembatalan penumpang ditutup **atomik** saat pengantaran berjalan (langkah 5, `trip_started`) | ✅ Selesai | `TransitionOptions.allowFrom` di `transitionOrder`; `cancelOrderByCustomer` memakai `CANCELLABLE_STATUSES`; aturan statusnya sudah diuji di `tests/unit/order-dto.test.ts` + `order-transitions.test.ts` |
| P7 | Hardening: rate limit, security headers, health check, runbook, PITR | 🟡 Sebagian | Rate limit (DB), security headers + request-id + JSON log (middleware), CSP terarah (`security.csp`: tile OSM + font Google diizinkan, `script-src` tetap `'self'` + hash Astro), `/api/health`, `scripts/check-wallet-integrity.ts`; **runbook & PITR (backup Neon) belum** |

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
| `bun run check` (astro check, 237 file) | ✅ 0 errors / 0 warnings / 0 hints |
| `bun run test` (vitest, 25 file) | ✅ **266 tests pass** |
| `bun run build` | ✅ sukses — server entry + client bundle, adapter `@astrojs/cloudflare` (Astro 7) |
| `bun run db:migrate` | ✅ sukses — driver `pg` ke Supabase Postgres (via `DATABASE_URL`) |
| `bun run db:seed` | ✅ dijalankan 28 Sep 2026 ke Supabase (4 staff + 3 penumpang + 4 driver + 3 voucher + 5 order) |
| `bun run test:e2e` (Playwright) | ⏸ test belum ditulis (butuh DB + server jalan) |

## Catatan: CORS untuk klien web

Aplikasi customer versi **web** (Flutter Web) tidak bisa memakai `/api/v1/*` tanpa header
CORS. Kebijakannya ada di `src/lib/http/cors.ts` dan dipasang di `src/middleware.ts`:
allowlist lewat `CORS_ALLOWED_ORIGINS` (bukan `*`), `localhost`/`127.0.0.1` port apa pun
otomatis diizinkan, preflight `OPTIONS` dijawab `204` di middleware (router Astro tidak punya
handler `OPTIONS`), dan origin asing tetap ditolak `403` sehingga proteksi CSRF tidak bocor.
Kanal WebSocket diperiksa terpisah di `src/realtime/channel-route.ts` karena browser tidak
menerapkan CORS pada WebSocket. Dokumentasi: `docs/cors_web_clients.md`.

## Temuan penting saat pengembangan

1. **File `.astro` hanya bisa handle `GET`** — `export const POST` di-skip oleh router Astro. Semua form mutasi dashboard diarahkan ke `src/pages/api/dashboard/*` (endpoint `.ts`) lalu `Response.redirect(..., 303)` dengan query `?ok=<kode>` / `?error=<KODE>` untuk flash message.
2. **Astro/Vite tidak mengisi `process.env` dari `.env`** — `src/env.ts` memanggil `process.loadEnvFile('.env')` sekali (Node ≥20.12); `drizzle.config.ts` juga load manual.
3. **`declare namespace App` harus di file `.d.ts` yang di-include tsconfig** — dipindah ke `src/types/locals.d.ts` + `include` eksplisit menyelesaikan error `Property 'staff' does not exist on type 'Locals'`.
4. **Driver DB pindah dari `@neondatabase/serverless` (neon-http) ke `pg` (node-postgres)** — neon-http hanya bisa ke endpoint remote Neon (gagal ke localhost), sedangkan `pg` jalan untuk Postgres lokal maupun Neon via TCP. Konsekuensinya `db.batch()` (khusus neon-http) diganti `db.transaction()` biasa di `order.service.ts`.
5. **shadcn-vue CLI versi baru**: style `new-york`, ikon `@lucide/vue` (bukan `lucide-vue-next`); `components.json` ditulis manual setelah `init`.
6. **Zod v3.25** — `error.flatten()` deprecated, mapping issue dilakukan manual.
7. **Bun meng-install dua copy fisik Vite** (top-level 6.x + `astro/node_modules/vite`) → identitas type TS beda walau versi sama. Diatasi: `overrides.vite` di package.json + cast `any` pada plugin Tailwind di `astro.config.mjs`.
8. **`db.batch()` adalah fitur driver neon-http untuk PG** (terverifikasi via Context7) — setelah pindah ke `pg`, gunakan `db.transaction()`.
9. **Hyperdrive meng-cache SELECT selama 60 detik (bawaan, +15 detik SWR)** — membuat read-after-write basi: `POST /orders/{id}/accept` sukses di database tapi responsnya masih membawa status lama. Dimatikan dengan `wrangler hyperdrive update <id> --caching-disabled`; wajib untuk aplikasi yang penuh baca-langsa-tulis seperti auth dan mesin status order.
10. **`security.checkOrigin` Astro menolak semua POST tanpa header `content-type`** — aksi driver dari aplikasi native (`accept`, `arriving`, `arrive`, `start`, `complete`) dikirim tanpa body sehingga kena `403`. Fitur dimatikan di `astro.config.mjs` dan aturan setara (Origin wajib same-origin **bila dikirim**) dipindah ke `src/middleware.ts`, sehingga klien native tanpa `Origin` lolos sementara CSRF browser tetap terblokir.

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

## Backend aplikasi driver (28 Sep 2026)

Mendukung spec `docs/flutter_driver_app_prompt.md` — semua endpoint sudah live dan teruji
E2E terhadap `https://connect-admin.faisaldwiki69.workers.dev`.

| Endpoint | Fungsi |
| --- | --- |
| `POST /api/v1/driver/auth/login` | Masuk telepon + password, token audience `connect-driver` (rate limit 10/menit/IP, kunci 5× gagal, `pending` boleh masuk, `suspended` → `403 DRIVER_SUSPENDED`) |
| `POST /api/v1/driver/auth/logout` | Cabut refresh token milik pemanggil → `204` |
| `GET /api/v1/driver/me` | Profil + dokumen + status verifikasi + ringkasan order |
| `GET /api/v1/driver/orders/available` | Order masuk radius (default 5 km), urut jarak, hanya `ojek`/`motor`, customer `{id,name}`, tambahan `distance_to_pickup_meters` |
| `GET /api/v1/driver/orders` | Order aktif + riwayat milik driver (kursor + filter `status`) |
| `GET /api/v1/driver/orders/{id}` | Detail order milik driver (404 untuk order lain) |
| `POST /api/v1/orders/{id}/arriving` | Transisi `driver_assigned → driver_arriving` (memperbaiki `arrive` yang selalu `409`) |

Perubahan pendukung:

- Migration `drizzle/0001_drivers_password_hash.sql`: kolom `drivers.password_hash`; `db:seed` kini
  menyetel password 4 driver (`<nomor telepon>` / `Connect#2026`).
- `refreshCustomerSession` → `refreshSession` (customer + driver, rotasi token) dan
  `logoutCustomer` → `logoutSession` (dengan verifikasi kepemilikan token).
- `normalizeIndonesianPhone()` menyeragamkan `+62`/`62`/`0` untuk lookup driver.
- CSRF pindah ke middleware (temuan nomor 10 di atas); cache Hyperdrive dimatikan (nomor 9).
- `scripts/issue-driver-token.ts` dihapus (sudah ada login resmi).
- Test baru `tests/unit/driver-auth.test.ts` → total **63/63 hijau**; `astro check` 0 error
  (157 file); `eslint` bersih.

## Rute & tracking realtime (29 Sep 2026)

Mendukung flow driver ↔ penumpang dengan garis rute & ikon motor yang sama di kedua peta.
Dokumentasi lengkap + cara pengecekan: `docs/route_tracking_flow.md`.

| Bagian | Realisasi |
| --- | --- |
| Model rute | Dua leg: `pickup` (titik awal driver → titik jemput, dibekukan saat ACC) dan `trip` (titik jemput → tujuan). Leg dipilih otomatis dari status order (`routeLegForStatus`) |
| Penyimpanan | Migration `drizzle/0002_orders_route_snapshots.sql`: kolom JSONB `orders.pickup_route`, `orders.drop_route` (rute dihitung sekali, dipakai ulang) |
| Penyedia rute | `src/lib/routing.ts` — OSRM `routing.openstreetmap.de/routed-car` `overview=full&geometries=geojson`, timeout 8 dtk, fallback garis lurus + log `route_provider_failed`, batas 30 hitung ulang/menit/order+leg |
| Progres | `routeProgress()`: posisi driver ditempelkan ke garis (`snapped`), jarak tempuh/sisa, rasio, arah hadap ikon, ETA — dihitung server agar kedua aplikasi identik |
| `GET /api/v1/orders/{id}/route` | Rute + progres untuk penumpang/driver; `?leg=pickup\|trip`, `?include_route=false`; driver boleh pratinjau `leg=trip` sebelum ACC |
| `POST /api/v1/orders/{id}/pickup-complete` | Tombol **"sudah sampai"**: `driver_arriving → driver_arrived → trip_started` sekali tekan (idempoten); rute tujuan disiapkan di sini |
| `GET /api/v1/orders/{id}/track` | Ditambah `route` + `progress` (leg otomatis); polling penumpang tetap 5 dtk dan kini 1 query join (tanpa timeline/notes) |

Perubahan pendukung:

- `requirePrincipal()` (`src/lib/auth/jwt.ts`): satu endpoint melayani token penumpang dan driver.
- `driverAcceptOrder()` membekukan rute penjemputan dari posisi driver saat ACC (best-effort, timeout 4 dtk,
  tidak pernah menggagalkan ACC).
- **Perbaikan bug penomoran order:** `nextOrderCode()` sekarang melompati kode yang sudah ada
  (`GREATEST(last_number + 1, MAX(nomor terpakai) + 1)`) dan `db:seed` menyetel `order_sequences`;
  sebelumnya order ke-4 yang dibuat lewat API bertabrakan dengan kode seed → `500 INTERNAL_ERROR`.
- Test baru `tests/unit/routing.test.ts` → total **76/76 hijau**; `astro check` 0 error (164 file); `eslint` bersih.
- Skrip verifikasi `scripts/check-route-flow.sh` (11 bagian, semua lolos): pratinjau rute sebelum ACC,
  rute penjemputan terkunci (`cached=true`, progres 0 → 916 m), peta penumpang menerima rute yang sama,
  tombol "sudah sampai" + urutan event utuh, rute pengantaran bersama (`ratio=0,51`, sisa 3.668 dari 7.458 m),
  batas akses `401`/`404`, lalu order ditutup `completed`.

## Kanal realtime WebSocket (29 Sep 2026)

Pembaruan order kini didorong seketika, bukan hanya lewat polling 5 detik. Polling
`GET /api/v1/orders/{id}/track` **tetap ada** dan tetap menjadi fallback resmi.
Dokumentasi lengkap + cara mengecek: `docs/realtime_channel.md`.

| Bagian | Realisasi |
| --- | --- |
| Durable Object | `OrderChannel` — satu per order (`idFromName(orderId)`), WebSocket Hibernation, siaran lewat RPC `broadcast()` |
| Entry Worker kustom | `src/worker.ts` (dirujuk `main` di `wrangler.jsonc`): melayani kanal, sisanya diteruskan ke `@astrojs/cloudflare/handler`. Respons upgrade 101 tidak boleh lewat pipeline Astro |
| Tiket kanal | `POST /api/v1/orders/{id}/channel-ticket` → tiket HMAC 60 detik (satu order, satu peran). Token utama tidak pernah masuk URL |
| Endpoint kanal | `GET /api/v1/orders/{id}/channel` (Upgrade WebSocket, `?ticket=` atau header `x-channel-ticket`) |
| Event | `ready`, `order.status`, `driver.location` (posisi + `route` tanpa geometri + `progress`), `pong`, `error` — protokol v1 di `src/types/realtime.ts` |
| Titik siaran | `transitionOrder()` (semua perubahan status), `driverAcceptOrder()`, `assignDriverToOrder()`, dan `POST /driver/location` (per order aktif driver) |
| Batas akses | Kanal hanya untuk pihak yang sudah terikat order: penumpang pemiliknya, atau driver yang **sudah** ditugaskan (`404` selain itu); kepemilikan selalu dicek ulang dari database |
| Pemantauan ops | `GET /api/v1/admin/orders/{id}/channel-stats` (staff) → jumlah socket + peran yang menyimak |
| Fallback | `track` menyertakan blok `channel` (path, versi protokol, heartbeat); klien wajib memanggil `track` sekali setiap tersambung ulang karena kanal tidak menyimpan riwayat event |

Perubahan pendukung:

- `updateDriverLocation()` mengembalikan id order aktif driver, jadi endpoint lokasi tahu
  ke kanal mana event harus disiarkan (satu query, tanpa roundtrip tambahan).
- `buildDriverLocationEvent()` (route.service) menyusun payload event dari rute tersimpan +
  posisi baru, memakai `routeProgress()` yang sama dengan `track` → angka di kedua jalur identik.
- `publishOrderEvent()` selalu best-effort (gagal → `realtime_publish_failed`, request inti tetap sukses)
  dan binding DO diambil dinamis supaya `db:seed`/skrip Node tidak terpengaruh.
- `wrangler.jsonc`: `main: ./src/worker.ts`, binding `ORDER_CHANNEL`, migration
  `v1 new_sqlite_classes: ["OrderChannel"]` (DO SQLite, tersedia di plan Free).
  Jalankan `bun run types` setelah mengubah binding.
- Test baru `tests/unit/channel-ticket.test.ts` → total **83/83 hijau**; `astro check` 0 error (173 file); `eslint` bersih.
- Skrip verifikasi `scripts/check-realtime-channel.ts` (semua lolos): tiket ditolak untuk
  penumpang lain/driver belum ditugaskan/tanpa token, `426` untuk non-upgrade, sambung tanpa
  tiket & tiket palsu gagal, `ready` + `pong`, event `driver.location` (leg `pickup` lalu `trip`)
  dan `order.status` sampai `completed` diterima **kedua** kanal (penumpang + driver).
- Regresi dicek ulang: `scripts/check-route-flow.sh` tetap 11/11 lolos, `/login`, `/dashboard`,
  `/api/health`, dan aset `/_astro/*.js` masih `200` setelah entry Worker diganti.

## Pembatalan order oleh staf & filter dashboard (29 Sep 2026)

Aksi batalkan order dari dashboard sudah ada sejak P4 (tombol `CancelOrderDialog`, form
`POST /api/dashboard/orders/{id}` dengan `action=cancel`, API `POST /api/v1/admin/orders/{id}/cancel`,
semua lewat `transitionOrder` → `audit_logs` + `order_events` + siaran realtime). Yang kurang:
**order yang sedang berjalan (`trip_started`) sama sekali tidak bisa dibatalkan** — tombolnya
selalu tersembunyi karena transisi `trip_started → cancelled` tidak ada di daftar transisi.

| Bagian | Realisasi |
| --- | --- |
| Transisi | `TRANSITIONS.trip_started` kini `['completed', 'cancelled']`; pembatalan di tengah perjalanan sah dilakukan **staf** |
| Pemisahan kewenangan | `CANCELLABLE_STATUSES` (penumpang, tanpa `trip_started`) dipisah dari `STAFF_CANCELLABLE_STATUSES` (staf, termasuk `trip_started`) — tabel transisi tetap satu-satunya sumber kebenaran, yang berbeda hanya siapa yang boleh |
| Kontrak API | `OrderDTO` dapat medan baru `can_cancel_staff`; `can_cancel` **tidak berubah** supaya tombol batal di aplikasi penumpang tidak muncul untuk perjalanan yang sudah jalan (`canCancel` di `customer_app` memakai medan lama) |
| Dashboard | `[id].astro` memakai `order.can_cancel_staff`; `CancelOrderDialog` menerima `inProgress` dan menampilkan peringatan tegas saat pengantaran sudah berjalan |
| Efek samping | Pembatalan tetap menandai pembayaran yang masih `pending` menjadi `failed` (`failOrderPayment`) — ConnectPay baru didebit saat order `completed`, jadi tidak ada saldo yang tersedot atau perlu di-refund. Tidak ada biaya sebagian di v1 |

### Bug: filter dashboard menolak field kosong

Form filter di **semua** halaman daftar dashboard mengirim seluruh field, termasuk yang tidak
dipakai (`/dashboard/orders?status=searching_driver&service=&payment_method=&from=&to=`), dan
zod menolak string kosong (`z.enum(...).optional()` hanya menerima `undefined`, bukan `''`).
Akibatnya setiap kali "Terapkan filter" ditekan dengan sebagian filter kosong, halaman membalas
**"Filter yang dikirim tidak valid. Reset filter lalu coba lagi."**

- Helper `optionalQuery()` di `src/schemas/orders.ts`: string kosong/spasi dianggap tidak dikirim,
lalu dipakai di **semua** schema query daftar (`orders`, `vouchers`, `customers`, `drivers`,
`payments`, `audit`) — sebelumnya hanya field `status`/`service` yang terisi yang lolos, sisanya
menggagalkan validasi.
- Berlaku juga untuk `cursor` dan `limit` (link paginasi sebelumnya bukan penyebab, tapi ikut rawan).
- Nilai yang benar-benar salah tetap ditolak (`status=nope` → `VALIDATION_ERROR`).

### Bug: menu Promo selalu gagal memuat voucher (`fare` wajib)

`availableVouchersQuerySchema` menuntut `fare` (`z.coerce.number().int().min(0)`), sedangkan
menu Promo memanggil `GET /api/v1/vouchers/available` **tanpa** query karena pengguna belum
memilih rute (klien memakai `query: {'fare': ?fare}` sehingga key-nya hilang saat null).
Akibatnya halaman Promo selalu dibalas `400 VALIDATION_ERROR` dengan pesan
**"Data yang dikirim tidak lengkap atau tidak valid."** (`fields: { fare: ["Expected number,
received nan"] }`).

- `fare` kini **opsional** lewat `optionalQuery()`: tanpa `fare`, filter `min_fare` dilewati
  sehingga voucher berminimum transaksi tetap terlihat (mengirim `fare=0` bukan solusi —
  semua voucher berminimum akan tersembunyi).
- `AvailableVoucherDTO.discount` menjadi `number | null`: diskon baru dihitung setelah tarifnya
  diketahui. Klien menampilkan manfaat voucher apa adanya saat `null`.
- Saat `fare` dikirim (layar booking) perilakunya tidak berubah: filter `min_fare` + diskon dihitung.

### Audit parameter query (semua endpoint)

Setelah dua bug di atas — filter dashboard menolak field kosong dan menu Promo selalu `400` —
semua endpoint yang membaca query string diaudit: **11 berkas** memakai schema, dan tidak ada lagi
pembacaan `searchParams` ad-hoc yang bisa menyembunyikan parameter wajib (sisa pemakaian hanya
`?ticket=` kanal, `?ok=`/`?error=` flash, dan `?next=` login — semuanya memang opsional).

Dua temuan tambahan diperbaiki:

| Endpoint | Masalah | Perbaikan |
| --- | --- | --- |
| `GET /driver/orders/available` | `?lat=&lng=` dibaca `0,0` (Teluk Guinea), radius 5 km → **semua order tersaring keluar tanpa error sama sekali**; `?radius_meters=` / `?limit=` kosong jadi `0` lalu `400` | `optionalQuery()` untuk `lat`/`lng`, `queryOrDefault()` untuk `radius_meters`/`limit` (default `5_000`/`20` tetap berlaku) |
| `GET /orders/{id}/route`, `/track` | `?leg=` / `?include_route=` kosong → `400`, padahal beberapa klien menuliskan key tanpa nilai | `leg` lewat `optionalQuery()`; `include_route` dinormalisasi **sebelum** schema supaya `''` tetap berarti bawaan `true` (membungkus `.optional()` di luar rantai transform akan mematikan transform-nya dan menyisakan `undefined`) |

Dua helper di `src/schemas/orders.ts` dibedakan dengan tegas: `optionalQuery()` (menambah
`.optional()`) dan `queryOrDefault()` (untuk schema ber-`.default()` — kalau dibungkus
`.optional()`, ZodOptional mem-`short-circuit` sehingga default-nya hilang).

### Jaring pengaman: test lintas schema

`tests/unit/query-filter.test.ts` kini memuat daftar **semua** schema query dan menuntut setiap
schema menerima `{}` (`"schema %s menerima query kosong"`). Menambah endpoint yang mewajibkan
parameter akan langsung menggagalkan test ini — inilah yang mencegah bug yang sama terulang untuk
ketiga kalinya. Selain itu dikunci: nilai kosong pada parameter ber-default kembali ke default
(stres: `lat`/`lng` menjadi `undefined`, bukan `0`), dan validasi nilai salah tetap jalan
(`limit=0` → `VALIDATION_ERROR`, `lat=999` → `VALIDATION_ERROR`).

### Belum dikerjakan (temuan audit, di luar cakupan)

**Handler form dashboard memakai `.parse()` yang melempar `ZodError`, bukan `AppError`** — 9 dari 10
handler (`api/dashboard/{orders/[id],drivers/[id],customers/[id],vouchers,payments/[id],fares}.ts`)
menangkap hanya `isAppError`, sehingga data form yang tidak valid (mis. catatan 2 karakter) berakhir
**`500`** alih-alih flash `VALIDATION_ERROR`. UI sekarang menutupinya dengan validasi HTML
(`required`/`minlength`), tapi permintaan yang dibuat manual akan menabraknya. Perbaikannya
mekanis (ganti ke `parseWithSchema`, seperti yang sudah dipakai `api/v1/*` dan
`dashboard/vouchers/[id].ts`) tapi menyentuh 9 berkas → sengaja tidak dicampur ke perubahan ini.

### Verifikasi

- Test baru `tests/unit/query-filter.test.ts` (27 test), `tests/unit/order-dto.test.ts` (3), dan
  `tests/unit/order-transitions.test.ts` diperbarui → total **125/125 hijau**.
- Bukti live (versi `6ed4aaa7-bafe-4e0a-8c38-1aced61383b8`): `?lat=&lng=&radius_meters=&limit=` →
  `200`; `?status=&cursor=&limit=` → `200`; `route?leg=&include_route=` → `200`;
  `track?include_route=` → `200`; sementara `?limit=0` dan `?lat=999` tetap `VALIDATION_ERROR`.
  Regresi dijaga: voucher tanpa `fare` `200` (`discount: null`), filter dashboard `200`, tanpa token `401`.
  Catatan: kolam order `ojek`/`motor` sedang kosong, jadi perbedaan "radius dilewati" vs "radius 0,0"
  tidak bisa diperlihatkan lewat hitungan live — perilaku itu dikunci unit test.
  `tests/unit/order-transitions.test.ts` diperbarui (18 test) → total **109/109 hijau**.
- `astro check` 0 error / 0 warning / 0 hint (179 file); `eslint` bersih; `bun run test` 15 file hijau;
  `astro build` sukses.
- Deploy: `19a4774b-521c-4db5-8c55-971bd2c8ab7f` (pembatalan + filter), lalu
  `7dc6aed0-37d2-48ac-88a3-15c15e553f5d` (kontrak voucher).
- Uji live kontrak voucher: tanpa `fare` → `200` + `discount: null` (voucher `min_fare` 25.000
  ikut tampil); `?fare=25000` → `200` + `discount: 3750`; tanpa token → `401`.
  Catatan: tepat setelah deploy, satu permintaan pertama masih dilayani versi lama (`400`) —
  ulangi beberapa detik kemudian sebelum menyimpulkan gagal.
- Skrip verifikasi baru `scripts/check-staff-cancel.sh` — **semua lolos** live terhadap
  `https://connect-admin.faisaldwiki69.workers.dev`:
  1. order percobaan didorong driver sampai `trip_started` (ACC → tombol "sudah sampai");
  2. DTO penumpang: `can_cancel=false`, `can_cancel_staff=true`, `allowed_next_statuses=[completed,cancelled]`;
  3. pembatalan oleh penumpang ditolak `409 ORDER_INVALID_STATUS` (regresi penting — perjalanan berjalan
     tidak boleh dihentikan sepihak dari aplikasi);
  4. `GET /dashboard/orders?status=searching_driver&service=&payment_method=&from=&to=` → `200`
     dan tanpa teks "Filter yang dikirim tidak valid" (bug filter);
  5. staf membatalkan lewat `POST /api/v1/admin/orders/{id}/cancel` → `cancelled`, alasan & pelaku tersimpan;
  6. jejak lengkap: `order_events` terakhir `trip_started → cancelled` dengan alasan,
     `audit_logs` `order.cancel` memuat `after.status=cancelled`, dan pembayaran `pending` menjadi `failed`
     (tidak ada saldo ConnectPay yang terdebit);
  7. membatalkan order `completed` tetap ditolak `409`.
- Data seed tidak disentuh: `ORD-2026-0002` (satu-satunya order `trip_started`) dibiarkan berjalan —
  kini `can_cancel_staff=true` sehingga tombolnya muncul di dashboard kapan pun dibutuhkan.

## Simulasi perjalanan & saldo driver (29 Sep 2026)

### Kenapa

Satu perjalanan penuh (order → ACC → jemput → antar → uang) belum bisa diperagakan tanpa
memasang aplikasi penumpang **dan** driver. Halaman `/simulasi` menjalankannya dari dashboard.
Yang penting: halaman ini **tidak menyalin logika**. Setiap langkah memakai fungsi produksi yang
sama (`placeOrderForCustomer`, `assignDriverToOrder`, `transitionOrder`,
`completePickupAndStartTrip`, `completeOrderByDriver`, `cancelOrderByStaff`), jadi yang diuji di
halaman ini memang perilaku asli — bukan jalur kedua yang bisa menyimpang.

Saldo driver **belum ada sama sekali** di skema (tabel `wallets` hanya milik penumpang, `drivers`
tidak punya saldo), padahal langkah 6–7 flow menuntutnya. Itu sebabnya pekerjaan ini menambah tabel
baru, bukan hanya halaman.

### Keputusan yang diambil (dikonfirmasi ke pemilik produk)

| Pertanyaan | Keputusan |
| --- | --- |
| Siapa yang menggerakkan driver? | **Browser**, waktu jadi acuan — bukan cron/DO. Klien menghitung posisi tiap detik lalu melaporkannya seperti aplikasi driver asli |
| Bentuk saldo driver | **Tabel baru** `driver_wallets` + `driver_ledger` (kembar dengan `wallets`/`wallet_ledger`) |
| Order tunai dengan saldo kurang | **Ditolak**, driver harus top up dulu (`DRIVER_BALANCE_INSUFFICIENT`) |
| Migration | Boleh dijalankan (additive: dua tabel baru) |

### Skema & aturan uang

`drizzle/0003_driver_wallets.sql` (sudah dimigrasi ke DB): `driver_wallets`
(satu baris per driver, `balance`) dan `driver_ledger` (append-only) dengan indeks unik
**`(ref_order_id, reason)`**. Indeks itulah kunci idempotensi penyelesaian: satu order hanya bisa
menghasilkan satu `trip_earning` dan satu `platform_fee`, jadi retry/tombol dobel/race tidak pernah
memotong saldo dua kali. `applyDriverMutation()` (`src/server/driver-wallet.service.ts`) mengklaim
baris ledger lebih dulu (`INSERT … ON CONFLICT DO NOTHING`), baru mengubah saldo dengan syarat
saldo tidak boleh minus — semuanya dalam satu transaksi.

Aturan pembagian uang ada di **satu fungsi murni** `driverSettlementPlan()` (diuji tanpa DB):

| Metode bayar | Penumpang | Driver |
| --- | --- | --- |
| `connectpay` | saldo didebit saat order **selesai** (bukan saat dibuat) | dikredit `total − biaya layanan` (`trip_earning`) |
| `cash` | bayar langsung ke driver | **ditagih** biaya layanan (`platform_fee`); saldo kurang → ditolak |

Biaya layanan tidak tersimpan di baris order (kolom `orders` hanya `fare`/`discount`/`total`), jadi
diambil dari konfigurasi tarif yang berlaku **pada saat order dibuat**
(`platformFeeForOrder()` → `getActiveFareConfig(serviceType, createdAt)`) — persis angka yang dipakai
saat menghitung tarif order itu, bahkan setelah tarif diubah staf.

Khusus order tunai, tagihan dikerjakan **sebelum** transisi ke `completed`
(`completeOrderByDriver`), sehingga saldo kurang berhenti saat order masih `trip_started` — bukan
setelah order selesai dengan uang menggantung.

### Endpoint baru

| Method | Path | Izin |
| --- | --- | --- |
| GET | `/api/v1/admin/simulation/options` | `simulation:run` |
| GET | `/api/v1/admin/simulation/requests` | `simulation:run` |
| POST | `/api/v1/admin/simulation/requests/{id}/attach` | `simulation:run` |
| POST | `/api/v1/admin/simulation/orders` | `simulation:run` |
| GET | `/api/v1/admin/simulation/orders/{id}` | `simulation:run` |
| POST | `/api/v1/admin/simulation/orders/{id}/actions` | `simulation:run` |
| POST | `/api/v1/admin/simulation/topup` | `simulation:run` |
| POST | `/api/v1/admin/orders/{id}/channel-ticket` | `order:read` |

### Langkah 1 mengambil permintaan **nyata dari aplikasi penumpang**

Awalnya langkah 1 membuat order atas nama penumpang lewat form staf. Itu keliru: yang
seharusnya diperagakan adalah permintaan yang dikirim penumpang dari ponselnya, sehingga
penumpang di aplikasinya ikut melihat driver datang, bergerak, dan perjalanan selesai.
Sekarang:

- `GET /admin/simulation/requests` mengembalikan permintaan yang **belum punya driver**
  (`pending`/`searching_driver`) beserta pelanggan, rute, tarif, dan umur permintaan; halaman
  menyegarkannya tiap 5 detik sehingga permintaan baru muncul sendiri;
- staf menekan **Gunakan** → `POST /admin/simulation/requests/{id}/attach`;
- penjagaan ada di server, bukan UI: permintaan yang sudah punya driver atau sudah selesai
  ditolak (`ORDER_ALREADY_ASSIGNED` / `ORDER_INVALID_STATUS`), jadi dua staf yang membuka
  halaman bersamaan tidak bisa menjalankan order yang sama;
- pengambilan tercatat sebagai `order.simulate_attach` di audit log.

Form manual **tetap ada** di dalam `<details>` sebagai cadangan kalau aplikasi penumpang tidak
sedang tersedia;`POST /admin/simulation/orders` kini hanya jalur cadangan itu (auditnya tetap
`order.simulate_create`).

Aksi langkah 2–6 digabung di satu endpoint dengan `discriminatedUnion` (`assign_driver`, `move`,
`pickup`, `complete`, `cancel`): pagar sesi/izin/error-nya sama, yang berbeda tetap dipisah di
service. `simulation:run` sengaja dibuat **terpisah dari `order:*`** karena halaman ini menjalankan
perjalanan lengkap atas nama penumpang & driver; hanya `admin` dan `ops` yang memilikinya, dan
`GET options` membalas `403` untuk role lain.

### Halaman `/simulasi`

- **Tidak** didaftarkan di `src/lib/navigation.ts` (tidak muncul di sidebar), tetapi tetap halaman
  internal: `/simulasi` ditambahkan ke `STAFF_ONLY_PREFIXES` di `middleware.ts`, dan halamannya
  menuntut izin `simulation:run`.
- Peta Leaflet (`SimulationMap.vue`) dengan tile OpenStreetMap yang sama dengan aplikasi penumpang.
  Peta **tidak patah** karena: geometri rute digambar sekali per `computed_at` (bukan tiap detik),
  marker digeser (`setLatLng`) bukan dibuat ulang, peta menggeser sendiri hanya saat driver keluar
  dari kotak tengah, dan kanal WebSocket hanya **bonus** — ada polling 5 detik yang menjaga halaman
  tetap hidup kalau socket gagal (badge di UI menunjukkan mode yang sedang dipakai).
- Kanal realtime kini punya peran **`staff`** (`ChannelRole`), lengkap dengan endpoint tiket berbasis
  sesi cookie (`POST /api/v1/admin/orders/{id}/channel-ticket`, izin `order:read`); staf hanya bisa
  menyimak (protokol v1 tidak punya perintah tulis). Diuji **live dengan WebSocket sungguhan** di
  `scripts/check-realtime-channel.ts` (bagian 6): tiket tanpa sesi `401`, `role=staff` diterima
  server, dan staf menerima `driver.location` (leg `trip`) + `order.status: completed` yang sama
  dengan penumpang.

### Mesin pergerakan (`src/lib/simulation.ts`)

Fungsi murni tanpa DOM: `advanceAlongPath()` memajukan driver `SIMULATION_SPEED_MPS = 5` meter per
langkah 1 detik, **tidak pernah** melewati ujung polyline (timer yang telat tidak membuat marker
melompat), dan menandai tiba saat sisa jarak ≤ `SIMULATION_ARRIVAL_METERS = 20` m. Server tetap
pemegang state machine: langkah pertama `move` menaikkan `driver_assigned → driver_arriving`, dan
begitu sisa jarak penjemputan ≤ 20 m naik sendiri ke `driver_arrived` — semuanya lewat
`transitionOrder` sehingga `order_events` + siaran realtime utuh. Tahap/langkah UI diturunkan dari
status order (`simulationStageForStatus`), jadi tombol yang tampil tidak pernah bertentangan dengan
transisi yang sah.

### Verifikasi

- Unit test baru: `tests/unit/simulation-path.test.ts` (17), `tests/unit/driver-wallet.test.ts` (5),
  `tests/unit/simulation-schema.test.ts` (13) → total **160/160 hijau** (18 berkas).
- `astro check` 0 error / 0 warning / 0 hint (195 berkas); `eslint` bersih; `astro build` sukses
  (Leaflet ikut dibundel; CSS-nya dimuat dari halaman karena island `client:only` tidak menautkan
  CSS sendiri).
- Skrip baru `scripts/check-simulation-flow.sh` — **semua lolos** (dijalankan dua kali: terhadap
  `astro dev` lokal dan terhadap worker produksi). Langkah 1 diuji seperti di dunia nyata:
  penumpang login dari API mobile lalu memesan (`POST /api/v1/orders`), permintaan itu muncul di
  `GET /simulation/requests`, staf mengambilnya lewat `attach`, dan pengambilan ulang setelah driver
  ditugaskan ditolak `409 ORDER_ALREADY_ASSIGNED`. Skrip memilih penumpang yang **tidak** sedang
  punya order aktif (kandidat `ayu@`/`nadia@`/`dimas@`) supaya order yang sedang ditangani staf lain
  tidak tersentuh, dan punya `trap` pembersih: kalau assertion gagal di tengah, order percobaan
  dibatalkan otomatis agar tidak memblokir percobaan berikutnya. Yang diperiksa: izin
  (`401`/`403`/`200`), pilihan penumpang & driver, pembuatan permintaan, ACC + rute penjemputan berpangkal dari titik awal driver,
  pergerakan driver memajukan status otomatis, konfirmasi jemput, rute berpindah ke leg `trip`,
  tiket kanal staf, penolakan order tunai tanpa saldo, top up, lalu pembukuan uang:
  tunai → saldo driver dipotong biaya layanan; ConnectPay → saldo penumpang terpotong `total` dan
  driver menerima `total − biaya layanan`. Ditutup dengan audit `order.simulate_*` +
  `*.wallet_topup`, ledger driver cocok dengan saldo terkini, dan pengecekan bahwa `/simulasi`
  **tidak** muncul di sidebar.
- Hasil live terakhir (versi `c9073ddb-3eb2-41bc-89dd-9df9f0edaf2a`): **127 PASS / 0 FAIL**, exit `0`,
  dijalankan dua kali berturut-turut tanpa menyisakan order menggantung.
- Uji live dijalankan terhadap DB produksi, jadi order percobaan dibuat **dan diselesaikan** di DB
  nyata (dua order selesai + satu dibatalkan). Sisa satu order uji yang tertinggal setelah proses
  pengembangan dibatalkan lewat endpoint pembatalan staf; data seed (`ORD-2026-0002`, `ORD-2026-0005`)
  tidak disentuh.

### CSP memblokir tile peta & font Google (29 Sep 2026)

- Gejala di konsol browser pada `/simulasi`: `img-src 'self' data:` memblokir tile
  `https://tile.openstreetmap.org/...` (peta jadi kotak kosong **tanpa pesan apa pun** di UI) dan
  `style-src 'self' 'unsafe-inline'` memblokir stylesheet `fonts.googleapis.com/css2?family=Geist…`
  sehingga font jatuh ke fallback.
- Perbaikan ada di `security.csp` (`astro.config.mjs`): `img-src 'self' data:
  https://tile.openstreetmap.org`, `font-src 'self' https://fonts.gstatic.com`, dan
  `styleDirective.resources` ditambah `https://fonts.googleapis.com` (Google Fonts diimpor di
  `src/styles/globals.css`). **Tidak ada host skrip yang ditambahkan** — `script-src` tetap
  `'self'` + hash yang dihasilkan Astro.
- `SimulationMap.vue` berhenti diam: `tileerror` memunculkan banner "Gambar peta (OpenStreetMap)
  gagal dimuat — rute dan posisi tetap akurat" dengan tombol "Coba lagi" (`redraw()`), supaya
  kegagalan sejenis tidak lagi hanya terlihat di konsol.
- Ter-deploy versi `40804eeb-3fd0-407c-b9a1-423928d9a256`. Header live `/simulasi` (status `200`):
  `img-src 'self' data: https://tile.openstreetmap.org`,
  `font-src 'self' https://fonts.gstatic.com`, `style-src 'self' 'unsafe-inline'
  https://fonts.googleapis.com`.
- **Bukan dari halaman kita**: galat `script-src-elem` yang ikut muncul di laporan (sumbernya
  `sandbox eval code`, disertai `moz-extension://…/detector.js`) berasal dari ekstensi browser.
  Dibuktikan langsung: tiga `<script>` inline yang dikirim halaman `/simulasi` dihitung SHA-256-nya
  lalu dicocokkan dengan hash di header — **ketiganya cocok** dengan hash yang dideklarasikan, dan
  hash yang disarankan pesan galat (`sha256-ieoeWcz…`) tidak ada di halaman kita. Jadi tidak ada
  nonce/hash tambahan yang perlu ditambahkan ke CSP.

### Catatan lingkungan

- `bun run dev` butuh `CLOUDFLARE_HYPERDRIVE_LOCAL_CONNECTION_STRING_HYPERDRIVE` (diisi dari
  `DATABASE_URL`) karena binding Hyperdrive tidak punya koneksi lokal.
- Astro dev **tidak mengirim badan HTML** untuk halaman dashboard (Vue SSR mem-`warn` lalu stream
  berhenti) — worker produksi normal (mis. `/dashboard` 32 KB, `/dashboard/orders` 50 KB). Karena itu
  skrip verifikasi melewati pemeriksaan isi halaman saat `BASE_URL` menunjuk ke localhost.

### Akun dev (setelah seed)

- Staff: `admin@` / `ops@` / `finance@` / `support@` `connect.id` — password `Connect#2026`
- Driver app: `081298765401`…`081298765404` — password `Connect#2026`
- Voucher: `HEMAT20`, `AKHIRPEKAN`, `NATAL2025`

## Tanpa polling: kanal feed & snapshot (29 Sep 2026)

### Kenapa

Permintaan pemilik produk: **jangan ada polling di mana pun, pakai WebSocket**. Yang ditemukan
saat menyisir kode:

| Lokasi | Bentuk lama | Nasib |
| --- | --- | --- |
| `SimulationRunner.vue` (dashboard `/simulasi`) | `setInterval` 5 dtk → `GET /simulation/orders/{id}` + `GET /simulation/requests` | dibuang; digantikan kanal feed + kanal order |
| `SimulationRunner.vue` mesin gerak | `POST …/actions` `move` **tiap 1 detik** selama perjalanan | dibuang; marker digerakkan di browser, server hanya diberi tahu **saat tiba** |
| `customer_app/order_tracking_data.dart` | `Timer.periodic` → `GET /orders/{id}/track` selama socket putus | dibuang; snapshot diambil sekali setiap kanal tersambung |
| `GET /orders/{id}/track` (kontrak) | membawa `next_poll_seconds: 5` — mengundang polling | medan dihapus dari respons & model klien |
| `GET /driver/orders/available` | dirancang "dipoll aplikasi tiap 5 detik" | jadi **snapshot**; feed tawaran yang mendorong order baru |
| `mock_realtime_service.dart` | ticker 2 dtk | tetap (mock event, bukan permintaan jaringan) |

### Yang menggantikannya

**Kanal feed.** Kanal lama melekat pada satu order, jadi daftar tidak punya kanal. Sekarang kelas
DO yang sama melayani tiga jenis kanal (`src/realtime/channels.ts` — satu sumber kebenaran untuk
jalur, kunci, dan peran):

| Kanal | Kunci DO | Jalur | Peran | Event |
| --- | --- | --- | --- | --- |
| Order | id order | `/api/v1/orders/{id}/channel` | customer/driver/staff | `order.status`, `driver.location` |
| Permintaan masuk | `staff:requests` | `/api/v1/admin/simulation/requests/channel` | staff | `request.available` (kartu lengkap), `request.removed` |
| Tawaran driver | `driver:{id}:offers` | `/api/v1/driver/orders/channel` | driver | `order.available` (kartu + jarak), `order.removed` |

Kunci feed **diturunkan dari identitas di dalam tiket**, bukan dari URL: satu driver tidak bisa
menyimak tawaran driver lain walau menebak jalurnya. Tiketnya tetap 60 detik dan berlaku untuk
satu kanal (`mintChannelTicket()`), sama seperti kanal order — tidak ada kredensial berumur
panjang di URL WebSocket.

Siaran dipancarkan dari jalur yang memang mengubah keadaan
(`src/server/request-feed.service.ts`, best-effort, tidak pernah menggagalkan order):

- penumpang memesan → `request.available` + `order.available` ke tiap driver online dalam radius
  `DRIVER_OFFER_RADIUS_METERS` (5 km);
- driver/staf menugaskan driver → `request.removed` (`assigned`) + `order.removed`;
- order keluar dari `pending`/`searching_driver` tanpa driver (mis. dibatalkan) → `request.removed`
  (`cancelled`) + `order.removed`.

**Aturan snapshot.** Karena kanal tidak menyimpan riwayat, setiap sambungan (termasuk setelah
putus) diikuti **satu** panggilan snapshot — sekali per sambungan, bukan berkala. Itu sebabnya
`GET /simulation/requests`, `GET /orders/{id}/track`, dan `GET /driver/orders/available` tetap ada:
sekarang perannya "menyamakan diri setelah tersambung", bukan "dipanggil tiap N detik".

**Mesin gerak `/simulasi`.** Marker digerakkan `advanceAlongPath()` di browser; satu permintaan
`move` dikirim saat driver **tiba** — server tetap yang memajukan status
(`driver_assigned → driver_arriving → driver_arrived`), jadi `order_events` dan kanal penumpang
utuh, hanya tidak dicicil per detik. Log di UI menyebut hal ini supaya tidak dikira bug.

### Verifikasi

- Unit test baru `tests/unit/channel-routing.test.ts` (12): pengenalan jalur, peran per kanal,
  kunci feed diturunkan dari tiket, tiket kanal lain ditolak, `mintChannelTicket()` tersambung ke
  `resolveChannelRequest()`. Total **174/174 hijau** (19 berkas).
- `astro check` 0 error, `eslint` bersih, `astro build` sukses. `customer_app`: `flutter analyze`
  bersih, **41 test** lulus (kode freezed/json di-generate ulang via build_runner).
- Live (versi `76025590-ecbb-4686-a13f-862550050038`):
  - `scripts/check-realtime-channel.ts` — **semua lolos**, termasuk bagian baru: order baru dari
    `nadia@` muncul di feed staf (`request.available` dengan kartunya) **dan** di feed driver
    (`order.available`, jarak 0 m karena driver uji diposisikan di titik jemput), lalu
    pembatalannya menghapus keduanya (`request.removed` `cancelled` + `order.removed`);
  - `scripts/check-simulation-flow.sh` — **semua 13 bagian lolos** (jalur simulasi utuh, uang &
    ledger cocok, audit lengkap);
  - `scripts/check-route-flow.sh` — semua lolos (`next_poll_seconds` diganti pemeriksaan blok
    `channel`).
- Catatan: run pertama `check-realtime-channel.ts` tepat setelah deploy sempat gagal di kanal
  penumpang (socket lama tidak menerima event) — diulang 8 detik kemudian lolos, dan run berikutnya
  (hangat) bersih. Gejala ini cocok dengan jendela isolate dingin tepat setelah deploy, bukan
  regresi: skripnya sekarang mencetak diagnosa `snapshot()` kalau gagal.
- **Temuan lama yang diperbaiki sambil jalan:** `scripts/check-route-flow.sh` masih mengharapkan
  `allowed_next_statuses = [completed]` untuk `trip_started`, padahal pekerjaan cancel-staf
  sebelumnya memang menambahkan `cancelled` (dan itu memang benar). Asrensi itu kini
  `completed,cancelled`.
- Order uji yang tertinggal dari run yang gagal di tengah dibatalkan lewat endpoint pembatalan
  staf; data seed (`ORD-2026-0002`, `ORD-2026-0005`) tidak disentuh.
- Script verifikasi menyetel driver uji **online** (feed tawaran hanya menyasar driver online) —
  disebut di header skrip supaya tidak mengejutkan.

## Chat penumpang ↔ driver (29 Sep 2026)

### Kenapa

Aplikasi penumpang sudah menampilkan tombol **Chat** di layar pelacakan sejak awal, tetapi
selalu berakhir snackbar "Fitur ini belum tersedia di API" — dan itu benar: tidak ada tabel
pesan, rute, maupun event realtime untuk chat. Aplikasi driver (belum dibangun) juga
mendaftarkan chat ↔ customer sebagai fitur yang tertunda.

### Keputusan yang diambil

- **Satu ruang per order**, bukan percakapan per pasangan pengguna. Isinya selalu tentang satu
  perjalanan, jadi riwayatnya ikut terhapus bersama order (`ON DELETE CASCADE`) dan tidak ada
  daftar percakapan lintas order di v1.
- **Menulis lewat HTTP, kanal hanya membawa hasilnya.** Protokol kanal v1 tetap satu arah dari
  server (klien hanya `ping`), jadi tidak ada perintah tulis lewat socket — sama seperti
  perubahan status dan posisi.
- **Menulis hanya selama perjalanan berjalan, membaca selalu boleh.** `CHAT_WRITABLE_STATUSES`
  tidak memuat `completed`/`cancelled`; riwayat tetap terbuka setelah selesai karena kasus
  "barang tertinggal" biasanya diselesaikan di percakapan yang sama. Sebelum ada driver juga
  belum bisa menulis (`ORDER_DRIVER_NOT_ASSIGNED`) — belum ada lawan bicara.
- **Membaca = menandai terbaca.** `GET` menandai pesan lawan bicara yang ikut terambil sebagai
  dibaca lalu menyiarkan `chat.read`; tidak ada endpoint "tandai dibaca" terpisah yang bisa
  terlupa dipanggil klien, dan tidak ada penulisan berulang karena hanya baris `read_at IS NULL`
  yang di-`update`.
- **Satu jalur untuk kedua aplikasi** (`/api/v1/orders/{id}/messages`), persis seperti aksi order
  lain (`accept`, `arrive`, `pickup-complete`). Tidak ada `/driver/...` terpisah karena ini satu
  ruangan, bukan dua; yang membedakan hanya `sender_role` pada tiap pesan.
- **Batas kirim 500 karakter dan 30 pesan/menit** per pihak per order (`RATE_LIMITED` + `Retry-After`).
- **Celah setelah kanal putus ditambal dengan id, bukan seluruh riwayat:** `?after=<id pesan
  terakhir>` mengembalikan hanya pesan yang lebih baru. Kanal tetap tidak menyimpan riwayat, jadi
  aturan snapshot saat menyambung tetap berlaku.

### Skema & endpoint

- Tabel baru `order_messages` (`src/db/schema/chat.ts`): `order_id` (cascade), `sender_role`
  (`customer`/`driver`), `sender_id` polimorfik **tanpa FK** — presedennya `order_events.actor_id`,
  arahnya dijaga `sender_role` — `body`, `read_at`, `created_at`. Dua index: urutan baca
  `(order_id, created_at, id)` dan pencarian yang belum dibaca `(order_id, read_at)`.
  Migrasi: `drizzle/0004_order_messages.sql` (dihasilkan `bun run db:generate`).
- `GET`/`POST /api/v1/orders/{id}/messages` (`src/pages/api/v1/orders/[id]/messages.ts`) untuk
  penumpang **dan** driver; realm dibaca dari klaim `role` token.
- `src/server/chat.service.ts`: hak akses, aturan kapan boleh menulis, jendela pesan (bawaan 50),
  mode `cursor`/`after`, penandaan terbaca, dan siaran event.
- Event baru di kanal order: `chat.message` (payload pesan lengkap, termasuk `sender_name`) dan
  `chat.read` (satu per pengambilan daftar, `last_read_message_id`).
- `orderAllowsChannelViewer()` diekstrak dari `orderChannelAccess()` di `src/server/order.service.ts`
  supaya aturan kepemilikan order **satu sumber** — chat sudah memegang barisnya sendiri, jadi
  tidak perlu (dan tidak boleh) menyusun versi kedua dari aturan yang sama.
- `order_messages` ikut masuk daftar `TABLES_IN_DELETE_ORDER` di `src/db/seed.ts` supaya seed tetap
  bersih.

### Verifikasi

- Unit test baru `tests/unit/chat.test.ts` (9): validasi body (trim, kosong, batas 500), query
  kosong & id bukan uuid, status yang masih terbuka (dibandingkan langsung dengan `ORDER_STATUSES`
  supaya status baru tidak diam-diam menutup chat), dan pemetaan DTO. `query-filter.test.ts`
  bertambah 2 pemeriksaan → total **185/185 hijau** (20 berkas).
- `astro check` 0 error (209 berkas), `eslint` bersih, `tsc --noEmit` bersih untuk `scripts/` dan
  `tests/`.
- Skrip live `scripts/check-realtime-channel.ts` bertambah bagian **8 (chat)** dan dua pemeriksaan
  guard di bagian feed: dua arah lewat kanal WebSocket, penolakan pesan kosong/kepanjangan,
  penumpang lain `404`, tanpa token `401`, `chat.read` sampai ke pengirim, `?after=` hanya memuat
  pesan lebih baru, `CHAT_CLOSED` setelah selesai (sementara riwayat tetap terbaca), dan
  `ORDER_DRIVER_NOT_ASSIGNED` untuk order yang belum punya driver.
- Migrasi `0004_order_messages.sql` **sudah diterapkan** ke database (diverifikasi langsung:
  tabel `order_messages` ada dengan 7 kolom, 2 index + primary key, enum `chat_sender_role` =
  `customer, driver`, 0 baris).
- **Deploy produksi** versi `79c6246f-cb30-4525-a0bc-84ea0c837272` (bundle 2 629 KiB, startup 34 ms).
  Live `scripts/check-realtime-channel.ts` — **semua lolos pada run pertama**, termasuk bagian 8:
  penumpang mengirim (`201`, `sender_name` "Ayu Lestari") → driver menerima `chat.message`
  seketika → pesan kosong & >500 karakter `400` → penumpang lain `404` → tanpa token `401` →
  driver membalas dan penumpang menerimanya → driver membuka riwayat (2 pesan, urut lama → baru,
  pesan penumpang langsung bertanda dibaca) → penumpang menerima `chat.read` → `?after=` hanya
  memuat pesan lebih baru → setelah `completed`, riwayat masih terbaca (`200`, 2 pesan) sementara
  kirim ditolak `409 CHAT_CLOSED`. Guard di bagian 7 juga lolos: `409 ORDER_DRIVER_NOT_ASSIGNED`
  untuk order yang belum punya driver dan `409 CHAT_CLOSED` untuk order yang dibatalkan.
- Chat tidak menambah koneksi baru: seluruh pemeriksaan itu memakai kanal order yang sama dengan
  pelacakan (`chat.message` dari driver tiba di socket penumpang yang sudah terbuka).

### Dokumen

- `docs/chat_api.md` (**baru**) — kontrak lengkap untuk kedua aplikasi: endpoint, parameter,
  bentuk respons, aturan realtime, kapan percakapan terbuka, kode error, alur klien yang benar,
  dan bagian khusus **aplikasi driver** (langkah pemasangan, dari mana nama lawan bicara diambil,
  apa yang belum ada).
- `docs/realtime_channel.md` — `chat.message`/`chat.read` masuk daftar event, tabel §2.4, aturan
  snapshot klien, ringkasan verifikasi, dan batasan v1 (yang dulu berbunyi "belum ada chat").
- `docs/flutter_driver_app_prompt.md` — chat naik ke daftar MVP, tabel endpoint bertambah dua baris
  (12/13), dan tabel "kapan server dipanggil" bertambah dua baris tanpa timer pembaca.
- `docs/connect_admin_api_prompt.md` — endpoint chat di daftar endpoint inti + potongan tabel
  `order_messages`.

### Belum dikerjakan

- UI chat di aplikasi driver (belum ada aplikasi `driver_app/`).
- Lampiran/gambar, pesan suara, "sedang mengetik", push notification, serta kotak masuk staf.

---

## P9. Guard origin kanal WebSocket & sumber data posisi driver (`f7d44df9`)

Sesi ini menutup dua keluhan yang terlihat sebagai "WebSocket rusak" padahal bukan.

### a. `NS_ERROR_WEBSOCKET_CONNECTION_REFUSED` di `/simulasi` (fixed)

Halaman `/simulasi` mendapat **tiket `200`** tetapi socket-nya ditolak browser. Penyebabnya
pemeriksaan origin kanal: permintaan tiket datang dengan header `Origin` yang sah, sedangkan
pemeriksaan lama membandingkannya dengan daftar `CORS_ALLOWED_ORIGINS` (kosong secara bawaan) —
jadi origin **same-host** pun ikut ditolak.

- `isSameHostOrigin(requestUrl, origin)` ditambahkan di `src/lib/http/cors.ts` dan dipakai
  `src/realtime/channel-route.ts`: same-host selalu boleh, lintas host tetap harus terdaftar.
- Tiket palsu / origin asing **tetap ditolak** (`tests/unit/cors.test.ts` bertambah 3 pemeriksaan).
- Live: `scripts/check-realtime-channel.ts` bagian 3 diperluas dengan sambungan ber-origin sendiri.

### b. Ikon motor di peta penumpang tidak bergerak (fixed)

Bukan bug kanal: handshake, tiket, dan `ready` sehat. Yang hilang **sumber datanya**. Satu-satunya
pengirim `POST /api/v1/driver/location` adalah halaman `/simulasi`, dan laporan posisinya pernah
dihapus sehingga server tidak punya posisi baru untuk disiarkan sebagai `driver.location`.

- `src/lib/simulation.ts`: `SIMULATION_REPORT_MS = 5_000` + fungsi murni
  `simulationReportDue({nowMs, lastReportMs, arrived})` — tiba **selalu** dilaporkan (momen itu
  yang mengubah status), sisanya tiap 5 detik.
- `src/components/simulation/SimulationRunner.vue`: menggerakkan peta di browser tiap detik
  (`SIMULATION_TICK_MS`) tetapi **hanya mengirim** saat jatuh tempo; `refreshState()` hanya saat
  tiba. Jaringan jadi turun dari ~1 permintaan/detik ke ~1 per 5 detik, tetap lebih segar dari
  yang dibutuhkan peta penumpang.
- `tests/unit/simulation-path.test.ts` bertambah 3 pemeriksaan untuk `simulationReportDue` →
  total **191/191 hijau** (20 berkas).
- Sisi klien diperbaiki di `customer_app` (lihat `customer_app/PROGRESS.md` bagian C12).

### Verifikasi & deploy

- Gate: `bun run test` **191/191**, `bunx astro check` 0 error (209 berkas), `eslint` bersih,
  `bun run build` sukses.
- **Deploy produksi versi `f7d44df9-bf8b-4f3a-90e9-9f322da6da8e`** (bundle 2 642 KiB, startup 41 ms).
- Live `BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bun run scripts/check-realtime-channel.ts`
  — **semua pemeriksaan lolos** (9 bagian: tiket kanal, penolakan 401/404/426, ping/pong,
  `driver.location` dua arah dengan `progress` pada leg `pickup` & `trip`, kanal staf, feed
  permintaan/tawaran, chat, dan penutupan bersih).
- Klien aplikasi sendiri diuji live lewat `customer_app/test/live_realtime_test.dart`
  (`WebSocketRealtimeService` → `disconnected → connecting → connected` + `ChannelReadyEvent`).

## P10. Pesan otomatis driver saat order di-ACC (30 Sep 2026)

Penumpang yang baru saja mendapat driver tidak punya cara membedakan "driver sudah lihat dan
berangkat" dari "driver dapat ordernya tapi belum bergerak dari tempatnya". Karena itu begitu
order di-ACC, server mengirim satu pesan dari driver ke percakapan order — pesan pertama yang
mereka lihat, dan sekaligus titik awal percakapan kalau nanti perlu tanya titik jemput.

### Keputusan

- **Teksnya dari server, bukan dari aplikasi driver.** Aplikasi driver (`driver_app/`) belum
  ada; kalau sapaan ini dikirim klien, perilakunya bergantung pada aplikasi yang belum ditulis
  dan staf di `/simulasi` tidak mendapatkannya sama sekali. Ditempatkan di server, satu definisi
  berlaku untuk semua jalan masuk ke status `driver_assigned`.
- **Dipanggil dari dua tempat**, karena keduanya adalah "driver menerima order" di sistem ini:
  `assignDriverToOrder` (staf ACC di `/simulasi` & dashboard — inilah jalur yang dipakai
  sekarang) dan `driverAcceptOrder` (`POST /api/v1/orders/{id}/accept`, untuk aplikasi driver).
- **Hanya saat drivernya benar-benar berganti** (`order.driverId !== driver.id`). Menugaskan
  ulang order ke driver yang sama tidak mengirim sapaan kedua.
- **Tidak memakai `sendOrderMessage`.** Fungsi itu jalur permintaan pengguna (memeriksa
  kepemilikan order, memakan kuota rate limit per pengirim, menolak order tanpa driver). Pesan
  ini lahir dari sistem tepat setelah kepemilikan order ditetapkan, jadi pemeriksaan itu tidak
  relevan — dan yang lebih penting, kegagalannya **tidak boleh** menggagalkan ACC-nya.
- **Kegagalan hanya dicatat** (`logger.warn('driver_greeting_failed')`): order sudah tersimpan
  dan `order.status` sudah disiarkan, jadi yang hilang cuma satu kalimat.

### Isi

- `src/server/driver-greeting.service.ts` (baru): `DEFAULT_DRIVER_GREETING`
  (**"saya akan segera datang, terima kasih"**), `driverGreetingText(setting)` — setelan driver
  menang, kosong/berisi spasi berarti pakai bawaan — dan `sendDriverGreetingMessage()` yang
  menyimpan pesan `sender_role: driver` lalu menyiarkan `chat.message` ke kanal order.
- `src/server/order.service.ts`: pemanggilan setelah `publishRequestRemoved`/
  `publishOrderOfferRemoved` di kedua fungsi, jadi penumpang menerima `order.status`
  (`driver_assigned`) lebih dulu, sapaan menyusul.
- `tests/unit/driver-greeting.test.ts` (3 test): teks bawaan, setelan driver dipangkas tepinya,
  dan teks bawaan lolos kontrak pesan chat (1–500 karakter).
- Klien **tidak berubah**: sapaan ini pesan biasa di kanal yang sama (`chat.message`), jadi
  layar chat penumpang menampilkannya seperti pesan lain — dan kanal order sudah disimak
  sejak layar pelacakan dibuka.

### Setelan per driver (belum)

Teks khusus per driver **belum bisa diisi**: kolomnya belum ada di skema `drivers`, dan
menambahkannya berarti `ALTER TABLE` + migrasi yang harus dijalankan ke database dev sebelum
kode yang membaca kolom itu di-deploy (kalau tidak, semua query `drivers` — termasuk login
driver — gagal). Sampai itu diputuskan, `driverGreetingText(null)` selalu memakai teks bawaan.
Menambahkannya nanti hanya perlu: kolom `greeting_message` di `src/db/schema/drivers.ts`,
migrasi drizzle, lalu teruskan nilainya di `sendDriverGreetingMessage`.

### Verifikasi

- Gate: `bun run test` **194/194** (21 berkas), `bunx astro check` 0 error (211 berkas),
  `eslint` bersih, `bun run build` sukses.
- Sisi klien: `flutter analyze` bersih; `flutter test` **66 lulus** (lihat
  `customer_app/PROGRESS.md` C13).
- **Belum di-deploy** saat commit ini dibuat — worker masih versi `f7d44df9`.

## P11. Pembatalan penumpang ditutup atomik saat pengantaran berjalan (30 Sep 2026)

Aturan produknya sudah ada sejak awal: `trip_started` — langkah 5 "Konfirmasi menuju tujuan"
— tidak masuk `CANCELLABLE_STATUSES`, jadi `can_cancel` false dan `cancelOrderByCustomer`
membalas `409 ORDER_INVALID_STATUS`. Yang kurang **atomisitasnya**: pemeriksaan itu memakai
status hasil bacaan sebelumnya, sedangkan `transitionOrder` membaca ulang status sebelum
update — dan `trip_started → cancelled` sendiri **sah** (staf boleh menghentikan perjalanan
yang berjalan). Jadi pembatalan penumpang yang kalah balapan dengan konfirmasi penjemputan
masih bisa menulis `cancelled`.

- `TransitionOptions.allowFrom` (opsional) masuk ke `WHERE` update bersyarat di
  `transitionOrder`: status asal harus salah satu dari daftar itu. Kosong = perilaku lama,
  jadi seluruh transisi staf/driver tidak berubah.
- `cancelOrderByCustomer` mengirim `allowFrom: CANCELLABLE_STATUSES`, jadi batas aturan
  penumpang ikut sampai ke penulisan. Kalah balapan sekarang berarti
  `409 ORDER_STATUS_CHANGED` (order tetap berjalan), bukan order yang terbatalkan.
- Sisi klien ikut diperbaiki di `customer_app` (C14): `can_cancel` dari snapshot lama di
  layar yang hidup lama membuat tombol "Batalkan pesanan" tetap tampil selama pengantaran.

## P12. Chat penumpang dari halaman `/simulasi` (30 Sep 2026)

Sampai P11, percakapan order hanya bisa diuji dari sisi penumpang: pesan masuk dari driver
hanya datang kalau ada aplikasi driver, dan `driver_app/` masih kosong. Staf yang menjalankan
simulasi tidak punya cara menjawab pertanyaan penumpang — padahal justru percakapan itu yang
paling mungkin muncul di perjalanan sungguhan ("saya di depan gedung", "tolong tunggu 2 menit").

### Keputusan: bicara **sebagai driver**, bukan sebagai staf

Halaman simulasi sudah berperan sebagai driver di semua langkah lain (posisi, konfirmasi
penjemputan, penyelesaian perjalanan), jadi pesannya pun dikirim atas nama driver yang di-ACC.
Alternatifnya — menambah `staff` sebagai peran ketiga di `order_messages` — berarti mengubah
enum lewat migrasi **dan** membuka pertanyaan baru (privasi nomor telepon, siapa yang boleh
ikut percakapan). Untuk v1, jalur komunikasi staf tetap `order_notes`.

Akibatnya penumpang melihat pesan dari **nama drivernya** (mis. "Eko Saputra"), jadi layar
penumpang diuji apa adanya. Agar jejak operator tidak hilang, setiap kiriman menulis satu baris
`audit_logs` (`order.simulate_message`), dan pesannya sendiri tetap tercatat sebagai pesan driver
(`sender_id` = driver).

### Isi

- `src/server/simulation.service.ts`: `listSimulationMessages()` dan `sendSimulationMessage()`
  memanggil **service chat yang sama** dengan endpoint penumpang/driver
  (`listOrderMessages`/`sendOrderMessage`) dengan viewer `{ role: 'driver', id: order.driver_id }`
  — jadi semua aturan (butuh driver `409 ORDER_DRIVER_NOT_ASSIGNED`, tutup setelah selesai
  `CHAT_CLOSED`, tandai dibaca → `chat.read` sebagai `driver`, rate limit kirim) tidak punya
  versi kedua. Order tanpa driver ditolak lebih dulu dengan pesan yang sesuai konteks simulasi.
- `src/pages/api/v1/admin/simulation/orders/[id]/messages.ts` (baru): `GET` snapshot + `POST`
  kirim, keduanya lewat sesi staf dan izin `simulation:run` (halaman ini memang hanya untuk
  menjalankan simulasi).
- `src/server/audit.service.ts`: aksi audit baru `order.simulate_message`.
- `src/components/simulation/SimulationRunner.vue`: panel "Chat penumpang" — gelembung pesan
  (driver kanan, penumpang kiri), centang "sudah dibaca" dari event `chat.read`, kotak
  pesan + tombol Kirim (`Ctrl/Cmd+Enter`), dan status kotak: nonaktif sebelum driver di-ACC,
  tertutup setelah perjalanan selesai (riwayat tetap terbaca).

### Realtime & snapshot

Kanal order yang sudah dibuka halaman itu (`chat.message`/`chat.read`) yang membawa pesan baru;
snapshot `GET` diambil saat driver pertama kali ada **dan setiap kali kanal tersambung** —
pola yang sama dengan layar pelacakan penumpang, bukan timer berkala. Pesan yang dikirim dari
halaman ini dua kali sampai (respons `POST` + event milik pengirim), jadi klien membuang
duplikatnya lewat `message.id`.

### Verifikasi

- Gate: `bun run test` **194/194** (21 berkas), `bunx astro check` 0 error (212 berkas),
  `eslint` bersih, `bun run build` sukses.
- Belum ada test otomatis untuk panel ini (butuh DB + browser; `test:e2e` Playwright belum
  ditulis). Yang bisa diverifikasi cepat setelah deploy: jalankan simulasi sampai langkah 2,
  kirim pesan dari panel, lalu pastikan pesan itu muncul di layar chat penumpang dengan nama
  driver — dan balasannya muncul di panel tanpa menyegarkan halaman.
- **Sudah di-deploy** sebagai worker **`aab6bd17`** (2 653 KiB, startup 40 ms) — verifikasi
  live penuh untuk P10–P12 belum dijalankan saat catatan ini ditulis.

---

## P13. Gambar di chat: kompresi di klien, simpan di R2 (30 Sep 2026)

Fitur ini dimulai dari satu permintaan sederhana ("upload gambar di chat, kompres ke WebP
70%, simpan di R2, configable ke local"), tetapi keputusannya diambil setelah **diukur** —
bukan diperkirakan — karena pertanyaan pertama yang muncul justru soal ukuran aplikasi.

### Keputusan: kompresi di klien, verifikasi di server

`flutter_image_compress` diukur sungguhan dengan membangun APK release sebelum dan sesudah
ditambahkan:

| Keadaan | APK release (universal, 4 ABI) | Selisih |
| --- | --- | --- |
| Baseline | 58.907.630 B | — |
| `+ image_picker` | 58.961.936 B | **+53 KB** |
| `+ flutter_image_compress` | 58.962.169 B | **+14 KB** (isi asli: dex 13.646 B + NOTICES 56 B) |

Berkasnya tampak hanya tumbuh 233 B karena padding blok tanda tangan APK ikut menyusut; yang
jujur dilaporkan adalah pertumbuhan isinya (±14 KB). Sebabnya di Android plugin ini memakai
encoder WebP sistem (`Bitmap.compress`), dan `commons-io` + `androidx.heifwriter` dibuang R8 —
hanya `ExifInterface` dan jalur kompresinya yang tersisa. (Di iOS biayanya berbeda: plugin
mengompilasi `SDWebImage` + `SDWebImageWebPCoder`, tetapi angka itu **tidak** bisa diukur di
mesin ini — Xcode/CocoaPods tidak terpasang — jadi tidak dilaporkan sebagai hasil ukur.)

Karena biaya di Android praktis nol, kompresi tetap di klien. Sisi server justru **tidak
mungkin** menanggungnya: plan Free Cloudflare dibatasi **10 ms CPU per request** (encoding foto
12 MP butuh ratusan ms), dan batas memori Worker 128 MB nyaris tersentuh oleh bitmap RGBA 12 MP
saja. Server tetap memegang kendali lewat verifikasi: format & dimensi dibaca dari **kepala
berkas**, bukan dari `Content-Type` klien.

### Isi

- **Endpoint**
  - `POST /api/v1/orders/{id}/messages/image` — `multipart/form-data`, field `image`.
  - `GET /api/v1/orders/{id}/messages/{message_id}/image` — menyajikan isi berkas.
  - `POST /api/v1/admin/simulation/orders/{id}/messages/image` — panel `/simulasi`.
- **`src/lib/image.ts`** — pengenalan format & dimensi dari byte, murni dan bisa diuji:
  WebP (`VP8 `/`VP8L`/`VP8X`), JPEG (dengan lompatan segmen), PNG. Ketiga bentuk WebP dikenali
  karena encoder Android bisa menulis salah satunya tergantung sumbernya.
- **`src/server/chat-image.service.ts`** — validasi + simpan ke R2 + penyusunan URL. Kunci objek
  `chat/{order_id}/{uuid}.{ext}`; **berkas diunggah lebih dulu, baris `order_messages`
  menyusul** (`discardChatImage` membersihkan objek bila insert-nya gagal).
- **`src/lib/http/upload.ts`** — pembacaan satu berkas multipart dengan ukuran diperiksa dua kali
  (`content-length` sebelum `formData()` supaya body raksasa tidak pernah ditampung di memori,
  lalu ukuran berkas sebenarnya setelah parsing).
- **`src/server/chat-viewer.ts`** — pemetaan bearer token → sudut pandang percakapan, dipakai
  bersama endpoint chat dan endpoint gambar (sebelumnya duplikat di dalam rute).
- **Aturan yang tidak diduplikasi**: syarat boleh-mengirim (ada driver, perjalanan belum
  selesai) dan kuota kirim diekstrak ke `assertChatWritable()` — jalur teks dan gambar
  memakainya bersama, jadi tidak ada versi kedua yang bisa menyimpang.
- **Rate limit gambar = rate limit pesan** (30/60 detik): satu gambar tetap satu pesan dari
  sudut pandang pengguna.
- **Migrasi `drizzle/0005_order_messages_image_columns.sql`** — lima kolom nullable di `order_messages`
  (`image_key`, `image_mime`, `image_width`, `image_height`, `image_bytes`). **Belum dijalankan**
  di database — menunggu izin, karena kode baru menuntut kolomnya sudah ada.

### Penyimpanan & penyajian

Bucket R2 baru `connect-images` dengan akses publik di
`https://pub-b53b6aab88414ab69d7892789173c6f5.r2.dev`; `CHAT_IMAGE_PUBLIC_BASE_URL` di
`wrangler.jsonc` menunjuk ke sana, sehingga di produksi penumpang/driver dilayani CDN dan Worker
tidak ikut bekerja saat gambar dibuka.

Kalau variabel itu **kosong**, `image.url` yang dikirim ke klien berupa jalur relatif
`/api/v1/orders/…/image` (endpoint Worker). Itu keadaan dev — `wrangler dev` menyimpan objek R2
secara lokal, jadi alamat publik bucket produksi tidak akan menemukannya. Rencana "simpan di
local" yang diminta tidak bisa berarti folder disk: **Worker tidak punya filesystem**, dan
`node:fs` tidak tersedia di workerd. Yang berlaku sekarang: saat dev, binding R2 otomatis lokal
(`.wrangler/state`) — dan endpoint Worker di atas yang menyajikannya ke aplikasi.

Endpoint gambar menerima **dua** jalur identitas: bearer token (penumpang/driver) dan sesi
cookie staf dengan izin `order:read` (halaman `/simulasi`). Tanpa jalur kedua, panel simulasi
menampilkan gambar rusak **hanya saat dev** — jenis cacat yang paling mudah lolos ke produksi.

### Verifikasi

- `bun run test` **217/217** (23 berkas) — termasuk `image.test.ts` (9: dimensi WebP lossy/
  lossless/extended, PNG, JPEG dengan segmen sebelum SOF, byte bukan gambar, WebP terpotong,
  RIFF non-WebP, dan tidak tertukarnya PNG vs WebP) dan `chat-image.test.ts` (10: penolakan
  byte bukan gambar, dimensi di luar batas, gambar sah tapi tanpa binding R2 →
  `IMAGE_STORAGE_UNAVAILABLE`, dua cabang URL, serta DTO gambar).
- `bunx astro check` 0 error (222 berkas), `eslint` bersih, `bun run build` sukses.
- `vitest.config.ts` menulis env ujinya sebagai `Record<string, string>`: `wrangler types`
  menurunkan tipe **literal** untuk variabel di `wrangler.jsonc` (mis. `CORS_ALLOWED_ORIGINS:
  ""`), sehingga nilai uji yang memang berbeda dari produksi ditolak pemeriksa tipe.
- **Belum ada uji live** untuk unggah gambar: butuh migrasi diterapkan lebih dulu, lalu satu
  unggahan nyata dari aplikasi penumpang (atau panel simulasi) dengan bucket terisi.
  (Migrasi sudah diterapkan pada 30 Sep 2026 — lihat P14; unggahan nyatanya masih belum diuji.)

### Langkah deploy yang tersisa

1. ~~`cd admin_api && bun run db:migrate`~~ — **sudah diterapkan 30 Sep 2026** (disetujui
   pemilik proyek). Kolom `image_key`, `image_mime`, `image_width`, `image_height`,
   `image_bytes` kini ada di `order_messages`.
2. **Urutannya mengikat**: jangan deploy worker sebelum migrasi diterapkan. Paket worker yang
   dibuat setelah kolom gambar ada akan meminta kolom itu di setiap query `order_messages` —
   termasuk jalur chat penumpang dan panel `/simulasi`, bukan hanya fitur gambar.
3. `CLOUDFLARE_ACCOUNT_ID=d3ee240835c197d74ed87d9b9dc034e8 bun run deploy` — bucket
   `connect-images` dan binding `CHAT_IMAGES` sudah siap, jadi tidak ada langkah R2 tambahan.
4. Verifikasi live: unggah satu gambar dari aplikasi penumpang, pastikan muncul di layar chat
   lawan bicara dan di panel `/simulasi`, lalu periksa objeknya ada di bucket.

## P14. Detail order: peta rute + riwayat percakapan untuk staf (30 Sep 2026)

Halaman `/dashboard/orders/{id}` sudah ada sejak lama, tetapi hanya berisi teks: alamat
dengan koordinat, dan tidak menampilkan percakapan sama sekali. Permintaan kali ini
menambahkan dua bagian yang memang belum ada di sana — **peta rute + posisi terakhir driver**
dan **riwayat percakapan penumpang–driver**.

### Keputusan: baca-saja, tidak menghitung apa pun

Bagian peta memakai snapshot rute yang **sudah tersimpan** (`orders.pickup_route` /
`drop_route`, leg mengikuti status order), bukan `ensureOrderRoute`. Membuka halaman order
tidak boleh memanggil penyedia rute publik: itu permintaan keluar dan biaya yang tidak diminta
siapa pun, dan bisa membebani penyedia hanya karena staf menelusuri daftar order. Kalau
geometrinya memang belum pernah dihitung, peta tetap berguna dengan dua penanda (jemput dan
tujuan) dan UI-nya mengatakan rutenya belum dihitung — bukan menggambar garis lurus yang
seolah-olah rute asli.

Posisi driver hanya ikut tampil selama perjalanan masih berjalan (`DRIVER_TRACKED_STATUSES`).
`drivers.last_lat` tetap terisi setelah perjalanan selesai, tetapi bukan lagi posisi yang
berhubungan dengan order itu; menampilkannya membuat order lama tampak sedang berjalan.
Definisinya dipindah ke `types/orders.ts` supaya daftar status yang sama tidak punya dua
versi (`updateDriverLocation` sekarang memakai konstanta yang sama).

Percakapan dibaca lewat `listOrderMessagesForStaff` (izin `order:read`, sama seperti izin yang
sudah membolehkan staf membaca order mana pun). Bedanya dari `listOrderMessages` bukan sekadar
hak akses, tetapi apa yang **tidak** dilakukannya: **tidak** menandai pesan sudah dibaca dan
**tidak** menyiarkan `chat.read`. Kalau staf membaca lewat jalur pemilik percakapan, penumpang
akan melihat centang "sudah dibaca" untuk pesan yang tidak pernah dibaca driver mana pun —
jejak yang salah di layar orang lain, dan tidak bisa ditarik kembali setelah tersiar.

Halaman ini juga **tidak** memakai kanal realtime: peta realtime sudah ada di `/simulasi`, dan
detail order adalah halaman penanganan (melihat apa yang terjadi), bukan monitor langsung.
Waktunya tetap ditampilkan supaya tidak ada kesan "sekarang".

### Isi

- `components/simulation/SimulationMap.vue` → **`components/maps/RouteMap.vue`**: komponen peta
  itu tidak pernah khusus simulasi (props-nya murni geometri + penanda), dan sekarang dipakai
  dua halaman. Halaman yang memakainya tetap wajib mengimpor `leaflet/dist/leaflet.css` sendiri
  (island `client:only` tidak menautkan CSS-nya).
- `getOrderRouteSnapshot(orderId)` + `buildOrderRouteSnapshot()` di `route.service.ts`; bagian
  murninya dipisah supaya keputusan leg dan penolakan JSONB korup bisa diuji tanpa database.
- `listOrderMessagesForStaff()` di `chat.service.ts`.
- Halaman detail: peta (island `client:only`), ringkasan leg/jarak/ETA, dan daftar percakapan
  (gelembung, nama pengirim, jam, penanda sudah dibaca, gambar lampiran).

### Temuan: satu bagian gagal tidak boleh menjatuhkan halaman

Percobaan pertama di runtime lokal membalas **500**. Sebabnya bukan kode baru ini: query
`order_messages` meminta kolom lampiran gambar (`image_key`, `image_mime`, …) yang **belum ada
di database** karena migrasi `0005` (P13) masih menunggu diterapkan. Yang membuatnya fatal
adalah bentuk pemuatannya — satu bagian yang gagal menjatuhkan seluruh halaman, padahal
justru saat ada masalah halaman inilah yang paling dibutuhkan tim ops.

Sekarang peta dan percakapan dimuat terpisah (`Promise.allSettled`): kegagalan satu bagian
hanya menampilkan pesan di bagian itu. Galat tak terduga tidak ditampilkan apa adanya ke staf
(pesannya bisa memuat potongan query dan nama kolom), melainkan dicatat sebagai
`order_detail_section_failed` dan diganti pesan umum.

### Verifikasi

- `bun run test` **224/224** (24 berkas) — termasuk `order-route-snapshot.test.ts` (7):
  pemilihan leg per status, urutan prioritas leg pengantaran saat rutenya sudah ada, order tanpa
  driver, penyembunyian posisi driver pada order selesai/dibatalkan, normalisasi waktu ke ISO,
  dan sembilan bentuk JSONB korup yang harus diperlakukan sebagai "belum dihitung".
- `bunx astro check` 0 error (224 berkas), `eslint` bersih, `bun run build` sukses.
- **Uji nyata di runtime Worker** (`wrangler dev` + database produksi, sesi staf `admin@connect.id`,
  order `ORD-2026-0080` berstatus `trip_started`): halaman **200**, urutan peta membaca
  `routeKey: trip:2026-09-30T00:14:25.407Z`, 198 titik geometri OSRM asli, posisi driver terakhir
  beserta waktunya, dan ringkasan "11.6 km · 15 menit".
- Sebelum migrasi diterapkan, bagian percakapan menampilkan pesan degradasinya sementara order
  dan peta tetap utuh — perilaku yang memang diinginkan, dan yang membuktikan pemisahan bagian
  itu bekerja.
- **Setelah migrasi `0005` diterapkan dan disetujui pemilik proyek**, bagian percakapan diuji
  ulang dengan isi nyata: tiga pesan order `ORD-2026-0080` tampil lengkap — sapaan otomatis
  driver ("saya akan segera datang, terima kasih"), balasan driver, dan balasan penumpang —
  dengan sisi gelembung yang benar (driver kanan `bg-primary`, penumpang kiri `bg-muted`) dan
  penanda "sudah dibaca" pada pesan driver.
- **Bukti baca-saja**: `read_at` ketiga pesan dicatat sebelum dan sesudah halaman dibuka, dan
  nilainya **tidak berubah** (`2026-09-30T00:29:57.609Z` tetap sama; pesan penumpang tetap
  `null`). Kalau staf membaca lewat jalur pemilik percakapan, ketiga nilai itu akan berubah —
  jadi inilah yang membuktikan pemisahan jalurnya benar.
- Catatan lingkungan: server `astro dev` yang sedang berjalan di `:4321` rusak karena cache
  `deps_ssr` Vite basi setelah re-optimasi (`The file does not exist at .../deps_ssr/handler-*.js`).
  Uji di atas karena itu dijalankan di `wrangler dev` terpisah, bukan dengan mematikan server itu.

## P15. `astro dev` memulangkan halaman kosong (30 Sep 2026)

Gejala: `bun run dev` membalas **HTTP 200 dengan body 0 byte** untuk seluruh halaman dashboard
(dan `/simulasi`) — di browser tampak putih kosong. Halaman yang tidak menyentuh Vue
(`/login`) normal, dan **build produksi juga normal** (`bun run build` + `wrangler dev`:
`/dashboard` 40 KB, `/dashboard/orders` 57 KB, detail order 69 KB).

### Bukan penyebabnya (sudah diuji satu per satu)

- **Cache Vite basi.** Dihapus (`rm -rf node_modules/.vite`) dan server dijalankan ulang — tetap kosong.
- **Fitur CSP Astro 7.** Dinonaktifkan sementara — tetap kosong.
- **`vite.ssr.noExternal: ['reka-ui']`.** Ditambahkan — tetap kosong.
- **Versi dependensi tidak sinkron.** Terpasang **sama persis** dengan `bun.lock`: astro 7.3.5,
  @astrojs/vue 7.0.3 (itu versi terbaru yang diterbitkan), vue 3.5.43, reka-ui 2.10.5.
- **Perubahan yang belum di-commit di worktree ini.** Halaman `/dashboard` dan `/simulasi`,
  yang tidak disentuh perubahan itu, sama-sama kosong.

### Sejauh mana penyebabnya berhasil dipersempit

Dengan halaman percobaan kecil (sudah dihapus setelah dipakai):

| Bentuk komponen | Hasil di `astro dev` |
| --- | --- |
| `<Primitive>teks</Primitive>` (reka-ui) | normal (5,8 KB) |
| `<div><slot/></div>` | normal (5,8 KB) |
| `<Primitive v-bind="reactiveOmit(props,'class')">teks</Primitive>` | normal (5,8 KB) |
| `<Primitive><slot/></Primitive>` | **kosong + `[Vue warn]: Unhandled error during execution of render function`** |

Pola terakhir itu adalah bentuk **setiap komponen shadcn-vue** (`Badge`, `Button`, …) dan juga
dipakai reka-ui sendiri (`TooltipProvider`, `SidebarProvider` — terlihat di jejak `/simulasi`).
Karena `DashboardLayout` selalu memuat island shell, **semua** halaman dashboard terkena.

Bukti pendukung: `@astrojs/vue/dist/server.js` membangun slot island sebagai
`slots[key] = () => h(StaticHtml, …)` — **satu vnode**, bukan larik — sementara jalur render
klien di Vue memanggil `ensureValidVNode(slot(props))` yang memanggil `.some()` pada hasilnya.
Komponen reka-ui tidak punya `ssrRender`, jadi SSR Vue menjatuhkannya ke jalur render klien,
dan di situlah slot Astro dipakai lewat jalur yang tidak menyiapkannya. Jejak `/simulasi`
menunjuk komponen reka-ui, konsisten dengan itu.

### Akar masalahnya (terbukti)

Instrumentasi harus dijalankan **setelah cache `deps_ssr` Vite dihapus** — tanpa itu Vite memakai
salinan lama dari `node_modules` dan tambalan tidak pernah terpakai (percobaan pertama saya
sia-sia karena itu). Setelah cache dibersihkan, galat aslinya muncul:

```
TypeError: Cannot read properties of null (reading 'ce')
  at renderSlot (@vue/runtime-core/dist/runtime-core.esm-bundler.js:3323)
  at probe-slot.vue:7          ← slot dipanggil dari normalizeChildren saat render Primitive
  at normalizeChildren (…:8066)
  at createBaseVNode (…:7856)
```

`renderSlot` memulai dengan membaca `currentRenderingInstance.ce`, dan di rantai ini
`currentRenderingInstance` **null**. Rantainya: komponen reka-ui (`Primitive`) tidak punya
`ssrRender`, jadi SSR Vue menanganinya lewat jalur render klien; di dalam render itu
`normalizeChildren` memanggil slot milik komponen pemakainya, slot itu memanggil `renderSlot`,
dan pada titik itu Vue tidak punya instance render yang sedang aktif. Satu `TypeError` di tengah
render membuat aliran respons Astro mati **setelah status 200 dikirim** — itulah sebabnya yang
tampak hanya halaman kosong tanpa satu pun pesan galat di log.

Dugaan "slot Astro satu vnode vs larik" **gugur**: tambalan slot-ke-larik di
`@astrojs/vue/dist/server.js` tidak mengubah apa pun.

### Perbaikan yang terbukti

Menjaga baris itu terhadap instance null:

```js
// @vue/runtime-core, renderSlot()
if (currentRenderingInstance && (currentRenderingInstance.ce || …)) { … }
```

Dengan penjaga itu, `astro dev` kembali normal seluruhnya: `/dashboard` **104 KB**,
`/dashboard/orders` **144 KB** (20 badge terender), **0** peringatan `Unhandled error`, dan
halaman detail order beserta peta tetap utuh. Kesimpulannya: slot-nya sendiri sehat — yang
kurang hanya penjaga di Vue, dan penjaga itu tidak pernah terpakai di build produksi (yang
sejak awal jalan), sehingga cacat ini murni milik jalur `astro dev`.

`vue` 3.5.43 adalah versi terbaru yang diterbitkan, jadi perbaikan ini belum ada di rilis mana
pun. Dokumen laporan upstream tetap berlaku (`docs/upstream_vue_render_slot_null.md`, repro
bisa dipakai untuk laporan ke Vue), tetapi **keputusannya berubah: tambalan dipasang permanen
lewat `bun patch`**, bukan dipulihkan lagi — tanpa itu `astro dev` tetap memulangkan halaman
kosong setiap kali dependensi diinstal ulang.

### Tambalan permanen (diterapkan)

Penjaga `if (currentRenderingInstance && …)` kini menetap di tiga berkas dist `@vue/runtime-core`
3.5.43 (`runtime-core.esm-bundler.js`, `runtime-core.cjs.js`, `runtime-core.cjs.prod.js`)
lewat `bun patch`, sehingga ikut ter-commit dan otomatis terpasang saat `bun install`:

| Berkas | Isi |
| --- | --- |
| `patches/@vue%2Fruntime-core@3.5.43.patch` | tambalannya (ditandai komentar `PATCH LOKAL`) |
| `package.json` → `patchedDependencies` | pendaftaran agar bun memakainya saat install |
| `bun.lock` → `patchedDependencies` | pasangan lockfile supaya install deterministik |

**WAJIB `rm -rf node_modules/.vite` setiap kali tambalan dipasang/diubah.** Vite menyimpan
duplikat `runtime-core.esm-bundler.js` di cache-nya (satu dengan `?v=…`, satu tanpa); kalau
cache lama tidak dibuang, tambalan tidak terpakai dan `currentRenderingInstance` tetap terbagi
dua — pelajaran dari percobaan pertama yang sia-sia (lihat "Akar masalahnya (terbukti)" di
atas, dan duplikasi `?v=` yang menyebabkan warning `SSR-optimized slot function detected`).

Verifikasi sesudah tambalan: `/dashboard` **101 907 B** (bukan 0), `bun run check` 0 temuan,
`eslint` bersih, `bun run test` **224/224**, `bun run build` OK.

### Dua gejala turunan yang ikut ditangani (30 Sep 2026)

1. **Warning hidrasi tiap halaman dashboard.** `[Vue warn]: Hydration node mismatch …
   at <TooltipProvider> … at <SidebarProvider> … at <DashboardShell>` muncul karena shell
   di-SSR-kan tetapi subtree-nya kosong di server (isi halaman selalu lewat
   `<template data-astro-template>`), jadi hidrasi membandingkan "fragment kosong" dengan
   `<div>` klien. Diperbaiki dengan `client:only="vue"` pada `DashboardShell` di
   `DashboardLayout.astro` — perilaku terlihat sama (konten memang baru muncul setelah JS
   jalan), nol peringatan. Uji Playwright mencatat **0 pesan** hydration/warn.
2. **Notifikasi antrean dihapus** dari `src/pages/dashboard/index.astro` atas permintaan:
   blok `<p role="alert">Ada {N} order belum dapat driver, tertua {N} menit. Buka daftar order</p>`
   (percabang `queueNeedsAttention`) hilang seluruhnya dari HTML; StatCard "Order menunggu
   driver" beserta hint `Antrean tertua N menit` tetap ada karena memakai data yang sama.
   Tak ada test yang menyentuh blok yang dihapus.

### Jalan sementara yang terbukti

`bun run build && bun run preview` (wrangler dev) — halaman terender penuh, dan itulah yang
dipakai untuk verifikasi P14. Ini juga sebabnya jalur ini tidak terlihat sebelumnya: verifikasi
proyek ini memang selalu lewat build + wrangler dev, bukan `astro dev`.

Pekerjaan lanjutan: **selesai** — penjaga sudah diterapkan lewat `bun patch` (bagian "Tambalan
permanen" di atas). `astro dev` dipakai lagi untuk verifikasi harian; laporan upstream ke Vue
lewat `docs/upstream_vue_render_slot_null.md` tetap mungkin (repro masih valid pada 3.5.43)
sebagai perbaikan jangka panjang setelah rilis memuat penjaga.

## P16. Dialog "Batalkan order" tertutup peta (30 Sep 2026)

Setelah peta ditambahkan ke halaman detail order (P14), dialog konfirmasi pembatalan **tertutup
separuh oleh peta**: pane Leaflet memakai `z-index` 200–1000, sedangkan dialog dan dropdown di
dashboard `z-50`. Selama wadah peta tidak membentuk stacking context sendiri, pane itu ikut
bertarung di akar dokumen dan menang.

Perbaikannya satu kelas di komponen peta bersama: `<div class="relative isolate">` —
`isolation: isolate` mengunci seluruh z-index Leaflet di dalam wadahnya, sehingga tidak lagi
mengalahkan lapisan mana pun di halaman. Berlaku untuk halaman `/simulasi` juga.

### Catatan metodologi: hit-testing tidak cukup untuk memeriksa hal ini

Pemeriksaan pertama saya menyimpulkan **salah** ("dialog aman") karena memakai
`document.elementFromPoint`: pane Leaflet memakai `pointer-events: none`, jadi justru **dilewati**
oleh hit-testing — peta yang menutupi dialog tidak pernah terlihat oleh pemeriksaan itu. Uji
yang benar adalah memaksa `pointer-events: auto` pada pane lalu menyampling seluruh wilayah
irisan dialog×peta (Playwright, viewport 1280×720, terhadapp build produksi via `wrangler dev`):

| Keadaan | Titik di wilayah irisan yang dimenangkan peta |
| --- | --- |
| Tanpa `isolate` | **989 dari 1032 (96%)** — inilah "separuh tertutup peta" yang dilaporkan |
| Dengan `isolate` | **0 dari 1032** |

Skrip pemeriksanya sementara (sudah dihapus setelah dipakai); cara menyusunnya ada di tabel ini.

### Belum terkirim: produksi masih mengirim bundel sebelum `isolate`

Perbaikan di atas **ada di kode, bukan di worker**. Keluhannya datang lagi sesudahnya, dan
pemeriksaan terhadap `https://connect-admin.faisaldwiki69.workers.dev` menjelaskan kenapa:
halaman detail order versi live sudah memuat peta & percakapan, tetapi bundel petanya masih yang
lama — wadahnya `{class:"relative"}`, tanpa `isolate`.

| Uji (viewport 1280×720, dialog dibuka di `ORD-2026-0080`) | Titik irisan yang dikuasai peta |
| --- | --- |
| Worker produksi, apa adanya | **2240 dari 2240 (100%)** |
| Build produksi lokal, tanpa `isolate` (A/B: `isolation` dimatikan saat halaman sudah jalan) | 2240 dari 2240 (100%) |
| Build produksi lokal, apa adanya (dengan `isolate`) | **0 dari 2240** |

Cara membedakan "perbaikannya salah" dari "perbaikannya belum dikirim": bandingkan berkas yang
benar-benar diunduh browser, jangan hanya kode sumbernya. Chunk masuk `RouteMap.<hash>.js` hanya
116 B dan mengimpor chunk isinya lewat nama; ambil chunk isi itu dari halaman live
(`/_astro/RouteMap.CjlRCk_D.js`, 6 236 B), lalu cari kelas wadah petanya:

| Bundel | Kelas wadah peta | Ukuran chunk isi |
| --- | --- | --- |
| Produksi (saat catatan ini ditulis) | `relative` | 6 236 B |
| Build lokal sekarang | `relative isolate` | 6 244 B |

Selisihnya tepat 8 byte (`" isolate"`). Karena itu: **jangan menyimpulkan P16 selesai sebelum
worker-nya di-deploy ulang** — mengubah kode, `wrangler.jsonc`, atau migrasi tidak berpengaruh
pada berkas klien yang sudah terkirim. Menunggu keputusan pemilik produk untuk mengirim.

## P17. Halaman "Top up driver" + tombol Detail di daftar (30 Sep 2026)

### Kenapa

Top up baru ada dari sisi aplikasi driver. Dari sisi staf tidak ada apa pun: kalau driver
melapor "sudah bayar tapi saldo tidak masuk", satu-satunya jalan adalah menambal saldo lewat
`/simulasi` — memakai izin `simulation:run`, tanpa kaitan ke tagihan yang sebenarnya.

Notifikasi gateway juga bisa hilang tanpa jejak (Worker sedang diperbarui, URL notifikasi belum
dipasang, atau kunci baru diperbaiki setelah pembayaran terjadi), dan tidak ada jalan pemulihan
selain tambalan manual itu.

### Yang ditambahkan

| Bagian | Berkas |
| --- | --- |
| Halaman daftar + filter status + tombol Sinkronkan | `src/pages/dashboard/topups/index.astro` |
| Aksi sinkronisasi (form POST) | `src/pages/api/dashboard/topups/[id].ts` |
| Daftar & sinkronisasi | `listDriverTopUpIntents`, `syncDriverTopUp` di `src/server/driver-topup.service.ts` |
| Pemeriksaan status ke gateway (Core API) | `fetchTransactionStatus`, `buildGatewayStatus` di `src/server/payment-gateway.service.ts` |
| Izin + navigasi | `topup:read` / `topup:manage` di `rbac.ts`; entri sidebar group **Keuangan** |
| Label & warna status | `DRIVER_TOPUP_STATUS_PRESENTATION` di `src/lib/order-status.ts` |
| Tombol Detail di daftar order/driver/penumpang | `src/components/dashboard/DetailLink.astro` |

### Keputusan

1. **Sinkronisasi tidak menyentuh saldo sendiri.** Statusnya ditanyakan ke gateway, lalu
diserahkan ke `settleDriverTopUpFromNotification` — jalur yang sama dengan notifikasi
sungguhan. Jadi verifikasi tanda tangan, pencocokan nominal, dan klaim `pending → paid` tetap
berlaku apa adanya: pemeriksaan status tidak boleh jadi pintu belakang yang melewatinya.
2. **Nominal dari gateway wajib string.** `buildGatewayStatus` menolak `gross_amount` berbentuk
angka. `"20000.00"` dan `"20000"` menghasilkan tanda tangan yang berbeda, jadi menormalkannya
di sisi kita akan membuat setiap sinkronisasi ditolak sebagai tanda tangan palsu — lebih baik
hasilnya `null` dan gagal terang-terangan daripada menebak bentuk nominalnya.
3. **Yang boleh disinkronkan hanya baris `pending`.** Status lain sudah final; memeriksanya lagi
hanya membuka peluang saldo bergerak lewat dua jalur berbeda. Baris yang kedaluwarsa *menurut
waktu* tetap `pending` di database dengan sengaja, jadi ia tetap ikut disinkronkan.
4. **`ignored` bukan kegagalan.** Kalau gateway bilang pembayarannya masih `pending`, saldo
tidak disentuh dan staf diberi tahu apa adanya — tiap hasil sinkronisasi punya pesan sendiri
(`driver.topup_{credited,already_settled,expired,failed,synced}`), karena tiap hasil menuntut
tindak lanjut yang berbeda.
5. **Ops melihat, finance bertindak.** `ops` dapat `topup:read` (merekalah yang menerima
keluhan driver, jadi menyembunyikan halamannya hanya membuat keluhan tak bisa ditelusuri),
tetapi tombol Sinkronkan hanya muncul untuk `topup:manage` — yang dipegang `finance` dan `admin`.
6. **Pembacaan status memakai Core API, bukan Snap.** Snap (`app.sandbox.midtrans.com`) dan Core
API (`api.sandbox.midtrans.com`) tinggal di host berbeda; menukar keduanya menghasilkan `401`
yang sama seperti kunci salah. Pemeriksaan 404 dari gateway juga bermakna sesuatu yang spesifik
("tagihan ini tidak pernah terbentuk"), jadi pesan mentahnya tetap dibawa di `details`.
7. **Pesan tombol Detail dibedakan, bukan cuma "Detail".** `ariaLabel` wajib berisi konteks
barisnya ("Detail order ORD-1234"); tanpa itu pembaca layar membacakan "Detail" berulang kali
tanpa tahu milik siapa — dan karena labelnya tetap memuat kata "Detail", teks yang terlihat
tetap cocok dengan nama yang diumumkan (WCAG 2.5.3). Tautan namanya sengaja dibiarkan, karena
sebagian staf sudah terbiasa mengklik nama.

### Verifikasi

| Perintah | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (237 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ **25 berkas, 266 uji lulus** — +12 dari uji `buildGatewayStatus` (nominal string, field hilang, lolos verifikasi tanda tangan yang sama), filter admin, dan izin `topup:*` |
| `bun run build` | ✅ sukses |

Belum: uji render halaman dengan data nyata (butuh DB) dan uji Playwright untuk tombol Sinkronkan.

---

## P18. Pendaftaran driver + foto profil + unggah dokumen (30 Sep 2026)

### Kenapa

Atas permintaan pengguna, driver kini bisa mendaftar sendiri dari aplikasi (sebelumnya hanya
admin — §6 `docs/flutter_driver_app_prompt.md`, yang secara eksplisit diubah), mengganti foto
profilnya, dan mengunggah KTP/SIM/STNK sendiri. Tujuannya satu: driver baru tidak perlu menunggu
admin mengetik datanya sebelum bisa masuk dan melengkapi berkas.

### Yang ditambahkan

- **Skema** `drivers.photoKey` (`photo_key text`) + migrasi `drizzle/0007_drivers_photo_key.sql`.
  Disimpan sebagai **kunci objek R2**, bukan URL, supaya bucket boleh dipindah tanpa memigrasi baris.
- **`src/server/image-bucket.service.ts`** (P17 sudah ada) dipakai ulang; **`driver-asset.service.ts`**
  menyimpan/membaca/membuang foto & dokumen, menuliskan media type dari ekstensi kunci.
- **Endpoint**: `POST /api/v1/driver/auth/register`, `POST|DELETE|GET /api/v1/driver/me/photo`,
  `POST /api/v1/driver/me/documents/{kind}`, `GET /api/v1/driver/me/documents/{kind}/file`,
  `GET /api/v1/admin/drivers/{id}/documents/{kind}/file`.
- **Dashboard**: foto profil + pratinjau tiap dokumen di `/dashboard/drivers/{id}`.

### Keputusan

1. **Dokumen tidak pernah lewat alamat publik bucket.** Isinya KTP/SIM/STNK; kalau ditaruh di
   alamat publik, tautannya tidak pernah kedaluwarsa dan siapa pun yang pernah melihatnya bisa
   membukanya. Jalurnya dipisah: pemilik vs staf. Karena itu `toDriverDocumentDTO` menerima
   `{ asStaff }` — jalur pemilik selalu diartikan "dokumen **saya**" dan tidak boleh dipakai staf.
2. **Kendaraan dipatok `motor` di skema.** Aplikasi ini hanya melayani motor; membiarkan pendaftar
   memilih mobil menghasilkan akun yang tidak pernah bisa menerima satu order pun.
3. **Sesi diberikan saat mendaftar.** Tanpa itu, driver yang baru mendaftar dipantulkan ke layar
   masuk alih-alih ke langkah unggah dokumen. Statusnya tetap `pending`.
4. **Unggahan mereset verifikasi, tetapi tidak menurunkan status.** Isi yang berubah tidak boleh
   tetap dianggap sudah diperiksa, tetapi driver yang sudah aktif tidak boleh mendadak tidak bisa
   Online hanya karena memperbarui foto STNK-nya.
5. **Urutan "unggah dulu, baris kemudian, objek lama terakhir".** Kalau dibalik dan unggahannya
   gagal, driver kehilangan fotonya tanpa gantinya.

### Verifikasi

| Perintah | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (246 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ **26 berkas, 279 uji lulus** — +13 dari `tests/unit/driver-assets.test.ts` (skema register, normalisasi plat, alamat aset, `toDriverDocumentDTO` pemilik vs staf) |

Belum: migrasi `0007` **belum diterapkan** dan worker **belum di-deploy** untuk rute baru ini.

## P19. Radius ditegakkan saat driver menerima order (1 Okt 2026)

### Kenapa

Penyaringan radius sudah ada di sisi **penawaran** (siapa yang melihat tawaran), tetapi
**tidak** di sisi **penerimaan**: `driverAcceptOrder` sama sekali tidak melihat posisi. Akibatnya
driver yang tahu id order bisa mengambilnya dari jarak berapa pun. Penyaringan penawaran juga
bocor — entri tanpa posisi (`distance === null`) ikut lolos sebagai "tidak diketahui jaraknya".
Ini celah yang sudah hidup, jadi dikerjakan lebih dulu (butir #1 fase 2, dokumen
`docs/phase2_radius.md`).

### Yang ditambahkan

- **`src/lib/offer-radius.ts`** (baru, murni tanpa db/HTTP): `checkOfferRadius()` +
  `isWithinOfferRadius()` + `DRIVER_POSITION_MAX_AGE_MS = 5 menit`. Satu tempat keputusan
  "boleh menerima order ini?", dipakai jalur penerimaan **dan** jalur penawaran supaya aturannya
  tidak pernah berbeda.
- **`src/server/order.service.ts`**
  - `driverAcceptOrder`: sebelum UPDATE, `checkOfferRadius()` menolak dengan kode yang berbeda
    per sebab — `ORDER_OUT_OF_RANGE` (membawa `distance_meters` + `max_distance_meters`),
    `DRIVER_POSITION_UNKNOWN`, `DRIVER_POSITION_STALE`.
  - `listAvailableOrdersForDriver`: filter radius memakai `isWithinOfferRadius()`, sehingga
    entri tanpa posisi tidak lagi lolos.
- **`driver_app`**: `offerAcceptOutcome()` di `features/offers/data/offers_data.dart` memusatkan
  pemetaan kode galat `accept`. `ORDER_OUT_OF_RANGE` **hilang** dari daftar (seperti `ORDER_TAKEN`);
  `DRIVER_POSITION_UNKNOWN`/`STALE` **tidak** hilang karena ordernya masih dalam jangkauan —
  hanya posisinya yang belum layak.

### Keputusan

1. **Satu sumber kebenaran tetap satu.** Perbandingan jarak hanya di `isWithinOfferRadius()`;
   penegakan dan filter memanggil fungsi yang sama. `DRIVER_OFFER_RADIUS_METERS` tetap dipakai
   sebagai nilai efektif (butir #7 akan menggantinya dengan pengaturan dashboard).
2. **Posisi basi diperiksa lebih dulu daripada jarak.** Pesannya berbeda (driver perlu menunggu
   GPS, bukan mencari order lebih dekat), dan angka jaraknya tetap dibawa untuk operator.
3. **Kode galat dibedakan supaya kartu tidak salah hilang.** Jika `DRIVER_POSITION_*` ikut
   menghilangkan kartu, order yang sebenarnya masih terjangkau akan lenyap dari layar.
4. **Pemetaan kode di klien dijadikan fungsi murni.** Repo menguji logika sebagai fungsi murni
   (`driver_state_logic_test.dart`), jadi `offerAcceptOutcome()` bisa diuji tanpa jaringan.

### Verifikasi

| Perintah | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (248 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ **27 berkas, 292 uji lulus** — +13 dari `tests/unit/offer-radius.test.ts` |
| `flutter analyze` | ✅ No issues found |
| `flutter test` | ✅ **96 lulus + 1 dilewati** — +5 dari `offerAcceptOutcome` |

Belum: worker **belum di-deploy** untuk penegakan radius ini (endpoint lama, jadi rilis app
opsional selama pemetaan error-nya belum dipakai).

## P20. Radius tawaran bisa diatur dari dashboard (1 Okt 2026)

### Kenapa

Setelah P19, radius sudah ditegakkan — tetapi hanya sebagai konstanta di kode
(`DRIVER_OFFER_RADIUS_METERS = 5 km`). Mengubahnya berarti mengubah kode, menguji, dan
men-deploy ulang. Operator tidak punya cara menyesuaikan jangkauan ketika jumlah driver berubah
di suatu wilayah. Butir #7 `docs/phase2_radius.md` memindahkan angka itu ke dashboard sebagai
pengaturan yang berlaku seketika.

### Yang ditambahkan

- **`src/db/schema/settings.ts`** (baru): tabel `offer_settings` (`id text PK`, `radius_meters`,
  `updated_by` → staf, `updated_at`). Diekspor lewat `db/schema/index.ts`. Migrasi
  `0008_offer_settings.sql` menyertakan baris bawaan `'default'`/`10000`, sehingga nilai
  selalu ada tanpa perlu seed manual.
- **`src/server/settings.service.ts`** (baru): `getOfferRadiusMeters()` (dipakai jalur runtime),
  `getOfferRadiusSetting()` (nilai + siapa/kapan untuk UI), `setOfferRadiusMeters()` (validasi
  batas, upsert, audit). Fallback ke `DRIVER_OFFER_RADIUS_METERS` bila baris kosong atau query
  gagal, jadi tawaran tidak pernah mati hanya karena tabelnya belum ada.
- **Izin**: `settings:read` untuk `ops`, `settings:update` hanya `admin`.
- **Endpoint** `src/pages/api/dashboard/settings/radius.ts`: `requireStaff` →
  `assertPermission('settings:update')` → `offerRadiusSchema` → simpan → redirect. Penolakan izin
  tetap menulis audit `permission.denied`.
- **Kartu "Radius tawaran"** di `src/pages/dashboard/settings/index.astro`: menampilkan nilai
  berlaku, form (km, 1–20) hanya untuk yang boleh menyimpan. `src/lib/flash.ts` mendapat pesan
  sukses dan galat baru.
- **Satu sumber di jalur runtime**: `order.service.ts` (`driverAcceptOrder`),
  `request-feed.service.ts` (2 titik), dan `orders/available.ts` semuanya membaca pengaturan yang
  sama. `schemas/drivers.ts` membuat `radius_meters` benar-benar opsional (tanpa default) supaya
  klien yang tidak mengirim apa pun otomatis mengikuti pengaturan dashboard.
- **`driver_app`**: berhenti mengirim `radius_meters` dan `AppConfig.offerRadiusMeters` dihapus —
  jangkauan sepenuhnya keputusan server, app tidak boleh punya salinan yang bisa basi.
- **Uji**: `tests/unit/offer-settings.test.ts` (baca nilai, fallback konstanta, tolak di luar batas
  tanpa menulis audit, simpan + audit before/after) dan `tests/unit/driver-accept-order.test.ts`
  (7 uji `driverAcceptOrder` di atas basis data tiruan lewat harness baru
  `tests/unit/support/fake-db.ts`).

### Keputusan

1. **Tanpa cache.** Aturan §5.3 melarang polling pembaca data; pengaturan dibaca segar setiap
   permintaan supaya perubahan dashboard langsung berlaku dan tidak ada salinan basi.
2. **km di form, meter di basis data.** Operator berpikir dalam km; kode dan `distance_meters`
   berpikir dalam meter. Konversi terjadi sekali di skema form, tidak di jalur runtime.
3. **Batas min/max satu sumber.** `DRIVER_OFFER_RADIUS_MIN_METERS`/`MAX_METERS` di `types/orders.ts`
   dipakai skema form **dan** validasi service, jadi angka tidak bisa berbeda antar lapisan.
4. **Audit ditulis di service, bukan di endpoint.** Siapa pun yang menyimpan lewat jalur lain
   (skrip, uji) tetap meninggalkan jejak `settings.update` dengan before/after.
5. **Mock basis data ditambahkan sebagai harness bersama.** Uji `driverAcceptOrder` mengembalikan
   hasil per query secara berurutan (`fake-db.ts`), sehingga alur penegakan radius bisa diuji tanpa
   Postgres sungguhan — sebelumnya jalur ini nol cakupan.

### Verifikasi

| Perintah | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (254 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ **29 berkas, 303 uji lulus** — +4 `offer-settings.test.ts`, +7 `driver-accept-order.test.ts` |
| `flutter analyze` | ✅ No issues found |
| `flutter test` | ✅ **96 lulus + 1 dilewati** |

Belum: migrasi `0008` **belum diterapkan** ke basis data mana pun dan worker **belum di-deploy**,
jadi kartu pengaturan radius ini belum aktif di produksi.

## P21. Radius bawaan (fallback) naik ke 10 km (1 Okt 2026)

### Kenapa

Butir #6 fase 2 (`docs/phase2_radius.md`) meminta jangkauan tawaran diperlebar. Begitu #7 ada,
angka efektif sudah ditentukan dashboard; yang tersisa hanya menyelaraskan **nilai bawaan**
(fallback yang dipakai bila baris `offer_settings` belum ada atau gagal dibaca) dengan baris
bawaan migrasi `0008` — sebelumnya 5 km melawan 10 km, yang berarti perilaku bisa berbeda
sebelum dan sesudah migrasi diterapkan.

### Yang ditambahkan

- **`src/types/orders.ts`**: `DRIVER_OFFER_RADIUS_METERS` 5.000 → 10.000, dengan komentar
  diperjelas bahwa konstanta ini kini murni **fallback** (bukan angka aktif).
- **`driver_app` tidak berubah**: #7 sudah menghapus pengiriman `radius_meters` dan
  `AppConfig.offerRadiusMeters`, jadi tidak ada salinan angka di klien.

### Keputusan

1. **Fallback = baris bawaan.** Keduanya 10 km, jadi radius tidak pernah berubah hanya karena
   migrasi belum diterapkan.
2. **`OFFER_CANDIDATE_LIMIT` tidak dinaikkan.** Kandidat diambil 50 paling lama (FIFO), bukan
   berdasarkan jarak, lalu disaring radius di memori — jadi batas itu tidak bergantung pada besar
   radius. Bila kelak terbukti kurang, yang dinaikkan batas kandidatnya, bukan urutannya.
3. **Tidak ada perubahan kontrak.** Endpoint dan bentuk DTO tetap; hanya nilai bawaan yang bergeser.

### Verifikasi

| Perintah | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (254 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 29 berkas, 303 uji lulus |
| `flutter analyze` | ✅ No issues found |
| `flutter test` | ✅ 96 lulus + 1 dilewati |

Belum: worker **belum di-deploy**; `driver_app` tidak berubah sehingga tidak perlu rilis app
untuk perubahan ini.

## P22. Simulasi perjalanan: armada lengkap, radius, kecepatan dinamis (1 Okt 2026)

### Kenapa

Halaman `/simulasi` hanya menampilkan **satu** driver (driver yang di-ACC) dan radius tidak
terlihat sama sekali, padahal radius itulah yang menentukan apakah sebuah order muncul di
layar driver. Kecepatan pergerakan juga dipaku 5 m/detik, sehingga menguji perjalanan jauh terasa
lambat. Staf tidak punya cara menyiapkan kondisi uji: menempatkan driver di titik tertentu atau
menyatakan siapa yang online — keduanya hanya bisa dilakukan dari aplikasi driver di ponsel.

### Yang ditambahkan

- **Snapshots opsi membawa radius aktif** — `SimulationOptionsDTO.offer_radius_meters` diisi
  `getOfferRadiusMeters()`, jadi peta menggambar jangkauan dengan angka yang sama dengan yang
  dipakai penegakan order (bukan angka kedua).
- **Lapisan armada di `RouteMap.vue`** — prop `drivers` baru menggambar **semua** driver sebagai
  marker berwarna (online/offline/terpilih) masing-masing dengan **lingkaran radius**;
  marker digeser bukan dibuat ulang, dan klik marker memancarkan `driverClick`.
- **Kontrol driver di `SimulationRunner.vue`** — panel "Armada driver" menampilkan seluruh driver
  aktif beserta status online, posisi, dan saldonya; tombol **Online/Offline** dan **Lokasi**
  (klik driver → klik peta = titik lokasinya). Driver yang sedang digerakkan order punya marker
  sendiri, jadi tidak digambar dua kali.
- **Kecepatan dinamis** — input kecepatan (m/detik) di kartu pergerakan, disimpan di
  **localStorage** (`connect.simulation.speed_mps`); `clampSimulationSpeedMps()` menjepit nilai ke
  1–200 sehingga angka rusak di penyimpanan tidak membuat driver melesat.
- **Endpoint baru** `POST /api/v1/admin/simulation/drivers/{id}` — schema
  `simulationDriverUpdateSchema` menerima `is_online` dan/atau `position` (minimal satu).
- **Service `updateSimulationDriver()`** — memakai jalur produksi yang sama: posisi lewat
  `recordDriverLocation` (ikut menyiarkan `driver.location` ke order yang dijalani), status online
  lewat `setDriverAvailability` (aturan `DRIVER_NOT_ACTIVE` yang sama). Audit baru
  `driver.simulate_state` mencatat nilai sebelum → sesudah.
- **Daftar "siapa yang bisa mengambil pesanan"** — endpoint baru
  `GET /api/v1/admin/simulation/orders/{id}/eligible-drivers` + service
  `listEligibleDriversForSimulationOrder()` menilai **setiap** driver aktif dengan
  `checkOfferRadius` dan radius dashboard yang sama seperti `driverAcceptOrder`, lengkap dengan
  jarak dan alasan penolakan (`position_unknown` / `position_stale` / `out_of_range`). Di panel
  armada, begitu sebuah pesanan masuk, tiap driver ditandai "bisa ambil · x km" (hijau) atau
  alasannya (redup), daftar diurutkan yang layak dulu lalu terdekat, dan opsi driver di langkah 2
  diberi akhiran "bisa/tidak bisa ambil".

### Keputusan

1. **Tanpa tabel baru.** Kecepatan adalah setelan tampilan per perangkat → localStorage. Posisi
   dan status online tidak butuh kolom baru: `drivers.last_lat/last_lng/is_online` sudah ada dan
   memang dipakai dispatch.
2. **Satu radius untuk semua.** Radius tawaran berlaku global (pengaturan dashboard), jadi peta
   tidak menggambar radius per driver yang berbeda — itu akan menyiratkan kemampuan yang tidak
   ada.
3. **Perubahan driver lewat jalur asli, bukan jalur peta.** Menyalin logika online/lokasi ke
   lapisan simulasi akan membuat uji yang lulus di sini tidak membuktikan apa pun di produksi;
   karena itu hanya `setDriverAvailability`/`recordDriverLocation` yang dipanggil.
4. **Klik marker tidak dihitung klik peta.** `bubblingMouseEvents: false` supaya "pilih driver"
   tidak sekaligus memindahkannya ke titiknya sendiri.
5. **Kelayakan dihitung server, bukan klien.** Klien tidak bisa menilai "basi" karena snapshot
   opsi tidak membawa `last_seen_at`; memakai `checkOfferRadius` di server membuat daftar ini
   menyatakan hal yang persis sama dengan yang akan diterima `driverAcceptOrder`.

### Verifikasi

| Perintah | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (257 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ **30 berkas, 312 uji lulus** — +9 dari `tests/unit/simulation-driver.test.ts` |
| `flutter analyze` | ✅ No issues found (tidak berubah) |
| `flutter test` | ✅ 96 lulus + 1 dilewati (tidak berubah) |

Belum: worker **belum di-deploy**, jadi halaman simulasi versi baru ini belum aktif di produksi.

## P23. Notifikasi order baru untuk driver — backend + jalur pendaftaran (1 Okt 2026)

### Kenapa

Driver hanya tahu ada order baru kalau aplikasinya sedang terbuka dan kanal realtime-nya
tersambung. Begitu aplikasi di latar belakang, order lewat tanpa satu pun tanda. Butir #3 fase 2
(`docs/phase2_notifikasi.md`) menutup celah itu **tanpa menambah pembacaan berkala** (aturan
§5.3): notifikasi dikirim sebagai reaksi di jalur yang sudah menentukan siapa yang menerima
tawaran.

### Yang ditambahkan

- **Tabel `driver_devices`** (`src/db/schema/devices.ts`) + migrasi
  `drizzle/0009_driver_devices.sql`. Kunci uniknya **token**, bukan `driver_id`: satu pemasangan
  aplikasi hanya boleh menunjuk satu driver, dan `ON CONFLICT` membuat ponsel yang berganti
  pemilik berpindah baris, bukan meninggalkan token yang salah alamat.
- **`src/server/device.service.ts`** — `registerDriverDevice` (upsert), `removeDriverDevice`
  (filter driver **dan** token — driver tidak bisa mencabut perangkat orang lain),
  `listDriverDeviceTokens`.
- **`src/server/push.service.ts`** — pengiriman FCM HTTP v1 (OAuth service account via `jose`,
  access token di-cache per-isolate), notifikasi Android kanal `connect_orders`, dan
  pembersihan token yang ditolak FCM (`UNREGISTERED`). **Tanpa `FCM_SERVICE_ACCOUNT` fungsi ini
  gagal-diam** (level debug): pendaftaran tetap berhasil, tidak ada yang dikirim, dan fitur inti
  tidak berubah.
- **Endpoint** `POST`/`DELETE /api/v1/driver/devices` (realm driver, `schemas/drivers.ts`).
- **Pemicu menempel di feed tawaran** — `request-feed.service.ts` menghitung jarak **sekali** per
  kandidat, lalu daftar penerima `order.available` yang sama dipakai untuk notifikasi. Radius
  dan syarat "masih tersedia" tidak dihitung ulang, jadi tidak ada dua daftar yang bisa berbeda.
- **`driver_app`** — `DriverRepository.registerDevice/forgetDevice`, `DeviceRegistrar`, dan
  `DeviceTokenSource` (`lib/core/notifications/device_registrar.dart`). Pendaftaran saat
  masuk/daftar, pencabutan saat keluar (sebelum token sesi dicabut). Sumber tokennya sementara
  **id pemasangan lokal** (`install_…`); menggantinya dengan token FCM nanti tidak mengubah
  endpoint maupun bentuk data di server.
- **Env baru**: `FCM_SERVICE_ACCOUNT` (isi JSON service account, satu baris) dan
  `FCM_PROJECT_ID` (opsional). Didokumentasikan di `.env.example`.

### Keputusan

1. **No-op, bukan error, tanpa kredensial.** Fitur inti (kanal realtime) tidak boleh mati hanya
   karena secret eksternal belum diisi; mengisi `FCM_SERVICE_ACCOUNT` saja sudah menyalakannya.
2. **Satu daftar penerima.** Notifikasi memakai daftar hasil penyaringan radius yang sama dengan
   siaran kanal — bukan query kedua yang bisa menyimpang.
3. **Token perangkat, bukan `driver_id`, yang unik.** Mengikuti cara kerja token FCM; sekaligus
   menutup kasus ponsel berganti pemilik.
4. **Sumber token dipisah dari jalur pendaftaran.** `driver_app` belum memasang Firebase, jadi
   tokennya masih id pemasangan; abstraksi kecil ini membuat penambahan `firebase_messaging`
   nanti tidak menyentuh repository, endpoint, atau tabel.
5. **Pendaftaran di momen sesi terbentuk, bukan tiap aplikasi dibuka.** Token tidak berubah;
   pemanggilan berkala hanya membuang baterai. Pembaruan token nanti datang sebagai event dari
   pustaka FCM, bukan pembacaan berkala (§5.3).
6. **FCM Firebase adalah jalur jangka panjang; tanpa-Firebase sengaja tidak dipakai.** Notifikasi
   lokal dari WebSocket tidak jalan saat OS membunuh aplikasi, foreground service menambah
   izin/baterai dan iOS tetap membatasi socket latar belakang, UnifiedPush butuh distributor di
   perangkat (dan tanpa iOS), sedangkan APNs hanya menutup iOS. Perbandingannya dicatat di
   `docs/phase2_notifikasi.md` §4. Konsekuensinya: hanya `push.service.ts` yang berbicara FCM,
   jadi kelak berpindah provider tidak menyentuh tabel, endpoint, atau `driver_app`.

### Verifikasi

| Perintah | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (263 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ **32 berkas, 323 uji lulus** — +4 `driver-device.test.ts`, +5 `push.service.test.ts` |
| `flutter analyze` | ✅ No issues found |
| `flutter test` | ✅ **101 lulus + 1 dilewati** — +2 uji device di `driver_repository_test.dart`, +3 di `device_registrar_test.dart` |

Belum: migrasi `0009` **belum diterapkan** dan worker **belum di-deploy**. Sisi `driver_app`
yang tersisa (menambah `firebase_messaging`, kanal `connect_orders`, izin saat Online, ketukan
notifikasi) menunggu project Firebase — dicatat sebagai R4b di `docs/phase2_notifikasi.md`.

## P24. `driver_app` memasang Firebase Messaging (R4b) (1 Okt 2026)

### Kenapa

P23 menutup jalur pendaftaran perangkat, tetapi sumber tokennya masih id pemasangan lokal —
tidak ada yang bisa menerima push. Langkah ini menyambungkan Firebase Messaging supaya token
FCM yang asli didaftarkan dan notifikasi benar-benar sampai saat aplikasi tidak di depan.

### Yang ditambahkan

- **Dependensi**: `firebase_core`, `firebase_messaging`, `flutter_local_notifications`, dengan
alasan tertulis di `pubspec.yaml` (kebiasaan repo untuk dependensi baru).
- **`lib/core/notifications/push_notifications.dart`** — `PushNotifications`: menyiapkan
  Firebase, membuat kanal Android `connect_orders` (id-nya sama dengan `DRIVER_OFFER_CHANNEL_ID`
  di server), `setForegroundNotificationPresentationOptions(alert: false, …)` agar tidak ada
  notifikasi ganda saat aplikasi di depan, menyimak `onTokenRefresh`, dan membuka beranda pada
  ketukan (`onMessageOpenedApp` + `getInitialMessage`).
- **`lib/core/notifications/device_token_source.dart`** (baru) — kontrak `DeviceTokenSource`
  dipisah dari implementasinya. `PushNotifications` yang mengimplementasikannya, jadi jalur
  pendaftaran (repository → `/api/v1/driver/devices` → `driver_devices`) **tidak berubah**.
- **Izin di momen yang tepat**: `AvailabilityController.setOnline(true)` meminta izin setelah
  Online berhasil — bukan saat aplikasi dibuka. Tidak di-`await`: dialog izin tidak boleh
  menahan/menggagalkan toggle Online.
- **Rotasi token ditangani**: `DeviceRegistrar` menyimak `tokenRefresh` dan mendaftar ulang, jadi
  driver yang lama tidak keluar-masuk tidak diam-diam berhenti menerima notifikasi. Langganannya
  dibatalkan saat keluar.
- **Aman tanpa konfigurasi**: `Firebase.initializeApp()` dibungkus try/catch; tanpa
  `google-services.json`, `isReady` tetap `false` → tidak ada token didaftarkan, tidak ada
  notifikasi, dan aplikasi berjalan seperti sebelumnya.
- **Android**: izin `POST_NOTIFICATIONS` + `RECEIVE_BOOT_COMPLETED`; plugin
  `com.google.gms.google-services` didaftarkan di `settings.gradle.kts` dengan `apply false` lalu
  diterapkan di `app/build.gradle.kts` **hanya bila** `google-services.json` ada — supaya build
  tanpa konfigurasi Firebase tetap mungkin (plugin ini menggagalkan build bila berkasnya hilang).
- **`.gitignore`**: `google-services.json` dan `GoogleService-Info.plist` diabaikan.

### Keputusan

1. **Implementasi tetap FCM** sesuai keputusan P23; jalur tanpa Firebase tidak dibangun berdampingan.
2. **Kontrak token dipisah** supaya inti `core/` tidak bergantung pada Firebase dan menggantinya
   kelak hanya menyentuh satu berkas implementasi.
3. **Router dibagikan lewat `AppRouting.router`** (diisi `ConnectApp`), karena ketukan notifikasi
   datang dari callback plugin tanpa `BuildContext`; router tetap satu instance.
4. **Ketukan hanya membuka beranda.** Beranda sudah mengambil snapshot tawaran saat dibuka, jadi
   tidak ada logika daftar tawaran kedua yang perlu ditambahkan.
5. **Izin diminta saat Online**, bukan saat aplikasi dibuka — permintaan yang beralasan lebih
   sering diterima, dan menolak izin tidak mengubah perilaku lama.

### Verifikasi

| Perintah | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (263 berkas) — backend tidak berubah di langkah ini |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 32 berkas, 323 uji lulus |
| `flutter analyze` | ✅ No issues found |
| `flutter test` | ✅ **101 lulus + 1 dilewati** — 3 uji kontrak di `test/push_notifications_test.dart` (id kanal & pemetaan payload ketukan) |

Catatan: `flutter build` Android/iOS **tidak** dijalankan di sini (butuh Android SDK/Xcode dan
konfigurasi Firebase). Perubahan Gradle dibuat **bersyarat** supaya build tanpa
`google-services.json` tetap berhasil.

Belum (R4c, tanpa perubahan kode): project Firebase — `android/app/google-services.json`,
`ios/Runner/GoogleService-Info.plist`, secret `FCM_SERVICE_ACCOUNT` — plus migrasi `0009` dan
deploy worker. Runbook langkah demi langkahnya (termasuk uji dan penanganan masalah) ada di
`docs/firebase_setup.md`.

---

## P25. Migrasi diterapkan, Worker di-deploy, dan FCM menyala di backend (1 Okt 2026)

Langkah rilis R4c: menjalankan apa yang selama P19–P24 sengaja ditahan di dokumen saja —
migrasi ke basis data, deploy Worker, dan mengisi kredensial push. **Tidak ada perubahan kode**
di entri ini; hasilnya murni keadaan runtime.

### Yang dikerjakan

1. **Migrasi `0007`–`0009` diterapkan** ke Postgres (Supabase, lewat `DATABASE_URL` di
   `admin_api/.env`). Ketiganya masih tertunda sebelum ini: `0007` (photo_key), `0008`
   (`offer_settings`), `0009` (`driver_devices`).
2. **Worker di-deploy** (`astro build && wrangler deploy`).
3. **`FCM_SERVICE_ACCOUNT` dipasang** sebagai secret Worker: kunci service account project
   `connect-317df`, dikirim sebagai **satu baris JSON** (`JSON.stringify` dari berkas unduhan)
   supaya `private_key` tidak perlu dipecah jadi variabel terpisah. `FCM_PROJECT_ID` sengaja
   **tidak** diisi — server membacanya dari `project_id` di JSON yang sama.
4. **`.gitignore` `admin_api` diperketat**: pola `*firebase-adminsdk*.json` supaya berkas kunci
   yang diunduh dari Firebase Console tidak pernah ikut ter-commit kalau disimpan di folder ini.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `drizzle.__drizzle_migrations` | ✅ 10 baris (migrasi 0–9); sesudahnya `driver_devices` + `offer_settings` ada |
| Baris seed `offer_settings` | ✅ `('default', 10000)` — radius bawaan 10 km |
| Tukar service account → access token | ✅ `oauth2.googleapis.com/token` 200 |
| Probe `projects/connect-317df/messages:send` (token palsu) | ✅ **400 `INVALID_ARGUMENT`** "registration token is not a valid FCM registration token" — artinya autentikasi, project, dan FCM HTTP v1 semuanya benar; hanya tokennya yang sengaja palsu |
| `wrangler secret list` | ✅ memuat `FCM_SERVICE_ACCOUNT` |
| Versi Worker aktif | ✅ `4bc2dd28-7ea7-4820-9bbe-a60de5c476fc` (dibuat saat secret dipasang, jadi secret sudah live) |
| `driver_devices` | 0 baris — wajar, aplikasi belum pernah jalan dengan Firebase aktif |

### Keputusan

1. **`FCM_PROJECT_ID` tidak diisi.** Nilainya sudah ada di dalam service account JSON; dua
   sumber untuk satu nilai hanya menambah tempat yang bisa tidak sinkron.
2. **`lib/firebase_options.dart` hasil `flutterfire configure` tidak dipakai.** Aplikasi tetap
   mengandalkan berkas native (`google-services.json` / `GoogleService-Info.plist`) yang sudah
   didaftarkan CLI ke project Xcode, persis seperti yang ditulis di runbook — jadi tidak ada
   sumber konfigurasi kedua yang bisa menyimpang.
3. **Kunci service account tetap di luar repo.** Berkas kunci yang dipakai di sini berada di
   `admin_api/` saat dipasang; polanya sekarang diabaikan git, tetapi tempat yang benar tetap
   di luar repo (mis. `~/secrets/`).

### Sisa pekerjaan (butuh manusia)

- **iOS**: unggah kunci APNs (`.p8` + Key ID + Team ID) ke Firebase Console — tanpa itu
  notifikasi iOS tidak akan sampai.
- **Uji perangkat**: jalankan `driver_app` di perangkat Android asli, nyalakan Online
  (dialog izin muncul di sini), lalu pastikan `driver_devices` bertambah dan notifikasi tiba
  saat aplikasi di latar belakang.

## P26. Saldo minimum Rp10.000 untuk Online + dipaksa Offline setelah perjalanan (1 Okt 2026)

Aturan produk: driver hanya boleh **Online** kalau saldo dompetnya minimal **Rp10.000**, dan
kalau setelah menyelesaikan perjalanan saldonya jatuh di bawah angka itu, server langsung
mematikan status Online-nya.

### Kenapa

Order tunai menagih biaya layanan ke **saldo driver**, dan penagihan itu baru terjadi di ujung
perjalanan. Sebelum aturan ini, driver bersaldo Rp 0 tetap bisa Online dan baru ditolak saat
menutup perjalanan — penumpang sudah diantar, order tidak bisa diselesaikan, dan perbaikannya
(top up) harus dilakukan dengan penumpang masih menunggu. Menahan Online sejak awal memindahkan
masalah itu ke saat driver bisa langsung memperbaikinya.

### Yang dikerjakan

1. **`admin_api/src/types/driver-money.ts`** — konstanta `DRIVER_MIN_BALANCE_TO_ONLINE = 10_000`,
   dan `DriverWalletDTO` mendapat `min_online_balance` (pola yang sama dengan `topup.min_amount`:
   angka aturannya hidup di server, aplikasi tidak menyalinnya).
2. **`admin_api/src/server/driver.service.ts`** — `setDriverAvailability()` menolak `is_online: true`
   dengan `DRIVER_BALANCE_TOO_LOW` (422) saat saldonya kurang; dan fungsi baru
   `forceOfflineWhenBalanceBelowMinimum()` yang dipanggil **setelah** transisi order ke
   `completed` berhasil (`order.service.ts`), bersyarat `is_online = true` supaya tidak menimpa
   keadaan yang lebih baru dan tidak mengirim event kedua.
3. **`admin_api/src/types/realtime.ts`** — event feed baru `driver.offline` (membawa saldo dan
   batasnya) yang disiarkan ke kanal tawaran driver, supaya aplikasi yang sedang membuka beranda
   tahu dan bukan hanya bingung karena tawaran berhenti datang.
4. **`driver_app`** — `DriverWallet.minOnlineBalance` + `belowOnlineMinimum`; `_OfflineHint` di
   beranda menyebut syaratnya **sebelum** sakelar ditekan; `AuthController.markOffline()` untuk
   event `driver.offline`; dan `ActiveOrderController` membaca ulang profil sekali begitu
   perjalanan selesai (kanal tawaran tertutup selama ada order, jadi event-nya tidak sampai).

### Keputusan

1. **Ditegakkan di satu tempat.** Baik aplikasi driver maupun halaman `/simulasi` lewat
   `setDriverAvailability()` yang sama — konsekuensinya, staf yang mengonlinekan driver bersaldo
   kurang di `/simulasi` juga ditolak dan harus menekan tombol top up di halaman itu dulu.
   Itu memang yang tertulis di komentar `updateSimulationDriver`: simulasi memakai aturan yang
   sama, bukan salinannya.
2. **Syaratnya diperiksa hanya saat menyala.** Driver yang sudah Online lalu saldonya terpakai
   tidak dicabut dari sesinya saat itu; yang dicegah adalah *memulai* sesi. Pemaksaan Offline
   hanya terjadi pada momen perjalanan selesai.
3. **Aplikasi tidak menghitung ulang aturannya.** Sakelar Online sengaja tidak dimatikan di
   klien: penolakannya datang dari server (`DRIVER_BALANCE_TOO_LOW`) dan tampil sebagai snackbar.
   Yang dilakukan klien hanyalah *menjelaskan* syaratnya lebih dulu lewat `min_online_balance`.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (264 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 33 berkas / **329 uji** (`tests/unit/driver-online-balance.test.ts` baru: 6 uji) |
| `flutter analyze` (`driver_app`) | ✅ No issues found |
| `flutter test` (`driver_app`) | ✅ **105 lulus** + 1 dilewati (4 uji baru: batas saldo + parsing `driver.offline`) |

## P27. Foto profil driver diatur admin + dokumen terverifikasi tidak lagi ditampilkan (1 Okt 2026)

Dua aturan produk yang keduanya menyentuh tab **Profil** di `driver_app`:

1. driver **tidak boleh** mengganti fotonya sendiri — yang memasangnya admin lewat dashboard;
2. dokumen yang sudah terverifikasi **tidak ditampilkan lagi**, dan kalau ketiganya sudah
   terverifikasi, bagian "Dokumen" hilang sama sekali.

### Kenapa

Foto profil dipakai penumpang untuk mencocokkan orang yang datang dengan yang terdaftar, jadi
ia bagian dari verifikasi identitas — bukan hiasan yang pantas diganti sendiri. Pada dokumen,
baris yang sudah terverifikasi tidak menyisakan apa pun untuk dikerjakan driver; menampilkannya
hanya menyediakan tombol "Ganti" yang justru **membatalkan** verifikasinya (`uploadDocument`
mereset `verified_at` di server).

### Yang dikerjakan

1. **`admin_api/src/pages/api/v1/driver/me/photo.ts`** — `POST`/`DELETE` tidak lagi menyimpan
   apa pun; keduanya membalas `403 DRIVER_PHOTO_ADMIN_ONLY`. Rutenya tetap ada (bukan `404`)
   supaya aplikasi versi lama mendapat penjelasan, bukan kegagalan yang tidak bisa dijelaskan.
   `GET` tidak berubah: aplikasi masih perlu menampilkan fotonya saat bucket belum punya alamat
   publik.
2. **`admin_api/src/server/driver.service.ts`** — `setDriverPhotoByStaff()` /
   `removeDriverPhotoByStaff()`: pembungkus tipis di atas `updateDriverPhoto()`/
   `removeDriverPhoto()` yang menambahkan **audit** (`driver.update_photo`,
   `driver.remove_photo`). Yang dicatat `has_photo: true/false`, bukan kunci objeknya.
3. **`admin_api/src/pages/api/dashboard/drivers/[id]/photo.ts`** (baru) — unggah (multipart,
   field `photo`) dan hapus (`action=remove`) oleh staf, di balik izin `driver:update_photo`.
   Rute terpisah dari `[id].ts` karena body hanya boleh dibaca sekali dan kedua bentuk body itu
   saling meniadakan; izinnya juga berbeda dari aksi status/dokumen. Formnya ditambahkan di
   kartu identitas `dashboard/drivers/[id].astro`.
4. **`driver_app`** — `uploadPhoto`/`deletePhoto` dihapus dari `DriverRepository` (termasuk
   `pickProfilePhoto`), dan `DriverAvatar` kehilangan `onTap` supaya tidak ada layar yang bisa
   memasang aksi tulis lagi. Kartu identitas kini menyebut "Foto profil diatur admin".
5. **`DocumentUploadCard`** — hanya menampilkan jenis yang masih bisa dikerjakan (belum ada
   berkas, belum terverifikasi, atau ditolak); tiga jenis tetap tampil selama belum ada
   berkasnya supaya driver baru masih punya tombol unggah pertamanya. Kalau tidak ada satu pun
   yang tersisa, kartunya mengembalikan `SizedBox.shrink()` — termasuk judulnya, bukan kotak
   kosong.

### Keputusan

1. **Penolakan dilakukan di server, bukan hanya disembunyikan di aplikasi.** Menghapus
   tombolnya saja akan menyisakan endpoint yang bisa dipanggil siapa saja yang punya token
   driver; satu-satunya cara aturan ini benar-benar berlaku adalah menolaknya di tempat datanya
   berubah.
2. **`driver:update_photo` memakai `driver:*`.** Ops sudah memegang `driver:*` (mereka yang
   memverifikasi dokumen dan menerima keluhan), jadi tidak ada peran baru yang perlu dibuat;
   finance dan support tetap tidak bisa.
3. **Halaman dashboard tetap menampilkan dokumen yang sudah diverifikasi.** Menyembunyikannya di
   sana menghapus bukti apa yang pernah diperiksa; yang disembunyikan adalah versi di sisi
   driver, karena hanya di sana tidak ada lagi yang bisa dikerjakan.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (266 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 34 berkas / **332 uji** (`driver-photo-staff.test.ts` baru: 2 uji; 1 uji izin di `rbac.test.ts`) |
| `flutter analyze` (`driver_app`) | ✅ No issues found |
| `flutter test` (`driver_app`) | ✅ **104 lulus** + 1 dilewati |

## P28. Sinkronkan top up: saldo terlihat berubah + driver dikabari lewat push (1 Okt 2026)

Laporan dari pemakaian: di `/dashboard/topups`, menekan **Sinkronkan** memunculkan pesan hijau
"pembayaran diterima", tetapi saldo driver tetap nol.

### Yang ditemukan lebih dulu

Jalur kreditnya **sudah benar**: `syncDriverTopUp` menanyakan status ke Midtrans lalu
menyerahkannya ke `settleDriverTopUpFromNotification` — jalur yang sama dengan webhook — dan di
situ saldo ditambah lewat `applyDriverMutation`. Yang tidak ada adalah **cara melihat dan
mengabarkan** hasilnya: daftar top up tidak punya kolom saldo, dan aplikasi driver tidak punya
cara tahu bahwa saldonya berubah tanpa dibuka ulang oleh pemiliknya. Ini dibuat sebagai
`tests/unit/driver-topup-sync.test.ts` sebelum perubahan apa pun: tiga uji yang memastikan
pernyataan update dompet benar-benar dijalankan, dan tetap hijau sesudahnya.

### Yang dikerjakan

1. **Notifikasi push "saldo bertambah"** — `notifyDriverTopUpCredited()` di `push.service.ts`,
   dipanggil dari `settleDriverTopUpFromNotification` setelah saldo bertambah. Kanal Android
   baru `connect_wallet` supaya mematikan notifikasi tawaran tidak mematikan kabar uang. Isi
   `data`-nya memuat `amount` dan `balance`.
2. **`driver_app` menyegarkan dompet saat kabar itu tiba** — `PushNotifications.walletUpdated`
   disimak `walletProvider` (reaksi atas satu peristiwa, bukan pembacaan berkala), dan ketukan
   notifikasi membuka layar dompet. `main.dart` sekarang meng-override
   `pushNotificationsProvider` dengan instance yang sudah diinisialisasi — tanpa itu, dompet
   mendengarkan instance kedua yang tidak pernah menerima pesan FCM.
3. **Kolom "Saldo driver"** di `/dashboard/topups` (saldo terkini, left join ke `driver_wallets`)
   supaya hasil Sinkronkan langsung terlihat, ditambah `driver_balance` di `DriverTopUpAdminDTO`.
4. **Pengiriman push dipisah dari jenis notifikasinya** — `sendDriverPush`/`dispatchDriverPush`
   sekarang dipakai bersama oleh notifikasi tawaran dan dompet; `notifyDriversOfferAvailable`
   tinggal menyusun isi pesannya.

### Perbaikan yang menemani

1. **Status gateway dibandingkan tanpa peduli huruf besar/kecil.** Dokumentasi status API
   Midtrans memuat contoh `PENDING` bersamaan dengan `pending`; tanpa normalisasi, status yang
   sudah lunas bisa jatuh ke cabang `unmapped` dan saldo tidak bertambah (uangnya sudah masuk).
2. **`applied: false` tidak lagi dilaporkan sebagai `credited`.** Kalau baris ledger untuk niat
   itu sudah ada, saldonya **tidak** bergerak — dulu hasilnya tetap "credited" sehingga staf
   melihat pesan sukses untuk uang yang tidak masuk. Sekarang hasilnya `already_settled` dengan
   alasan `ledger_already_applied`.
3. **Tanpa kredensial FCM, daftar perangkat tidak lagi dibaca.** Pengiriman tawaran yang pasti
   tidak terjadi tidak perlu menyentuh basis data lebih dulu.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (267 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 35 berkas / **336 uji** (`driver-topup-sync.test.ts` baru: 3 uji; 1 uji baru di `push.service.test.ts`) |
| `flutter analyze` (`driver_app`) | ✅ No issues found |
| `flutter test` (`driver_app`) | ✅ **105 lulus** + 1 dilewati |

### Sisa yang butuh manusia

- **Notifikasi tetap belum bisa benar-benar terkirim** sampai `MIDTRANS_SERVER_KEY` di Worker
  berisi *server key* (bukan client key): tanpa itu, Sinkronkan gagal dengan
  `PAYMENT_GATEWAY_AUTH_FAILED` lebih dulu, dan tidak ada yang dikreditkan untuk dikabarkan.
- `driver_devices` masih kosong (belum ada perangkat asli yang mendaftar), jadi pengiriman push
  belum pernah teruji di perangkat.

## P29. Notifikasi driver belum muncul — tiga sebab yang diperbaiki (1 Okt 2026)

### Sebab 1: perangkat hanya didaftarkan saat masuk/daftar

`DeviceRegistrar.register()` dipanggil dari `signIn()` dan `register()` saja. Driver yang
sesinya dipulihkan dari storage — atau yang sudah masuk **sebelum** fitur notifikasi ada — tidak
pernah mendaftarkan tokennya, sehingga `driver_devices` tetap kosong. Gejalanya persis
"notifikasi tidak muncul" tanpa satu pun galat: server memang tidak punya alamat tujuan.

→ `restore()` sekarang ikut mendaftarkan perangkat.

### Sebab 2: izin notifikasi menempel pada keberhasilan menyalakan Online

`if (online) unawaited(_push.requestPermission())` diletakkan **setelah** server menyetujui
Online. Menyalakan Online bisa ditolak — dan sejak aturan saldo minimum (P26) penolakan itu
justru jadi keadaan normal untuk driver baru — sehingga dialog izin tidak pernah muncul.
Akibatnya Android 13+ membuang setiap notifikasi tanpa galat, dan tak ada yang bisa dilihat.

→ Permintaan izin dipindahkan ke **awal** `setOnline()`: yang memicunya adalah niat driver,
bukan hasil permintaan ke server.

### Sebab 3: build rilis tidak punya izin jaringan

Template Flutter hanya menaruh `android.permission.INTERNET` di manifest `debug` dan `profile`
(diverifikasi langsung di template SDK: `packages/flutter_tools/templates/app/android.tmpl/…`).
Build rilis karena itu tidak punya izin jaringan sama sekali — `flutter run` normal, rilis diam-
diam gagal.

→ `INTERNET` dideklarasikan di `driver_app/android/app/src/main/AndroidManifest.xml`.

### Ditambah supaya bisa dilihat, bukan ditebak

- **Kolom “Perangkat notifikasi”** di detail driver (`/dashboard/drivers/{id}`) + field
  `registered_devices` di `DriverDetailDTO`: nol berarti server tidak punya tujuan notifikasi,
  jadi penyebabnya pasti di aplikasi — bukan di pengiriman.
- **Urutan pemeriksaan tertulis** di `docs/phase2_notifikasi.md` §3, termasuk dua sebab yang
  belum bisa diperbaiki dari sisi kode: driver harus **top up dulu** sebelum bisa Online (tanpa
  Online tidak ada tawaran yang dikirim), dan `MIDTRANS_SERVER_KEY` masih perlu diperbaiki.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (267 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 35 berkas / **336 uji** |
| `flutter analyze` (`driver_app`) | ✅ No issues found |
| `flutter test` (`driver_app`) | ✅ **109 lulus** + 1 dilewati (`device_registrar_test.dart` baru: 4 uji) |

## P30. Tombol “Tes notif” di halaman simulasi (1 Okt 2026)

### Masalahnya

“Notifikasi tidak muncul” tidak bisa dijawab dari aplikasi: tidak ada galat di mana pun, dan
penyebabnya ada di empat tempat yang berbeda — kredensial FCM di server, perangkat yang belum
terdaftar, izin notifikasi yang belum diberikan, atau pengiriman yang ditolak. Satu-satunya cara
menguji adalah menunggu order sungguhan muncul, yang sekaligus mencampur banyak variabel
(driver harus Online, saldo cukup, di dalam radius, dan seterusnya).

### Jalannya

- **`notifyDriverTestPush`** (`push.service.ts`) — satu notifikasi ke kanal tawaran
  (`connect_orders`), `data.type = "diagnostic.push_test"`. Mengembalikan `DriverPushResult`
  **apa adanya**, karena justru di situ nilai diagnostiknya.
- **`sendSimulationTestPush`** (`simulation.service.ts`) — memastikan driver ada, mengirim, lalu
  mencatat audit `driver.push_test` (termasuk saat belum dikonfigurasi — itu justru jawabannya).
- **`POST /api/v1/admin/simulation/drivers/[id]/notify`** — di balik izin `simulation:run`.
- **Tombol “Tes notif”** di setiap baris armada `/simulasi`, dengan balasan yang menunjuk sebab:
  kredensial FCM belum diisi → “belum punya kredensial FCM”; `device_count = 0` → “belum punya
  perangkat notifikasi terdaftar”; `delivered < device_count` → “hanya terkirim ke N dari M”.
- **`diagnostic.push_test`** ditambahkan ke `pushTapTargetFor` di `driver_app`, supaya ketukan
  notifikasi uji juga membuktikan jalur ketukannya hidup.

Notifikasi ini **hanya** membuktikan sisi server → perangkat. Driver yang belum bisa Online
(tanpa saldo, tanpa izin) tidak akan menerima tawaran sungguhan walau tes ini hijau.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (268 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 35 berkas / **343 uji** (4 uji baru di `push.service.test.ts`, 3 di `simulation-driver.test.ts`) |
| `flutter analyze` (`driver_app`) | ✅ No issues found |
| `flutter test` (`driver_app`) | ✅ **110 lulus** + 1 dilewati (1 uji baru) |

## P31. Jendela tawaran 15 detik benar-benar 15 detik + driver yang tidak ACC tidak ditawari lagi (2 Okt 2026)

### Kenapa

Dua perilaku yang diminta pengguna:

1. kalau order **tidak di-ACC dalam 15 detik**, order dialihkan ke driver lain;
2. driver yang **tidak meng-ACC tidak ditawari lagi** untuk order itu.

Infrastruktur gelombangnya sudah ada (fase 3.1), tetapi dua celah membuat perilakunya tidak
terjadi:

- **Waktu**: gelombang hanya dilanjutkan oleh Cron Trigger Cloudflare, yang **minimumnya satu
  menit**. Jendela 15 detik di `order_offers.expires_at` tidak pernah ditegakkan tepat waktu —
  order baru dialihkan hingga \~60 detik kemudian.
- **Jalur lolos**: `GET /driver/orders/available` dan fallback siaran radius **tidak** menyaring
  driver yang sudah pernah ditawari, jadi driver yang tidak meng-ACC tetap melihat order itu di
  daftar (dan pada fallback, ditawari ulang). Kartu di aplikasi driver juga tidak dihapus saat
  tawarannya kedaluwarsa.

### Yang diperbaiki

- **Alarm Durable Object per order** (`src/realtime/order-channel.ts`): `scheduleOfferDeadline(at)`
  menyetel `ctx.storage.setAlarm` di `expires_at`; `alarm()` menjalankan
  `advanceOrderOfferFromAlarm(orderId)` lalu mengulang alarm untuk gelombang berikutnya. DO order
  sudah satu per order, jadi tidak ada instance baru. Keputusan gelombang dipisah murni di
  `src/lib/offer-advance.ts` (`planOfferAdvance`), dipakai baik oleh alarm maupun cron
  (`runOfferScheduler` tetap sebagai jaring pengaman).
- **Pemberitahuan kedaluwarsa** (`notifyExpiredOffers`): driver yang tawarannya habis menerima
  `order.removed` di feed-nya, sehingga kartunya hilang — tidak lagi tombol yang tidak akan berhasil.
- **Saringan "jangan tawarkan lagi"** di tiga jalur: gelombang terarah (sudah ada), **fallback
  siaran radius** (`broadcastOrderOfferAvailable`), dan **snapshot** `listAvailableOrdersForDriver`
  (kini menerima `driverId` dan memakai `notExists` pada `order_offers`).
- **Alarm dibatalkan** saat order dapat driver/dibatalkan (`clearOrderOfferDeadline`) di ACC,
  penugasan staf, dan pembatalan.
- `recordOfferWave`/`startOrderOfferWave` mengembalikan `expiresAt` supaya alarm dapat dijadwalkan
  dari sumber waktu yang sama dengan baris tawaran (`offerExpiryAt`).

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (284 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 42 berkas / **394 uji** (6 uji baru di `offer-advance.test.ts`) |
| `bun run build` | ✅ sukses (entry Worker + Durable Object terbundel) |

## P32. Tombol Tolak + kartu tawaran benar-benar hilang setelah jendelanya lewat (2 Okt 2026)

### Kenapa

Setelah P31, dua hal masih kurang dari sisi pengguna:

1. **Tidak ada tombol Tolak** di bagian "order di sekitar" aplikasi driver; driver hanya bisa
   diam atau menunggu kartunya hilang sendiri.
2. **Kartu tidak hilang setelah 15 detik** (dilaporkan masih ada setelah 30 menit). Penyebabnya
   dua: backend P31 belum di-deploy, **dan** payload tawaran tidak pernah membawa batas waktu —
   jadi aplikasi tidak punya cara menghilangkan kartu sendiri saat event penghapusan terlambat.

### Yang ditambahkan

- **Endpoint `POST /api/v1/orders/{id}/decline`** (`driverDeclineOrder`): order tidak berubah
   status (menolak bukan membatalkan). `recordOfferDeclinedOrExcluded` mencatat penolakan —
   tawaran gelombang aktif `offered → declined` dengan penalti menolak (sekali, idempoten);
   kalau tidak ada tawaran aktif, cukup insert penanda `declined` (wave 0) supaya driver itu
   tidak ditawari lagi, **tanpa penalti**. Lalu `publishOrderOfferRemovedForDriver` menghapus
   kartunya dari feed driver tersebut.
- **`expires_at` di payload `order.available`** (`ChannelOrderOffer` + `toOffer`), sehingga
   aplikasi driver bisa menghitung mundur dan menghilangkan kartu tepat waktu — server tetap
   penentu utama (alarm + `order.removed`), ini hanya jaring pengaman tampilan.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (286 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 43 berkas / **398 uji** (4 uji baru di `driver-decline-order.test.ts`) |
| `bun run build` | ✅ sukses |
| `flutter analyze` / `flutter test` (`driver_app`) | ✅ bersih / **140 lulus** (9 uji baru di `offer_decline_test.dart`) |

## P33. Lama waktu driver menerima order bisa diatur dari dashboard (2 Okt 2026)

### Kenapa

Jendela tawaran (`offer_settings.offer_window_seconds`) sudah dipakai penegakan kedaluwarsa
alarm (P31/P32), tetapi nilainya hanya bisa diubah lewat SQL. Operator perlu menyesuaikannya
sendiri — 15 detik terlalu pendek untuk jam sibuk — tanpa menunggu deploy.

### Yang ditambahkan

- **`getOfferWindowSeconds()` / `getOfferWindowSetting()`** di `src/server/settings.service.ts`:
  pembacaan nilai efektif (fallback ke `DEFAULT_OFFER_ALLOCATION.window_seconds`) dan pembacaan
  nilai + siapa/kapan untuk UI. Satu-satunya jalur baca, sehingga alarm (`offerExpiryAt`) dan
  dashboard tidak pernah memakai angka berbeda.
- **`setOfferWindowSeconds()`**: validasi `5 ≤ dtk ≤ 120` → `OFFER_WINDOW_INVALID` (422) sebelum
  menyentuh basis data, upsert `ON CONFLICT DO UPDATE` (menyertakan `radius_meters` karena kolom
  itu NOT NULL tanpa default saat baris dibuat), dan `recordAudit` (`settings.update`,
  `offer_settings`, nilai lama → baru). Batas di `DRIVER_OFFER_WINDOW_MIN_SECONDS` /
  `DRIVER_OFFER_WINDOW_MAX_SECONDS` (`src/types/orders.ts`).
- **Endpoint `POST /api/dashboard/settings/window`** (`src/pages/api/dashboard/settings/window.ts`)
  meniru alur radius: `assertPermission('settings:update')` → `offerWindowSchema` → simpan →
  redirect. Penolakan izin dicatat `permission.denied`.
- **Kartu "Lama waktu driver menerima order"** di `src/pages/dashboard/settings/index.astro`:
  menampilkan nilai + kapan terakhir diubah, form detik dengan batas yang sama, dan pesan bahwa
  perubahan berlaku untuk tawaran berikutnya.
- Pesan `settings.window_updated` dan `OFFER_WINDOW_INVALID` di `src/lib/flash.ts`.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (287 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 43 berkas / **402 uji** (4 uji baru di `offer-settings.test.ts`) |

## P34. Profil penumpang bisa diubah dari aplikasi (2 Okt 2026)

### Kenapa

Layar Pengaturan di `customer_app` punya baris **Profil** yang belum menuju apa pun, dan
`GET /api/v1/me` hanya bisa dibaca. Nama yang salah ketik saat mendaftar — atau nomor telepon
yang berganti — tidak bisa diperbaiki sendiri oleh pengguna.

### Yang ditambahkan

- **`updateCustomerProfileSchema`** (`src/schemas/auth.ts`): nama 3–80 karakter dan telepon
  dengan pola yang sama seperti pendaftaran. **Email tidak ikut** — ia identitas masuk, dan
  menggantinya adalah alur lain yang butuh verifikasi alamat baru.
- **`updateCustomerProfile()`** (`src/server/auth.service.ts`): menolak `PHONE_TAKEN` (409) bila
  nomornya dipakai akun lain — dicek dengan `ne(users.id, …)` supaya menyimpan nomor yang tidak
  berubah tidak ditolak sendiri. Baris yang sudah tidak ada → `401`.
- **`PATCH /api/v1/me`** di `src/pages/api/v1/me.ts`: `requireCustomer` → `readJsonBody` →
  `parseWithSchema` → service. Balasannya profil yang **sudah diperbarui**, bukan `{ ok: true }`,
  supaya aplikasi tidak perlu permintaan kedua hanya untuk menampilkan hasilnya.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (288 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 44 berkas / **404 uji** (2 uji baru di `customer-profile-update.test.ts`) |

## P35. Penumpang bisa mengisi saldo ConnectPay (2 Okt 2026)

### Kenapa

Driver sudah bisa top up saldo lewat `POST /api/v1/driver/wallet/topup` (P8/P12), tetapi
penumpang belum: satu-satunya cara menambah saldo ConnectPay adalah lewat aksi staff. Padahal
saldo penumpang sudah dipakai untuk membayar perjalanan, jadi alur isi saldo mandiri adalah
pelengkap yang wajar — dan memang sudah ditandai sebagai pekerjaan berikutnya di
`customer_app/PROGRESS.md`.

### Yang ditambahkan

- **Tabel `customer_topup_intents`** (`src/db/schema/customer-money.ts`): satu baris = satu
  niat isi saldo, `order_id` tagihan adalah id barisnya. Indeks `customer_topup_user_idx` dan
  `customer_topup_status_idx`. Migrasi `drizzle/0013_customer_topup_intents.sql` +
  `drizzle/meta/0013_snapshot.json`; `schema/index.ts` mengekspor `./customer-money`.
  **Belum dijalankan ke DB dev** — `bun run db:migrate` perlu dijalankan sebelum alur ini hidup.
- **`CustomerWalletDTO` / `CustomerTopUpIntentDTO` + batas nominal** (`src/types/customer-money.ts`):
  `CUSTOMER_TOPUP_MIN_AMOUNT` 10.000, `CUSTOMER_TOPUP_MAX_AMOUNT` 1.000.000, dan status
  `pending|paid|expired|failed`. Aturan nominal ikut dikirim di `topup` supaya aplikasi tidak
  menyalin angkanya.
- **`customer-topup.service.ts`**: `getCustomerWallet`, `createCustomerTopUp` (baris dulu,
  tagihan Midtrans kemudian — supaya kegagalan tagihan meninggalkan baris `failed` yang bisa
  ditelusuri), `getCustomerTopUp` (hanya milik pemanggil), dan
  `settleCustomerTopUpFromNotification`. Penambahan saldo tetap lewat `creditWallet` di
  `payment.service.ts` — jalur uang yang sama dengan top up lain.
- **Idempotensi dari klaim baris, bukan ledger.** `wallet_ledger` penumpang belum punya indeks
  unik `(ref_order_id, reason)`, jadi urutannya: verifikasi tanda tangan Midtrans → cocokkan
  nominal dengan tagihan kita → klaim `pending`→`paid` (satu pernyataan bersyarat) → baru
  `creditWallet`. Bila `creditWallet` melempar, status dikembalikan ke `pending` supaya
  notifikasi ulang bisa memprosesnya lagi; saldo tidak pernah bertambah dua kali.
- **Endpoint** `GET /api/v1/wallet` (saldo + aturan top up), `POST /api/v1/wallet/topup`
  (rate limit `customer:topup:<id>` 10/60 dtk), dan `GET /api/v1/wallet/topup/{id}`.
- **Webhook `src/pages/api/v1/webhooks/midtrans.ts`** disesuaikan: menyelesaikan niat driver
  lebih dulu, lalu niat penumpang (pindah hanya bila hasilnya `NOT_FOUND`); `order_id` yang
  tidak dikenal tetap dibalas `200 {outcome:'ignored'}` supaya gateway tidak mengulanginya.
- **`TOPUP_EXPIRY_MINUTES`** dipindah menjadi konstanta privat di `payment-gateway.service.ts`:
  kedaluwarsa tagihan kini dibagi dua alur (driver & penumpang), dan tidak ada alasan
  mengekspornya lewat `types/driver-money.ts` lagi.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (296 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 45 berkas / **409 uji** (5 uji baru di `customer-topup.test.ts`: saldo bertambah sekali saat settlement, `pending` diabaikan tanpa menyentuh DB, klaim kedua `already_settled`, nominal tak cocok ditolak, tanda tangan palsu ditolak sebelum DB) |
| `bun run db:migrate` (migrasi `0013`) | ⏳ **belum dijalankan** — perlu dijalankan ke DB dev |

## P36. Halaman top up punya tab Driver | Penumpang (2 Okt 2026)

### Kenapa

Halaman `/dashboard/topups` hanya menampilkan antrean top up driver. Setelah penumpang bisa
mengisi saldo sendiri (P35), antrean itu jadi dua sumber yang sama-sama butuh tindakan staf —
tetapi tidak ada tempat melihat yang sisi penumpang, dan penanda sidebar hanya menghitung
driver. Halaman yang sama diperluas dengan tab, bukan dibuat kedua, supaya staf melihat kedua
antrean dari satu tempat.

### Yang ditambahkan

- **Sisi staf top up penumpang** di `src/server/customer-topup.service.ts`:
  `toCustomerTopUpAdminDTO`, `listCustomerTopUpIntents` (inner join `users`, left join `wallets`
  supaya penumpang tanpa baris dompet tetap tampil), `syncCustomerTopUp`, dan
  `countPendingCustomerTopUps`. `syncCustomerTopUp` memakai jalur settlement yang sama dengan
  notifikasi sungguhan (`settleCustomerTopUpFromNotification`) — bukan saldo langsung.
- **`CustomerTopUpAdminDTO`** (`src/types/customer-money.ts`) + **`customerTopupAdminQuerySchema`**
  (`src/schemas/customer-money.ts`): status & `user_id` sebagai filter.
- **Endpoint `POST /api/dashboard/customer-topups/[id]`** — kembar dengan endpoint driver;
  audit `customer.topup_sync` (ditambahkan ke `AUDIT_ACTIONS`) + label di `order-status.ts`.
- **Tab Driver | Penumpang** di `src/pages/dashboard/topups/index.astro`, dipilih lewat `?kind=`
  (tanpa `kind` tetap driver, jadi tautan lama tidak rusak). Baris kedua tab dinormalkan ke satu
  bentuk sehingga tabel, filter, dan paginasi ditulis sekali. Pemetaan status dipakai bersama
  (`CUSTOMER_TOPUP_STATUS_PRESENTATION` menunjuk objek driver) karena statusnya identik.
- **Penanda sidebar** (`DashboardLayout.astro`) menjumlah antrean driver + penumpang; judul nav
  berubah dari "Top up driver" menjadi "Top up". Pesan flash `customer.topup_*` ditambahkan.
  Halaman detail penumpang menaut ke `?kind=customer&user_id=…` seperti detail driver menaut ke
  `?driver_id=…`, jadi riwayat saldo di sana bisa ditelusuri lebih jauh.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (297 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 45 berkas / **414 uji** (5 uji baru: penggabungan identitas penumpang, saldo nol saat dompet belum ada, hitungan antrean, penolakan sinkronisasi niat final, aturan top up dari dompet) |
| `bun run build` | ✅ sukses |

## P37. Riwayat isi saldo penumpang + kabar saldo lewat push (2 Okt 2026)

### Kenapa

Penumpang bisa mengisi saldo (P35), tetapi tidak punya tempat melihat riwayatnya, dan tidak
punya cara tahu saldonya bertambah saat aplikasi di latar belakang — mis. admin menekan
**Sinkronkan** di dashboard. Keduanya ditutup di sini, dengan pola yang sudah dipakai driver:
riwayat dari satu endpoint berkursor, dan kabar saldo lewat **push** (bukan polling, §5.3).

### Yang ditambahkan

- **Riwayat isi saldo** `listCustomerTopUps` (`customer-topup.service.ts`) + `GET /api/v1/wallet/topups`:
  hanya niat milik pemanggil (filter dari token, bukan kueri), terbaru dulu, berkursor.
- **Tabel `customer_devices`** (`db/schema/devices.ts`) + migrasi `drizzle/0014_customer_devices.sql`
  + snapshot. Kunci uniknya **token**, sama seperti `driver_devices`: satu pemasangan aplikasi
  menunjuk satu penumpang. **Belum dijalankan** ke DB dev.
- **`device.service.ts`**: `registerCustomerDevice` (upsert), `removeCustomerDevice`,
  `listCustomerDeviceTokens`.
- **`POST`/`DELETE /api/v1/devices`** — kembar dengan endpoint driver; bentuk permintaannya
  dipakai bersama lewat `schemas/devices.ts` (driver kini mengalias skema yang sama).
- **`push.service.ts`**: pengiriman FCM disatukan ke `sendPushToToken` (dipakai driver &
  penumpang) dan `notifyCustomerTopUpCredited`. Dipanggil **best-effort** dari penyelesaian top
  up, di luar blok rollback — kegagalan push tidak boleh memutar balik saldo yang sudah bertambah.
  `data.type = "wallet.topup_credited"` membawa nominal & saldo barunya.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (301 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 46 berkas / **422 uji** (7 uji baru: riwayat memetakan niat ke DTO, perangkat penumpang upsert/hapus/token, dan 3 uji push penumpang) |
| `bun run build` | ✅ sukses |
| `bun run db:migrate` (migrasi `0013` & `0014`) | ⏳ **belum dijalankan** — perlu dijalankan ke DB dev |

## P38. Satu tagihan top up berjalan per pengguna (2 Okt 2026)

### Kenapa

Aplikasi penumpang dan driver bisa mengajukan tagihan baru walau tagihan sebelumnya masih
menunggu pembayaran. Akibatnya ada dua tagihan berjalan untuk satu maksud yang sama: pengguna
bisa membayar keduanya, dan tidak ada yang tahu mana yang harus dipakai. Yang dilaporkan dari
lapangan lebih jauh lagi — setelah meninggalkan halaman pembayaran lalu membukanya lagi,
yang tampil adalah formulir nominal baru, padahal tagihan lama masih hidup di gateway.

### Yang ditambahkan

- **`getActiveCustomerTopUp` / `getActiveDriverTopUp`** — niat `pending` yang **belum lewat
  `expires_at`**, terbaru dulu. Definisi "masih menunggu" sengaja menyertakan jam, bukan hanya
  status: baris yang sudah kedaluwarsa tetap `pending` di database (notifikasi terlambat harus
  tetap bisa menambah saldo) tetapi tidak boleh memblokir tagihan baru.
- **`createCustomerTopUp` / `createDriverTopUp` menolak tagihan kedua** dengan
  `422 TOPUP_ALREADY_PENDING`, membawa niat yang sudah ada di `details.intent` supaya aplikasi
  bisa langsung menampilkannya. Penolakannya terjadi **sebelum** baris/tagihan apa pun dibuat.
- **`GET /api/v1/wallet/topup/active`** dan **`GET /api/v1/driver/wallet/topup/active`** —
  `{ intent: … | null }`. Dipanggil sekali saat layar top up dibuka (bukan berkala, §5.3),
  supaya yang tampil adalah tagihan yang sudah ada beserta tombol membukanya lagi.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (304 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 48 berkas / **434 uji** (12 uji baru: 4 penumpang + 4 driver — penolakan tagihan kedua, pembacaan niat berjalan, `null` saat tidak ada, dan niat kedaluwarsa tidak lagi dianggap menunggu; plus 4 uji `midtrans-webhook.test.ts` untuk pemilihan tabel notifikasi) |
| `bun run build` | ✅ sukses |

### Catatan: webhook notifikasi sudah ada, kini dijaga uji

`POST /api/v1/webhooks/midtrans` sudah menjadi jalur otomatis yang menambah saldo saat
Midtrans melaporkan pembayaran **settlement** (atau `capture` dengan `fraud_status: accept`):
satu endpoint melayani dua tabel — niat driver dulu, lalu niat penumpang — dan keduanya
memakai jalur klaim `pending → paid` yang sama (P35). Yang ditambahkan di sini hanya
`tests/unit/midtrans-webhook.test.ts` (4 uji), karena pemilihan tabel itu bagian paling mahal
kalau salah: notifikasi penumpang yang gagal dicocokkan berarti saldo tidak pernah bertambah,
sedangkan tanda tangan yang salah yang ikut jatuh ke tabel kedua akan berakhir `ignored` alih-
alih dicoba ulang. Agar benar-benar berjalan di produksi, tiga hal masih perlu disiapkan:
jalankan migrasi `0013` & `0014`, pastikan `MIDTRANS_SERVER_KEY` adalah **server key** (bukan
client key), dan pasang alamat notifikasi `https://<host-worker>/api/v1/webhooks/midtrans` di
dashboard Midtrans (Settings → Configuration → Payment Notification URL).

## P39. Link pembayaran Midtrans per order di dashboard (2 Okt 2026)

### Kenapa

Halaman order menampilkan metode bayar, tetapi staf tidak punya cara memberi penumpang halaman
pembayaran Midtrans untuk order tertentu. Nominalnya pun harus diambil dari order, bukan
diketik ulang — angka yang diketik staf adalah sumber selisih yang paling mudah terjadi.

### Yang ditambahkan

- **Kolom `orders.payment_url`** + migrasi `drizzle/0015_orders_payment_url.sql`. Tautannya
  disimpan per order supaya staf bisa mengirim tautan yang sama berulang kali.
- **`createOrderPaymentCharge`** (`payment-gateway.service.ts`) — pengiriman Snap disatukan ke
  `createSnapCharge` privat; `createTopUpCharge` (60 menit) dan link order (24 jam) hanya berbeda
  umur dan pesan "belum dikonfigurasi", bukan cara memanggil Snap-nya.
- **`createOrderPaymentLink` / `getOrderPaymentLink`** (`payment.service.ts`): membuat tagihan
  senilai **total order** lalu menyimpan `redirect_url`-nya. Order `completed`/`cancelled`
  ditolak (`ORDER_PAYMENT_NOT_ALLOWED`); membuat ulang menimpa tautan lama supaya tidak ada dua
  tautan hidup untuk satu order.
- **Aksi dashboard `payment_link`** (`POST /api/dashboard/orders/[id]`) dengan izin
  `payment:link` (finance/admin — bukan `order:*` milik ops, karena ini membuat tagihan nyata)
  dan audit `order.payment_link`. Tautannya sengaja **tidak** dicatat di audit log: ia memuat
  token Snap yang masih bisa dibayar, dan audit log dibaca lebih banyak orang.
- **Halaman `/dashboard/orders/[id]`**: bagian "Tarif dan pembayaran" menampilkan tautannya
  (bisa dibuka) dan tombol **Buat link Midtrans** / **Buat ulang link Midtrans**.
- `payment_url` **tidak** ikut `OrderDetailDTO`: DTO itu dipakai aplikasi penumpang/driver, dan
  halaman order membacanya sendiri lewat `getOrderPaymentLink`.

### Batas yang disadari (celah)

Tautan ini berhenti di "tersimpan": **membayarnya belum menandai order lunas**. Webhook
`/api/v1/webhooks/midtrans` mencocokkan `order_id` ke tabel niat top up, jadi notifikasi untuk
order akan berakhir `ignored` — tidak ada saldo yang salah, tetapi order tidak berubah. Untuk
menjadikannya jalur pembayaran sungguhan, penyelesaian order (menandai `payments` lunas,
mengkredit penghasilan driver, dan **tidak** mendebit ConnectPay) perlu ditambahkan ke jalur
notifikasi — belum dikerjakan.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (306 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 49 berkas / **439 uji** (5 uji baru: tagihan dibuat dari total order, order selesai ditolak sebelum menyentuh gateway, order tak ada → `NOT_FOUND`, baca tautan tersimpan, `null` saat belum ada) |
| `bun run build` | ✅ sukses |
| `bun run db:migrate` (migrasi `0015`) | ✅ **dijalankan** — bersama `0013` & `0014` yang tertunda; `customer_topup_intents`, `customer_devices`, dan `orders.payment_url` kini ada di DB dev |

## P40. Notifikasi Midtrans menandai order lunas + mengkredit driver (2 Okt 2026)

### Kenapa

Link pembayaran order (P39) membuat tagihan nyata, tetapi membayarnya tidak mengubah apa pun:
webhook hanya mencocokkan `order_id` ke tabel niat top up, sehingga notifikasi order berakhir
`ignored`. Uang masuk ke merchant tanpa order yang mencatatnya.

### Aturan uangnya

Dipilih bersama pemilik produk: begitu notifikasi pembayaran masuk, order ditandai lunas **dan
saldo driver dikreditkan seketika** (bila sudah ada driver). Order yang dibayar sebelum dapat
driver tetap lunas; kreditnya menyusul di `settleOrderPayment` saat perjalanan selesai.

Order yang dibayar lewat Midtrans memindahkan metode bayarnya menjadi **`midtrans`**: uangnya
dipegang platform, jadi penyelesaian saat perjalanan selesai mengkredit driver
`total − biaya layanan` dan **tidak** mendebit saldo penumpang dan **tidak** menagih biaya
layanan ke driver (yang keduanya justru benar untuk tunai).

### Yang diubah

- **`settleOrderFromGatewayNotification`** (`payment.service.ts`): periksa tanda tangan → cari
  order → **wajib punya `payment_url`** (tanpa syarat ini, notifikasi sah untuk transaksi lain
  bisa menandai order apa pun lunas) → cocokkan nominal dengan `payments.amount` → klaim
  `payments` `pending → paid` → set `orders.payment_method = 'midtrans'` → kredit driver.
  Kredit sengaja **di luar** klaim supaya notifikasi ulang bisa menutup kredit yang sempat
  gagal, tanpa menggandakan (`trip_earning` idempoten per order).
- **Webhook** kini mencocokkan tiga tabel berurutan: niat driver → niat penumpang → order;
  `order_id` asing tetap `200 ignored`.
- **Penyaring `order_id` non-uuid**: notifikasi **percobaan** Midtrans dari dashboard memakai
  id buatan (`payment_notif_test_G421715606_…`), dan meng-query kolom `uuid` dengan teks itu
  melempar galat tipe Postgres → `500` (inilah penyebab pesan "internal error" yang dilaporkan,
  bukan hanya tabel yang belum ada). Id seperti itu sekarang dibalas `200 ignored` tanpa
  menyentuh basis data.
- **`driverSettlementPlan`**: `midtrans` diperlakukan seperti `connectpay` (satu cabang
  "platform memegang uang"). `creditDriverEarningForConnectPayOrder` diganti nama menjadi
  `creditDriverEarningForPlatformOrder` karena sekarang melayani keduanya.
- **`settleOrderPayment`**: cabang `midtrans` — tanpa debit dompet, tanpa tagih biaya layanan.
- **`PAYMENT_METHODS`** kini memuat `midtrans`, tetapi pemesanan penumpang dan halaman simulasi
  memakai **`BOOKING_PAYMENT_METHODS`** (`cash`, `connectpay`) supaya klien tidak bisa memilihnya;
  endpoint `/api/v1/payment-methods` tetap menawarkan dua itu saja.
- **Migrasi `0016_payment_method_midtrans.sql`** (`ALTER TYPE payment_method ADD VALUE
  'midtrans'`), dijalankan ke DB dev.
- **Halaman order**: status pembayaran (Lunas / Belum dibayar) ditampilkan di samping link; tombol
  pembuatan link disembunyikan saat sudah lunas.
- **Aplikasi penumpang & driver**: label metode bayar `midtrans` ditambahkan
  (`paymentMethodLabel` di `formatters.dart` masing-masing), supaya order yang dibayar lewat
  Midtrans tidak lagi tampil sebagai "ConnectPay".

### Batas yang disadari

- Order yang **dibatalkan setelah dibayar** tidak otomatis di-refund; uangnya sudah di merchant dan
  pembalikannya keputusan manual (sama dengan catatan `refund`/`chargeback` di `planTopUpNotification`).
- Kalau perjalanan sudah `completed` sebagai ConnectPay/tunai **sebelum** notifikasi tiba, debit
  dompet/tagihan biaya layanan sudah telanjur jalan. Dalam praktik notifikasi tiba dalam hitungan
  detik, tetapi ini celah yang disadari.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors (307 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 50 berkas / **449 uji** (10 uji baru: 7 penyelesaian order dari notifikasi + 2 webhook merutekan ke order & menyaring id non-uuid + 1 aturan `driverSettlementPlan` midtrans) |
| `bun run build` | ✅ sukses |
| `flutter analyze` / `flutter test` (customer_app) | ✅ bersih / **125 lulus** |
| `flutter analyze` / `flutter test` (driver_app) | ✅ bersih / **162 lulus** |
| `bun run deploy` | ✅ `connect-admin` versi `aa77422b` |
| Uji langsung worker: payload percobaan Midtrans (`payment_notif_test_…`) | ✅ `200` + `{"outcome":"ignored","reason":"unknown_intent"}` (sebelumnya `500`) |
| Uji langsung worker: `order_id` uuid + tanda tangan palsu | ✅ `401 INVALID_SIGNATURE` (tidak ada regresi) |

## P41. Pesan status lewat cookie + metode pembayaran ikut diperbarui (2 Okt 2026)

Dua keluhan dari pemakaian nyata dashboard, keduanya soal "status yang tidak sinkron".

### 1. Pesan status tidak lagi menempel di URL

Pesan flash dulu dibawa di query string (`?ok=order.note`, `?error=PAYMENT_GATEWAY_ERROR`) lalu
`formRedirect` **mengubah URL** — konsekuensinya pesan ikut di setiap muat ulang, bookmark, dan
kirim-ulang tautan. Staf yang gagal membuat link pembayaran melihat "Penyedia pembayaran tidak bisa
dihubungi. Coba lagi." terus-menerus walau aksinya sudah lama selesai (contoh persis dari laporan).

- **`lib/flash.ts`**: kode aksi dititipkan lewat cookie `connect_admin_flash`, bukan URL.
  `flashCookie(kind, code, secure)` menyusun header `Set-Cookie` (`Max-Age=60`, `HttpOnly`,
  `SameSite=Lax`, `Secure` saat https), dan `consumeFlash(cookies)` membacanya **lalu selalu
  menghapusnya** — termasuk saat isinya tidak dikenal — jadi muat ulang sudah bersih.
- **`lib/http/form.ts`**: `formRedirect` tetap memakai tanda tangan lama (semua ~15 pemanggil tidak
  ikut berubah) tetapi sekarang membalas `303` dengan `Set-Cookie` alih-alih menempelkan kode di URL.
- **`api/auth/login.ts`** dan **`pages/login.astro`**: kegagalan masuk juga memakai cookie.
- **Diambil di middleware, bukan di komponen.** Percobaan pertama membaca cookie di
  `FlashMessage.astro`, dan itu **gagal di produksi**: pesan tampil tetapi `Set-Cookie`
  penghapusnya tidak pernah terkirim, jadi muat ulang terus menampilkan pesan yang sama.
  Penyebabnya runtime Cloudflare: komponen dirender saat body sudah streaming, sehingga cookie
  yang dihapus di situ datang setelah header response ter-flush dan hilang. Halaman `/login` yang
  kecil tidak kena karena `consumeFlash` di sana dipanggil di frontmatter, sebelum render.
  Sekarang `consumeFlash(context.cookies)` dijalankan **di middleware sebelum `next()`** (untuk
  permintaan halaman, bukan API) dan hasilnya ditaruh di `locals.flash`; `FlashMessage.astro`
  serta `login.astro` tinggal membaca `Astro.locals.flash`.
- **Bukti nyata:** sebelum perbaikan, `GET /dashboard/topups?kind=customer` dengan cookie flash
  membalas pesan tetapi **tanpa** `Set-Cookie`; sesudah deploy, keempat halaman dashboard
  (`/dashboard`, `/dashboard/payments`, `/dashboard/topups`, `/dashboard/orders`) mengirim
  `connect_admin_flash=deleted`, cookie hilang dari jar, dan muat ulang berikutnya bersih.

### 2. Order yang lunas lewat Midtrans ikut tampil benar di dashboard

`settleOrderFromGatewayNotification` mengubah `orders.paymentMethod` menjadi `midtrans`, tetapi
**tidak** mengubah `payments.method`. Akibatnya daftar transaksi masih menampilkan metode lama, dan
lebih serius: `settleOrderPayment`/`driverSettlementPlan` membaca kolom itu, jadi order yang dibayar
**sebelum dapat driver** diselesaikan sebagai tunai (driver ditagih biaya layanan) atau ConnectPay
(saldo penumpang terpotong dua kali).

- Klaim baris `payments` (`pending` → `paid`) kini sekaligus menulis `method: 'midtrans'`.
- `paymentListQuerySchema.method` dan filter metode di halaman **Pembayaran** menerima `midtrans`.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors / 0 warnings (308 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 51 berkas / **456 uji** (7 uji baru untuk cookie flash + 1 asersi `payments.method` = `midtrans` pada penyelesaian order) |
| `bun run build` | ✅ sukses |
| `bun run deploy` | ✅ `connect-admin` versi `750770b8`, lalu `a5b3c449` (perbaikan middleware flash) |


## P42. Riwayat saldo penumpang lengkap + riwayat top up driver (2 Okt 2026)

Dua riwayat yang sebelumnya hanya separuh sekarang lengkap, dan keduanya bertumpu pada satu
aturan yang sama: **pertanyaannya berbeda, jadi daftarnya juga berbeda** — "isi saldo saya yang
mana yang sudah masuk" (niat top up) versus "kok saldo saya berubah" (mutasi/ledger).

### 1. Mutasi saldo penumpang punya endpointnya sendiri

Sebelumnya ledger penumpang hanya dipakai dashboard (`listWalletLedger` di `payment.service.ts`);
aplikasi penumpang tidak punya jalannya sama sekali.

- **`GET /api/v1/wallet/ledger`** (`pages/api/v1/wallet/ledger.ts`) mengembalikan halaman ledger
  milik penumpang pemanggil. Filternya `userId` dari token, bukan dari kueri — mutasi penumpang
  lain tidak pernah bisa terbaca. Bentuknya memakai `WalletLedgerDTO` yang sudah ada
  (`server/dto.ts`), jadi tidak ada DTO kembar yang bisa menyimpang.
- `customerLedgerQuerySchema` ditambahkan (kunci halaman yang sama dengan daftar lain).
- Catatan di `types/customer-money.ts` yang menyebut ledger "belum ditampilkan" diperbarui.

### 2. Riwayat top up driver punya endpoint dan fungsinya

Dashboard sudah punya `listDriverTopUpIntents`, tetapi itu membawa identitas driver (khusus
staf). Aplikasi driver tidak punya daftar niat top up sendiri.

- **`listDriverTopUps({ driverId, limit, cursor })`** di `server/driver-topup.service.ts`
  mengembalikan `DriverTopUpIntentDTO` (bentuk aplikasi) yang **terikat `driverId` pemanggil**.
  Semua baris disaring di `where`, bukan dibaca semua lalu dibuang di klien.
- **`GET /api/v1/driver/wallet/topups`** (`pages/api/v1/driver/wallet/topups.ts`) memakainya.
- `driverTopupListQuerySchema` ditambahkan untuk kunci halaman.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors / 0 warnings (311 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 52 berkas / **460 uji** (uji baru: `driver-topup-history.test.ts` 3, pemetaan ledger penumpang 1) |


## P43. Layanan mobil diaktifkan dengan pencocokan kendaraan (2 Okt 2026)

Sampai sekarang `car` adalah layanan "setengah jadi": schemanya menerima, tarifnya diseed, dan
driver mobil (`Wahyu Hidayat`) ada di data dev — tetapi order mobil tidak pernah sampai ke driver
karena jalur penawaran masih dikunci motor. Sekarang jalurnya dibuka, dan yang lebih penting:
penawaran **dicocokkan ke jenis kendaraan** supaya order mobil tidak jatuh ke driver motor.

### 1. Satu sumber kebenaran layanan ↔ kendaraan

`types/orders.ts` kini memuat `VEHICLE_TYPES`, `SERVICE_VEHICLE_TYPE` (`ojek`/`motor` → motor,
`car` → mobil), dan fungsi murni `vehicleTypeForService`, `serviceTypesForVehicle`,
`isOfferableServiceType`, `canVehicleServeService`. Konstanta lama `OFFERABLE_SERVICE_TYPES`
dihapus — digantikan pencocokan per kendaraan, bukan daftar layanan yang dilayani.

### 2. Tiga jalur penawaran menyaring kandidat per kendaraan

- `offer.service.ts` → `selectOfferRecipients` membaca `orders.service_type`, menolak layanan tak
dikenal, dan menambahkan `eq(drivers.vehicle_type, required)` pada kueri kandidat. Ini juga
menutup celah lama: **sebelumnya tidak ada filter kendaraan sama sekali**, jadi kalau `car` dibuka
begitu saja order mobil akan ditawarkan ke semua driver.
- `request-feed.service.ts` → siaran radius (`broadcastOrderOfferAvailable`) memakai
`driversWithPosition(requiredVehicle)`; gelombang terarah dan `isOrderOfferable` memakai
`isOfferableServiceType`.
- `order.service.ts` → `listAvailableOrdersForDriver` membaca kendaraan driver pemanggil lalu
membatasi `inArray(orders.serviceType, serviceTypesForVehicle(vehicle))`.

### 3. Penegakan saat pengambilan dan penugasan

- `driverAcceptOrder` menolak `ORDER_VEHICLE_MISMATCH` bila kendaraan driver tidak melayani
`order.service_type` — pertahanan berlapis bila id order diketahui langsung.
- `assignDriverToOrder` (staf) memakai aturan yang sama supaya dashboard tidak bisa menugaskan
driver motor ke order mobil.
- `orderForRouteViewer` hanya membolehkan pratinjau rute untuk order yang sesuai kendaraan.
- Dasbor `AssignDriverDialog.vue` ikut menyaring daftar driver per kendaraan (salinan kecil peta;
server tetap penentu akhir).
- `registerDriverSchema.vehicle_type` kini `z.enum(VEHICLE_TYPES)` — pendaftar boleh memilih mobil.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` | ✅ 0 errors / 0 warnings (312 berkas) |
| `bun run lint` | ✅ bersih |
| `bun run test` | ✅ 53 berkas / **467 uji** (uji baru: `vehicle-matching.test.ts` 5, dua uji pencocokan kendaraan di `driver-accept-order.test.ts`; `driver-assets.test.ts` diperbarui — `car` kini diterima) |

## Docker: seluruh runtime kecuali database (5 Okt 2026)

Permintaan: satu perintah `docker compose up` yang menjalankan **semua** komponen
admin_api di container — HTTP + aset, WebSocket realtime (Durable Object), R2 gambar
chat, dan cron — **tanpa database di container**; Postgres tetap di Supabase dan diakses
lewat `DATABASE_URL` / binding Hyperdrive.

### Berkas yang ditambahkan

| Berkas | Peran |
| --- | --- |
| `Dockerfile` | Multi-stage: `bun install --frozen-lockfile` → `astro build` → image runtime (user non-root `bun`, port 8787, healthcheck `/api/health`) |
| `.dockerignore` | Menjaga `.env`, `.dev.vars`, dan kunci `*firebase-adminsdk*.json` tidak pernah masuk konteks build |
| `docker/entrypoint.sh` | Menulis `.env` dari environment container, menurunkan koneksi Hyperdrive dari `DATABASE_URL`, **migrasi otomatis** (`AUTO_MIGRATE`, bawaan `true`), loop cron opsional (`AUTO_CRON`), lalu menjalankan runtime |
| `docker/serve.mjs` | Runtime container berbasis **Miniflare** (mesin lokal yang sama dengan `wrangler dev`) membaca binding dari `dist/server/wrangler.json` |
| `docker-compose.yml` | Service tunggal (tanpa service db), `env_file: .env`, healthcheck, volume `wrangler-state` untuk state R2 + SQLite DO |

### Temuan: `wrangler dev` menggantung di dalam Docker (dan solusinya)

Jalur awal memakai `wrangler dev` persis seperti di host, tapi di container semua
request menggantung tanpa log sama sekali. Diagnosisnya:

- Core-workerd **menerima** koneksi TCP (socket `CLOSE_WAIT` menumpuk) tetapi tidak
  pernah memprosesnya — event loop lapisan proxy macet; instance user-worker yang
  menyajikan aplikasi justru sehat (langsung `200` jika dijelajahi).
- Murni masalah environment, bukan konfigurasi: **worker polos** (`export default
  {fetch() …}`) dengan wrangler versi proyek pun ikut hang. Ini mereproduksi issue
  upstream [cloudflare/workers-sdk#6280](https://github.com/cloudflare/workers-sdk/issues/6280)
  (`wrangler dev` hangs when run in docker).

Karena itu container menjalankan **Miniflare langsung** (`docker/serve.mjs`) — engine
lokal resmi milik wrangler, hanya lapisan ProxyWorker-nya yang dilewati. Detail yang
harus diperhatikan saat menulisnya (semuanya teruji):

1. **Daftar modul eksplisit** — workerd tidak bisa me-resolve import relatif antar
   file build; semua `.mjs` di `dist/server` didaftarkan dan **`entry.mjs` harus
   pertama** (modul utama tempat `fetch`/`scheduled`/class DO diekspor).
2. **`assets.routerConfig.has_user_worker: true`** — tanpa ini workerd menganggap
   konfigurasi aset-saja dan semua request non-aset dibalas `404` polos (wrangler
   selalu mengisi `routerConfig` sendiri).
3. **`_enableControlEndpoints()` + `unsafeTriggerHandlers: true`** — keduanya yang
   membuat `GET /cdn-cgi/local/scheduled` (pemicu Cron Trigger lokal) berfungsi;
   wrangler juga selalu mengirim `unsafeTriggerHandlers`.
4. **`convertV4MiniflareOptions()`** — konverter resmi dari bentuk opsi V4 (yang
   dipakai wrangler) ke skema internal Miniflare (`workers: [{ config: … }]`).
5. **`astro build` menulis `dist/server/.dev.vars` berisi rahasia** dari `.env` —
   langsung dihapus di Dockerfile (`RUN bun run build && rm -f …`), runtime mengambil
   rahasia dari environment container. Diverifikasi: image final tidak punya
   `.env` maupun `.dev.vars`.
6. **Ownership volume** — direktori `.wrangler` dibuat di Dockerfile milik `bun`
   supaya named volume warisi ownership (kalau tidak, state tertulis root:root).

### Cara pakai

```bash
cd admin_api
docker compose up -d --build      # build + migrasi + jalankan
docker compose logs -f            # pantau
curl localhost:8787/api/health    # cek kesehatan

docker compose run --rm admin_api bun run db:seed     # seed (sekali, reset data dev)
docker compose run --rm admin_api bun run db:migrate   # migrasi manual
docker compose down                # matikan (state R2/DO tetap di volume)
docker compose down -v             # matikan + hapus state lokal
```

| Variabel | Bawaan | Fungsi |
| --- | --- | --- |
| `HOST_PORT` | `8787` | Port di host (compose `${HOST_PORT:-8787}:8787`) |
| `AUTO_MIGRATE` | `true` | Jalankan `drizzle-kit migrate` (ke Supabase) sebelum server mulai |
| `AUTO_CRON` | `false` | Picu Cron Trigger (`offer-scheduler`) tiap 60 detik lewat `/cdn-cgi/local/scheduled`. Sengaja **mati** — kalau Worker produksi juga masih menjalankan cron terhadap database yang sama, scheduler bisa jalan dua kali (tawaran/notifikasi dobel). Nyalakan hanya kalau container ini pengganti deploy Worker |
| `PORT` | `8787` | Port di dalam container |

### Konfigurasi otomatis (20 Okt 2026)

Sasaran: `docker compose up -d --build` dari clone bersih — tanpa `.env`, tanpa
`openssl rand` manual, tanpa langkah tambahan.

| Perubahan | Efek |
| --- | --- |
| `env_file: - path: .env, required: false` | `.env` opsional; compose tetap valid walau file itu tidak ada |
| Rahasia digenerate entrypoint | `JWT_SECRET`/`WS_TOKEN_SECRET` kosong atau < 32 karakter digenerate acak (48 byte base64) saat start |
| Volume `admin-config` → `/app/.config/secrets.env` | Rahasia hasil generate bertahan lintas recreate, jadi cookie sesi tidak mendadak mati; nilai dari `.env`/`-e` selalu menang |
| Migrasi dengan retry (10× / 2 dtk) | Start tidak gagal hanya karena Postgres baru menerima koneksi pertama |
| `AUTO_SEED` (bawaan `false`) | Data contoh bisa diisi otomatis saat start; tetap mati secara bawaan karena seed menghapus isi tabel |
| Perintah passthrough (`exec "$@"`) | `docker compose run --rm admin_api bun run db:seed` menjalankan seed, bukan menyalakan server (sebelumnya perintah diabaikan) |
| `ENV NODE_ENV=production` + `GOOGLE_CLIENT_IDS` di binding | Mode produksi untuk hasil build, dan `GOOGLE_CLIENT_IDS` dari `.env` ikut terbaca runtime |
| Log target database disamarkan | `postgresql://***@db:5432/connect` — kredensial tidak muncul di `docker compose logs` |

### Verifikasi live (5 Okt 2026, terhadap container hasil `docker compose up`)

| Pemeriksaan | Hasil |
| --- | --- |
| `GET /api/health` | ✅ `200` — `database: up` (latensi ke Supabase ±0,5 dtk) |
| Migrasi otomatis saat start | ✅ `migrations applied successfully` ke Supabase (tanpa perubahan — semua sudah terpakai) |
| `GET /login` | ✅ `200` + HTML utuh (form, `<title>Masuk — Connect Admin</title>`) |
| Login E2E (`POST /api/auth/login`, `admin@connect.id`) | ✅ `303 → /dashboard` + cookie sesi `HttpOnly` |
| `GET /dashboard` (dengan sesi) | ✅ `200`, 16.985 byte, data order `ORD-2026-*` dari Supabase |
| Aset statis `/_astro/*.css` | ✅ `200` + `Cache-Control: immutable` |
| Guard sesi `/dashboard/orders` | ✅ `302 → /login?next=…` |
| Durable Object (`GET /api/v1/admin/orders/{id}/channel-stats`) | ✅ `200`, `realtime_active: true` |
| **WebSocket realtime** (tiket staf → `ws://…/channel`) | ✅ terhubung, menerima event `ready` `protocol_version: 1` dari DO |
| Cron lokal `GET /cdn-cgi/local/scheduled` | ✅ `200 ok` (dan loop `AUTO_CRON=true` aktif tiap 60 detik) |
| Rahasia di image | ✅ tidak ada `.env` / `.dev.vars` di image final |
| `bun run lint` / `bun run check` / `bun run test` | ✅ bersih / 0-0-0 (312 berkas) / **467/467** |

Catatan: `docker/serve.mjs` ditambahkan ke blok `files` baru di `eslint.config.js`
(global Node + `no-console` off, mengikuti aturan `scripts/`). Perilaku cron lewat
endpoint `/cdn-cgi/local/scheduled` diverifikasi manual; pengamatan jangka panjang
(efek `offer-scheduler` di database) tidak diuji di sini karena cron bawaan sengaja
mati.

## P44. Masuk dengan Google di aplikasi driver (8 Okt 2026)

Login driver sebelumnya hanya telepon + kata sandi. Sekarang ada jalur kedua,
`POST /api/v1/driver/auth/google`, dengan pola **register-or-login**: akun Google yang sudah
punya baris driver langsung diberi sesi; yang belum dibuat `pending` — tetapi hanya kalau
klien ikut mengirim data kendaraan yang lengkap.

### 1. ID token diverifikasi di server, bukan di aplikasi

`src/server/google-signin.service.ts` memverifikasi tanda tangan lewat JWKS Google
(`jose` + remote key set), lalu memeriksa kebijakan sendiri: `aud` harus salah satu
`GOOGLE_CLIENT_IDS`, `iss` akun Google, `exp` belum lewat, dan `email_verified` benar.
Kebijakannya sengaja di luar `jwtVerify` supaya terbaca di satu tempat dan bisa diuji
tanpa membuat JWT sungguhan (verifikatornya bisa ditukar di test). Tiga galat dipisah:
`GOOGLE_SIGNIN_UNAVAILABLE` (503, konfigurasi kosong), `GOOGLE_TOKEN_INVALID` (401), dan
`GOOGLE_EMAIL_UNVERIFIED` (401) — supaya pesan ke pengguna bisa ditindaklanjuti.

### 2. Register-or-login yang tidak menebak-nebak

`signInDriverWithGoogle` (`src/server/auth.service.ts`):

- cari driver oleh `google_sub` → ada: terbitkan sesi (hanya `suspended`/terhapus yang
ditolak, `pending` tetap boleh masuk untuk unggah dokumen);
- belum ada **tanpa** data kendaraan → `409 GOOGLE_PROFILE_REQUIRED`, tidak ada baris yang
dibuat; aplikasi lalu membuka formulir "Lengkapi pendaftaran" dan mengulang permintaan yang
sama bersama telepon + jenis kendaraan + plat;
- belum ada **dengan** data lengkap → baris `pending` dibuat (`password_hash` null —
pemiliknya selalu masuk lewat Google), sesi diterbitkan.

**Kenapa tidak menautkan Google ke driver lama berdasarkan nomor telepon:** nomor bisa diketik
siapa pun, sehingga penautan otomatis berarti siapa pun yang mengetahui sebuah nomor bisa
mengambil alih akun drivernya. Konflik nomor dijawab `PHONE_TAKEN` (pemilik aslinya masuk
dengan cara lamanya) dan konflik email `GOOGLE_ACCOUNT_CONFLICT`. Kalau kelak tautan akun
memang diperlukan, jalurnya harus memverifikasi kepemilikan nomor (OTP) lebih dulu.

### 3. Skema & konfigurasi

- Migrasi `drizzle/0017_driver_google_signin.sql`: kolom `drivers.google_sub` + `drivers.email`,
masing-masing dengan unique index (NULL banyak tetap diizinkan — driver telepon tidak
memiliki keduanya).
- Skema badan `driverGoogleSigninSchema` (`src/schemas/auth.ts`): `id_token` wajib, empat field
profil **semua atau tidak sama sama sekali** (`superRefine`) — memakai potongan regex plat &
telepon yang sama dengan pendaftaran biasa, jadi tidak ada aturan yang disalin ulang.
- `GOOGLE_CLIENT_IDS` ditambahkan ke `src/env.ts`, `.env.example`, dan `vars` di
`wrangler.jsonc` (kosong = fitur mati dengan pesan jelas, login telepon tetap berjalan).
- Panduan langkah demi langkah: `docs/google_signin.md`.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `npm run check` (`astro check`) | ✅ 0 errors / 0 warnings (315 berkas) |
| `npm run lint` | ✅ bersih |
| `npm test` | ✅ 54 berkas / **485 uji** (uji baru: `driver-google-signin.test.ts` **18** — kebijakan aud/iss/exp/email, pemilihan client id, dan skema badan) |
| `npx drizzle-kit generate --name driver_google_signin` | ✅ `drizzle/0017_driver_google_signin.sql` + snapshot/journal ikut diperbarui |

## P45. Ketukan notifikasi order tidak lagi menunjuk daftar kosong (8 Okt 2026)

**Gejala:** driver mengetuk notifikasi `order.available` → beranda terbuka, tetapi kartu
ordernya tidak ada di daftar tawaran (sering: daftar sama sekali kosong).

**Akar masalahnya di dua lapisan:**

1. **Server** — `listAvailableOrdersForDriver` menyembunyikan **setiap** order yang punya baris
   `order_offers` untuk driver ini, termasuk tawaran yang masih hidup (status `offered`, jendela
   15 detik belum lewat). Akibatnya penerima tawaran — orang yang justru paling berhak melihat
   kartu itu — adalah satu-satunya driver yang tidak melihatnya, padahal order yang sama terbuka
   lewat daftar untuk semua driver lain di radius yang tak pernah ditawari.
2. **Aplikasi** — ketukan notifikasi hanya memanggil `router.go(home)`; bila `offersProvider`
   sudah hidup dengan isi lama, tidak ada penyegaran sama sekali (lihat D13 di
   `driver_app/PROGRESS.md`).

**Perubahan:**

- `src/server/order.service.ts` — klausa eksklusi kini hanya menyembunyikan order yang **pernah
  ditolak** (`notExists` baris `status = 'declined'`; versi awalnya salah memakai `exists` yang
  membalik makna sehingga order tanpa tawaran ikut terbuang — tertangkap oleh pemeriksaan
  langsung ke worker live, lalu dikunci uji render SQL). Tawaran yang belum dijawab tetap tampil
  selama ordernya masih `pending`/`searching_driver` tanpa driver. Aturan "jangan tawarkan
  lagi" tetap dipegang gelombang terarah & siaran radius (`selectOfferRecipients` mengecualikan
  semua penerima lama apa pun statusnya), jadi perilaku push/gelombang tidak berubah.
- `DriverOfferDTO` (`src/server/dto.ts`) kini memuat `expires_at` — hanya terisi bila baris
  tawaran driver ini masih `offered` **dan** belum lewat, sehingga kartu dari snapshot ikut
  menghitung mundur dan hilang tepat waktu seperti kartu dari kanal
  (`ChannelOrderOffer.expires_at`). Setelah jendela lewat (atau saat barisnya `expired`), kartu
  kembali **tanpa** hitung mundur sebagai order biasa sampai diambil orang — konsisten dengan
  keputusan 8 Okt 2026: order yang masih open & tidak pernah ditolak selalu tampil. Field ini
  aditif, klien lama mengabaikannya.
- Komentar di `src/pages/api/v1/driver/orders/available.ts` ikut disesuaikan.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `npm run check` (`astro check`) | ✅ 0 errors / 0 warnings |
| `npm run lint` | ✅ bersih |
| `npm test` | ✅ 55 berkas / **491 uji** (uji baru: `driver-available-orders.test.ts` **6** — tawaran hidup tampil + `expires_at`, order tanpa tawaran `expires_at: null`, radius/jarak/halaman, tanpa posisi → kosong, pemanggil internal tanpa query kendaraan/jendela, **render SQL klausa `notExists(... status = 'declined')`**) |
| `npm run build` | ✅ sukses |
| Pemeriksaan live ke worker (2× deploy, skrip sementara dibersihkan) | ✅ order uji **tanpa tawaran tampil**, **tawaran aktif tampil + `expires_at`**, **yang pernah ditolak tidak tampil** — melalui `GET /driver/orders/available` dengan sesi driver sungguhan; seluruh baris uji dihapus setelahnya |

## Migrasi runtime ke VPS: tanpa Cloudflare/wrangler (20 Okt 2026)

Permintaan: aplikasi tidak lagi di-deploy sebagai Cloudflare Worker — VPS sendiri, proses
Node biasa. Seluruh ketergantungan platform (Workers, Durable Object, R2, Hyperdrive, Cron
Trigger, wrangler) dilepas, bukan sekadar dibungkus ulang.

### Pengganti tiap komponen platform

| Sebelum (Cloudflare) | Sekarang (VPS) |
| --- | --- |
| Adapter `@astrojs/cloudflare` + `src/worker.ts` | `@astrojs/node` mode `middleware`, dipasang di `src/server/main.ts` |
| Durable Object `OrderChannel` (WebSocket) | Registry in-process `src/realtime/hub.ts` (satu proses, satu VPS) |
| DO alarm per order (jendela tawaran 15 dtk) | Timer proses per order di `src/realtime/publish.ts` |
| Cron Trigger offer-scheduler | `setInterval` 60 dtk di `src/server/main.ts` (`AUTO_CRON`, bawaan `true`) |
| Binding `CHAT_IMAGES` (R2) | Disk `UPLOAD_DIR` (bawaan `./uploads`, container `/app/data/uploads`, volume `uploads`) |
| Binding `HYPERDRIVE` | `DATABASE_URL` dengan satu pool proses (`src/db/client.ts`) |
| Secrets Worker via `wrangler secret put` | Environment container / `.env` (rahasia wajib digenerate entrypoint) |

### Berkas yang ditambahkan / dihapus

| Berkas | Perubahan |
| --- | --- |
| `src/server/main.ts` | **Baru** — server HTTP: handler Astro, aset `dist/client`, upgrade WebSocket, penjadwal tawaran, shutdown rapi |
| `src/realtime/hub.ts` | **Baru** — registry koneksi per kunci kanal + statistik socket |
| `src/realtime/publish.ts` | Tanpa Durable Object; siaran langsung ke hub, timer order menggantikan alarm |
| `src/realtime/channel-route.ts` | `authorizeChannel()`: origin + tiket + kepemilikan order, dipakai server (bukan `worker.ts`) |
| `src/server/image-bucket.service.ts` | Bucket disk (put/get/delete, guard path traversal), `Content-Type` tetap diputuskan lapisan respons |
| `src/db/client.ts` | Satu pool proses (dulu satu pool per request karena isolate), plus `closeDatabase()` |
| `src/worker.ts`, `src/realtime/order-channel.ts`, `docker/serve.mjs`, `wrangler.jsonc`, `worker-configuration.d.ts` | **Dihapus** |
| `Dockerfile` | Build dengan Bun, runtime `node:22-bookworm-slim`; tidak ada Miniflare/workerd |
| `docker/entrypoint.sh` | Tanpa turunan Hyperdrive; migrate lewat `drizzle-kit` lokal; server `node --import tsx src/server/main.ts` |
| `docker-compose.yml` | Volume `uploads` + `admin-config`; `AUTO_CRON` bawaan `true`; `wrangler-state` dihapus |

### Catatan operasional

- **Satu proses** memegang HTTP, WebSocket, dan penjadwal. Menjalankan lebih dari satu replika
  di belakang load balancer butuh pub/sub lintas proses (mis. Postgres `LISTEN/NOTIFY`) karena
  registry socket ada di memori proses. Untuk satu VPS, ini tidak diperlukan.
- Jendela tawaran tetap presisi detik lewat timer per order; kalau proses restart, penjadwal
  berkala menyelesaikan tawaran yang kedaluwarsa.
- Berkas gambar wajib berada di volume (`uploads`); tanpa itu semua foto hilang saat recreate.
- `CHAT_IMAGE_PUBLIC_BASE_URL` kosong = gambar disajikan aplikasi lewat endpoint ber-guard
  (bawaan aman). Isi hanya kalau ada Nginx/CDN di depan volume unggahan.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `bun run check` (`astro check`) | ✅ 0 errors / 0 warnings (315 berkas) |
| `bun run lint` | ✅ bersih |
| `bun test` | ✅ 55 berkas / **491 uji** (dua uji unggahan diperbarui: penyimpanan kini disk, jadi alurnya simpan → baca → hapus, bukan "binding R2 tidak ada") |
| `bun run build` | ✅ `adapter: @astrojs/node`, `dist/server/entry.mjs` mengekspor `handler` |
| Boot server lokal (`node --import tsx src/server/main.ts`) | ✅ `GET /login` 200, `/dashboard` → 302 `/login?next=…`, `/api/health` 503 saat DB tak terjangkau (sesuai harapan) |
| Aset statis | ✅ `/_astro/*.css` 200 `text/css`, `Cache-Control: immutable` |
| WebSocket | ✅ tanpa tiket → `401 CHANNEL_TICKET_INVALID`; path bukan kanal → `404`; tiket sah → **101** + `ready` (`protocol_version: 1`) + `pong` |
| Hub & siaran | ✅ `publishStaffRequestsEvent` sampai ke socket terdaftar, `channelStats` benar, `detach` membersihkan map |
| Penyimpanan disk | ✅ put/get/delete round-trip, `../../etc/passwd` ditolak |
| Image Docker | ⚠️ belum dibangun di sesi ini (uji coba dilakukan di VPS) |
- `bun run dev` (`astro dev`) tetap dipakai untuk halaman & REST API, tetapi **kanal WebSocket
  dan penjadwal tawaran hanya hidup di server runtime** (`bun run preview`, atau container).
  `astro dev` tidak memakai server HTTP kita, jadi tidak ada event `upgrade`/cron di sana.

## Gateway WebSocket di container Go (20 Okt 2026)

Permintaan lanjutan: kanal realtime dipisah ke container sendiri dan ditulis dengan Go.
Keputusan yang dipakai: **gateway Go terpisah**, event dari Node lewat **HTTP internal**,
klien menyambung ke **port/subdomain gateway** sendiri (tanpa Nginx).

### Pembagian tanggung jawab

| Bagian | Pemilik |
| --- | --- |
| Koneksi WebSocket, ping/pong, siaran ke klien | `ws_gateway/` (Go) |
| Tiket kanal, masa berlaku, peran, origin, kepemilikan order | `admin_api` (`authorizeChannel`) |
| Timer jendela tawaran + penjadwal tawaran tiap menit | `admin_api` (`realtime/publish.ts`, `server/main.ts`) |
| Event masuk ke gateway | `POST /internal/publish` dari `src/realtime/publish.ts` |

Alasannya: aturan akses butuh query database (`orderChannelAccess`) dan allowlist origin.
Menyalinnya ke Go berarti dua sumber kebenaran yang bisa berbeda diam-diam. Jadi gateway
memanggil `POST {ADMIN_API_INTERNAL_URL}/internal/channel/authorize` **sebelum** upgrade dan
meneruskan status penolakan apa adanya (401/403/404/426).

### Berkas

| Berkas | Peran |
| --- | --- |
| `ws_gateway/main.go` | Bootstrap server + shutdown rapi |
| `ws_gateway/config.go` | Env + menunggu `WS_INTERNAL_TOKEN` di `secrets.env` (volume `admin-config`) sampai 90 dtk |
| `ws_gateway/handlers.go` | Kanal, `POST /internal/publish`, `GET /internal/stats`, `/healthz` |
| `ws_gateway/hub.go` | Registry koneksi per kunci kanal, siaran, statistik |
| `ws_gateway/authorize.go` | Klien HTTP ke endpoint otorisasi internal admin_api |
| `ws_gateway/Dockerfile` | Build statis (`CGO_ENABLED=0`) → `alpine`, user non-root, healthcheck |
| `src/server/main.ts` | Tambah **listener internal** (`INTERNAL_PORT`, tidak dipublikasikan) berisi endpoint otorisasi |
| `src/realtime/publish.ts` | Siaran lewat HTTP ke gateway; statistik kanal ditanyakan ke gateway |
| `src/realtime/channels.ts` | `WS_PUBLIC_BASE_URL` menentukan URL socket di tiket; skema http(s)→ws(s) |
| `src/realtime/channel-route.ts` | Tambah `WS_ALLOWED_ORIGINS` (origin dashboard saat host gateway berbeda) |
| `src/realtime/hub.ts` | **Dihapus** — koneksi tidak lagi di proses Node |

### Konfigurasi baru

| Variabel | Bawaan | Fungsi |
| --- | --- | --- |
| `WS_GATEWAY_URL` | — (compose: `http://ws_gateway:8090`) | Alamat gateway untuk siaran & statistik |
| `WS_INTERNAL_TOKEN` | digenerate entrypoint | Token bersama Node ↔ gateway (`x-internal-token`) |
| `WS_PUBLIC_BASE_URL` | kosong | Alamat gateway yang dipakai klien di tiket, mis. `wss://ws.connect.id` |
| `WS_ALLOWED_ORIGINS` | kosong | Origin browser tambahan yang boleh membuka kanal |
| `INTERNAL_HOST` / `INTERNAL_PORT` | `127.0.0.1` / `8788` | Listener internal (compose memakai `0.0.0.0:8788`, tanpa publish ke host) |
| `WS_HOST_PORT` | `8090` | Port gateway di host (compose) |

Catatan: kalau `WS_PUBLIC_BASE_URL` diisi host lain (bukan host aplikasi), masukkan origin
dashboard ke `WS_ALLOWED_ORIGINS` — browser mengirim Origin halaman, bukan host gateway.
Event tetap **best-effort** (timeout 3 dtk, gagal hanya dicatat) seperti sebelumnya.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `go vet ./...` + `go test ./...` | ✅ 6 uji: pemetaan path kanal, pembacaan `secrets.env`, alur `ready`/`ping`/`pong`/siaran/stats, penolakan tiket & path, token internal, validasi event |
| `bun run check` / `bun run lint` / `bun test` | ✅ 0 errors / bersih / **493 uji** (2 uji baru `channelSocketUrl`) |
| `bun run build` | ✅ |
| E2E lokal: Node (`main.ts`) + gateway Go | ✅ `ready` (`role=staff`, `key=staff:requests`), `ping`→`pong`, `publishStaffRequestsEvent` → gateway → klien, `orderChannelStats` = `{sockets:1, roles:["staff"]}`, tiket palsu **401**, path bukan kanal **404** |
| Guard origin dengan host gateway berbeda | ✅ `WS_ALLOWED_ORIGINS=https://admin.example.com` → **101**; origin asing → **403** |
| `docker compose config` | ✅ 3 service (`db`, `admin_api`, `ws_gateway`), dengan & tanpa `.env` |
| `docker build` image gateway | ⚠️ belum selesai di sesi ini (daemon Docker berhenti merespons saat pull base image); `go build` lokal sukses, jadi tinggal diverifikasi di VPS |

### Batasan

- Satu replica gateway: registry socket ada di memori proses. Multi-instance butuh pub/sub
  (mis. Redis) — untuk satu VPS tidak perlu.
- Gateway membaca `WS_INTERNAL_TOKEN` saat start. Setelah `docker compose down -v`, token
  digenerate ulang oleh admin_api; jalankan `docker compose up -d` sehingga gateway ikut
  dibuat ulang dengan token yang sama.
- Kanal realtime hanya hidup di stack Docker/`bun run preview` (server runtime). `astro dev`
  tetap tidak menjalankan gateway maupun penjadwal.

## Port tidak terekspos + Adminer lewat Nginx (21 Okt 2026)

Permintaan: `http://<ip-vps>:8787` tidak boleh bisa dibuka dari internet karena VPS akan
memakai Nginx, dan Adminer disediakan di `public/adminer.php`.

### Yang berubah

| Berkas | Perubahan |
| --- | --- |
| `docker-compose.yml` | Semua `ports` diberi prefiks `127.0.0.1:` — `8787` (aplikasi), `8090` (gateway), `5433` (Postgres). Komentar menjelaskan kenapa prefiks itu wajib |
| `docker/nginx.conf.example` | **Baru**: vhost TLS `admin.<domain>` (proxy ke `127.0.0.1:8787`) dan `ws.<domain>` (upgrade ke `127.0.0.1:8090`), plus `location = /adminer.php` → php-fpm |
| `src/server/main.ts` | `TRUST_PROXY` (bawaan `true`): `x-forwarded-proto: https` dari Nginx diubah menjadi `socket.encrypted = true` sebelum Astro membaca request; `serveStatic()` menolak `.php` dengan `404` |
| `public/adminer.php` | **Baru**: pembungkus tipis yang memuat inti Adminer (`ADMINER_CORE`, `adminer-core.php`, paket distro) + header `no-store`/`noindex`/`nosniff` |
| `.dockerignore` | `public/adminer.php` tidak ikut konteks build — Adminer dijalankan php-fpm di host, image Node tidak perlu berkasnya |
| `.env.example` | Catatan bahwa port hanya loopback, plus `TRUST_PROXY` |
| `docker/entrypoint.sh` | `TRUST_PROXY` diteruskan dari environment ke `.env` runtime |

Kenapa `127.0.0.1:` dan bukan sekadar `8787:8787`: Docker memasang aturan DNAT langsung di
iptables, jadi port yang di-publish **menembus** ufw/firewalld. Tanpa prefiks loopback, API
terbuka ke internet tanpa TLS meskipun firewall host terlihat tertutup.

### Kenapa `TRUST_PROXY` perlu

Adapter `@astrojs/node` menurunkan protokol request hanya dari `req.socket.encrypted`,
bukan header proxy. Tanpa penyesuaian, semua request dari Nginx dianggap `http://…`:
cek same-origin menolak `POST` dashboard (`403`), cookie flash tidak `Secure`, dan tiket
kanal memakai `ws://`. `applyForwardedProto()` menyalin `x-forwarded-proto: https` ke
`socket.encrypted` sebelum handler Astro dipanggil. Aman karena port 8787 hanya loopback,
jadi satu-satunya pengirim header itu adalah Nginx di mesin yang sama; set
`TRUST_PROXY=false` kalau server dibuka langsung.

### Adminer

`public/adminer.php` **bukan** halaman yang dilayani aplikasi: server Node tidak punya
pengeksekusi PHP, dan menyajikan berkasnya apa adanya akan membocorkan skrip. Karena itu
`serveStatic()` membalas `404` untuk `.php`, dan satu-satunya jalan masuk adalah Nginx →
php-fpm:

```bash
sudo apt install adminer php-fpm
sudo mkdir -p /var/www/connect
sudo cp admin_api/public/adminer.php /var/www/connect/adminer.php
# lalu salin blok `location = /adminer.php` dari docker/nginx.conf.example
sudo nginx -t && sudo systemctl reload nginx
```

Tanpa `auth_basic`, siapa pun yang tahu URL-nya melihat halaman login Adminer (hanya form
login; kredensial tetap dibutuhkan). Dua baris `auth_basic` disediakan sebagai komentar di
contoh konfigurasi. Login memakai `127.0.0.1:5433` (Postgres compose dari host) atau
`db:5432` dari dalam jaringan compose.

### Verifikasi

| Pemeriksaan | Hasil |
| --- | --- |
| `docker compose config` | ✅ ketiga port ber-`host_ip: 127.0.0.1` (`8787`, `8090`, `5433`) |
| Nginx + php-fpm 8.4 lokal (konfigurasi contoh, PHP 8.4.25) | ✅ `GET /adminer.php` `200`, `<title>Login - Adminer</title>`, `X-Robots-Tag: noindex`, cookie `Secure; HttpOnly; SameSite=lax` |
| `php -l public/adminer.php` | ✅ tidak ada error sintaks |
| `GET /adminer.php` di server Node (`:8795`) | ✅ `404 Not Found` (isi skrip tidak pernah terkirim); `/_astro/*.css` tetap `200` |
| `TRUST_PROXY` postur CSRF | ✅ `POST /api/auth/login` + `Origin: https://admin.connect.id` → `403` tanpa header proxy, lolos cek (lanjut ke handler, `500` karena DB uji tidak ada) saat `x-forwarded-proto: https` dikirim |
| `bun run check` / `bun run lint` / `bun run test` | ✅ 0 errors / bersih / **493/493** (314 berkas) |
| `bun run build` | ✅ `dist/client` tetap memuat `adminer.php` (ditolak `serveStatic`) |

Catatan: uji Nginx memakai biner Nginx + php-fpm dari Herd di folder sementara, bukan VPS;
yang belum diuji di sini adalah `systemctl reload nginx` dan sertifikat Let's Encrypt nyata.
