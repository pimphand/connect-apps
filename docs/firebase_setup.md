# Connect — Konfigurasi Firebase (notifikasi order ke driver)

> Status: **dijalankan sebagian** — langkah 1–5 ✅, langkah 6–7 ⏳ (butuh perangkat & kunci APNs).
> Tanggal: 1 Okt 2026
> Cakupan: `driver_app` (klien) + `admin_api` (Worker)
> Latar belakang: [`phase2_notifikasi.md`](phase2_notifikasi.md) §3–§4

Kode notifikasi sudah selesai (backend maupun aplikasi). Yang belum ada hanya **konfigurasi
Firebase**, karena isinya rahasia per project dan tidak ikut di repo. Sebelum langkah-langkah ini
dijalankan, aplikasi **tetap berjalan normal** — hanya fitur notifikasinya yang tidak aktif.

| Hasil akhir | Dipakai oleh |
| --- | --- |
| `driver_app/android/app/google-services.json` | aplikasi Android (lewat plugin Gradle Google Services) |
| `driver_app/ios/Runner/GoogleService-Info.plist` | aplikasi iOS |
| Secret Worker `FCM_SERVICE_ACCOUNT` | server saat mengirim notifikasi (FCM HTTP v1) |

Ketiganya **tidak pernah di-commit** — sudah masuk `.gitignore` (`driver_app/.gitignore`).

### Sudah dijalankan (1 Okt 2026)

Project Firebase: **`connect-317df`**; app Android & iOS terdaftar dengan id `id.connect.driver`.

| Langkah | Keadaan | Bukti |
| --- | --- | --- |
| 2 — daftar app lewat FlutterFire CLI | ✅ | `google-services.json` + `GoogleService-Info.plist` ada dan **tidak** terlihat `git status`; plist sudah masuk ke project Xcode |
| 3 — ambil service account | ✅ | kunci project `connect-317df`, `client_email` `firebase-adminsdk-fbsvc@…` |
| 4 — simpan secret Worker | ✅ | `wrangler secret list` memuat `FCM_SERVICE_ACCOUNT` |
| 5 — migrasi + deploy | ✅ | 10 migrasi terpasang, Worker versi `4bc2dd28-7ea7-4820-9bbe-a60de5c476fc` |
| 6 — kunci APNs iOS | ⏳ | belum diunggah |
| 7 — uji di perangkat | ⏳ | `driver_devices` masih 0 baris |

Bukti bahwa jalur backend benar (bukan sekadar secret tersimpan): service account ditukar menjadi
access token (`oauth2.googleapis.com/token` → **200**), lalu `projects/connect-317df/messages:send`
dengan token palsu dijawab **400 `INVALID_ARGUMENT` — "registration token is not a valid FCM
registration token"**. Artinya autentikasi, project, dan FCM HTTP v1 semuanya benar; hanya token
yang memang sengaja palsu.

---

## 0. Prasyarat

| Alat | Kenapa |
| --- | --- |
| Akun Google + akses Firebase Console | membuat project & mengambil service account |
| Flutter SDK | menjalankan `flutterfire configure` dan menguji aplikasi |
| `firebase-tools` (`npm i -g firebase-tools`) | login ke Firebase dari terminal |
| `flutterfire_cli` (`dart pub global activate flutterfire_cli`) | menghasilkan berkas konfigurasi untuk Flutter |
| `wrangler` (sudah ada di `admin_api/node_modules`) | menyimpan secret & deploy Worker |

Identitas aplikasi yang **harus** dipakai sama saat mendaftarkan app di Firebase:

| Platform | Id |
| --- | --- |
| Android | `id.connect.driver` (package name) |
| iOS | `id.connect.driver` (bundle id) |

---

## 1. Buat project Firebase

1. Buka <https://console.firebase.google.com> → **Add project**.
2. Beri nama (mis. `connect-driver`). Google Analytics boleh dimatikan — tidak dipakai.
3. Tunggu sampai project selesai dibuat.

## 2. Daftarkan aplikasi lewat FlutterFire CLI (cara yang disarankan)

Jalankan dari folder `driver_app/`:

```bash
firebase login
flutterfire configure --project=<PROJECT_ID> --platforms=android,ios
```

