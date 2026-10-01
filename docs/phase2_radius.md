# Connect — Fase 2: Batas Radius (penegakan + dapat diatur dari dashboard)

> Status: **Butir #1 (P0), #7 (P1), dan #6 (P2) sudah dieksekusi & terverifikasi (1 Okt 2026).**
> Detail di §3–§5.
> Tanggal: 30 Sep 2026 (diperbarui 1 Okt 2026)
> Cakupan: `admin_api`, `driver_app`
> Dokumen fase 2 lainnya: [`phase2_notifikasi.md`](phase2_notifikasi.md),
> [`phase2_keamanan.md`](phase2_keamanan.md)
> Aturan utama: **setiap butir harus bisa dikerjakan tanpa mengubah perilaku fitur yang sudah
> ada** (lihat §2).

Dokumen ini memuat pekerjaan **radius** dari rencana fase 2: menegakkan batas jarak saat driver
menerima order, dan menjadikan besar radius itu **bisa diatur dari dashboard admin** (tanpa perlu
deploy ulang). Butirnya tiga dan memakai satu sumber nilai yang sama:

| # | Pekerjaan | Prioritas | Kenapa di urutan ini | Perkiraan ukuran |
| --- | --- | --- | --- | --- |
| **1** | **Tegakkan batas radius saat menerima order** | **P0** | Celah yang **sudah hidup**: siapa pun yang tahu id order bisa menerimanya dari jarak berapa pun. Perubahannya kecil, tanpa migrasi. | Kecil |
| **7** | **Radius dapat diatur dari dashboard (satuan km)** | **P1** | Operasional bisa menyesuaikan jangkauan (jam sibuk, driver langka) tanpa menunggu rilis. Baru aman setelah #1 ada. | Kecil–sedang |
| **6** | **Naikkan radius bawaan 5 km → 10 km (sisi penawaran)** ✅ | **P2** | Sisi "kenyamanan" dari batas yang sama. Setelah #1, memperlebarnya aman. | Kecil |

#1 dikerjakan lebih dulu karena **penegakan** lebih penting daripada **keluasan** —
memperlebar radius sebelum ada penegakan hanya memperbesar wilayah yang bisa disalahgunakan.
#7 menyusul supaya angka radius tidak lagi "terkunci di kode".

---

## 1. Keadaan hari ini (yang jadi dasar rencana)

Diperiksa langsung dari kode, bukan dari ingatan:

| Hal | Keadaan sekarang | Implikasi |
| --- | --- | --- |
| Radius tawaran | `DRIVER_OFFER_RADIUS_METERS = 5_000` (`admin_api/src/types/orders.ts`) | Angka ini **tertanam di kode**: menaikkan/menurunkan berarti deploy ulang, dan dipakai di **tiga** tempat |
| Penyaringan radius | `listAvailableOrdersForDriver` (`order.service.ts`) menyaring `distance <= radius`, **tetapi entri tanpa posisi (`distance === null`) ikut lolos** | Ada celah: driver tanpa posisi melihat semua kandidat |
| Penerimaan order | `driverAcceptOrder` (`order.service.ts:845`) **tidak memeriksa jarak sama sekali** | Driver bisa menerima order mana pun yang ia tahu id-nya, walau 100 km jauhnya |
| Feed tawaran | `request-feed.service.ts:213,252` menyaring kandidat dengan `DRIVER_OFFER_RADIUS_METERS` sebelum mengirim `order.available` | Titik yang sama bisa dipakai untuk memicu notifikasi (lihat `phase2_notifikasi.md`) |
| Perhitungan jarak | `admin_api/src/lib/geo.ts` menyediakan `distanceMeters(from, to)` (haversine) + `assertCoordinate` | Sudah ada, tinggal dipakai di jalur penerimaan |
| Batas query | `driverAvailableOrdersQuerySchema` (`schemas/drivers.ts`): default radius 5.000, maksimum 20.000 | Maksimum sudah menampung 10 km; jadikan batas yang sama untuk validasi pengaturan |
| Pengaturan platform | **Belum ada tabel pengaturan sama sekali.** Halaman `/dashboard/settings` (`admin_api/src/pages/dashboard/settings/index.astro`) saat ini hanya memuat konfigurasi tarif dengan pola "riwayat + `effective_from`" | Butuh tabel pengaturan baru (aditif); pola tarif tidak cocok untuk satu angka radius |

---

## 2. Cara memastikan tidak menyenggol fitur yang sudah ada

Ini prinsip yang mengikat seluruh dokumen radius:

1. **Aditif, bukan perubahan kontrak.** Endpoint lama (`orders/available`,
   `orders/{id}/accept`) **tidak berubah bentuk**. Klien versi lama harus tetap jalan.
   - Pengecualian yang sadar: #1 **menambah satu** kode error baru (`ORDER_OUT_OF_RANGE`).
     Ini bukan perubahan kontrak — kode lama tidak pernah dihasilkan untuk kasus ini, dan
     klien lama tetap menampilkan pesan server apa adanya.
2. **Satu sumber kebenaran tetap satu.** Nilai efektif radius hanya satu: hasil
   `getOfferRadiusMeters()`. `DRIVER_OFFER_RADIUS_METERS` berubah peran menjadi **nilai
   bawaan/fallback** (dipakai bila baris pengaturan belum ada atau gagal dibaca), bukan angka
   kedua yang bisa berbeda. Penegakan di #1, feed, dan default snapshot harus memanggil helper
   yang sama — tidak boleh ada `10_000` yang ditulis ulang di beberapa tempat.
3. **Migrasi selalu aditif.** Hanya menambah tabel baru (`offer_settings`); tidak ada `ALTER`
   kolom yang dipakai fitur lain. Migrasi bernomor baru, tidak menyentuh `0000`–`0007`.
4. **Setiap pekerjaan punya uji regresi untuk jalur lama.** Sebelum menambah aturan baru,
   tulis uji yang mengunci perilaku sekarang (mis. "selesai → tidak bisa diterima lagi",
   "order berjarak 4 km tetap terlihat"), baru tambahkan uji aturan baru.
5. **Dokumentasi serah-terima diperbarui bersama kodenya**, seperti kebiasaan di `PROGRESS.md`
   (bagian "Verifikasi" + "Celah").
6. **Tidak menyentuh pekerjaan yang sedang berjalan** (D11 pendaftaran/foto/dokumen). Butir
   mana pun yang butuh `driver_app`, dikerjakan di atas `main` setelah D11 selesai dan di-commit.

---

## 3. Butir 1 — Tegakkan batas radius saat menerima order (P0) — ✅ selesai 1 Okt 2026

Diimplementasikan sebagai `admin_api/src/lib/offer-radius.ts` (`checkOfferRadius`,
`isWithinOfferRadius`, `DRIVER_POSITION_MAX_AGE_MS`), dipakai `driverAcceptOrder` +
`listAvailableOrdersForDriver`, dengan pemetaan kode di klien lewat `offerAcceptOutcome()`
(`driver_app`). Verifikasi: `bun run check` 0 error, `bun run lint` bersih, `bun run test`
27 berkas / 292 uji, `flutter analyze` bersih, `flutter test` 96 lulus + 1 dilewati.
Belum: worker belum di-deploy. Uraian rencana di bawah dipertahankan sebagai catatan.

**Masalah.** `driverAcceptOrder` tidak melihat posisi sama sekali. Penyaringan radius hari ini
hanya di sisi **penawaran** (siapa yang melihat), bukan di sisi **penerimaan** (apa yang boleh
diambil). Penyaringan penawaran juga bocor untuk driver tanpa posisi.

**Yang dikerjakan**

