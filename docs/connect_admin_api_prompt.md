# Connect — Admin Dashboard + API (CTX 7)

Dokumen konteks untuk membangun **API backend** dan **Admin Dashboard** Connect.

Dashboard ini adalah panel operasional untuk tim internal (bukan untuk customer). Aplikasi
customer-nya sudah ada di repo ini (`flutter_customer_app_prompt.md`), dan **API di dokumen ini
harus melayani aplikasi Flutter tersebut** — bukan API fiksi yang dibuat dari nol.

Dokumen dipecah menjadi **7 blok konteks (CTX-1 … CTX-7)**. Bacakan blok yang relevan saja agar
konteks tidak membengkak:

| CTX | Isi | Dipakai saat |
| --- | --- | --- |
| CTX-1 | Domain & batasan produk | Awal kerja, saat ambigu soal fitur |
| CTX-2 | Stack, environment, perintah | Setup project |
| CTX-3 | Design system & UI | Membangun halaman dashboard |
| CTX-4 | Data model | Menulis schema & migration |
| CTX-5 | Kontrak API | Menulis endpoint |
| CTX-6 | Security, auth, ops | Auth, middleware, deploy |
| CTX-7 | Quality gate & anti-AI-slop | Setiap kali menulis kode |

**Aturan verifikasi library:** sebelum menulis kode yang menyentuh API library (Astro, Vue, Drizzle,
shadcn-vue, jose, dst.), cek dulu dokumentasinya lewat Context7:

```bash
npx ctx7@latest library "Astro" "server output and API routes"
npx ctx7@latest docs /withastro/astro "on-demand rendering and endpoint handlers"
```

Jangan menulis signature API dari ingatan. Training data sering tertinggal dari versi terkini.

---

## CTX-1 — Domain & Batasan Produk

### Yang dibangun

Dua deliverable dalam **satu project Astro** (`output: 'server'` + adapter Node):

1. **API** (`/api/v1/*`) — dikonsumsi aplikasi Flutter customer dan aplikasi driver.
2. **Admin Dashboard** (`/dashboard/*`) — dikonsumsi tim internal via browser.

Satu deployable, dua konsumen. Alasan: menghindari duplikasi tipe, validasi, dan business logic
tarif antara API dan dashboard.

### Aktor

| Aktor | Realm auth | Akses |
| --- | --- | --- |
| Customer | JWT bearer (dari app Flutter) | Endpoint `/api/v1/*` milik dirinya sendiri |
| Driver | JWT bearer, audience berbeda | Endpoint driver, hanya order yang ditugaskan |
| Admin | Cookie session (dashboard) | CRUD penuh + verifikasi driver |
| Ops | Cookie session | Order, driver, insentif — **tanpa** akses pembayaran |
| Finance | Cookie session | Settlement, payout, rekonsiliasi — read-only order |
| Support | Cookie session | Read-only + komentar tiket order |

RBAC berlaku di **server**, bukan di UI. Menyembunyikan menu bukan otorisasi.

### Cakupan fitur dashboard (v1)

Fungsional:

- **Dashboard ringkasan** — order hari ini, GMV, order gagal/batal, driver online, waktu tunggu rata-rata.
- **Orders** — tabel + filter (status, layanan, rentang tanggal, metode bayar), detail order
  (timeline status, rute, driver, tarif, pembayaran, alasan batal), aksi: assign/reassign driver,
  batalkan dengan alasan (tercatat di audit log), tambah catatan internal.
- **Drivers** — daftar, detail, verifikasi dokumen (KTP/SIM/STNK), status online-offline,
  suspend/aktifkan dengan alasan wajib.
- **Customers** — daftar, detail, riwayat order, blokir/unblokir akun.
- **Vouchers** — CRUD voucher (kode, tipe diskon, nilai, minimum transaksi, kuota, masa berlaku).
- **Payments** — daftar transaksi ConnectPay, saldo tidak konsisten, refund manual berjenjang
  (butuh approval Finance).
- **Settings** — tarif dasar per km, tarif minimum, biaya platform, jam operasional.
- **Audit log** — semua aksi mutasi oleh staff, read-only.

Endpoint API untuk aplikasi mobile (minimum v1):

- Auth: register, login, refresh, logout, `GET /me`.
- `POST /fare/estimate` — hitung tarif (satu-satunya sumber kebenaran tarif).
- `POST /orders` — buat order (wajib header `Idempotency-Key`).
- `GET /orders`, `GET /orders/:id`.
- `POST /orders/:id/cancel` — batal dengan alasan; **status baru berubah setelah API sukses**.
- `GET /orders/:id/track` — posisi driver (snapshot; pembaruan lewat kanal WSS).
- `GET /orders/:id/history` — riwayat perjalanan customer.
- `GET /vouchers/available?fare=`, `GET /payment-methods`.
  `fare` **opsional**: tanpa `fare` (layar Promo, pengguna belum memilih rute) filter
  `min_fare` dilewati dan `discount` bernilai `null` — diskon hanya dihitung kalau
  tarifnya diketahui. Jangan mengira-ngira diskon dari `value` voucher persentase.
- Driver: `POST /driver/availability`, `POST /orders/:id/accept`, `POST /orders/:id/arrive`,
  `POST /orders/:id/start`, `POST /orders/:id/complete`, `POST /driver/location`.

### Batasan (non-goal v1)

- Tidak ada self-service registrasi staff. Akun dashboard dibuat via seed/CLI, di-*invite* admin.
- Tidak ada mobile app untuk admin.
- Tidak ada multi-tenant/multi-kota di v1. Satu kota, satu zona.
- Tidak ada ML matching driver. Penugasan = manual + broadcast sederhana.

### Aturan domain yang tidak boleh dilanggar

1. Order batal **hanya** setelah API mengembalikan sukses. Jangan optimistically update status.
2. Urutan status order monoton: `pending → searching_driver → driver_assigned → driver_arriving →
   driver_arrived → trip_started → completed`. `cancelled` dari status sebelum `trip_started` boleh
   dilakukan **penumpang pemilik** maupun staf; `trip_started → cancelled` hanya boleh oleh **staf**
   dari dashboard (perjalanan dihentikan di tengah jalan, pembayaran yang masih `pending` ditandai
   `failed`, tanpa biaya sebagian). Transisi di luar itu = `409`.
   Dua daftar terpisah di `src/types/orders.ts`: `CANCELLABLE_STATUSES` (penumpang → medan DTO
   `can_cancel`) dan `STAFF_CANCELLABLE_STATUSES` (staf → medan DTO `can_cancel_staff`). Jangan pakai
   `can_cancel_staff` untuk klien penumpang.