- `<PROJECT_ID>` = id project (terlihat di Firebase Console; bukan nama tampilan).
- CLI akan menanyakan app Android & iOS; pilih **Create new** dan pastikan id-nya
  `id.connect.driver` untuk keduanya.
- Hasilnya:
  - `android/app/google-services.json`
  - `ios/Runner/GoogleService-Info.plist`
  - `lib/firebase_options.dart` — **tidak kita pakai** (kita memanggil `Firebase.initializeApp()`
    tanpa argumen dan mengandalkan berkas native). Boleh dibiarkan; kalau ingin bersih, hapus
    saja karena tidak ada yang mengimpornya.

Cek bahwa berkas rahasianya **tidak** muncul di `git status`:

```bash
git status --short driver_app/android/app driver_app/ios/Runner | grep -i google || echo "aman"
```

> **Kalau CLI mengubah Gradle:** `flutterfire configure` kadang menambahkan baris
> `apply plugin: "com.google.gms.google-services"` sendiri. Repo ini sudah menerapkannya
> **bersyarat** (`android/app/build.gradle.kts`, hanya bila `google-services.json` ada). Kalau
> muncul duplikat, hapus baris tambahan itu dan biarkan versi bersyarat — tujuannya agar build
> tetap bisa jalan tanpa berkas Firebase.

## 3. Ambil service account untuk server

1. Firebase Console → ⚙️ **Project settings** → tab **Service accounts**.
2. Klik **Generate new private key** → **Generate key**. Sebuah berkas JSON terunduh.
3. Simpan berkas itu **di luar repo** (mis. `~/secrets/connect-fcm.json`). Perlakukan seperti
   kata sandi: siapa pun yang memegangnya bisa mengirim notifikasi atas nama project.

Isi JSON-nya berbentuk satu baris (baris baru pada `private_key` ditulis sebagai `\n`):

```bash
jq -c . ~/secrets/connect-fcm.json   # jq opsional, hanya untuk memastikan satu baris
```

## 4. Simpan secret di Worker

```bash
cd admin_api
./node_modules/.bin/wrangler secret put FCM_SERVICE_ACCOUNT   # tempel seluruh isi JSON, lalu Enter
```

- Nilainya **satu baris JSON utuh** dari langkah 3.
- `FCM_PROJECT_ID` **opsional** — kalau kosong, server membacanya dari `project_id` di JSON.
  Isi hanya bila project id-nya berbeda:

```bash
./node_modules/.bin/wrangler secret put FCM_PROJECT_ID
```

Untuk pengembangan lokal (`wrangler dev` / `bun run dev`), isi berkas `.env` (tidak di-commit):

```
FCM_SERVICE_ACCOUNT={"type":"service_account","project_id":"connect-driver",...}
```

## 5. Terapkan migrasi & deploy Worker — ✅ sudah dijalankan

Migrasi `0007`, `0008`, dan `0009` (tabel `driver_devices`) kini **sudah terpasang**, dan Worker
sudah di-deploy ulang. Perintahnya, untuk diulang saat ada migrasi baru:

```bash
cd admin_api
DATABASE_URL="<connection string produksi>" bun run db:migrate   # .env sudah memuatnya
bun run deploy
```

Cek tabelnya sudah ada:

```sql
SELECT id, driver_id, platform, last_seen_at FROM driver_devices LIMIT 5;
```

Hasil yang diharapkan saat pertama kali: `drizzle.__drizzle_migrations` berisi 10 baris (migrasi
0–9), tabel `offer_settings` memuat baris `('default', 10000)`, dan `driver_devices` masih kosong
sampai aplikasi dijalankan di perangkat dengan Firebase aktif.

> Pemasangan secret (langkah 4) **sudah cukup untuk mengaktifkan push** — `wrangler secret put`
menerbitkan versi Worker baru. Deploy ulang di langkah ini hanya untuk kode, bukan untuk secret.

## 6. iOS: unggah kunci APNs

Notifikasi iOS **tidak akan sampai** sampai kunci APNs diunggah — FCM hanya perantara.

1. Apple Developer → **Keys** → buat kunci dengan **Apple Push Notifications service (APNs)** aktif
   → unduh berkas `.p8` (hanya bisa diunduh sekali; catat Key ID & Team ID).