1. `admin_api/src/server/order.service.ts`
   - `driverAcceptOrder`: sebelum mengubah baris, hitung `distanceMeters(posisiDriver, titik
     jemput)` dan tolak bila melewati batas efektif radius (`getOfferRadiusMeters()`, lihat #7)
     dengan `businessError('ORDER_OUT_OF_RANGE', …)`, `details` memuat `distance_meters` dan
     `max_distance_meters`.
   - Posisi yang **tidak diketahui atau basi** (`lastLat/lastLng` null, atau `lastSeenAt` lebih
     lama dari ambang — usul 5 menit) diperlakukan sebagai **tidak memenuhi syarat**, dengan
     pesan yang membedakannya ("posisi belum diketahui / sudah lama") supaya driver tidak
     bingung.
   - `listAvailableOrdersForDriver`: entri tanpa posisi **tidak lagi lolos** (`distance === null`
     jangan dianggap dalam radius). Ini menutup celah yang sama di sisi penawaran.
2. `admin_api/src/schemas/drivers.ts` — `driverAvailableOrdersQuerySchema` tidak diubah
   bentuknya; `radius_meters` tetap opsional dengan maksimum 20.000. Perubahan hanya pada
   **nilai default** bila klien tidak mengirim (lihat #7).
3. `driver_app` — tambahkan pemetaan `ORDER_OUT_OF_RANGE` di
   `offers_data.dart` (`accept`) supaya kartu yang sudah tidak terjangkau **hilang** dari
   daftar, seperti perlakuan `ORDER_TAKEN`, dan pesannya jelas. Tanpa ini, driver akan menekan
   tombol yang sama berulang kali.

**Tidak menyenggol apa pun karena**: `driverAcceptOrder` hanya dipakai satu endpoint (`accept`)
dan satu tempat (baris di `offers_data.dart`); tidak ada alur lain yang bergantung pada
kemampuan menerima order jauh. Order yang **sudah** diterima tidak pernah diperiksa ulang, jadi
perjalanan yang sedang berjalan tidak terganggu.

**Uji**: unit `order.service` untuk (dalam radius → sukses, di luar → `ORDER_OUT_OF_RANGE`,
posisi null/basi → ditolak dengan kode berbeda), plus uji `driver_repository`/`offers_data`
untuk pemetaan kode di klien.

---

## 4. Butir 7 — Radius dapat diatur dari dashboard (satuan km) (P1) — ✅ selesai 1 Okt 2026

Diimplementasikan sebagai tabel `offer_settings` (migrasi `drizzle/0008_clammy_invisible_woman.sql`,
baris bawaan `INSERT … ON CONFLICT DO NOTHING`), service `src/server/settings.service.ts`
(`getOfferRadiusMeters`, `getOfferRadiusSetting`, `setOfferRadiusMeters`), izin `settings:read`
(admin+ops) & `settings:update` (admin), endpoint `POST /api/dashboard/settings/radius`, dan
kartu **Radius tawaran** di `/dashboard/settings`. Penegakan (`driverAcceptOrder`), penawaran
(`request-feed.service.ts`), dan default snapshot (`orders/available`) kini membaca
`getOfferRadiusMeters()`; `driver_app` berhenti mengirim `radius_meters` eksplisit.

**Tanpa cache** (bukan seperti draf di bawah): satu query ber-indeks per panggilan murah, dan
perubahan dashboard langsung berlaku — tidak ada jeda membingungkan bagi operator. Verifikasi:
`bun run check` 0 error (254 berkas), `bun run lint` bersih, `bun run test` 29 berkas / 303 uji,
`flutter analyze` bersih, `flutter test` 96 lulus + 1 dilewati. Belum: migrasi `0008` **belum
diterapkan** dan worker **belum di-deploy**. Uraian rencana di bawah dipertahankan sebagai
catatan.

**Masalah.** Angka radius hari ini adalah konstanta di kode. Setiap kali operasional ingin
menyesuaikan jangkauan — misalnya memperlebar saat driver langka di jam sibuk, atau
mempersempit saat kota padat — harus ada perubahan kode lalu deploy ulang worker. Tidak ada
jejak siapa mengubah apa dan kapan.

**Yang dikerjakan**

1. **Tabel baru `offer_settings`** (aditif, satu baris). Migrasi bernomor baru (mis. `0008_…`),
   tidak menyentuh `0000`–`0007`.
   - Kolom: `id` (uuid, PK), `radius_meters integer not null` (default 10.000), `updated_by
     uuid null references staff_users(id)`, `updated_at timestamptz not null default now()`.
   - Migrasi menyisipkan **satu baris bawaan** (`INSERT … ON CONFLICT DO NOTHING`) supaya
     pembacaan tidak pernah "kosong".
2. **Service `admin_api/src/server/settings.service.ts`** (baru)
   - `getOfferRadiusMeters(): Promise<number>` — baca baris `offer_settings`, kembalikan
     `radius_meters`. **Fallback** ke `DRIVER_OFFER_RADIUS_METERS` bila baris tidak ada atau
     pembacaan gagal, supaya order tetap jalan walau migrasi belum diterapkan.
   - `setOfferRadiusMeters(meters, actor)` — validasi `1_000 ≤ m ≤ 20_000` (batas atas
     disamakan dengan `driverAvailableOrdersQuerySchema` supaya tidak ada dua batas yang
     berbeda), lalu `UPDATE` baris + tulis `audit_log` (nilai lama → nilai baru, siapa).
   - **Tanpa cache** (keputusan akhir saat implementasi): satu query ber-indeks per panggilan
     murah dan membuat perubahan berlaku seketika. Kalau nanti jadi jalur panas, cache boleh
     ditambahkan — tetapi **bukan** `Timer.periodic` (patuh §5.3).
   - **Bukan** cron, **bukan** WebSocket, **bukan** tabel pengaturan generik. Nama tabel
     spesifik disengaja agar tidak jadi tempat sampah konfigurasi.
3. **Halaman dashboard** — tambahkan kartu **"Radius tawaran"** di
   `admin_api/src/pages/dashboard/settings/index.astro` (halaman Pengaturan yang sudah ada):
   - Menampilkan nilai aktif dalam **km** (mis. "10 km") beserta `updated_at`/`updated_by`.
   - Form input `type="number"` dengan `min="1"`, `max="20"`, `step="0.5"` dalam **km**;
     server menyimpan sebagai **meter** (integer, dibulatkan) supaya tetap sejalan dengan
     `distanceMeters` dan format API yang memakai meter.
   - Kirim ke `POST /api/dashboard/settings/radius` (izin `settings:update`) dengan pola flash +
     audit seperti form tarif yang sudah ada. Form hanya tampil bila `hasPermission` benar.
4. **Izin baru di `admin_api/src/lib/auth/rbac.ts`**
   - `settings:read` → `admin`, `ops` (dan peran lain bila perlu membaca).
   - `settings:update` → `admin` saja. Perubahan radius memengaruhi seluruh driver, jadi
     sengaja tidak dibuka untuk `ops` menulis.
5. **Pemakaian satu sumber** — ganti pembacaan `DRIVER_OFFER_RADIUS_METERS` langsung di
   `driverAcceptOrder`, `listAvailableOrdersForDriver`, dan `request-feed.service.ts` menjadi
   `await getOfferRadiusMeters()`. Konstanta tetap ada sebagai fallback.
6. **Default query snapshot** — bila klien **tidak** mengirim `radius_meters`, server memakai
   `getOfferRadiusMeters()` sebagai default (bukan konstanta), sehingga pengaturan dashboard
   berlaku juga untuk snapshot. Karena itu:
   - `driver_app/lib/app/config/app_config.dart`: **berhenti mengirim `radius_meters`
     eksplisit** (hapus/abaikan `offerRadiusMeters`) supaya klien mengikuti nilai server.
     Klien lama yang masih mengirim angka sendiri tetap dihormati (tidak ada perubahan kontrak),
     hanya tidak ikut pengaturan.
7. **Batas pengaruh** — pengaturan hanya memengaruhi **penawaran order baru** dan **penerimaan
   order**. Order yang sudah berjalan (`driver_assigned` ke atas), riwayat, dan tagihan tidak
   berubah.

**Tidak menyenggol apa pun karena**: tabel & endpoint baru, default tetap konstanta sampai
baris pengaturan dibaca; klien lama yang mengirim radius eksplisit tetap dihormati; perubahan
nilai tidak mengubah bentuk data maupun status order.

**Uji**: unit `settings.service` (baca fallback saat baris kosong, tolak nilai di luar batas,
`setOfferRadiusMeters` menulis audit & memperbarui nilai), unit `order.service` (batas mengikuti
nilai pengaturan — dalam radius nilainya sukses, di luar gagal), dan uji handler `POST
/api/dashboard/settings/radius` (izin `settings:update`, validasi km→meter).

---

## 5. Butir 6 — Naikkan radius bawaan ke 10 km (P2) — ✅ selesai 1 Okt 2026

Diimplementasikan dengan menaikkan `DRIVER_OFFER_RADIUS_METERS` 5.000 → 10.000
(`admin_api/src/types/orders.ts`). Nilai ini kini murni **fallback** (dipakai hanya bila baris
`offer_settings` belum ada atau gagal dibaca), jadi angka efektif tetap pengaturan dashboard dan
sudah selaras dengan baris bawaan migrasi `0008` yang juga 10.000. `driver_app` tidak ikut diubah:
#7 sudah menghapus pengiriman `radius_meters`, sehingga tidak ada lagi salinan angka di klien.
Verifikasi: `bun run check` 0 error (254 berkas), `bun run lint` bersih, `bun run test` 29 berkas /
303 uji. Belum: worker **belum di-deploy**.

**Catatan `OFFER_CANDIDATE_LIMIT`.** Kandidat diambil **50 paling lama** (`order by createdAt`,
bukan berdasarkan jarak) lalu disaring radius di memori, jadi batas kandidat **tidak** bergantung
pada besar radius — ia sudah membatasi sejak 5 km. Karena itu #6 tidak menaikkannya; bila kelak
terbukti order di kota padat lebih dari 50 dalam radius, yang dinaikkan adalah batas kandidatnya
(bukan mengubah urutan FIFO-nya). Jarak di kartu tawaran juga sudah tersedia lewat
`distance_to_pickup_meters`.

Uraian rencana awal dipertahankan sebagai catatan:

1. `admin_api/src/types/orders.ts`: `DRIVER_OFFER_RADIUS_METERS` 5.000 → 10.000. Konstanta ini
   kini berperan sebagai **fallback** (lihat #7) dan dipakai bila baris pengaturan belum ada.
2. `driver_app/lib/app/config/app_config.dart`: hapus ketergantungan pada `offerRadiusMeters`
   (lihat #7 butir 6) — radius ditentukan server.
3. Pastikan `OFFER_CANDIDATE_LIMIT = 50` masih memadai saat radius dua kali lebih luas
   (bila kandidat di kota padat membengkak, naikkan batas kandidat — bukan mengubah urutan).
4. Pertimbangkan menyebut jarak di kartu tawaran (sudah ada `distance_to_pickup_meters`).

**Tidak menyenggol apa pun karena**: memperlebar radius hanya **menambah** tawaran; ia tidak
mengubah bentuk data maupun status order.

---

## 6. Urutan rilis (internal dokumen radius)

| Langkah | Isi | Butuh migrasi? | Butuh deploy worker? | Butuh rilis app? |
| --- | --- | --- | --- | --- |
| R1 | Butir 1 (tegakkan batas; baca pengaturan dengan fallback konstanta) | Tidak | Ya | Ya (pemetaan `ORDER_OUT_OF_RANGE`) |
| R2 | ✅ Butir 7 (tabel `offer_settings` + kartu Pengaturan + endpoint + izin) | Ya (`offer_settings`, migrasi `0008`) | Ya | Tidak |
| R3 | ✅ Butir 6 (bawaan 10 km; `driver_app` berhenti mengirim radius eksplisit) | Tidak | Ya | Ya (sudah termasuk rilis #7) |

R1 sengaja paling depan: perubahan terkecil, menutup celah aktif, dan tidak menunggu apa pun.
Tabel pengaturan (#7) menyusul tanpa menghambat R1 karena R1 sudah punya fallback.

---

## 7. Kriteria penerimaan

- Driver tidak bisa menerima order di luar batas → `ORDER_OUT_OF_RANGE` (batas mengikuti nilai
  pengaturan aktif).
- Driver tanpa posisi tidak melihat kandidat.
- Order dalam radius tetap normal.
- Perjalanan yang sudah berjalan tidak terpengaruh.
- **Dashboard**: staf ber-izin `settings:update` bisa mengubah radius dalam **km**, melihat nilai
  aktif, dan nilai lama tersimpan di audit; staf tanpa izin tidak melihat form.
- **Konsistensi**: mengubah pengaturan langsung mengubah batas penawaran **dan** penerimaan
  (tanpa cache, jadi seketika).
- **Bawaan**: bila baris pengaturan belum ada/gagal dibaca, fallback dan baris bawaan migrasi
  sama-sama **10 km** (`DRIVER_OFFER_RADIUS_METERS`), jadi tidak ada nilai `10_000` yang ditulis
  ulang di beberapa tempat.
- Regresi: `bun run check`, `bun run lint`, `bun run test`, `flutter analyze`, `flutter test`
  hijau.

---

## 8. Sengaja TIDAK dilakukan

- Tidak mengubah bentuk respons endpoint `orders/available` dan `orders/{id}/accept`.
- Tidak membuat tabel pengaturan serbaguna (hanya `offer_settings` satu baris).
- Tidak memakai `Timer.periodic` untuk membaca pengaturan (cukup cache berbasis `updatedAt`).
- Tidak menyentuh pekerjaan D11 (pendaftaran/foto/dokumen) yang sedang berjalan.

---

## Lampiran — berkas yang akan disentuh

| Butir | Berkas utama |
| --- | --- |
| 1 | `admin_api/src/server/order.service.ts`, `driver_app/lib/features/offers/data/offers_data.dart` |
| 7 | `admin_api/src/db/schema/system.ts` (atau skema baru) + migrasi baru, `admin_api/src/server/settings.service.ts` (baru), `admin_api/src/pages/dashboard/settings/index.astro`, `admin_api/src/pages/api/dashboard/settings/radius.ts` (baru), `admin_api/src/lib/auth/rbac.ts` |
| 6 | ✅ `admin_api/src/types/orders.ts` (naikkan bawaan ke 10.000); `driver_app` tidak berubah karena #7 sudah menghapus radius di `app_config.dart` |

Rujukan pendukung: `admin_api/src/lib/geo.ts` (`distanceMeters`, `assertCoordinate`),
`admin_api/src/server/request-feed.service.ts` (baris 213, 252),
`admin_api/src/schemas/drivers.ts` (`driverAvailableOrdersQuerySchema`),
`admin_api/src/server/fare.service.ts` + `admin_api/src/pages/dashboard/settings/index.astro`
(pola form + flash + audit yang akan ditiru).