3. Tarif dihitung **hanya** di server. Client tidak pernah mengirim harga.
4. Uang disimpan sebagai integer satuan terkecil IDR (rupiah utuh). Tidak ada `float`/`double`
   untuk uang, di layer mana pun, termasuk response JSON.
5. Setiap mutasi order menulis satu baris `order_events` (append-only) — itu sumber timeline.
6. **Uang berpindah saat order selesai, bukan saat order dibuat.** ConnectPay baru didebit di
   `completed`; order tunai tidak menyentuh dompet penumpang sama sekali, melainkan menagih **biaya
   layanan** ke saldo driver. Saldo driver tidak boleh minus: order tunai bersaldo kurang ditolak
   (`DRIVER_BALANCE_INSUFFICIENT`) dan ordernya **tetap** `trip_started` sampai driver top up.
7. **Biaya layanan dibaca dari konfigurasi tarif yang berlaku saat order dibuat**, bukan dari tarif
   hari ini — mengubah tarif tidak boleh mengubah pembagian uang order lama.
8. Status order tidak pernah ditulis langsung dari UI/halaman: satu-satunya jalur adalah
   `transitionOrder()` (validasi transisi + `order_events` + siaran realtime + efek samping
   pembayaran). Halaman simulasi pun memakainya.

---

## CTX-2 — Stack, Environment, dan Perintah

### Stack

| Layer | Pilihan | Catatan |
| --- | --- | --- |
| Framework | Astro 5 (`output: 'server'`) | Adapter `@astrojs/node` mode `standalone` |
| UI islands | Vue 3 (`@astrojs/vue`) + TypeScript | SFC, `<script setup lang="ts">` |
| Komponen | shadcn-vue (`new-york`, cssVariables) | Kode di-vendor ke repo, bukan dependency |
| Styling | Tailwind CSS v4, konfigurasi CSS-first | `@import "tailwindcss"` + `@theme inline` |
| Ikon | lucide-vue-next | |
| Database | PostgreSQL (Neon) | `@neondatabase/serverless` |
| ORM | Drizzle ORM + drizzle-kit | Migration SQL asli, di-commit |
| Validasi | Zod | Satu schema, dipakai ulang untuk input + tipe |
| JWT | `jose` | HS256 untuk mobile client |
| Password | `@node-rs/argon2` (argon2id) | Fallback `argon2`; jangan `md5`/`sha256` polos |
| Toast | `vue-sonner` | |
| Tabel | `@tanstack/vue-table` | Untuk tabel order/driver/customer |
| Form | `vee-validate` + `@vee-validate/zod` | |
| Tanggal | `date-fns` + locale `id` | Semua render waktu di zona `Asia/Jakarta` |
| Package manager | pnpm | Jangan campur dengan npm/yarn |
| Test | Vitest + Playwright | Lihat CTX-7 |
| Lint/format | ESLint (`typescript-eslint`) + Prettier + `prettier-plugin-astro` | |
| Deploy | Node runtime (Vercel/Fly/Railway/VPS) | Butuh Node, bukan static hosting |

Jangan menambah library baru kalau yang sudah ada bisa dipakai. Setiap dependency baru = satu
alasan tertulis di deskripsi PR ("kenapa bukan yang sudah ada").

### Setup project

Ikuti jalur resmi shadcn-vue untuk Astro:

```bash
pnpm create astro@latest connect-admin --template with-tailwindcss --install --add vue --git
cd connect-admin

# shadcn-vue
pnpm dlx shadcn-vue@latest init

# Blocks yang diminta
pnpm dlx shadcn-vue@latest add sidebar-07
pnpm dlx shadcn-vue@latest add login-03
```

`sidebar-07` dan `login-03` adalah **block**, bukan komponen tunggal. Ia men-generate banyak file
sekaligus (`app-sidebar.vue`, `nav-main.vue`, `nav-user.vue`, `team-switcher.vue`,
`sidebar-provider.vue`, dll.) ke `src/components/`. Setelah generate:

- Pindahkan blok dashboard ke `src/components/dashboard/`.
- **Wajib**: ganti `RouterLink`/`NuxtLink` → `<a href="...">`, dan `useRoute()`/`useRouter()` →
  props/`window.location` atau form POST ke Astro Action. Astro tidak punya Vue Router; menaruh
  block apa adanya akan error atau jadi link mati.
- Ganti `next/image` (kalau ada sisa) → `<img>` / `astro:assets`.

Sisa instalasi:

```bash
pnpm add -D @astrojs/node drizzle-kit vitest @vitest/coverage-v8 @playwright/test
pnpm add @neondatabase/serverless drizzle-orm zod jose @node-rs/argon2 \
         @tanstack/vue-table vee-validate @vee-validate/zod vue-sonner date-fns
```

### `astro.config.mjs`

```js
import { defineConfig } from 'astro/config';
import vue from '@astrojs/vue';
import tailwindcss from '@tailwindcss/vite';
import node from '@astrojs/node';

export default defineConfig({
  output: 'server',
  adapter: node({ mode: 'standalone' }),
  integrations: [vue()],
  vite: { plugins: [tailwindcss()] },
  security: { checkOrigin: true },   // proteksi CSRF untuk request on-demand
  server: { port: 4321, host: true },
});
```

Catatan: halaman statis tetap boleh pakai `export const prerender = true`. Halaman dashboard
**jangan** prerender — semua data per-user dan harus lewat session.

### Environment

`.env.example` (commit file ini, `.env` jangan):

```dotenv
# Database — Postgres terkelola, lihat CTX-6
DATABASE_URL=postgresql://user:password@host/dbname?sslmode=require

# Auth
JWT_SECRET=            # min 32 byte acak: openssl rand -base64 48
JWT_ISSUER=connect-api
SESSION_COOKIE_NAME=connect_admin_session
SESSION_TTL_HOURS=12
COOKIE_DOMAIN=

# Aplikasi
PUBLIC_APP_NAME=Connect
PUBLIC_TZ=Asia/Jakarta
DEFAULT_CITY=BANDUNG

# Opsional (fase realtime)
WS_TOKEN_SECRET=
```

Validasi env **sekali** di `src/env.ts` pakai Zod, dan lempar error saat boot kalau ada yang
kurang. Jangan biarkan `process.env.X!` tersebar di banyak file.

### Struktur folder