2. Firebase Console → **Project settings** → tab **Cloud Messaging** → bagian **Apple app
   configuration** → unggah `.p8` beserta Key ID & Team ID.

## 7. Uji

1. **Jalankan aplikasi** di perangkat Android asli (`flutter run`). Aplikasi harus jalan tanpa
   galat — kalau `Firebase.initializeApp()` gagal, notifikasi sekadar tidak aktif.
2. Login sebagai driver, lalu **nyalakan Online**. Pada Android 13+ dialog izin notifikasi muncul
   di sini (bukan saat aplikasi dibuka).
3. Pastikan perangkatnya terdaftar:
   - Server: `SELECT count(*) FROM driver_devices;` harus bertambah.
   - Kalau masih nol, cek log Worker untuk `push_skipped_unconfigured` (secret belum terbaca).
4. **Pindahkan aplikasi ke latar belakang**, lalu buat order baru (bisa lewat halaman
   `/simulasi` dashboard) yang **berada dalam radius driver**.
5. Notifikasi "Order baru di sekitarmu" harus muncul. Ketuk → aplikasi membuka beranda dan
   menampilkan kartu order itu.
6. Tanpa izin notifikasi (ditolak): perilaku lama tetap berlaku — kartu tetap muncul saat
   aplikasi dibuka dan kanal realtime tersambung.

---

## 8. Kalau ada yang tidak jalan

| Gejala | Kemungkinan penyebab | Tindakan |
| --- | --- | --- |
| Log Worker memuat `push_skipped_unconfigured` | `FCM_SERVICE_ACCOUNT` belum diisi/salah nama | ulangi langkah 4, pastikan nilainya satu baris JSON utuh |
| Log Worker memuat `push_config_invalid` | JSON terpotong (mis. `private_key` tidak utuh) | ambil ulang kunci (langkah 3), tempel utuh |
| Log memuat `fcm_oauth_401/403` | service account bukan milik project yang sama, atau kuncinya dicabut | buat kunci baru dari project yang benar |
| `push_send_failed` dengan `UNREGISTERED` | token perangkat sudah mati (app dihapus / token dirotasi) | normal — barisnya dihapus otomatis; aplikasi mendaftar ulang saat login berikutnya |
| Notifikasi tidak muncul di Android 13+ | izin `POST_NOTIFICATIONS` belum diberikan | Pengaturan sistem → Aplikasi → Connect Driver → Notifikasi; di aplikasi, matikan-lalu-nyalakan Online untuk memicu permintaan izin |
| Notifikasi tidak muncul di iOS | kunci APNs belum diunggah | jalankan langkah 6 |
| `Firebase.initializeApp()` gagal / `isReady` false | `google-services.json` tidak ada atau package name tidak cocok | ulangi langkah 2; pastikan package `id.connect.driver` |
| Build Android gagal "File google-services.json is missing" | plugin Google Services terpasang padahal berkasnya belum ada | pastikan `android/app/build.gradle.kts` masih menerapkan plugin secara **bersyarat** |
| Build Android gagal soal `java.time` / desugaring | `isCoreLibraryDesugaringEnabled`/`coreLibraryDesugaring` terhapus | kembalikan keduanya di `android/app/build.gradle.kts` |

---

## 9. Catatan keamanan

- `google-services.json`, `GoogleService-Info.plist`, dan service account JSON **tidak** boleh
  masuk repo. Ketiganya sudah diabaikan `.gitignore` — tetap periksa `git status` setelah
  langkah 2. Khusus kunci service account yang terunduh, `admin_api/.gitignore` juga mengabaikan
  pola `*firebase-adminsdk*.json`, jadi berkas dengan nama bawaan Firebase Console aman
  walaupun tersimpan di dalam repo; tempat yang benar tetap di luar repo (mis. `~/secrets/`).
- Kunci service account bersifat rahasia: rotasi (Generate new private key) bila bocor, lalu
  ulangi langkah 4.
- Service account ini hanya untuk FCM. Jangan dipakai untuk mengakses layanan lain, dan jangan
  taruh di aplikasi klien — klien hanya butuh berkas konfigurasi, bukan kunci server.
