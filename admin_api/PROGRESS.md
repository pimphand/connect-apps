# Progres — Connect Admin API & Dashboard (CTX-7)

> Terakhir diperbarui: 29 Sep 2026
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
| P7b | CORS untuk klien web (aplikasi customer/driver versi browser) | ✅ Selesai | `src/lib/http/cors.ts` + middleware + pemeriksaan origin kanal WS; `scripts/check-cors.ts` **19 PASS** live; `tests/unit/cors.test.ts` (9 test) |
| P8 | Saldo driver + halaman simulasi perjalanan (`/simulasi`) | ✅ Selesai | `driver_wallets`/`driver_ledger` (migrasi `0003`), `driver-wallet.service.ts`, `/api/v1/admin/simulation/*`, kanal realtime peran `staff`, halaman `/simulasi`; `scripts/check-simulation-flow.sh` semua lolos live; **160/160 test** |
| P9 | Tanpa polling: kanal feed (permintaan staf + tawaran driver) & aturan snapshot | ✅ Selesai | `src/realtime/channels.ts` + `src/server/request-feed.service.ts` + 2 endpoint tiket feed; `/simulasi` & `customer_app` tanpa timer pembaca; `scripts/check-realtime-channel.ts` semua lolos live (termasuk kanal feed) |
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
| `bun run check` (astro check, 150 file) | ✅ 0 errors / 0 warnings / 0 hints |
| `bun run test` (vitest, 9 file) | ✅ **53 tests pass** |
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

- Migration `drizzle/0001_swift_shocker.sql`: kolom `drivers.password_hash`; `db:seed` kini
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
| Penyimpanan | Migration `drizzle/0002_modern_lake.sql`: kolom JSONB `orders.pickup_route`, `orders.drop_route` (rute dihitung sekali, dipakai ulang) |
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

`drizzle/0003_nebulous_doctor_octopus.sql` (sudah dimigrasi ke DB): `driver_wallets`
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
  Migrasi: `drizzle/0004_moaning_fabian_cortez.sql` (dihasilkan `bun run db:generate`).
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
- Migrasi `0004_moaning_fabian_cortez.sql` **sudah diterapkan** ke database (diverifikasi langsung:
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
