# Masuk dengan Google (aplikasi driver)

> Berlaku untuk `driver_app` (Flutter) + `admin_api` (Worker). Lihat juga
> `docs/firebase_setup.md` untuk berkas `google-services.json`/`GoogleService-Info.plist`
> yang dipakai bersama fitur ini.

## 1. Ringkasan alur

```
ponsel                                   Worker (admin_api)
──────                                   ──────────────────
tombol "Masuk dengan Google"
  → google_sign_in.authenticate()
  → ID token (JWT)  ──────────────────►  POST /api/v1/driver/auth/google
                                          verifikasi tanda tangan (JWKS Google)
                                          periksa aud / iss / exp / email_verified
                                          cari driver oleh `google_sub`
                                          ├─ ada      → terbitkan sesi
                                          ├─ belum, data kendaraan lengkap → buat driver `pending` + sesi
                                          └─ belum, tanpa data             → 409 GOOGLE_PROFILE_REQUIRED
  formulir "Lengkapi pendaftaran"  ◄─────┘
  (telepon, jenis kendaraan, plat)
  → kirim ulang id_token + data ────────►  buat driver `pending` + sesi
  → layar menunggu verifikasi (unggah KTP/SIM/STNK)
```

Keputusan yang dipegang di kode (alasannya ada di komentar masing-masing):

| Keputusan | Alasan |
| --- | --- |
| **Register-or-login**: akun Google yang belum punya baris driver dibuat `pending` otomatis | Driver tidak perlu mengetik ulang nama/email; semua akun baru tetap melewati verifikasi dokumen yang sama |
| Server **tidak pernah** menautkan Google ke driver lama berdasarkan nomor telepon | Nomor bisa diketik siapa pun → akun orang lain bisa diambil alih. Konflik nomor dijawab `PHONE_TAKEN` |
| ID token diverifikasi **di server** (JWKS Google + kebijakan `aud`/`iss`/`exp`) | Aplikasi tidak bisa dipercaya; token yang tidak lolos tidak pernah menjadi sesi |
| Kata sandi tidak diminta saat daftar lewat Google | Pemiliknya selalu masuk lewat Google; admin bisa memberi sandi kemudian (baris tanpa `password_hash` memang didukung) |
| Kolom baru `drivers.google_sub` (unik) + `drivers.email` (unik) | `sub` Google stabil selamanya; email hanya pelengkap identitas & tampilan |

## 2. Membuat kredensial OAuth

Cara tercepat memakai proyek Firebase yang sudah ada (`connect-317df`), karena kredensialnya
saling terkait:

1. **Firebase Console → Authentication → Sign-in method → Google → Enable.**
   Ini membuat **Web client ID** (+ secret) yang menjadi `serverClientId` aplikasi.
2. **Android**: pastikan SHA-1 build kamu terdaftar (Firebase → Project settings →
   Your apps → Android app `id.connect.driver`). Ambil SHA-1 dari keystore:

   ```bash
   # debug
   keytool -list -v -keystore ~/.android/debug.keystore \
     -alias androiddebugkey -storepass android | grep SHA1
   # rilis: keystore milikmu (lihat android/app/build.gradle.kts, signingConfigs)
   ```

   Setelah itu unduh ulang `google-services.json` (atau `flutterfire configure`); entri
   `oauth_client` dan `default_web_client_id` akan muncul di dalamnya.
3. **iOS**: di Firebase (atau Google Cloud → Credentials) buat **iOS OAuth client id**
   dengan bundle id `id.connect.driver`, lalu unduh `GoogleService-Info.plist`.

Aturan pencocokan `aud` ID token (yang diperiksa Worker lewat `GOOGLE_CLIENT_IDS`):

| Platform | `aud` ID token | Nilai yang didaftarkan |
| --- | --- | --- |
| Android | `serverClientId` (Web) bila diisi; kalau tidak, client ID Android | Web client ID **atau** client ID Android |
| iOS | `serverClientId` (Web) bila diisi; kalau tidak, client ID iOS | Web client ID **atau** client ID iOS |

Aman dan paling sederhana: **daftarkan semuanya** (koma) di `GOOGLE_CLIENT_IDS`.

