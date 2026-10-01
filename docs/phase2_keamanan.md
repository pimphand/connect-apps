# Connect — Fase 2: Keamanan

> Status: **RENCANA SAJA — belum ada satu pun baris kode yang dieksekusi.**
> Tanggal: 30 Sep 2026
> Cakupan: dashboard (`admin_api`), `customer_app`, `driver_app`
> Dokumen fase 2 lainnya: [`phase2_radius.md`](phase2_radius.md),
> [`phase2_notifikasi.md`](phase2_notifikasi.md)
> Aturan utama: **setiap butir harus bisa dikerjakan tanpa mengubah perilaku fitur yang sudah
> ada** (lihat §2).

Dokumen ini memuat pekerjaan **keamanan** dari rencana fase 2, mencakup dashboard, kedua
aplikasi mobile, dan sisi backend/operasional.

| # | Pekerjaan | Prioritas | Kenapa di urutan ini | Perkiraan ukuran |
| --- | --- | --- | --- | --- |
| **2** | **Keamanan dashboard: CSP + 2FA + sesi diperketat** | **P0** | Dampak terburuk: akun staf yang dibajak = seluruh data penumpang & driver. | Sedang |
| **4** | **Keamanan aplikasi mobile (`customer_app` + `driver_app`)** | **P1** | Melindungi token & PII di perangkat; tidak bisa ditambal dari server. | Sedang |
| **5** | **Keamanan backend & operasional (CI, dependensi, audit izin)** | **P2** | Mencegah regresi; penting, tetapi tidak menutup celah aktif hari ini. | Sedang |

Semua pekerjaan di dokumen ini bersifat **aditif**: tidak ada kontrak endpoint yang berubah.

---

## 1. Keadaan hari ini (yang jadi dasar rencana)

Diperiksa langsung dari kode, bukan dari ingatan:

| Hal | Keadaan sekarang | Implikasi |
| --- | --- | --- |
| Header keamanan dashboard | Sudah ada `X-Content-Type-Options`, `Referrer-Policy`, `X-Frame-Options`, `Permissions-Policy`, HSTS (`middleware.ts` `withHeaders`) | **CSP belum ada** |
| CSRF | Sudah: method tidak aman dengan header `Origin` wajib same-origin; klien native lewat | Dasar yang kuat, cukup diperketat |
| Sesi & peran | JWT + refresh rotation + RBAC + audit log | 2FA belum ada, sesi belum terikat perangkat |
| Aplikasi mobile | Token di secure storage, refresh single-flight, `proguard-rules.pro` tipis (23 baris) | Belum ada cert pinning / perlindungan tangkapan layar |
| Dokumen driver | Hanya lewat jalur ber-izin (`driver:read` / pemilik) | Sudah benar; tidak diubah |
| Webhook | Tanda tangan wajib + idempoten | Perlu pencatatan percobaan tanda tangan gagal |

---

## 2. Cara memastikan tidak menyenggol fitur yang sudah ada

Ini prinsip yang mengikat seluruh dokumen keamanan:

1. **Aditif, bukan perubahan kontrak.** Tidak ada bentuk respons endpoint yang berubah. Halaman
   dan alur lama harus tetap jalan.
2. **CSP dulu dalam mode laporan.** `Content-Security-Policy-Report-Only` sebelum penegakan,
   supaya tidak mematahkan halaman.
3. **2FA opt-in per staf.** Alur login yang ada tidak berubah sampai staf mengaktifkan 2FA.
4. **Sesi lama tidak dipaksa keluar** saat 2FA diaktifkan (diberi masa tenggang).
5. **Migrasi selalu aditif.** Tabel baru (`staff_totp_secrets`, `staff_recovery_codes`), tanpa
   `ALTER` kolom yang dipakai fitur lain; migrasi bernomor baru, tidak menyentuh `0000`–`0007`.
6. **Kegagalan yang aman.** Pinning punya jalur cadangan; root/jailbreak memberi peringatan,
   bukan blokir. Fail-open untuk UX, fail-closed untuk kredensial.

---

## 3. Butir 2 — Keamanan dashboard (P0)

**Masalah.** Dashboard adalah permukaan berbahaya tertinggi: satu sesi staf = akses seluruh data
pelanggan, dokumen KTP/SIM/STNK, dan aksi uang (refund, sinkron top up). Hari ini belum ada
2FA, belum ada CSP, dan belum ada pengikatan sesi.

**Yang dikerjakan**

1. **CSP** di `admin_api/src/middleware.ts` (`withHeaders`) — `default-src 'self'`, tanpa
   `unsafe-inline` bila memungkinkan (Astro/Vue butuh penyesuaian `script-src`/`style-src`;
   mulai dari `Content-Security-Policy-Report-Only` lebih dulu supaya tidak mematahkan halaman,
   lalu naik ke mode penegakan setelah bersih).
2. **2FA (TOTP) untuk peran `admin` dan `finance`**:
   - Tabel baru `staff_totp_secrets` + `staff_recovery_codes` (aditif).
   - Enrolment dari halaman Pengaturan; verifikasi setelah kata sandi.
   - `loginStaff` meminta kode bila staf sudah mengaktifkan 2FA; sesi yang sudah ada tidak
     dipaksa keluar (opsional diberi masa tenggang).
3. **Sesi diperketat**:
   - Rotasi token sesi dashboard pada tiap perubahan hak akses/status staf (sudah ada
     `revokeStaffSessions`; perlu dipastikan terpanggil pada semua jalur).
   - Catat `userAgent`/IP sesi (sebagian sudah) dan tampilkan daftar sesi aktif agar staf bisa
     mencabutnya.
