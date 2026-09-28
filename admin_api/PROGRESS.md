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
| `bun run build` | ✅ sukses — server entry + client bundle, adapter `@astrojs/node` standalone |
| `bun run db:migrate` | ✅ sukses — driver `pg` ke Postgres lokal `localhost:5432` |
| `bun run db:seed` | ⏸ belum dijalankan (melakukan reset semua tabel — tunggu konfirmasi) |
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
| `@node-rs/argon2` | Hash password sesuai rekomendasi keamanan (pre-built binary, cepat). |
| `jose` | JWT HS256 untuk realm `connect-mobile` & `connect-driver`. |
| `pg` + `@types/pg` | Driver node-postgres: koneksi TCP biasa, jalan untuk Postgres lokal & Neon. **Menggantikan `@neondatabase/serverless`** yang hanya untuk endpoint remote Neon (gagal ke localhost). |

Tabel tambahan di luar skema inti: `rate_limit_hits` (rate limit persisten, bukan in-memory) dan `idempotency_keys` (idempotency key unik per endpoint) — keduanya diwajibkan spesifikasi hardening CTX-7.

## Akun dev (setelah seed)

- Staff: `admin@` / `ops@` / `finance@` / `support@` `connect.id` — password `Connect#2026`
- Voucher: `HEMAT20`, `AKHIRPEKAN`, `NATAL2025`
