# Connect Driver

Aplikasi driver Connect (Flutter) — menerima order ojek di sekitar, menjalankan perjalanan
melalui empat transisi status, berkomunikasi dengan penumpang, melihat saldo dompet dan
melakukan top up, serta melihat riwayat dan status verifikasi akun.

Pasangan dari `customer_app`; keduanya berbicara ke backend yang sama (`admin_api` — Astro 7 +
Cloudflare Workers) dan **memakai kanal WebSocket yang sama** untuk order yang sedang berjalan.
Kontrak lengkapnya ada di `docs/flutter_driver_app_prompt.md` (§7 daftar endpoint,
§10 daftar layar, §18 aturan implementasi).

## Menjalankan

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=https://connect-admin.faisaldwiki69.workers.dev
```

Base URL punya nilai bawaan yang sama dengan worker dev, jadi `flutter run` saja sudah cukup
selama aplikasinya tidak perlu menunjuk backend lain.

### Masuk dengan Google

> **Status: tombol disembunyikan sementara.** Layar masuk kini hanya menampilkan masuk
> telepon — pilihan Google (tombol + pemisah "atau") dipatok mati lewat
> `googleLoginVisibleProvider` (`lib/features/auth/presentation/login_screen.dart`) sampai
> kredensial OAuth di Firebase Console beres. Nyalakan lagi dengan mengubah nilai bawaan
> provider itu jadi `true` (uji memakai override yang sama).

SDK Google butuh `serverClientId` (Web client ID) supaya tombolnya tidak menjawab
"Login Google belum aktif di aplikasi ini". `google-services.json` di repo ini masih
berisi `oauth_client: []` (belum diunduh ulang setelah Google provider diaktifkan), jadi
`default_web_client_id` tidak ada — sementara itu WAJIB diisi per build:

```bash
flutter build apk --release \
  --dart-define=GOOGLE_SERVER_CLIENT_ID=223726719179-clugckdjdk8rbptf8m5jp9k51v3i4i5e.apps.googleusercontent.com
```

Client ID yang sama juga terpasang sebagai `GOOGLE_CLIENT_IDS` di Worker produksi
(`wrangler.jsonc`). Langkah console untuk mengganti kredensial (SHA-1, unduh ulang
`google-services.json`) ada di `docs/google_signin.md` §2–§3.

## Pemeriksaan

```bash
flutter analyze                 # harus 0 isu
flutter test                    # 91 lulus (+1 uji live dilewati)
```

Uji asap ke worker sungguhan bersifat **opt-in** karena menulis ke data dev (status Online dan
satu laporan posisi):

```bash
flutter test test/live_driver_api_smoke_test.dart --dart-define=CONNECT_LIVE_API=true
```

Akun bawaannya driver hasil `db:seed` (`081298765401` / `Connect#2026`).

## Daftar, foto profil, dan dokumen

Driver bisa **mendaftar sendiri** dari layar masuk (nama, telepon, sandi, plat motor). Akunnya
langsung bisa masuk tetapi berstatus `pending` sampai admin memverifikasi dokumen, dan aplikasi
mengarahkannya ke layar menunggu verifikasi — di sanalah tombol unggah **KTP/SIM/STNK** berada.

- **Foto profil** diganti dari tab Profil (ketuk avatar atau tombol Ganti/Tambah foto), dan
  tombol Hapus mengembalikannya ke avatar bawaan.
- **Dokumen** diunggah dari layar menunggu verifikasi atau dari Profil. Mengunggah ulang
  menggantikan berkas lama dan **mereset verifikasinya** (isi yang berubah harus diperiksa lagi).
- Dokumen **tidak pernah** disajikan lewat alamat publik; hanya pemiliknya dan staf ber-izin yang
  bisa membukanya.

Butuh dua hal di `admin_api` agar foto profil berfungsi:

```bash
bun run db:migrate     # migrasi 0007: kolom drivers.photo_key
```

lalu deploy ulang worker (rute pendaftaran/foto/dokumen baru).

## Build rilis

```bash
tool/build_release.sh
```

Itu menjalankan dua keluaran: `.aab` untuk Play Store dan APK per-ABI untuk dibagikan langsung.

| Perintah | Ukuran |
| --- | --- |
| `flutter build apk` | **132 MB** — jangan dipakai sebagai patokan, ini build debug |
| `flutter build apk --release --split-per-abi` | **19,3–23,2 MB** per ABI |

Ukuran debug dan rilis berbeda jauh bukan karena kodenya: `kernel_blob.bin` (110 MB) dan
lapisan validasi Vulkan (15 MB) hanya ada di build debug, yang membawa seluruh kernel Dart untuk
JIT. Rilis dikompilasi AOT, dan `--split-per-abi` mencegah satu berkas memuat arsitektur yang
tidak dipakai perangkatnya.