> Jangan pakai kredensial dari proyek Firebase lain: `aud` tidak akan cocok dan token
> ditolak `GOOGLE_TOKEN_INVALID`.

## 3. Konfigurasi

### 3.1 Worker (`admin_api`)

`GOOGLE_CLIENT_IDS` = daftar client ID yang diizinkan, dipisah koma.

| Lingkungan | Cara mengisi |
| --- | --- |
| lokal (`npm run dev`) | `.env` → `GOOGLE_CLIENT_IDS=123-abc.apps.googleusercontent.com,456-def.apps.googleusercontent.com` |
| lokal (`wrangler dev` / `preview`) | `.dev.vars` → nilai yang sama (lihat `docs/chat_api.md` §9) |
| produksi | `wrangler.jsonc` → `vars.GOOGLE_CLIENT_IDS` (client ID **bukan** rahasia; ia ikut terkirim ke aplikasi), atau `wrangler secret put GOOGLE_CLIENT_IDS` |

Kosong = fitur mati dengan pesan jelas: endpoint menjawab
`503 GOOGLE_SIGNIN_UNAVAILABLE` dan tombol Google di aplikasi menampilkan
"Login Google belum aktif. Gunakan nomor telepon." — login telepon tetap berjalan.

Setiap entri **wajib berbentuk** `<angka>-<random>.apps.googleusercontent.com`. Entri lain
(contoh yang sering terjadi: `client_id` milik **service account** Firebase, angka murni
21 digit) **diabaikan** server — supaya konfigurasi yang salah terbaca sebagai "belum
 diisi", bukan sebagai `GOOGLE_TOKEN_INVALID` yang membingungkan di tengah login.

Migrasi tabel (`drizzle/0017_driver_google_signin.sql`) ikut terjalankan lewat
`npm run deploy` (urutannya `drizzle-kit migrate`).

### 3.2 Aplikasi (`driver_app`)

Dua pilihan; keduanya boleh berdampingan:

**A. Lewat `--dart-define` (mudah diganti per build):**

```bash
flutter run \
  --dart-define=GOOGLE_CLIENT_ID=<android-or-ios-client-id>.apps.googleusercontent.com \
  --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>.apps.googleusercontent.com
```

* `GOOGLE_SERVER_CLIENT_ID` → `serverClientId`; **nilai inilah yang muncul di `aud`** dan
  wajib ada di `GOOGLE_CLIENT_IDS`.
* `GOOGLE_CLIENT_ID` → `clientId` platform; boleh kosong (lihat B).

**B. Lewat berkas native (otomatis, tanpa dart-define):**

* Android — `default_web_client_id` di `google-services.json` (hasil langkah 2.2). Berkas lama
  (sebelum Google provider diaktifkan) berisi `"oauth_client": []` sehingga string itu tidak
  pernah dibuat. **Ini wajib untuk Android**: `google_sign_in_android` 7.2 memakai Credential
  Manager dan menolak permintaan tanpa `serverClientId` (`MISSING_SERVER_CLIENT_ID`) —
  nilainya diambil dari dart-define dulu, baru dari `default_web_client_id`. Kalau hanya salah
  satu dari keduanya terisi, Android tetap jalan; kalau keduanya kosong, tombolnya menjawab
  galat konfigurasi.
* iOS — `REVERSED_CLIENT_ID` dari `GoogleService-Info.plist` didaftarkan sebagai
  **URL Type** di `Info.plist` (`Runner` → Info → URL Types), bentuknya
  `com.googleusercontent.apps.<id-terbalik>`.

Kalau keduanya kosong, SDK menjawab `clientConfigurationError` dan aplikasi menampilkan
"Login Google belum aktif di aplikasi ini. Gunakan nomor telepon."

### Status konfigurasi (9 Okt 2026)

