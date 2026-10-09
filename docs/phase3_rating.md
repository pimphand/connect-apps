# Connect — Fase 3: Rating Driver (penumpang menilai driver, 1–5 bintang)

> Status: **Sebagian dieksekusi (1 Okt 2026).**
> - **Fase 3 (backend rating):** ✅ migrasi `0010` (`order_ratings`), `src/server/rating.service.ts`,
>   `POST /api/v1/orders/{id}/rating`, field `rating` pada `OrderDTO` + `rating`/`rating_count`
>   pada DTO driver. Verifikasi: `bun run check` 0 error, `lint` bersih, `bun run test` **375** uji.
> - **Fase 3 (UI penumpang):** ✅ bintang 1–5 + mode baca-saja di `customer_app`
>   (`RatingStars`, `RatingCard`, `rateOrder`), `flutter analyze` bersih, `flutter test` **86** lulus.
> - **Fase 3.1 (alokasi order):** ✅ **inti** — migrasi `0011` (`order_offers`, kolom
>   `score_x10`/`last_offered_at`/`offers_received`/`offers_accepted`, parameter alokasi),
>   peringkat jarak→rating→skor (`src/lib/offer-ranking.ts`), gelombang + penalti + pemulihan
>   (`src/server/offer.service.ts`), start gelombang (`request-feed.service.ts`), penjadwal cron
>   (`src/server/offer-scheduler.service.ts` + `worker.ts` + `wrangler.jsonc`).
> - **Fase 3.1 (jendela 15 detik):** ✅ **alarm per order** — Durable Object `OrderChannel`
>   menyetel alarm di `expires_at` (`scheduleOfferDeadline`/`alarm`), sehingga gelombang berikutnya
>   ditawarkan tepat saat jendela habis, bukan menunggu cron (minimum satu menit). Saat kedaluwarsa,
>   driver yang tidak merespons diberi `order.removed` (kartunya hilang). Driver yang sudah pernah
>   ditawari tidak ditawari lagi — di gelombang terarah dan di siaran radius cadangan (baik yang
>   diam maupun yang menolak); di snapshot `GET /driver/orders/available` hanya yang **pernah
>   menolak** yang disembunyikan (8 Okt 2026). Tawaran yang belum dijawab tetap tampil selama
>   ordernya masih terbuka — ordernya memang terlihat di daftar itu oleh semua driver lain di
>   radius, jadi menyembunyikannya hanya dari penerima tawaran membuat ketukan notifikasi
>   menunjuk daftar kosong. Snapshot kini ikut menyertakan `expires_at` selama jendelanya
>   berlaku (lihat P45 di `admin_api/PROGRESS.md`).
> - **Fase 3.1 (tombol Tolak + jendela di klien):** ✅ **`POST /api/v1/orders/{id}/decline`**
>   (`driverDeclineOrder` → `recordOfferDeclinedOrExcluded`, `recordOfferDeclined`), `expires_at`
>   ikut di payload `order.available`, dan aplikasi driver menghitung mundur + menghilangkan
>   kartu tepat waktu (jaring pengaman tampilan; server tetap penentu utama).
> - **Belum:** tampilan rating di dashboard admin; verifikasi runtime penjadwal/DO (butuh deploy).
> Tanggal: 1 Okt 2026
> Cakupan: `admin_api`, `customer_app`, `driver_app`
> **Tambahan:** §15 memuat **alur alokasi order ke driver** (jarak terdekat + rating
> tertinggi + skor, jendela 15 detik, penalti, keadilan). Intinya sudah diimplementasikan
> (lihat status di atas); sisa keputusan terbuka ada di §15.9.
> Dokumen terkait: [`phase2_notifikasi.md`](phase2_notifikasi.md),
> [`route_tracking_flow.md`](route_tracking_flow.md),
> [`flutter_customer_app_prompt.md`](flutter_customer_app_prompt.md),
> [`flutter_driver_app_prompt.md`](flutter_driver_app_prompt.md)

Fitur ini menambahkan satu hal yang **belum ada sama sekali di backend**: penilaian driver
oleh penumpang. Rating **diisi penumpang setelah order selesai** (`completed`), berupa
**bintang 1–5** (integer, tidak boleh 0, tidak boleh lebih dari 5), dengan **komentar
opsional**. Hasilnya tampil di **dashboard admin**; aplikasi driver menampilkan **rata-rata
miliknya sendiri**.

Aturan yang mengikat seluruh dokumen ini, senada dengan dokumen fase 2:

1. **Aditif.** Tidak ada respons endpoint lama yang berubah bentuk. Yang ditambahkan hanya
   *field baru* (`rating`, `rating_count`) dan satu endpoint baru. Klien versi lama tetap jalan.
2. **Satu sumber kebenaran.** Rata-rata driver **dihitung dari tabel `order_ratings`**, tidak
   disimpan sebagai kolom di `drivers`. Tidak ada angka yang ditulis ulang di beberapa tempat.
3. **Tidak menyentuh uang, status, atau tarif.** Rating hanya dibaca setelah order `completed`;
   ia tidak pernah memicu transisi status, debit, maupun notifikasi.
4. **Anti-slop.** Tidak ada nilai palsu. Selama belum ada penilaian, yang tampil adalah
   "Belum ada penilaian", **bukan** 5,0 atau angka bawaan lain.

---

## 1. Ringkasan keputusan (yang dikunci)