Isi APK rilis arm64 (23,2 MB) sudah wajar: `libflutter.so` 11,7 MB (mesin Flutter — biaya tetap
untuk setiap aplikasi Flutter), `libapp.so` 7,7 MB (kode Dart hasil AOT), `classes.dex` 2,6 MB,
lalu sisanya resource dan satu berkas logo 0,34 MB. Margin yang tersisa kecil, dan yang paling
mudah membengkak adalah `assets/`: apa pun yang diletakkan di sana ikut terkirim ke tiap
perangkat, dimuat atau tidak. `logo_mark.png` sempat begitu — 0,4 MB per ABI tanpa pernah
dibuka aplikasi — dan sekarang tinggal di `brand/`, di luar direktori aset.

Opsional, kalau ukuran masih perlu ditekan dan crash report sudah ada: tambahkan
`--obfuscate --split-debug-info=build/symbols`. Jangan pakai tanpa menyimpan `build/symbols` —
tanpa itu stack trace dari produksi tidak bisa dibaca.

## Dompet & top up

Saldo tampil di kartu bawah beranda dan di layar **Dompet** (tiap baris mutasi membawa
`balance_after` dari server, jadi tidak ada penjumlahan di klien). Tombol **Top up** membuat
tagihan di gateway pembayaran (Midtrans), membukanya di peramban, lalu memeriksa statusnya saat
driver kembali ke aplikasi. Saldo **tidak** bertambah dari aplikasi: gateway mengabarkan
pembayarannya ke backend, dan backend yang menambahkan saldo.

Menyalakan top up butuh tiga langkah di `admin_api` — selama ini belum dijalankan, endpoint
`GET /api/v1/driver/wallet` balas `topup.available = false` dan tombol Top up mati dengan
sendirinya:

```bash
# 1. terapkan tabel niat top up
cd admin_api && bun run db:migrate           # drizzle/0006_driver_topup_intents.sql

# 2. pasang kunci Midtrans (sandbox dulu)
bunx wrangler secret put MIDTRANS_SERVER_KEY
bunx wrangler secret put MIDTRANS_CLIENT_KEY

# 3. di dashboard Midtrans, set URL notifikasi ke:
#    https://connect-admin.faisaldwiki69.workers.dev/api/v1/webhooks/midtrans
```

`MIDTRANS_IS_PRODUCTION` bawaannya `false` (sandbox); ubah ke `true` di `wrangler.jsonc` saat
siap menerima pembayaran sungguhan.

### Kalau top up gagal

| Pesan di aplikasi | Artinya |
| --- | --- |
| "Top up sedang tidak tersedia" | `MIDTRANS_SERVER_KEY` belum terpasang — `GET /api/v1/driver/wallet` balas `topup.available = false` |
| "Halaman pembayaran gagal dibuat" | Gateway menolak atau tidak terjangkau (`502`). Balasan mentahnya ada di `details.gateway_messages` |
| "Top up sedang tidak bisa diproses karena kredensial pembayaran bermasalah" | Gateway menolak kredensialnya (`401`/`403`). Mengulang tidak akan berhasil — lihat `details.diagnostic` |

Kunci sandbox Midtrans selalu berawalan `SB-Mid-` dan yang dipakai di sini harus **server key**
(`SB-Mid-server-…`), **bukan client key** (`SB-Mid-client-…`). Client key tidak akan pernah
diterima Snap — ia dipakai frontend, sedangkan pembuatan tagihan terjadi di backend. Kunci
produksi pada `MIDTRANS_IS_PRODUCTION=false` menghasilkan `401` yang sama, karena itu server
ikut melaporkan dugaan penyebabnya di `details.diagnostic`.

Cara memeriksa tanpa membuka aplikasi:

```bash
TOKEN=$(curl -s -X POST https://connect-admin.faisaldwiki69.workers.dev/api/v1/driver/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"phone":"081298765401","password":"Connect#2026"}' | jq -r .data.access_token)

curl -s -X POST https://connect-admin.faisaldwiki69.workers.dev/api/v1/driver/wallet/topup \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"amount":20000}' | jq .error.details
```

## Catatan

- **Tidak ada mode mock.** Seluruh data order berasal dari API — tidak ada `MockRealtimeService`
  maupun repository palsu di rilis (§18 poin 3). Pengujian memakai *fake* di dalam `test/`
  (adapter Dio tiruan), bukan flag di aplikasi.
- **Tidak ada polling.** Snapshot hanya diambil saat layar dibuka dan sekali setiap kanal
  tersambung kembali; setelah itu perubahan datang dari kanal (§5.3).
- Login memakai nomor telepon + kata sandi; akun driver dibuat dan diverifikasi admin, jadi
  tidak ada layar pendaftaran.
- Status akun menentukan seluruh navigasi: `pending` → layar menunggu verifikasi,
  `suspended` → layar keterangan + keluar, `active` → aplikasi penuh.
- Hanya layanan **motor** (`ojek`/`motor`) yang ditampilkan; order `car` dibuang di model dan
  repository.
- Status top up diperiksa sebagai **reaksi** atas tindakan pengguna (kembali dari halaman
  pembayaran atau menekan "Saya sudah bayar"), bukan dengan timer.

Status fitur, keputusan teknis, dan celah yang masih tersisa dicatat di
[`PROGRESS.md`](PROGRESS.md).