4. **Konfirmasi aksi destruktif** — refund, suspend driver, sinkron top up: minta pengetikan
   ulang kode entitas (mis. `ORD-1234`) sebelum form dikirim, dan pastikan semuanya tercatat
   audit (sebagian sudah).
5. **Masking PII** — nomor telepon/email di daftar dimasker sebagian, dengan tombol "tampilkan"
   yang tercatat di audit. Dokumen driver tetap hanya lewat jalur ber-izin (sudah benar).

**Tidak menyenggol apa pun karena**: semua aditif. CSP dimulai dalam mode laporan; 2FA bersifat
opt-in per staf sehingga alur login yang ada tidak berubah sampai diaktifkan; konfirmasi hanya
menambahkan langkah di form yang sudah ada.

---

## 4. Butir 4 — Keamanan aplikasi mobile (P1)

Berlaku untuk `customer_app` **dan** `driver_app` (keduanya berbagi pola).

1. **Certificate pinning** pada klien HTTP (Dio): kunci publik SPKI host worker di-pin, dengan
   **jalur cadangan yang aman** supaya melesetnya pin (rotasi sertifikat) tidak mematikan
   aplikasi — pin dicadangkan dua (sekarang + berikutnya).
2. **Perlindungan tangkapan layar** (`FLAG_SECURE` Android / `isCaptured` iOS) di layar
   sensitif: unggah dokumen, pembayaran, dan detail order yang memuat nomor penumpang.
3. **Deteksi perangkat di-root/jailbreak** — **peringatan**, bukan pemblokiran: memblokir total
   akan mengunci pengguna sah dengan perangkat tidak standar. Cukup memperingatkan dan
   menonaktifkan penyimpanan kredensial paling sensitif.
4. **Obfuskasi rilis**: `proguard-rules.pro` diperluas (Simpan nama kelas DTO? Jangan — peluk
   aturan yang mencegah refleksi rusak), plus `--obfuscate --split-debug-info` pada build rilis
   (dokumentasikan di `tool/build_release.sh`).
5. **Kurangi PII di log** — audit log aplikasi supaya tidak memuat nomor telepon/token; pastikan
   pesan galat yang ditampilkan tidak memuat isi permintaan.
6. **Ketatkan umur token** bila perlu (mis. `access_token` tetap 15 menit — sudah baik; refresh
   token 30 hari bisa dipertimbangkan ulang).

**Tidak menyenggol apa pun karena**: semuanya lapisan klien, tidak mengubah kontrak HTTP. Pinning
dengan cadangan + peringatan root membuat kegagalan aman (fail-open untuk UX, fail-closed untuk
kredensial).

---

## 5. Butir 5 — Keamanan backend & operasional (P2)

1. **Audit cakupan rate limit** untuk semua endpoint tulis (yang sudah ada dipertahankan).
2. **Pemindaian dependensi & rahasia** di CI (`bun audit`/Dependabot + `gitleaks`), dan
   `bun run check`+`lint`+`test` sebagai gerbang PR.
3. **Rotasi rahasia** terjadwal (`JWT_SECRET`, kunci Midtrans) dengan prosedur yang
   didokumentasikan, plus larangan rahasia di repo (`.env.example` tetap tanpa nilai).
4. **Halaman audit izin** — menampilkan peran → izin → aksi, supaya perubahan `rbac.ts` bisa
   ditinjau tanpa membaca kode.
5. **Tinjauan webhook**: pastikan tanda tangan tetap wajib dan idempoten (sudah ada); tambahkan
   pencatatan percobaan tanda tangan gagal.

---

## 6. Urutan rilis

| Langkah | Isi | Butuh migrasi? | Butuh deploy worker? | Butuh rilis app? |
| --- | --- | --- | --- | --- |
| R2 | Butir 2 (CSP laporan → penegakan) | Tidak | Ya | Tidak |
| R3 | Butir 2 (2FA + sesi) | Ya (tabel baru) | Ya | Tidak |
| R5 | Butir 4 (keamanan mobile) | Tidak | Tidak | Ya |
| R6 | Butir 5 (CI & operasional) | Tidak | Tidak | Tidak |

---

## 7. Kriteria penerimaan

- **Dashboard**: halaman tetap berfungsi dengan CSP aktif (laporan bersih sebelum penegakan);
  staf `admin`/`finance` bisa mengaktifkan 2FA dan login tetap berhasil; pencabutan sesi bekerja.
- **Mobile**: aplikasi tetap bisa login dan menjalankan alur inti dengan pinning aktif;
  tangkapan layar diblokir di layar sensitif.
- **Regresi**: `bun run check`, `bun run lint`, `bun run test`, `flutter analyze`, `flutter test`
  hijau di setiap langkah.

---

## 8. Sengaja TIDAK dilakukan

- Tidak mengaktifkan mode penegakan CSP sebelum laporan bersih.
- Tidak memblokir perangkat yang di-root secara total.
- Tidak memaksa keluar sesi staf yang sudah aktif saat 2FA diaktifkan.
- Tidak mengubah bentuk respons endpoint yang sudah dipakai kedua aplikasi.

---

## Lampiran — berkas yang akan disentuh

| Butir | Berkas utama |
| --- | --- |
| 2 | `admin_api/src/middleware.ts`, `admin_api/src/server/auth.service.ts`, `admin_api/src/lib/auth/rbac.ts`, tabel baru, `admin_api/src/pages/dashboard/settings/*` |
| 4 | `*/lib/core/network/api_client.dart`, `driver_app/android/app/proguard-rules.pro`, `customer_app/android/app/proguard-rules.pro`, `driver_app/tool/build_release.sh` |
| 5 | `.github/workflows/*` (baru), `admin_api/package.json`, `admin_api/src/lib/auth/rbac.ts` |