| # | Keputusan | Alasan |
| --- | --- | --- |
| D1 | Hanya **penumpang pemilik order** yang boleh menilai, **hanya saat order `completed`** | Rating harus punya peserta yang jelas; order yang batal/berjalan tidak dinilai |
| D2 | Skala **integer 1–5**, wajib; komentar **opsional** (maks 280 karakter) | Permintaan langsung: "bintang max 5 min 1" |
| D3 | **Satu penilaian per order**, dan **tidak bisa diubah** di v1 (immutable) | Mencegah perang nilai dan menjaga rata-rata dapat dipercaya |
| D4 | Rata-rata **dihitung saat dibaca** dari `order_ratings`, tidak disimpan di `drivers` | Satu sumber kebenaran; tidak perlu trigger/pemeliharaan agregat |
| D5 | **Komentar hanya untuk dashboard admin**; driver hanya melihat rata-rata + jumlah | Mencegah pembalasan (retaliation) ke penumpang; keputusan ini perlu dikonfirmasi produk sebelum rilis |
| D6 | Order `cancelled` **tidak** bisa dinilai | Permintaan langsung: dinilai "setelah selesai" |
| D7 | Tidak ada event realtime untuk rating | Tidak ada layar yang perlu pembaruan seketika; dashboard membaca saat render |
| D8 | Klien lama tidak diubah paksa; field rating opsional (`null` = belum dinilai) | Kompatibilitas ke belakang |

---

## 2. Keadaan hari ini (diperiksa dari kode, bukan ingatan)

| Hal | Keadaan sekarang | Implikasi |
| --- | --- | --- |
| Rating di model Flutter | `customer_app`/`driver_app` punya model `Driver` dengan field `rating` (`lib/core/models/models.dart`), tetapi ia **tidak dipakai jalur API** — yang dipakai `ApiDriverSummary` (`lib/core/models/api_models.dart`) dan **tidak punya** `rating` | Angka `[Rating]` di prompt hanya aspirational; belum ada sumbernya |
| Backend rating | `admin_api/src` **tidak punya** kolom `rating`, tabel penilaian, maupun endpoint | Fitur ini 100% baru di backend |
| DTO driver | `DriverDTO` + `DriverDetailDTO` (`src/server/dto.ts`) memuat `completed_orders`, `cancelled_orders`, `registered_devices` — tanpa rating | Tempat menambahkan ringkasan rating sudah ada polanya |
| Penyelesaian order | `POST /api/v1/orders/{id}/complete` (driver) → `completeOrderByDriver` (`src/server/order.service.ts`); status akhir `completed` | Titik "order selesai" yang menjadi syarat rating |
| Endpoint order penumpang | `GET /api/v1/orders/{id}` dan `GET /api/v1/orders/{id}/history` (`getCustomerOrderDetail`) | Jalur baca tempat `rating` penumpang akan ikut tampil |
| Idempotensi | Pola `withIdempotency` sudah dipakai `cancel.ts`/`complete.ts` | Endpoint rating mengikuti pola yang sama |
| Tabel | `orders` (`src/db/schema/orders.ts`), `drivers` (`src/db/schema/drivers.ts`); migrasi terakhir `0009_driver_devices.sql` | Migrasi baru bernomor `0010`, **aditif** |
| Dashboard | `pages/dashboard/drivers/index.astro`, `drivers/[id].astro` (izin `driver:read`), `orders/[id].astro` | Tempat menampilkan rating |
| Layar klien | Penumpang: `features/driver_tracking/presentation/driver_tracking_screen.dart`, `features/activity/presentation/order_detail_screen.dart`. Driver: `features/active_order/presentation/active_order_screen.dart` + profil (`/api/v1/driver/me`) | Titik UI |

---

## 3. Model data

### 3.1 Tabel baru `order_ratings`

Migrasi baru (`drizzle/0010_<nama>.sql`, nama dibangkitkan drizzle), **aditif** — tidak
menyentuh `0000`–`0009`.

| Kolom | Tipe | Aturan | Kenapa |
| --- | --- | --- | --- |
| `id` | uuid | PK, default random | Konsisten dengan tabel lain |
| `order_id` | uuid | **not null**, `unique`, references `orders(id)` on delete cascade | Kunci "satu penilaian per order"; hapus order = hapus penilaiannya |
| `driver_id` | uuid | **nullable**, references `drivers(id)` on delete **set null** | Denormalisasi: rata-rata tidak perlu join ke orders. Driver dihapus ≠ nilai hilang dari riwayat |
| `customer_id` | uuid | not null, references `users(id)` on delete cascade | Pemilik yang menilai; memudahkan audit & deteksi penyalahgunaan |
| `stars` | integer | not null, **check `stars between 1 and 5`** | Menegakkan "min 1, max 5" di level basis data, bukan hanya Zod |
| `comment` | text | null | Opsional |
| `created_at` | timestamp (with time zone) | not null, default now() | **UTC di DB**, sesuai aturan proyek |

Indeks:

- `uniqueIndex('order_ratings_order_idx')` pada `order_id` — **penjaga utama** terhadap
  penilaian ganda, tahan balapan (dua POST bersamaan → satu lolos, satu kena 409).
- `index('order_ratings_driver_idx')` pada `driver_id` — agregat rata-rata.
- opsional `index('order_ratings_customer_idx')` pada `customer_id, created_at`.

**Tidak ada** kolom `rating`/`rating_avg` di `drivers`. Menyimpannya berarti harus dijaga
(dihitung ulang tiap penilaian) dan berisiko menyimpang dari tabel sumber. Rata-rata selalu
dihitung dari `order_ratings`.

### 3.2 DTO baru

`OrderRatingDTO` (`src/server/dto.ts`):

```ts
export interface OrderRatingDTO {
  order_id: string;
  stars: number;          // 1..5
  comment: string | null;
  created_at: string;     // ISO, UTC
}
```