```text
connect-admin/
├─ astro.config.mjs
├─ components.json
├─ drizzle.config.ts
├─ drizzle/                        # migration SQL (commit ke git)
├─ src/
│  ├─ env.ts                       # validasi env, throw saat boot
│  ├─ middleware.ts                # guard /dashboard, request-id, auth API
│  ├─ db/
│  │  ├─ client.ts                 # koneksi Drizzle
│  │  ├─ schema/{users,drivers,orders,payments,vouchers,audit,index}.ts
│  │  └─ seed.ts                   # data dev; TIDAK boleh jalan di produksi
│  ├─ lib/
│  │  ├─ utils.ts                  # cn() dari shadcn
│  │  ├─ money.ts  datetime.ts  pagination.ts
│  │  ├─ http/{envelope.ts,errors.ts,validate.ts}
│  │  └─ auth/{jwt.ts,password.ts,session.ts,rbac.ts}
│  ├─ server/                      # business logic (framework-agnostic)
│  │  ├─ auth.service.ts  order.service.ts  fare.service.ts
│  │  ├─ driver.service.ts  payment.service.ts  voucher.service.ts
│  │  └─ audit.service.ts
│  ├─ pages/
│  │  ├─ api/v1/…                 # endpoint JSON
│  │  ├─ (auth)/login.astro  (auth)/register.astro
│  │  └─ (dashboard)/dashboard/{index,orders,drivers,customers,vouchers,payments,settings,audit}.astro
│  ├─ layouts/{DashboardLayout.astro,AuthLayout.astro}
│  ├─ components/{ui/,dashboard/,orders/,drivers/,…}
│  ├─ composables/
│  └─ styles/globals.css
└─ tests/{unit,e2e}/
```

Aturan lapisan: `pages/` boleh import `server/` dan `lib/`, tidak sebaliknya. `server/` tidak
boleh import `astro:*` atau `vue`. Business logic yang butuh `Astro.request` berarti tempatnya
salah.

---

## CTX-3 — Design System & UI

### Prinsip

Dashboard internal. Prioritasnya **kepadatan informasi dan kecepatan**, bukan kesan "produk keren".
Hindari hero section, ilustrasi besar, dan animasi dekoratif di dashboard.

### Block yang dipakai

- **`sidebar-07`** → shell dashboard. Sidebar collapsible dengan mode icon, `SidebarProvider` +
  `SidebarInset`. Ini layout utama `/dashboard/*`, jangan menulis sidebar sendiri.
- **`login-03`** → halaman login **dan** register (dua kolom: form + panel brand). Register =
  varian `login-03` dengan field tambahan (nama, email, password, konfirmasi) — reuse komponennya,
  jangan bikin halaman baru dari nol.

Block shadcn-vue itu titik awal, bukan hasil akhir. Setelah di-generate:

1. Ganti semua link internal ke `<a href>` (Astro, tanpa Vue Router).
2. Ganti string placeholder berbahasa Inggris ke copy Indonesia (lihat aturan copy di bawah).
3. Sesuaikan token warna ke brand Connect (CTX-3 bagian token) — jangan biarkan warna default
   netral kalau brand butuh aksen hijau.
4. Hapus menu/komponen blok yang tidak dipakai. Sisa file yang tidak direferensikan = slop.

### Token warna

Brand app customer memakai hijau. Token di `src/styles/globals.css` harus mengikuti, dalam
format oklch, dengan `:root` + `.dark`:

```css
:root {
  --primary: oklch(0.72 0.19 148);          /* hijau brand */
  --primary-foreground: oklch(0.99 0 0);
  --success: oklch(0.65 0.17 145);
  --warning: oklch(0.78 0.15 80);
  --destructive: oklch(0.58 0.24 27);
  --radius: 0.625rem;
}
```

Tambahkan `--color-success`/`--color-warning` ke blok `@theme inline` supaya bisa dipakai sebagai
utility (`bg-success`, `text-warning`). Jangan hardcode hex di komponen — kalau butuh warna baru,
tambahkan token.

### Status order → badge

Satu tempat, satu kebenaran (`src/components/orders/order-status-badge.vue`):

| Status | Warna | Label |
| --- | --- | --- |
| `pending` | muted | Menunggu |
| `searching_driver` | warning | Mencari driver |
| `driver_assigned` | info | Driver ditugaskan |
| `driver_arriving` | info | Driver menuju lokasi |
| `driver_arrived` | info | Driver tiba |
| `trip_started` | primary | Dalam perjalanan |
| `completed` | success | Selesai |
| `cancelled` | destructive | Dibatalkan |

Jangan menulis map status di lebih dari satu file. Kalau butuh di tempat lain, import.

### Copy (bahasa)

- Semua teks UI **Indonesia**, sentence case, tanpa emoji, tanpa tanda seru berlebihan.
- Istilah domain konsisten: `jemput`, `tujuan`, `tarif`, `driver`, `penumpang`, `saldo`, `top up`.
  Jangan campur `pickup`/`drop` di UI (boleh di kode sebagai nama kolom/field API).
- Angka & mata uang: `Rp90.000` (tanpa spasi, pemisah ribuan titik), waktu `28 Sep 2026, 14:05 WIB`,
  tanggal relatif hanya untuk < 7 hari ("2 jam lalu").
- Pesan error menjelaskan langkah berikutnya, bukan status teknis. Salah:
  `"Error 500"`. Benar: `"Gagal menyimpan perubahan. Coba lagi sebentar lagi."`
- Empty state menyebut aksi spesifik: `"Belum ada order dengan filter ini. Reset filter."`, bukan
  `"Tidak ada data"`.
- Label tombol = kata kerja + objek: `"Simpan perubahan"`, `"Batalkan order"`, `"Verifikasi driver"`.

### Interaksi yang wajib benar

- **Aksi destruktif** (batalkan order, suspend driver, blokir akun, refund) selalu lewat
  `AlertDialog` dengan konsekuensi eksplisit dan, kalau perlu, alasan wajib diisi.
- **Loading**: skeleton untuk muat awal tabel; spinner inline hanya di dalam tombol untuk aksi
  yang berjalan. Jangan spinner layar penuh untuk aksi kecil.
- **Empty vs error dibedakan.** Empty = ilustrasi ringan + CTA. Error = pesan + tombol "Coba lagi".
- **Tabel**: header sticky, kolom angka rata kanan, kolom aksi rata kanan, lebar kolom stabil
  antar-halaman, pagination cursor-based.