| Komponen | Status |
| --- | --- |
| Tombol di layar masuk aplikasi | 🙈 **Disembunyikan sementara** — `googleLoginVisibleProvider` default `false` (`login_screen.dart`); nyalakan lagi setelah baris-baris di bawah beres. Uji alur tetap hijau lewat override provider |
| Worker produksi | ✅ `GOOGLE_CLIENT_IDS` terisi di `wrangler.jsonc` (deploy `dfe20c08`); diverifikasi: token semu kini dijawab `401 GOOGLE_TOKEN_INVALID`, bukan `503 GOOGLE_SIGNIN_UNAVAILABLE` |
| `google-services.json` (Android) | ⚠️ Masih `oauth_client: []` — `default_web_client_id` tidak ada. Sampai diunduh ulang dari console (langkah 2.2), tiap build harus membawa `--dart-define=GOOGLE_SERVER_CLIENT_ID=…` (lihat README driver) |
| `GoogleService-Info.plist` (iOS) | ⚠️ Belum ada `REVERSED_CLIENT_ID`/`CLIENT_ID` — iOS butuh langkah 2.3 sebelum tombol Google bisa dipakai |
| SHA-1 keystore build (Android) | Debug/release keduanya memakai keystore debug (lihat `signingConfigs` di `android/app/build.gradle.kts`): `63:43:3C:4E:21:A3:44:7F:BE:19:C2:3C:50:E1:A2:0F:49:4E:F4:1C` — daftarkan di Firebase → Project settings → Android app `id.connect.driver` lalu unduh ulang `google-services.json` |

## 4. Kode error yang dipahami aplikasi

| Kode | HTTP | Arti | Yang ditampilkan |
| --- | --- | --- | --- |
| `GOOGLE_PROFILE_REQUIRED` | 409 | Akun Google belum punya baris driver | Buka formulir **Lengkapi pendaftaran** (telepon + kendaraan), lalu kirim ulang |
| `PHONE_TAKEN` | 409 | Nomor sudah dipakai akun lain | "Nomor ini sudah terdaftar. Masuk dengan nomor tersebut." |
| `GOOGLE_ACCOUNT_CONFLICT` | 409 | Email Google sudah terhubung ke akun lain | Pesan server (hubungi admin) |
| `GOOGLE_TOKEN_INVALID` | 401 | Token kadaluarsa / audience salah / tanda tangan tidak sah | "Sesi Google tidak valid. Coba lagi." |
| `GOOGLE_EMAIL_UNVERIFIED` | 401 | Email Google belum diverifikasi | Pesan server |
| `GOOGLE_SIGNIN_UNAVAILABLE` | 503 | `GOOGLE_CLIENT_IDS` belum diisi | "Login Google belum aktif. Gunakan nomor telepon." |
| `DRIVER_SUSPENDED` / `ACCOUNT_DELETED` | 403 | Akun ditangguhkan/dihapus | Pesan server |

Pembatalan oleh pengguna (`GoogleSignInExceptionCode.canceled`) bukan galat: tidak ada
pesan yang ditampilkan.

## 5. Pengujian

* `admin_api`: `tests/unit/driver-google-signin.test.ts` — kebijakan verifikasi klaim
  (aud/iss/exp/email) tanpa JWT sungguhan, dan skema badannya (`npm test`).
* `driver_app`: `test/google_signin_test.dart` — kontrak HTTP, formulir kelanjutan, dan
  tombolnya di layar masuk (`flutter test`).

Uji manual di perangkat: siapkan kredensial (§2–§3) → jalankan app → tekan
**Masuk dengan Google**. Dua jalur yang layak dicoba:

1. akun yang sudah pernah masuk → langsung ke beranda/layar menunggu verifikasi;
2. akun Google **baru** (belum punya nomor terdaftar) → formulir kelanjutan →
   `pending` → unggah dokumen.

## 6. Batasan yang disengaja

* **Belum ada tautan akun.** Driver lama (terdaftar via telepon) masuk dengan Google
  tetap ditolak `PHONE_TAKEN` — tidak ada tombol "Tautkan Google". Menambahkannya berarti
  memverifikasi kepemilikan nomor dulu (OTP), bukan sekadar mencocokkan teks.
* **Keluar dari aplikasi tidak mengeluarkan akun Google.** Pemilih akun mungkin langsung
  memakai akun terakhir; ganti akun lewat pemilih akun Google yang muncul bila ada lebih
  dari satu akun di perangkat.
* **Web belum didukung** (sesuai keputusan): `google_sign_in_web` ikut terpasang sebagai
  dependensi turunan, tetapi tidak ada tombol maupun konfigurasi untuk web.