Ringkasan rata-rata (dipakai driver & dashboard):

```ts
export interface DriverRatingSummaryDTO {
  rating: number | null;  // rata-rata mentah (mis. 4.75); null = belum ada
  rating_count: number;   // 0 bila belum ada
}
```

---

## 4. Aturan server (invariant yang wajib diuji)

1. **Pemilik.** Hanya `order.customerId === user.id` yang boleh menilai. Driver/staf/di luar
   pemilik → `403 FORBIDDEN`.
2. **Status.** Order harus `completed`. Selain itu → `422 ORDER_NOT_COMPLETED`
   (termasuk `cancelled`, `trip_started`, dan seterusnya).
3. **Skala.** `stars` integer `1 ≤ stars ≤ 5`. Di luar itu → `422 VALIDATION_ERROR`
   (pesan field `stars` dalam bahasa Indonesia).
4. **Komentar.** Opsional, di-trim; kosong → `null`; panjang > 280 → `422 VALIDATION_ERROR`.
5. **Sekali.** Bila order sudah punya penilaian → `409 ORDER_ALREADY_RATED`, `details`
   memuat rating yang sudah ada (supaya klien bisa langsung beralih ke tampilan read-only).
6. **Tidak mengubah apa pun yang lain.** Rating tidak menyentuh `orders.status`, saldo,
   pembayaran, maupun `order_events`.
7. **Pemetaan kode error** (konsisten dengan `src/types/errors.ts`): semua di atas memakai
   `businessError(code, message, details)`, tanpa `catch` kosong.

---

## 5. Endpoint

### 5.1 `POST /api/v1/orders/{id}/rating`

- **Auth**: `requireCustomer(request)`.
- **Body**: `{ "stars": 5, "comment": "Bersih dan ramah" }` — divalidasi `orderRatingSchema`
  (Zod) di `src/schemas/orders.ts`.
- **Idempotensi**: dibungkus `withIdempotency` (pola sama dengan `cancel.ts`/`complete.ts`),
  **ditambah** unique index `order_id` sebagai penjaga akhir. Header `Idempotency-Key`
  opsional; tanpa header, tekanan ganda ditangkap oleh unique index → 409.
- **Respons `200`**:

```jsonc
{
  "data": {
    "order_id": "…",
    "stars": 5,
    "comment": "Bersih dan ramah",
    "created_at": "2026-10-01T07:05:00.000Z",
    "driver": { "id": "…", "rating": 4.8, "rating_count": 121 }
  }
}
```

`driver` di respons memakai ringkasan **terbaru setelah** penilaian ini, supaya klien tidak
perlu memanggil ulang.

### 5.2 Kanal baca (tanpa endpoint baru)

- `GET /api/v1/orders/{id}` (penumpang) → `OrderDTO.rating` (nullable).
- `GET /api/v1/orders/{id}/history` → sertakan `rating` juga.
- `GET /api/v1/driver/me` dan `GET /api/v1/driver/orders/{id}` → rata-rata pada DTO driver
  (lihat §6).

Tidak ada endpoint `GET` terpisah untuk penilaian; ia menempel pada order.

---

## 6. Perubahan DTO & service

`src/server/dto.ts`:

| DTO | Tambahan | Dipakai siapa |
| --- | --- | --- |
| `OrderDTO` | `rating: OrderRatingDTO \| null` | penumpang (order detail/riwayat), dashboard |
| `OrderDriverDTO` | `rating: number \| null`, `rating_count: number` | penumpang (layar "Driver ditemukan"), track, driver order detail |
| `DriverDTO` | `rating`, `rating_count` | dashboard daftar driver |
| `DriverDetailDTO` | `rating`, `rating_count` (+ opsional distribusi 1–5) | dashboard detail driver |

Service baru `src/server/rating.service.ts`:

- `rateOrder(input, actor)` — menegakkan §4, menulis satu baris, mengembalikan `OrderRatingDTO`
  + ringkasan driver terbaru.
- `getOrderRating(orderId): Promise<OrderRatingDTO | null>`.
- `getDriverRatingSummary(driverId): Promise<DriverRatingSummaryDTO>`.
- `getDriverRatingSummaries(driverIds: string[]): Promise<Map<string, DriverRatingSummaryDTO>>`
  — **satu** query `group by driver_id` dengan `inArray`, agar daftar driver tidak N+1.

**Menjaga `toDriverDTO` tetap murni.** Fungsi DTO tidak menyentuh database. Ringkasan rating
disuplai pemanggil (`driver.service.ts`) sebagai argumen opsional, seperti `toDriverDTO(row,
summary)`. Rata-rata **tidak dibulatkan di API** (mengembalikan angka mentah + `rating_count`);
pembulatan & format ("4,8") dilakukan di lapisan tampilan, satu tempat per klien.

`order.service.ts`: `toOrderDTO` menerima `rating` pada `OrderRefs`; jalur `getOrderDetail`,
`getCustomerOrderDetail`, dan `getTrackedOrderForCustomer` mengisi rating driver dari
`getDriverRatingSummary` (batch bila memungkinkan).

---

## 7. Dashboard admin

- **`drivers/index.astro`** — tambah kolom **Penilaian**: `4,8 (120)` atau
  **"Belum ada penilaian"**. Format angka di satu helper (`src/lib/format-rating.ts`,
  `formatRating(rating, count)`), desimal **koma**, tanpa bintang palsu.
- **`drivers/[id].astro`** — kartu **Penilaian**: rata-rata besar + jumlah, dan (opsional)
  distribusi 1–5. Tambahkan bagian **komentar terbaru** (v1: 10 terbaru, tanpa paginasi)
  dengan waktu format `28 Sep 2026, 14:05 WIB`.