- **Optimistic update dilarang** untuk mutasi status (lihat aturan domain #1). UI menunggu response.
- **Responsif**: ≥1280px sidebar terbuka, 768–1279px sidebar icon, <768px sidebar jadi sheet.
  Tabel lebar → scroll horizontal, jangan menyembunyikan kolom kritis.
- **Dark mode**: semua token punya pasangan `.dark`. Cek kontras teks muted di dark.

---

## CTX-4 — Data Model

Postgres via Drizzle. Semua nama tabel/kolom `snake_case`; kolom dikutip di SQL mentah.

### Konvensi wajib

- **PK**: `uuid` (`uuid_generate_v7()` atau `gen_random_uuid()`). Jangan auto-increment int yang
  diekspos ke URL API.
- **Waktu**: `timestamptz`, selalu UTC di DB; render di `Asia/Jakarta` hanya di UI.
- **Uang**: `bigint` rupiah utuh, nama kolom berakhiran `_amount` / `_fare` dan tipe-nya integer.
  Tidak ada `numeric` pecahan untuk transaksi, tidak ada float di JSON.
- **Enum**: `pgEnum` dengan nilai `snake_case` (harus sama dengan `OrderStatus` di app Flutter:
  `pending, searching_driver, driver_assigned, driver_arriving, driver_arrived, trip_started,
  completed, cancelled`).
- **Geometri**: `lat`/`lng` sebagai `double precision` untuk v1. Kalau nanti butuh query radius,
  tambah kolom `geography(Point,4326)` + index GiST, jangan bongkar yang lama.
- **Soft delete**: hanya untuk `users` dan `drivers` (`deleted_at timestamptz`). Order tidak pernah
  dihapus.
- **Setiap tabel**: `created_at`, `updated_at` (`defaultNow()`, update di aplikasi via helper, bukan
  trigger tersembunyi).

### Tabel inti

```ts
// src/db/schema/orders.ts (potongan)
export const orderStatus = pgEnum('order_status', [
  'pending', 'searching_driver', 'driver_assigned', 'driver_arriving',
  'driver_arrived', 'trip_started', 'completed', 'cancelled',
]);

export const orders = pgTable('orders', {
  id: uuid('id').primaryKey().defaultRandom(),
  code: text('code').notNull().unique(),                 // ORD-2026-0001
  customerId: uuid('customer_id').notNull().references(() => users.id),
  driverId: uuid('driver_id').references(() => drivers.id),
  serviceType: text('service_type').notNull(),           // ojek | motor | car
  status: orderStatus('status').notNull().default('pending'),
  pickupAddress: text('pickup_address').notNull(),
  pickupLat: doublePrecision('pickup_lat').notNull(),
  pickupLng: doublePrecision('pickup_lng').notNull(),
  dropAddress: text('drop_address').notNull(),
  dropLat: doublePrecision('drop_lat').notNull(),
  dropLng: doublePrecision('drop_lng').notNull(),
  distanceMeters: integer('distance_meters').notNull(),
  fare: bigint('fare', { mode: 'number' }).notNull(),     // rupiah utuh
  discount: bigint('discount', { mode: 'number' }).notNull().default(0),
  total: bigint('total', { mode: 'number' }).notNull(),
  voucherId: uuid('voucher_id').references(() => vouchers.id),
  paymentMethod: text('payment_method').notNull(),        // cash | connectpay
  cancelReason: text('cancel_reason'),
  cancelledBy: text('cancelled_by'),                      // customer | driver | ops | system
  cancelledAt: timestamp('cancelled_at', { withTimezone: true }),
  createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
}, (t) => [
  index('orders_status_created_idx').on(t.status, t.createdAt),
  index('orders_customer_idx').on(t.customerId, t.createdAt),
  index('orders_driver_idx').on(t.driverId, t.createdAt),
  uniqueIndex('orders_code_idx').on(t.code),
]);
```

```ts
// src/db/schema/chat.ts — chat penumpang ↔ driver, satu ruang per order (docs/chat_api.md)
export const chatSenderRole = pgEnum('chat_sender_role', ['customer', 'driver']);

export const orderMessages = pgTable('order_messages', {
  id: uuid('id').primaryKey().defaultRandom(),
  orderId: uuid('order_id').notNull().references(() => orders.id, { onDelete: 'cascade' }),
  senderRole: chatSenderRole('sender_role').notNull(),
  senderId: uuid('sender_id').notNull(),        // polimorfik: users.id atau drivers.id (seperti order_events.actor_id)
  body: text('body').notNull(),                 // 1..500 karakter, dijaga chat.service
  readAt: timestamp('read_at', { withTimezone: true }),
  createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
});
```

Tabel lain (detail kolom mengikuti aturan yang sama):

| Tabel | Isi pokok |
| --- | --- |
| `users` | customer; `email` unique, `phone` unique, `password_hash`, `name`, `status` (`active`/`blocked`), `deleted_at` |
| `staff_users` | akun dashboard; `email` unique, `password_hash`, `role` (`admin`/`ops`/`finance`/`support`), `status`, `last_login_at` |
| `dashboard_sessions` | session cookie: `staff_user_id`, `token_hash`, `expires_at`, `ip`, `user_agent`, `revoked_at` |
| `drivers` | `user_id` (kalau driver juga punya akun app), `name`, `phone`, `vehicle_type`, `plate_number`, `status` (`pending`/`active`/`suspended`), `is_online`, `last_lat`, `last_lng`, `last_seen_at` |
| `driver_documents` | `driver_id`, `kind` (`ktp`/`sim`/`stnk`), `file_url`, `verified_at`, `verified_by`, `rejection_reason` |
| `order_events` | append-only timeline: `order_id`, `from_status`, `to_status`, `actor_type`, `actor_id`, `note`, `created_at` |
| `order_notes` | catatan internal ops: `order_id`, `staff_user_id`, `body`, `created_at` |
| `payments` | `order_id`, `method`, `amount`, `status` (`pending`/`paid`/`failed`/`refunded`), `provider_ref`, `paid_at` |
| `wallets` | saldo ConnectPay customer: `user_id` unique, `balance` (bigint), `updated_at` |
| `wallet_ledger` | append-only: `wallet_id`, `delta`, `reason`, `ref_order_id`, `balance_after` |
| `driver_wallets` | saldo driver (terpisah dari `wallets` karena driver bukan `users`): `driver_id` unique, `balance` (bigint), `updated_at` |
| `driver_ledger` | append-only: `driver_wallet_id`, `delta`, `reason` (`trip_earning`/`platform_fee`/`topup`/`adjustment`), `ref_order_id`, `balance_after`; **unique `(ref_order_id, reason)`** = kunci idempotensi penyelesaian |
| `vouchers` | `code` unique, `type` (`fixed`/`percent`), `value`, `max_discount`, `min_fare`, `quota`, `used_count`, `starts_at`, `ends_at`, `is_active` |
| `voucher_redemptions` | `voucher_id`, `user_id`, `order_id` unique, `discounted_amount` |
| `fare_configs` | konfigurasi tarif berversi: `service_type`, `base_fare`, `per_km`, `min_fare`, `platform_fee`, `effective_from` |
| `audit_logs` | `staff_user_id`, `action`, `entity_type`, `entity_id`, `before` jsonb, `after` jsonb, `ip`, `created_at` |
| `idempotency_keys` | `key` unique, `endpoint`, `request_hash`, `response_body` jsonb, `status`, `created_at` |

Aturan konsistensi uang: setiap perubahan `wallets.balance` **wajib** menulis satu baris
`wallet_ledger` dengan `balance_after` di transaksi DB yang sama. Kalau `SUM(delta) != balance`,
itu bug — sediakan query pengecekan di `scripts/check-wallet-integrity.ts`. Aturan yang sama berlaku
untuk `driver_wallets`/`driver_ledger`, dengan tambahan: **saldo driver tidak boleh minus**
(pengurangan yang melebihi saldo ditolak, bukan menghasilkan saldo negatif), dan
`(ref_order_id, reason)` unik sehingga penyelesaian yang terpanggil dua kali tidak pernah
menggandakan uang.

Pembagian uang saat order selesai (satu sumber: `driverSettlementPlan()` di
`src/server/driver-wallet.service.ts`):

| Metode bayar | Penumpang | Driver |
| --- | --- | --- |
| `connectpay` | saldo didebit saat order selesai | dikredit `total − biaya layanan` (`trip_earning`) |
| `cash` | bayar langsung ke driver | ditagih biaya layanan (`platform_fee`); saldo kurang → order **tidak** diselesaikan |

Biaya layanan tidak disimpan di `orders`; ia diambil dari `fare_configs` yang berlaku **pada saat
order dibuat**, jadi angkanya tetap sama walau tarif diubah setelahnya.

### Migration

```bash
pnpm drizzle-kit generate     # bikin SQL
pnpm drizzle-kit migrate      # jalankan
```

- File migration **di-commit**. Review SQL-nya sebelum merge.
- Produksi: selalu `migrate`, **jangan** `drizzle-kit push`.
- Perubahan destruktif (drop kolom/tabel, ubah tipe) = migration terpisah dengan langkah
  backfill, dan tidak digabung dengan perubahan fitur.
- `pnpm db:seed` hanya untuk dev dan wajib menolak jalan kalau `NODE_ENV=production`.

---

## CTX-5 — Kontrak API

### Prinsip

- Base path `/api/v1`. Versi baru = `/api/v2`, jangan mengubah arti field di v1.
- Resource pakai `snake_case` (konsisten dengan kolom DB — mempermudah, dan app Flutter sudah
  memakai nama field ini di modelnya).
- Handler tipis: parse → validasi Zod → panggil `server/*.service.ts` → bentuk envelope. Tidak ada
  query DB langsung di file route kecuali baca-satu-tabel read-only.
- Semua handler `export const prerender = false` (default di `output: 'server'`, tapi tulis eksplisit
  di endpoint yang bergantung waktu/auth).

### Envelope

Sukses:

```json
{ "data": { }, "meta": { "request_id": "req_01J..." } }
```

List:

```json
{
  "data": [],
  "meta": { "request_id": "req_01J...", "next_cursor": "eyJpZCI6…", "has_more": true }
}
```

Error:

```json
{
  "error": { "code": "ORDER_INVALID_STATUS", "message": "Order sudah dalam perjalanan.", "details": {} },
  "meta": { "request_id": "req_01J..." }
}
```

`code` itu konstan dan `SCREAMING_SNAKE`; `message` untuk manusia. Klien Flutter boleh bercabang
pada `code`, tidak pernah pada `message`.

### Status HTTP

| Kode | Kapan |
| --- | --- |
| 200 / 201 / 204 | Sukses / dibuat / tanpa body |
| 400 | Payload tidak valid (detail field di `details`) |
| 401 | Token tidak ada/kadaluarsa |
| 403 | Token valid, tidak punya izin |
| 404 | Resource tidak ada **atau** bukan milik pemanggil |
| 409 | Konflik status (transisi order tidak sah, kuota voucher habis) |
| 422 | Validasi bisnis gagal (jarak > batas, saldo kurang) |
| 429 | Rate limit; sertakan header `Retry-After` |
| 500 | Bug. Log lengkap, response generik |

Catatan: 404 dipakai untuk resource milik orang lain supaya keberadaannya tidak bocor.

### Endpoint inti

| Method | Path | Auth | Idempotent |
| --- | --- | --- | --- |
| POST | `/auth/register` | – | tadinya ya, pakai `Idempotency-Key` |
| POST | `/auth/login` | – | – |
| POST | `/auth/refresh` | refresh token | – |
| POST | `/auth/logout` | bearer | – |
| GET | `/me` | bearer | – |
| POST | `/fare/estimate` | bearer | – |
| POST | `/orders` | bearer customer | **wajib `Idempotency-Key`** |
| GET | `/orders?status=&cursor=&limit=` | bearer | – |
| GET | `/orders/:id` | bearer (owner/driver) | – |
| POST | `/orders/:id/cancel` | bearer (owner) | wajib `Idempotency-Key` |
| GET | `/orders/:id/track` | bearer | – |
| GET | `/orders/:id/messages?limit=&cursor=&after=` | bearer (penumpang pemilik / driver yang ditugaskan) | – |
| POST | `/orders/:id/messages` | bearer (penumpang pemilik / driver yang ditugaskan) | – |
| GET | `/vouchers/available?fare=` | bearer | `fare` opsional |
| GET | `/payment-methods` | bearer | – |
| POST | `/driver/availability` | bearer driver | – |
| POST | `/driver/location` | bearer driver | – |

Admin (cookie session, hanya dipanggil dari dashboard):

| Method | Path | Role |
| --- | --- | --- |
| GET | `/admin/orders` | ops, finance, support, admin |
| POST | `/admin/orders/:id/assign` | ops, admin |
| POST | `/admin/orders/:id/cancel` | ops, admin |
| POST | `/admin/drivers/:id/verify` | ops, admin |
| POST | `/admin/drivers/:id/suspend` | ops, admin |
| GET/POST | `/admin/vouchers` | ops, admin |
| GET | `/admin/payments` | finance, admin |
| POST | `/admin/payments/:id/refund` | finance, admin |
| GET/PATCH | `/admin/settings/fares` | admin |
| GET | `/admin/audit-logs` | admin |
| POST | `/admin/orders/:id/channel-ticket` | ops, finance, support, admin (`order:read`) |
| GET | `/admin/simulation/options` | `simulation:run` (admin, ops) |
| GET | `/admin/simulation/requests` | `simulation:run` |
| POST | `/admin/simulation/requests/:id/attach` | `simulation:run` |
| POST | `/admin/simulation/orders` | `simulation:run` (cadangan tanpa aplikasi penumpang) |
| GET | `/admin/simulation/orders/:id` | `simulation:run` |
| POST | `/admin/simulation/orders/:id/actions` | `simulation:run` |
| POST | `/admin/simulation/topup` | `simulation:run` |

Endpoint simulasi menjalankan satu perjalanan penuh untuk keperluan pengujian/demo **lewat jalur
produksi yang sama** (`placeOrderForCustomer`, `assignDriverToOrder`, `transitionOrder`,
`completePickupAndStartTrip`, `completeOrderByDriver`) — bukan salinan logika. **Langkah 1 selalu
mengambil permintaan nyata yang dikirim penumpang dari aplikasi mobile**
(`GET /admin/simulation/requests` → `POST …/attach`); permintaan yang sudah punya driver ditolak
`ORDER_ALREADY_ASSIGNED` dan pengambilannya dicatat sebagai `order.simulate_attach`. Staf tidak
membuat permintaan penumpang kecuali sebagai cadangan (`POST /admin/simulation/orders`). Aksi langkah 2–6
memakai satu endpoint dengan `discriminatedUnion` (`assign_driver`, `move`, `pickup`, `complete`,
`cancel`). `simulation:run` dipisahkan dari `order:*` karena halaman ini bertindak atas nama
penumpang **dan** driver. Halaman `/simulasi` sengaja tidak masuk sidebar, tetapi tetap dijaga
middleware (sesi staf) + izin `simulation:run`.

### Aturan endpoint

1. **Idempotency**: `POST /orders` dan `cancel` menerima `Idempotency-Key` (UUID dari client).
   Server menyimpan hasil di `idempotency_keys` dan mengembalikan response yang sama untuk key yang
   sama dalam 24 jam. Tanpa ini, double-tap tombol = dua order.
2. **Pagination**: cursor-based, `limit` default 20, maksimum 100. Dilarang `OFFSET` untuk dataset
   order. Response selalu sertakan `has_more`.
3. **Filter**: hanya field yang ada di whitelist Zod. Filter tanggal pakai rentang
   `from`/`to` (ISO 8601, inklusif-eksklusif) dan dihitung di `Asia/Jakarta` untuk input tanggal
   polos.
3b. **Parameter query tidak boleh wajib di luar keperluan.** Query string adalah input opsional
   menurut sifatnya: form HTML mengirim **semua** field termasuk yang kosong (`?service=&from=`),
   dan klien mobile menghilangkan key yang nilainya null. Karena itu:
   - schema query wajib menerima query kosong (`?`) — parameter yang tidak dikirim harus punya
     `default` atau berarti "tanpa filter"; ada test yang menjaga ini untuk semua schema;
   - nilai kosong (`?fare=`, `?lat=`) diperlakukan sebagai **tidak dikirim**, bukan `400` —
     pakai `optionalQuery()` / `queryOrDefault()` di `src/schemas/orders.ts`;
   - hati-hati `z.coerce.number()`: `''` menjadi `0`, sehingga `?lat=&lng=` dulu diam-diam dibaca
     sebagai posisi 0,0. Normalisasi kosong **sebelum** coerce;
   - kalau parameter benar-benar wajib, jelaskan alasannya di schema dan pastikan klien selalu
     mengirimnya (mis. `fare` untuk `GET /vouchers/available` sengaja dibuat opsional karena menu
     Promo tidak punya konteks tarif).
4. **Rate limit**: auth 10 req/menit/IP (login gagal dihitung), `POST /orders` 20 req/menit/user,
   endpoint baca 120 req/menit/user. Implementasi: tabel/Redis, bukan variabel in-memory.
5. **Realtime tracking**: WebSocket `/ws/v1/tracking?token=` mengirim
   `{ type: 'driver_location' | 'status_changed', payload }`. Fallback: `GET /orders/:id/track`
   tiap 5 detik. Client harus menangani reconnect dengan backoff, dan server tidak boleh crash saat
   socket putus.
6. **Perubahan status order** selalu lewat satu fungsi `transitionOrder(orderId, to, actor)` di
   `order.service.ts` yang memvalidasi transisi + menulis `order_events`. Tidak ada `UPDATE orders
   SET status = …` di tempat lain.
7. **Tarif** hanya dari `fare.service.ts` yang membaca `fare_configs` versi aktif. Response
   `fare/estimate` mengembalikan rincian: `base_fare`, `distance_meters`, `distance_fare`,
   `platform_fee`, `discount`, `total`, `currency: "IDR"`, semuanya integer.

Contoh handler:

```ts
// src/pages/api/v1/orders/index.ts
import type { APIRoute } from 'astro';
import { z } from 'zod';
import { ok, fail, readJson } from '@/lib/http/envelope';
import { requireCustomer } from '@/lib/auth/jwt';
import { createOrder } from '@/server/order.service';

const CreateOrder = z.object({
  service_type: z.enum(['ojek', 'motor', 'car']),
  pickup: z.object({ address: z.string().min(3), lat: z.number().min(-90).max(90), lng: z.number().min(-180).max(180) }),
  drop: z.object({ address: z.string().min(3), lat: z.number().min(-90).max(90), lng: z.number().min(-180).max(180) }),
  payment_method: z.enum(['cash', 'connectpay']),
  voucher_code: z.string().trim().toUpperCase().optional(),
});

export const POST: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const parsed = CreateOrder.safeParse(await readJson(request));
  if (!parsed.success) return fail('VALIDATION_ERROR', 400, parsed.error.flatten());

  const key = request.headers.get('Idempotency-Key');
  if (!key) return fail('IDEMPOTENCY_KEY_REQUIRED', 400);

  const result = await createOrder({ userId: user.id, input: parsed.data, idempotencyKey: key });
  return result instanceof Response ? result : ok(result, 201);
};
```

Perhatikan: tidak ada `try/catch` yang menelan semua error. Error tak terduga dibiarkan naik ke
error handler global (yang mencatat `request_id`), bukan diubah jadi `500` buta di setiap handler.

---

## CTX-6 — Security, Auth, dan Ops

### Dua realm auth, sengaja dipisah

| | Mobile (customer/driver) | Dashboard (staff) |
| --- | --- | --- |
| Kredensial | access token JWT (15 menit) + refresh token (30 hari) | session cookie |
| Transport | header `Authorization: Bearer` | cookie `HttpOnly` |
| Penyimpanan | secure storage di app | cookie `Secure; HttpOnly; SameSite=Lax; Path=/` |
| Audience claim | `connect-mobile` | `connect-admin` |
| Revoke | refresh token di-hash di DB (`refresh_tokens`) | baris `dashboard_sessions.revoked_at` |

Token **tidak boleh** lintas realm: JWT mobile dengan `aud: connect-mobile` harus ditolak di
`/api/v1/admin/*`, dan cookie dashboard tidak berlaku untuk endpoint mobile.

### Password

- argon2id via `@node-rs/argon2`. Parameter minimum: `memoryCost: 19456` (19 MiB), `timeCost: 2`,
  `parallelism: 1` — sesuaikan, tapi jangan turun di bawah ini.
- Tidak ada password yang pernah di-log, di-response, atau masuk `audit_logs.before/after`.
- Reset password dan invite pakai token sekali-pakai, hash di DB, TTL ≤ 1 jam.

### Session dashboard

- Token acak 32 byte, **hanya hash SHA-256-nya** yang disimpan di `dashboard_sessions`.
- Sliding expiration: perpanjang kalau sisa umur < 25%, jangan setiap request (tulis DB itu mahal).
- Logout = `revoked_at` di-set. Ganti parameter auth = revoke semua sesi staff itu.

### CSRF

- `security.checkOrigin: true` di Astro config (sudah di CTX-2) menolak request on-demand
  lintas-origin.
- Form dashboard = POST biasa (Astro Action) atau fetch dengan header `Origin` yang valid. **Jangan**
  menaruh mutasi di `GET`.
- Endpoint API mobile pakai bearer token, jadi tidak butuh CSRF token — tapi tetap tolak cookie
  sebagai sumber identitas di `/api/v1/*` non-admin.

### RBAC

```ts
// src/lib/auth/rbac.ts
const PERMISSIONS = {
  admin:   ['*'],
  ops:     ['order:*', 'driver:*', 'voucher:*', 'user:read', 'user:block'],
  finance: ['payment:*', 'order:read', 'refund:approve'],
  support: ['order:read', 'order:note', 'user:read'],
} as const;
```

`requirePermission(staff, 'order:cancel')` dipanggil di handler, bukan disimpulkan dari menu yang
tampil. Setiap penolakan izin dicatat ke `audit_logs`.

### Audit log

Wajib ditulis untuk: batalkan order, assign/reassign driver, verifikasi/tolak dokumen driver,
suspend/blokir akun, refund, ubah tarif, buat/ubah voucher, create/revoke staff, login gagal
berulang.

Isi `before`/`after` = **field yang berubah saja**, bukan seluruh row. Redaksi field sensitif
(`password_hash`, token) sebelum menulis.

### Rate limit & abuse

- Login: 10/menit/IP, kunci 15 menit setelah 5 kegagalan per akun.
- `POST /orders`: 20/menit/user, plus cek order aktif (maksimum 1 order berjalan per customer).
- Body size limit di endpoint JSON: 64 KB. Upload dokumen: 5 MB, tipe MIME di-whitelist, simpan di
  object storage (bukan filesystem container yang ephemeral).

### Header & hardening

- `Content-Type: application/json; charset=utf-8` untuk API.
- Security headers: `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`,
  `Strict-Transport-Security`, dan CSP yang mengizinkan hanya origin sendiri (nonce untuk script
  inline Astro).
- CORS: **tidak** ada `Access-Control-Allow-Origin: *` di endpoint ber-auth. Kalau butuh untuk web
  klien, daftar origin eksplisit.
- `X-Request-Id` diterima atau dibuat, diikutkan ke log dan ke `meta.request_id`.

### Logging

- Log terstruktur JSON: `timestamp`, `level`, `request_id`, `route`, `status`, `duration_ms`,
  `actor_type`, `actor_id`. **Jangan** log body request berisi kredensial atau PII (no telepon,
  alamat lengkap) — log `user_id` saja.
- Error 5xx disertai stack trace di server log, tidak pernah dikirim ke klien.

### Database (Neon)

Postgres terkelola, direkomendasikan Neon (serverless, pooling cocok untuk runtime Node/serverless,
free tier memadai untuk dev):

1. Buat project di Neon, salin connection string dari *Connection Details*.
2. Simpan sebagai `DATABASE_URL` (selalu dengan `sslmode=require`).

```ts
// src/db/client.ts
import { neon } from '@neondatabase/serverless';
import { drizzle } from 'drizzle-orm/neon-http';
import * as schema from './schema';

const sql = neon(process.env.DATABASE_URL!);
export const db = drizzle(sql, { schema });
```

Aturan:

- Semua akses DB lewat `src/db/client.ts`. Tidak ada `new Pool()` liar di service.
- `SET statement_timeout` / batas query: jangan ada `SELECT *` tanpa `LIMIT` pada tabel order,
  ledger, atau audit log.
- Backup: aktifkan point-in-time recovery. Uji restore sekali sebelum produksi, dan tulis
  langkahnya di `docs/runbook.md`.
- Migration dijalankan sebagai langkah deploy terpisah, sebelum instance baru menerima traffic.

### Ops minimum

- Health check `GET /api/health` → status DB + versi build (tanpa data sensitif).
- `docs/runbook.md`: cara restore DB, rotate `JWT_SECRET` (dengan catatan semua sesi logout),
  menaikkan tarif, membatalkan order macet.
- Alert: error rate 5xx > 1% selama 5 menit, dan antrean order `searching_driver` > 10 menit tanpa
  driver.

---

## CTX-7 — Quality Gate & Anti-AI-Slop

Bagian ini mengikat. Kode yang melanggar aturan di sini belum selesai, walaupun fitur "bisa jalan".

### Aturan anti-slop (wajib)

**Kejujuran kode**

1. Tidak ada mock/dummy/hardcoded data di jalur produksi. Data contoh hanya di `db/seed.ts` dan
   fixture test.
2. Tidak ada `TODO`, `FIXME`, atau `// implement nanti` yang di-commit. Kalau belum jadi, jangan
   tulis filenya.
3. Tidak ada `console.log` sisa debugging. Pakai logger terstruktur di CTX-6.
4. Tidak ada handler yang sukses secara palsu (mengembalikan 200 dengan data kosong karena belum
   diimplementasi). Lebih baik `501` eksplisit.
5. Komentar hanya untuk **kenapa**, bukan **apa**. `// increment counter` di atas `counter++` =
   hapus. Jangan mengomentari setiap blok kode.
6. Tidak ada file/komponen/fungsi yang tidak direferensikan. Sisa generate blok shadcn yang tidak
   dipakai harus dihapus.
7. Tidak ada duplikasi kebenaran: tarif, transisi status, map status→badge, dan aturan validasi
   masing-masing ada di **satu** tempat.

**Tipe & data**

8. `strict: true` di tsconfig. Dilarang `any`, `as unknown as`, `@ts-ignore`. Kalau tipe library
   salah, bikin tipe sempit sendiri di `src/types/`.
9. Semua input eksternal (body, query, param, header) divalidasi Zod di boundary. Tidak ada
   `request.json()` yang langsung dipakai.
10. Uang integer rupiah. Kalau muncul `parseFloat` pada nilai uang, itu bug.
11. Waktu selalu UTC di DB/kode; konversi zona hanya di formatter. Dilarang menyimpan string tanggal
    yang tidak berzona.
12. Response API dibentuk dari tipe eksplisit, bukan `return order` mentah yang membocorkan
    `password_hash` atau kolom internal. Pakai `toOrderDTO(order)`.

**Error handling**

13. Dilarang `try { … } catch (e) {}` kosong, dan dilarang menangkap lalu mengembalikan `500`
    generik di setiap handler. Error bisnis = kelas error bertipe (`AppError` dengan `code` + status);
    error tak terduga naik ke handler global.
14. Pesan error tidak membocorkan detail internal (nama constraint, query SQL, stack).

**UI**

15. Dilarang tampilan generik ala template AI: gradien ungu-biru, glassmorphism di dashboard, emoji
    di judul, copy seperti "Welcome to your dashboard 🚀", "Lorem ipsum", angka palsu
    (`$12,345`), avatar placeholder berulang, ikon dekoratif tanpa fungsi.
16. Dashboard memakai `sidebar-07` yang sudah di-generate dan disesuaikan ke token brand Connect —
    bukan sidebar buatan sendiri, dan bukan blok default yang dibiarkan utuh apa adanya.
17. Setiap tabel punya loading skeleton, empty state, dan error state yang nyata. Tiga state, bukan
    satu spinner.
18. Semua teks mengikuti aturan copy CTX-3. Tidak ada sisa bahasa Inggris dari blok shadcn.
19. Tidak ada `Alert`/`Dialog` untuk hal yang tidak destruktif. Sebaliknya, aksi destruktif wajib
    konfirmasi.
20. Aksesibilitas dasar: setiap input punya `label`, tombol ikon punya `aria-label`, fokus keyboard
    terlihat, kontras teks ≥ 4.5:1, form bisa disubmit dengan Enter.

**Performa**

21. Tidak ada query di dalam loop (N+1). Pakai join atau `inArray`.
22. Tidak ada endpoint list tanpa `LIMIT`.
23. Batch data untuk tabel besar: server-side pagination, bukan render 10.000 baris lalu filter di
    klien.

### Verifikasi sebelum bilang selesai

```bash
pnpm astro check        # tipe + diagnosa Astro/Vue
pnpm lint
pnpm test               # Vitest
pnpm test:e2e           # Playwright
pnpm build              # build produksi harus hijau
```

Kalau salah satu gagal, tugas belum selesai. Laporkan output apa adanya, jangan diklaim hijau.

### Test yang bernilai (bukan snapshot spam)

- **Unit**: `fare.service` (tarif minimum, jarak 0, pembulatan, diskon > tarif → total tidak negatif),
  `transitionOrder` (semua transisi sah + minimal 5 transisi tidak sah → `409`),
  validasi voucher (kuota habis, kedaluwarsa, minimum tidak terpenuhi),
  `wallet` (ledger vs balance konsisten), sesi & JWT (token lintas realm ditolak).
- **Integrasi**: `POST /orders` dua kali dengan `Idempotency-Key` sama → satu order;
  register→login→`/me`; akses `/admin/*` dengan role `support` untuk refund → 403.
- **E2E (Playwright)**: login → dashboard tampil dengan data nyata; buka detail order → ubah status
  → timeline bertambah; batalkan order tanpa konfirmasi → ditolak; logout → `/dashboard` redirect ke
  login.

Tidak perlu test yang hanya mengecek bahwa komponen "bisa dirender" atau snapshot markup besar.

### Definisi selesai (Definition of Done)

- [ ] Fitur berjalan dengan data dari Postgres, bukan mock.
- [ ] Schema + migration di-commit dan sudah dijalankan di DB dev.
- [ ] Endpoint punya validasi Zod, otorisasi, dan kode error yang terdokumentasi.
- [ ] Mutasi menulis `audit_logs` (kalau aksi staff) dan `order_events` (kalau perubahan order).
- [ ] Tiga state UI (loading/empty/error) ada dan benar.
- [ ] Copy Indonesia, konsisten dengan glosarium CTX-3.
- [ ] `astro check`, `lint`, `test`, `build` hijau.
- [ ] Tidak ada pelanggaran daftar anti-slop di atas.
- [ ] Kalau menambah dependency atau menambah tabel: ada alasan tertulis singkat.

### Urutan pengerjaan

| Fase | Isi | Bukti selesai |
| --- | --- | --- |
| P0 | Project awal: Astro server + Vue + Tailwind v4 + shadcn-vue init | `pnpm build` hijau, `components.json` ada |
| P1 | DB: schema inti + migration + seed dev + `db/client.ts` | `drizzle-kit migrate` sukses, seed bisa jalan |
| P2 | Auth: staff login/logout/register, session cookie, middleware guard `/dashboard` | Bisa login, `/dashboard` terproteksi, E2E login lewat |
| P3 | Shell dashboard: `sidebar-07` diadaptasi ke token brand + halaman ringkasan (data nyata) | Tampilan konsisten, angka dari DB |
| P4 | Orders: list + filter + pagination + detail + timeline + aksi assign/cancel | Semua aksi tercatat di `audit_logs`/`order_events` |
| P5 | Drivers, Customers, Vouchers, Payments, Settings | CRUD + RBAC teruji |
| P6 | API mobile (`/api/v1/*`) + JWT + idempotency + fare service | Kontrak di CTX-5 terimplementasi, app Flutter bisa hit endpoint |
| P7 | Hardening: rate limit, security headers, health check, runbook, PITR | Checklist DoD penuh |

Kerjakan berurutan. Jangan mulai P6 sebelum P2 stabil — JWT dan session berbagi lapisan auth yang
sama.

### Larangan eksplisit

- Jangan membuat proyek npm kedua untuk "API" terpisah.
- Jangan membuat REST API versi palsu di sisi dashboard (memanggil `internal fetch` ke endpoint
  sendiri) — dashboard memanggil service layer langsung, endpoint API untuk klien luar.
- Jangan menambahkan GraphQL, tRPC, Prisma, atau state manager (Pinia) tanpa diminta. Stack sudah
  ditentukan di CTX-2.
- Jangan mengubah dokumen ini agar cocok dengan implementasi. Kalau ada konflik, tanyakan lebih dulu.