- **`orders/[id].astro`** — bagian **Penilaian** untuk order `completed`: bintang + komentar.
  Order `cancelled`/lainnya → "Tidak berlaku".
- **Izin**: cukup `driver:read` yang sudah ada (`assertPermission` di kedua halaman). Tidak ada
  izin baru. Komentar bisa mengandung PII → hanya staf, dan halaman sudah di balik login staf.
- **Keadaan kosong eksplisit** di ketiga tempat; tidak ada angka pengganti.

---

## 8. UI aplikasi penumpang (`customer_app`)

1. **Input (wajib):** setelah status `completed`, tampilkan kartu/sheet
   **"Beri nilai perjalanan"** di `driver_tracking_screen.dart`.
   - 5 bintang, ketuk untuk memilih 1–5; nilai awal 0 (belum dipilih) — tombol
     **"Kirim penilaian"** nonaktif sampai `stars ≥ 1`.
   - Kolom komentar opsional, maks 280 karakter, dengan penghitung.
   - Komponen baru `features/rating/presentation/rating_stars.dart` (interaktif + read-only)
     dan `rating_sheet.dart`.
   - **Semantics** per bintang: "1 dari 5 bintang", "2 dari 5 bintang", … supaya pembaca layar
     terbaca; bintang yang dipilih punya penanda visual **dan** semantik.
2. **Sudah dinilai:** dari `order.rating` (muat ulang app), langsung tampilkan read-only
   "4 dari 5" + **"Terima kasih, penilaianmu terkirim."**; tidak ada tombol ubah.
3. **Setelah kirim:** ganti ke read-only tanpa menunggu muat ulang (respons endpoint sudah
   memuat rating final).
4. **"Driver ditemukan":** `[Rating]` diganti nilai nyata dari `order.driver.rating` /
   `ApiDriverSummary.rating`; bila `null` → "Belum ada penilaian".
5. **Riwayat/`order_detail_screen.dart`:** tampilkan rating yang pernah diberikan.
6. **Pemetaan error** di repository: `ORDER_ALREADY_RATED` → alihkan ke read-only (bukan error
   merah), `ORDER_NOT_COMPLETED` → "Perjalanan belum selesai". Semua lewat `ApiException`
   berbahasa Indonesia (tanpa pesan mentah).
7. `ApiDriverSummary` (`api_models.dart`) mendapat `rating` + `rating_count` sebagai field
   opsional; model `Driver` di `models.dart` yang tidak terpakai **dihapus** bersama
   freezed/generated-nya yang menganggur (hindari dua model dengan arti berbeda).

---

## 9. UI aplikasi driver (`driver_app`)

- **Profil** (`/api/v1/driver/me`): tampilkan **rata-rata + jumlah** ("4,8 dari 5 · 120
  penilaian"); `null` → "Belum ada penilaian".
- **Kartu order selesai** (opsional): bintang bila order itu punya rating.
- **Read-only**, driver tidak pernah bisa menilai.
- **Tidak menampilkan komentar** (D5).
- `ApiDriverSummary` / model driver yang dipakai jalur API mendapat `rating` + `rating_count`.

---

## 10. Anti-slop (yang dilarang di fitur ini)

- Tidak ada nilai bintang bawaan/karangan (mis. `4.9`, `5.0`) saat data belum ada.
- Tidak ada "rating 4,9" di seed produksi; data contoh hanya di seed **dev**.
- Tidak ada setengah bintang yang mengarang angka; satu tempat membulatkan (`formatRating`).
- Tidak ada endpoint/handler yang mengembalikan "sukses" palsu tanpa menulis bintang.
- Tidak ada `any`, tidak ada `catch` kosong, tidak ada TODO/FIXME, tidak ada `console.log`.
- Copy Indonesia, sentence case, tanpa emoji; desimal koma (aturan CTX-3).

---

## 11. Urutan rilis

| Langkah | Isi | Migrasi? | Deploy worker? | Rilis app? |
| --- | --- | --- | --- | --- |
| R1 | Tabel `order_ratings` + `rating.service.ts` + endpoint `POST .../rating` + field DTO | Ya (`0010`) | Ya | Tidak |
| R2 | Dashboard: daftar/detail driver + order detail | Tidak | Ya | Tidak |
| R3 | `customer_app`: input bintang + tampilan rata-rata + read-only | Tidak | Ya | Ya |
| R4 | `driver_app`: rata-rata di profil | Tidak | Ya | Ya |

R1 harus lebih dulu; R2–R4 bisa paralel setelah R1 ter-deploy.

---

## 12. Uji

**`admin_api` (vitest)**

- `rating.service`: bukan pemilik → 403; status `trip_started`/`cancelled` → 422
  `ORDER_NOT_COMPLETED`; `stars` 0, 6, dan bukan integer → 422; komentar > 280 → 422;
  penilaian kedua → 409 `ORDER_ALREADY_RATED` dengan rating lama di `details`; sukses → baris
  tertulis & ringkasan naik.
- `getDriverRatingSummaries`: rata-rata & jumlah benar, `null` saat kosong, satu query (bukan
  N+1).
- `toOrderDTO` menyertakan `rating`; `toOrderDTO` pada order belum dinilai → `null`.
- Batas bintang di level DB: `check` menolak 0/6 (uji integrasi bila tersedia).
- Handler `POST`: idempotensi (dua panggilan dengan key sama → satu baris).

**`customer_app` (flutter test)**

- `RatingStars`: tap menetapkan 1–5, tidak bisa 0 saat kirim, semantics benar.
- Repository: parse DTO, pemetaan `ORDER_ALREADY_RATED`/`ORDER_NOT_COMPLETED`.
- Layar: nonaktif saat 0 bintang; read-only setelah dinilai; tidak ada penilaian ganda.

**`driver_app` (flutter test)**

- Parse `rating`/`rating_count` dari `/driver/me`; `null` → teks "Belum ada penilaian".

---

## 13. Kriteria penerimaan

- Penumpang **hanya** bisa menilai order miliknya yang **`completed`**; skala 1–5.
- Satu order satu penilaian; percobaan kedua → `ORDER_ALREADY_RATED` dan klien beralih ke
  tampilan read-only.
- Order `cancelled`/berjalan tidak bisa dinilai (`ORDER_NOT_COMPLETED`).
- Dashboard admin menampilkan rata-rata + jumlah (atau "Belum ada penilaian") di daftar &
  detail driver, serta bintang + komentar di detail order `completed`.
- Aplikasi driver menampilkan rata-rata miliknya, **tanpa** komentar.
- Rata-rata selalu dihitung dari `order_ratings`; tidak ada kolom agregat di `drivers`.
- Regresi: `bun run check`, `bun run lint`, `bun run test`, `flutter analyze`, `flutter test`
  hijau di kedua app.

---

## 14. Sengaja TIDAK dilakukan

- Tidak menyimpan `rating_avg`/`rating_count` di tabel `drivers` (hindari agregat yang menyimpang).
- Tidak mengizinkan mengubah atau menghapus penilaian di v1.
- Tidak menampilkan komentar ke driver (D5).
- Tidak menilai order `cancelled` atau order yang belum selesai.
- Tidak mengirim notifikasi saat dinilai (bukan pekerjaan fase 1).
- Tidak membuat event realtime rating.
- Tidak menambahkan endpoint `GET` penilaian terpisah.
- Tidak menyentuh perhitungan tarif, pembayaran, atau status order.

---

## 15. Fase 3.1 — Alur alokasi order ke driver: jarak, rating, skor, dan keadilan (usulan untuk diskusi)

> Bagian ini menjawab permintaan: order diberikan ke **driver dengan rating tertinggi dan
> jarak terdekat**, driver yang **tidak meng-ACC dalam 15 detik kena pengurangan skor**, ada
> **alur pembagian yang adil**, dan **satu order hanya boleh diterima satu driver tanpa race
> condition**. Semua angka di bawah adalah **usulan awal** — bukan keputusan final.

### 15.0 Keadaan hari ini (yang harus dipertahankan)

| Hal | Keadaan sekarang | Implikasi untuk usulan |
| --- | --- | --- |
| Cara tawaran keluar | Disiarkan ke **semua** driver dalam radius (`request-feed.service.ts`, kanal `driver:{id}:offers`); siapa pun yang menekan ACC lebih dulu menang | Belum ada urutan prioritas; rating belum dipakai sama sekali |
| Penerimaan | `driverAcceptOrder` (`order.service.ts`) | Menjadi tempat menempelkan gelombang & penjagaan |
| Penjagaan 1 order | **Sudah atomic.** Penetapan driver lewat conditional `UPDATE … WHERE id = … AND status = <status yg dibaca> AND status IN ('pending','searching_driver','driver_assigned')`, lalu `updated.length === 0` → `409 ORDER_INVALID_STATUS`. Ada pre-check `ORDER_TAKEN` | Dua ACC bersamaan **sudah** hanya satu yang menang (Postgres READ COMMITTED + row lock: WHERE dievaluasi ulang setelah lock). Yang baru hanya lapisan skor/gelombang — **jangan** mengganti penjaga ini |
| Radius | `getOfferRadiusMeters()` (pengaturan dashboard, fallback konstanta) | Sumber tunggal jarak maksimum |
| Timer | Durable Object `OrderChannel` **satu per order** sudah ada (`src/realtime/order-channel.ts`), mendukung `alarm` (belum dipakai) | Kandidat kuat untuk jam 15 detik tanpa cron global |
| Konfigurasi | `offer_settings` (tabel satu baris, fase 2) | Tempat menaruh parameter gelombang |
| Belum ada | Skor, penalti, riwayat tawaran per driver | Semua ini barang baru |

### 15.1 Prioritas driver: jarak → rating → skor (usulan)

Prioritas mengikuti urutan yang diminta: **jarak → rating → skor**. Supaya rating
benar-benar berpengaruh, jarak dipecah menjadi **tingkat (tier)** — bukan urutan jarak
mentah. Alasannya: hampir tidak pernah ada dua driver berjarak persis sama, jadi "urut
jarak" murni membuat rating nyaris tidak menentukan; sebaliknya, jumlah berbobot membuat
jarak bisa kalah oleh rating sehingga penjemputan jadi lama. Tier adalah jalan tengahnya.

**Aturan peringkat (dipakai untuk memilih isi gelombang):**

1. **Jarak (utama).** `tier = floor(jarak / DISTANCE_TIER_METERS)`, usul
   `DISTANCE_TIER_METERS = 500 m`. Tier terdekat dipertimbangkan lebih dulu.
2. **Rating (kedua).** Di dalam tier yang sama, urutkan `rating_eff` **turun**.
3. **Skor (ketiga).** Bila rating sama, urutkan `skor` **turun** (§15.2).
4. **Tie-break deterministik:** `last_offered_at` paling lama → `driver_id` (stabil,
   tidak acak antar-panggilan).

| Kunci | Nilai | Sumber |
| --- | --- | --- |
| `jarak` | meter, haversine | `distanceMeters(posisiDriver, titikJemput)` |
| `rating_eff` | rata-rata **Bayesian** `(n·rata + M·prior)/(n+M)`, `M = 5`, `prior = 4,0` | agregat `order_ratings` (§3) |
| `skor` | 0–100, awal **100** | `drivers.score_x10` (§15.2) |

- `rating_eff` memakai prior supaya driver baru (1 penilaian bintang 5) **tidak** otomatis
  mengalahkan driver 4,9 dari 200 penilaian, dan driver tanpa penilaian tetap punya peluang.
- Skor **tidak** menghitung ulang jarak jalan; tetap haversine `distanceMeters`
  (lihat §15.9 saran #8).

### 15.2 Aturan 15 detik & penalti

**Diam dan menolak sama-sama kena penalti.** Skor awal setiap driver **100**.

| Aturan | Detail |
| --- | --- |
| Jendela tawaran | `OFFER_WINDOW_SECONDS = 15` (dapat diatur dari dashboard: **Pengaturan → Lama waktu driver menerima order**, 5–120 dtk). Tersimpan di baris tawaran: `expires_at = offered_at + jendela` |
| Skor awal | **100** (`drivers.score_x10 = 1000`). Disimpan **×10 sebagai integer** supaya penalti 0,5 tetap bilangan bulat dan peringkat deterministik (tidak ada pembulatan float) |
| Diam (tidak merespons) | Tepat saat `expires_at` lewat → status `offered → expired`, penalti **−0,5** |
| Menolak eksplisit (tombol "lewati") | `offered → declined`, penalti **−1** — **lebih berat** dari diam, karena menolak adalah pilihan sadar. Endpoint: `POST /api/v1/orders/{id}/decline`. Menolak order yang **tidak** sedang ditawarkan (ditemukan lewat daftar) tetap dicatat agar tidak ditawari lagi, **tanpa penalti** |
| Diterapkan **sekali** | Penalti hanya ditulis bila conditional `UPDATE order_offers SET status='expired' WHERE id=… AND status='offered'` mengembalikan 1 baris. Retry/alarm ganda tidak menambah penalti (idempoten) |
| Lantai & plafon | `skor` dijepit ke `[50, 100]` — cukup memisahkan urutan, tetapi tidak mengubur driver selamanya |
| Pemulihan | `skor` naik perlahan menuju 100: usul **+0,5 per order yang di-ACC lalu selesai** dan **+0,1 per menit** sejak penalti terakhir. Inilah yang membuat alur tetap adil — driver yang pernah kena penalti bisa kembali bersaing |
| Batal setelah ACC | Lebih berat, usul **−5**, memakai data pembatalan yang sudah ada |

> Catatan trade-off: karena menolak (−1) lebih berat daripada diam (−0,5), sebagian driver
> mungkin memilih diam saja. Ini disengaja (diam tetap terkena penalti), tetapi pantau rasio
> `declined : expired` setelah rilis; bila diam melonjak, cukup tukar kedua angkanya — keduanya
> parameter dashboard, bukan kode.

### 15.3 Alur pembagian yang adil — tiga opsi

| Opsi | Cara kerja | Kelebihan | Kekurangan |
| --- | --- | --- | --- |
| **A. Gelombang (rekomendasi)** | Kirim tawaran ke **K driver teratas** (usul K = 3) bersamaan selama 15 dtk; tak ada yang ACC → expire + penalti → **gelombang berikutnya** (K berikutnya). Batas `MAX_WAVES` (usul 4) atau `OFFER_TOTAL_DEADLINE` (usul 60 dtk) | Cepat **dan** adil; driver punya kesempatan nyata | Perlu state gelombang + timer |
| **B. Sekuensial (1 per 1)** | Tawarkan ke driver peringkat 1; 15 dtk → berikutnya | Paling mudah dipahami & paling adil dipandang driver | Order lambat dapat driver di jam sepi (15 dtk × N) |
| **C. Siaran radius (status quo) + skor untuk urutan** | Kirim ke semua seperti sekarang; skor hanya menentukan urutan notifikasi/kartu | Perubahan paling kecil, kompatibel penuh | Rating **tidak** benar-benar menentukan; driver cepat selalu menang |

**Rekomendasi (yang paling efektif):** opsi **A dengan gelombang kecil**. Satu driver per
gelombang terlalu lambat (15 dtk × N); siaran radius terlalu boros dan tidak adil. Gelombang
**K = 3** hampir selalu menemukan satu ACC dalam satu-dua gelombang, sementara tier jarak
memastikan yang menerima tawaran duluan memang yang paling dekat.

**Setelan efektif awal (semua dapat diatur dari dashboard):**

| Parameter | Nilai usul | Alasan |
| --- | --- | --- |
| `OFFER_WAVE_SIZE` (K) | 3 | Cukup untuk peluang ACC cepat, tidak membanjiri layar |
| `OFFER_WINDOW_SECONDS` | 15 | Sesuai permintaan; dapat diubah operator dari dashboard |
| `MAX_WAVES` | 4 | 4 × 15 dtk = 60 dtk, lalu jatuh ke fallback |
| `OFFER_TOTAL_DEADLINE_SECONDS` | 60 | Batas atas sebelum fallback |
| `DISTANCE_TIER_METERS` | 500 | Jarak tetap dominan, rating tetap relevan |
| `PENALTY_SILENT` / `PENALTY_DECLINE` | 0,5 / 1 | Sesuai keputusan |
| `SCORE_RECOVERY_PER_MINUTE` / `_PER_ORDER` | +0,1 / +0,5 | Menjaga pasokan & keadilan |

**Mekanisme gelombang:**

1. Saat order dibuat `searching_driver`, susun peringkat kandidat dalam radius dengan
   aturan §15.1 (tier jarak → rating → skor), ambil K teratas, tulis baris `order_offers`
   (status `offered`, `expires_at`), kirim event `order.available` **ke K driver itu saja**.
2. DO `OrderChannel` untuk order itu menyetel `alarm` di `expires_at` (`scheduleOfferDeadline`;
   lihat `src/realtime/order-channel.ts`).
3. Saat alarm: jalankan `advanceOrderOfferFromAlarm(orderId)` — expire tawaran gelombang berjalan
   (penalti §15.2), kirim `order.removed` ke driver yang tidak merespons, lalu mulai gelombang
   berikutnya dari kandidat yang **belum pernah ditawari** dan setel alarm lagi. Berhenti bila
   order sudah punya driver, atau `MAX_WAVES` lewat. Cron tetap berjalan sebagai jaring pengaman
   (`runOfferScheduler`), memakai keputusan yang sama (`planOfferAdvance` di
   `src/lib/offer-advance.ts`). Order yang sudah punya driver/dibatalkan membatalkan alarmnya
   (`clearOrderOfferDeadline`).
4. **Fallback:** bila tawaran terarah habis tanpa ACC, kembali ke **opsi C** (siaran radius)
   untuk sisa jendela, lalu eskalasi ke pool staf (`/simulasi`) bila tetap kosong.

**Kenapa ini adil:** tier jarak menjaga "yang dekat dapat duluan"; rating memberi insentif
layanan; skor + pemulihan memastikan driver yang sesekali kena penalti (sinyal jelek) tidak
teringkir permanen; `last_offered_at` sebagai tie-break memutar kesempatan.

### 15.4 Jaminan "satu order satu driver" & anti race condition

| Skenario balapan | Penjaga |
| --- | --- |
| Dua driver menekan ACC bersamaan | **CAS UPDATE yang sudah ada** (`WHERE id=… AND status=<status dibaca> AND status IN (…)`) — hanya satu UPDATE mengembalikan baris; yang lain `409 ORDER_INVALID_STATUS`. Postgres mengevaluasi ulang `WHERE` setelah mengambil lock baris |
| ACC pada gelombang lama sementara gelombang baru mulai | `advanceOfferWave` hanya meng-expire tawaran `offered` **dan** hanya bila `orders.driver_id IS NULL`; sekali order punya driver, seluruh gelombang berhenti |
| Dua gelombang aktif sekaligus | Diperiksa di **kode** sebelum memulai gelombang baru (`hasActiveOffer`), dan status tawaran hanya berubah lewat conditional UPDATE. Partial unique `(order_id)` **tidak bisa** dipakai di sini: satu gelombang menulis **beberapa** baris `offered` untuk order yang sama (K driver) |
| Driver yang sama ditawari dua kali | `unique(order_id, driver_id)` |
| Penalti dobel karena alarm/retry | Conditional UPDATE status tawaran (§15.2) |
| Double-tap ACC oleh driver yang sama | Pre-check `order.driverId === driver.id` → kembalikan hasil tanpa efek samping ganda; `Idempotency-Key` mengikuti pola endpoint lain |

**Prinsip:** penerimaan tetap **satu transaksi baris `orders`**; gelombang/skor adalah *penentu urutan*, **bukan** penentu kepemilikan. Kepemilikan tetap hanya lewat UPDATE atomik itu.

### 15.5 Perubahan data (usulan)

- **Tabel `order_offers`** (baru, aditif): `id`, `order_id`, `driver_id`, `wave` (int), `offered_at`, `expires_at`, `status` (`offered` \| `accepted` \| `declined` \| `expired` \| `superseded`), `responded_at`.
  - `unique(order_id, driver_id)` (driver yang sama tidak ditawari dua kali) dan `index(driver_id, offered_at)`. Penjaga "satu gelombang aktif" ada di kode, bukan di index.
- **`drivers`** (kolom aditif): `last_offered_at`, `offers_received`, `offers_accepted` (counter untuk kesegaran & acceptance), `score_x10` (§15.2).
- **Skor/penalti** — dua pilihan untuk didiskusikan:
  - (a) **Hitung dari `order_offers`** dalam jendela waktu (satu sumber kebenaran, tanpa agregat tersimpan, tanpa peluruhan manual). Query ber-indeks; cocok untuk volume sekarang.
  - (b) Simpan `drivers.score_x10` termaterialisasi + pemulihan. Dipilih untuk fase 3.1: skor adalah **peringkat ketiga** dan nilainya kecil (0,5–1), jadi lebih murah dibaca langsung daripada dihitung ulang tiap tawaran.
- **`drivers`** tambah `score_x10 integer not null default 1000` (skor 100,0; integer ×10).
- **`offer_settings`** (perluas tabel fase 2): `offer_window_seconds`, `offer_wave_size`, `max_waves`, `offer_total_deadline_seconds`, `distance_tier_meters`, `penalty_silent_x10`, `penalty_decline_x10`, `penalty_cancel_x10`, `score_recovery_per_minute_x10`, `score_recovery_per_order_x10`.

### 15.6 Efek ke rating (fase 3)

- `rating_eff` memakai agregat `order_ratings` (§3). Driver tanpa penilaian memakai **prior**, bukan 0 — supaya tidak terkunci dari tawaran.
- Skor **tidak** menampilkan angka bintang palsu; bila tidak ada penilaian, UI tetap "Belum ada penilaian".

### 15.7 Uji

- Unit: peringkat skor (urut benar untuk kombinasi jarak/rating/kesegaran), prior Bayesian, peluruhan penalti, `advanceOfferWave` idempoten, penalti diterapkan sekali, tie-break deterministik.
- Integrasi: dua ACC bersamaan → satu sukses & satu `409`; alarm kedaluwarsa → penalti sekali; order sudah punya driver → gelombang berhenti; deadline lewat → fallback C.
- Regresi: perilaku siaran radius (C) tetap benar saat dijadikan fallback.

### 15.8 Kriteria penerimaan (fase 3.1)

- Order hanya bisa diterima **tepat satu** driver, termasuk saat dua ACC bersamaan (tanpa race condition).
- Urutan tawaran mengikuti **jarak (tier) → rating → skor**; driver terdekat di tier terdekat ditawari lebih dulu.
- Driver yang tidak meng-ACC dalam **15 detik** mendapat penalti skor **−0,5** sekali; menolak eksplisit **−1**; skor awal **100** dan pulih perlahan.
- Ada alur adil: driver baru dan yang jarang kebagian tetap mendapat kesempatan; tidak ada yang mendominasi.
- Semua parameter (K, jendela, bobot, penalti) **dapat diatur dari dashboard**, tidak tertanam di kode.

### 15.9 Saran untuk didiskusikan (open questions)

1. ~~Bobot~~ **Dijawab:** prioritas **jarak → rating → skor** (jarak sebagai tier 500 m, rating kedua, skor ketiga).
2. **Ukuran gelombang**: usul K = 3; apakah perlu mengecil saat permintaan tinggi (K = 2 agar lebih cepat) atau tetap?
3. ~~Penalti~~ **Dijawab:** awal skor 100; **diam −0,5**, **menolak −1**. Sisa yang perlu diputuskan: kecepatan pemulihan (usul +0,1/menit & +0,5/order selesai) dan besar penalti batal setelah ACC (usul −5).
4. **Penghasilan adil**: perlu jaminan/kuota minimum per driver per hari, atau cukup kesegaran (freshness)?
5. **Pilihan penumpang**: apakah penumpang boleh memilih driver (bukan otomatis), seperti beberapa platform? Ini mengubah alur.
6. **Adaptif jam sibuk**: jendela 15 detik tetap, atau memendek saat permintaan tinggi?
7. **Transparansi skor**: apakah driver boleh melihat skornya? Usul: **tidak** (memicu gaming); cukup pesan "peluang lebih baik bila dekat & rating tinggi".
8. **Jarak**: haversine (murah) vs jarak jalan (akurat). Usul: haversine dulu, pertimbangkan jarak jalan setelah volume naik.
9. **Anti-gaming**: cara mencegah order palsu untuk menaikkan rating, dan moderasi komentar.
10. **Bila tetap kosong**: eskalasi otomatis ke staf/pool vs naikkan radius bertahap vs tawarkan ke driver di luar radius dengan imbalan.
11. **Biaya**: satu alarm DO per order adalah biaya nyata; perlu batas per kota atau alternatif cron global.
12. **Order yang dibatalkan setelah ACC**: seberapa berat penaltinya agar tidak menyakiti driver yang benar-benar apes (mogok, ban bocor)?

---

## Lampiran — berkas yang akan disentuh

| Area | Berkas |
| --- | --- |
| Skema & migrasi | `admin_api/src/db/schema/orders.ts` (tabel baru) atau berkas skema baru, `admin_api/drizzle/0010_<nama>.sql` |
| Service & DTO | `admin_api/src/server/rating.service.ts` (baru), `admin_api/src/server/dto.ts`, `admin_api/src/schemas/orders.ts`, `admin_api/src/server/order.service.ts`, `admin_api/src/server/driver.service.ts` |
| Endpoint | `admin_api/src/pages/api/v1/orders/[id]/rating.ts` (baru) |
| Dashboard | `admin_api/src/pages/dashboard/drivers/index.astro`, `drivers/[id].astro`, `orders/[id].astro`, `admin_api/src/lib/format-rating.ts` (baru) |
| Penumpang | `customer_app/lib/core/models/api_models.dart`, `features/rating/presentation/rating_stars.dart` + `rating_sheet.dart` (baru), `features/driver_tracking/presentation/driver_tracking_screen.dart`, `features/activity/presentation/order_detail_screen.dart`, repository order, `core/utils/formatters.dart` |
| Driver | `driver_app/lib/core/models/` (DTO driver), `features/profile/presentation/profile_screen.dart`, `features/active_order/presentation/active_order_screen.dart` |
| Uji | `admin_api/tests/unit/rating.service.test.ts`, uji DTO; `customer_app/test/rating_*.dart`; `driver_app/test/*rating*` |
| Alokasi (§15) | `admin_api/src/server/offer.service.ts` (baru: skor, gelombang, penalti), `admin_api/src/realtime/order-channel.ts` (alarm), `admin_api/src/server/order.service.ts` (`driverAcceptOrder`), `admin_api/src/db/schema/orders.ts` (`order_offers`), `admin_api/src/server/settings.service.ts` (`offer_settings`), dashboard `/dashboard/settings` |

Rujukan pendukung: `admin_api/src/server/order.service.ts` (`completeOrderByDriver`,
`getCustomerOrderDetail`), `admin_api/src/pages/api/v1/orders/[id]/cancel.ts` (pola
`withIdempotency`), `admin_api/src/server/dto.ts` (`toDriverDTO`, `toOrderDTO`),
`admin_api/src/lib/auth/rbac.ts` (`driver:read`), dan pola tabel aditif di
[`phase2_radius.md`](phase2_radius.md) (`offer_settings`).
