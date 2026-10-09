# Connect — Fase 2: Notifikasi Order Baru untuk Driver

> Status: **Backend dan `driver_app` SUDAH DIEKSEKUSI (1 Okt 2026).** Konfigurasi Firebase juga
> **sudah dipasang** (project `connect-317df`, secret `FCM_SERVICE_ACCOUNT`, migrasi `0007`–`0009`
> diterapkan, Worker di-deploy) — lihat §5 R4c. Yang masih menunggu: kunci APNs iOS dan uji di
> perangkat sungguhan. Detail di §3.
> **Keputusan (1 Okt 2026): notifikasi memakai FCM Firebase.** Alternatif tanpa Firebase sudah
> ditimbang dan sengaja tidak dipakai — lihat §4.
> Tanggal: 30 Sep 2026 (diperbarui 1 Okt 2026)
> Cakupan: `admin_api`, `driver_app`
> Dokumen fase 2 lainnya: [`phase2_radius.md`](phase2_radius.md),
> [`phase2_keamanan.md`](phase2_keamanan.md)
> Runbook operasional: [`firebase_setup.md`](firebase_setup.md) — langkah konfigurasi Firebase
> (R4c), sudah dijalankan langkah 1–5.
> Aturan utama: **setiap butir harus bisa dikerjakan tanpa mengubah perilaku fitur yang sudah
> ada** (lihat §3).

Dokumen ini memuat satu pekerjaan dari rencana fase 2: **notifikasi saat ada order baru untuk
driver.**

| # | Pekerjaan | Prioritas | Kenapa di urutan ini | Perkiraan ukuran |
| --- | --- | --- | --- | --- |
| **3** | **Notifikasi order baru untuk driver** | **P1** | Inti nilai aplikasi driver. Tanpa ini, order di latar belakang tidak pernah terlihat. | Sedang–besar |

---

## 1. Keadaan hari ini (yang jadi dasar rencana)

Diperiksa langsung dari kode, bukan dari ingatan:

| Hal | Keadaan sekarang | Implikasi |
| --- | --- | --- |
| Notifikasi | **Jalur pendaftaran perangkat sudah ada** (tabel `driver_devices`, endpoint `POST/DELETE /api/v1/driver/devices`, `push.service.ts`); pengiriman FCM **no-op tanpa kredensial**. Driver masih tahu order baru lewat kanal WebSocket saat aplikasi terbuka (`driver_app/lib/features/offers/data/offers_data.dart`) | Aplikasi yang dibawa ke latar belakang masih kehilangan order sampai kredensial FCM diisi |
| Feed tawaran | `request-feed.service.ts` (`publishOrderOfferAvailable`) menghitung jarak tiap kandidat dengan radius pengaturan lalu mengirim `order.available` hanya yang di dalam jangkauan | Titik itu **sudah** dipakai untuk memicu notifikasi: daftar penerima yang sama dipakai kanal dan push, jadi radius tidak dihitung dua kali |
| Sumber tawaran | Satu sumber: kanal WebSocket + snapshot `orders/available` (`offers_data.dart`) | Ketukan notifikasi mengumumkan sinyal `PushNotifications.orderTapped` yang memicu `refresh()` atas snapshot yang sama; tidak ada penyimpanan kedua |
| Aturan §5.3 | Tidak boleh ada pembacaan berkala (`Timer.periodic` pembaca data) | Notifikasi harus **push**, bukan polling |

---

## 2. Cara memastikan tidak menyenggol fitur yang sudah ada

Ini prinsip yang mengikat dokumen notifikasi:

1. **Aditif, bukan perubahan kontrak.** Endpoint baru ditambahkan; endpoint lama (`login`,
   `me`, `orders/available`) **tidak berubah bentuk**. Klien versi lama harus tetap jalan.
2. **Migrasi selalu aditif.** Hanya menambah tabel baru (`driver_devices`); tidak ada `ALTER`
   kolom yang dipakai fitur lain. Migrasi bernomor baru (`0009`), tidak menyentuh `0000`–`0008`.
3. **Satu sumber kebenaran tetap satu.** Tidak ada daftar tawaran kedua di klien;
   notifikasi hanya memicu `refresh()` atas snapshot yang sudah ada.
4. **Dokumentasi serah-terima diperbarui bersama kodenya**, seperti kebiasaan di `PROGRESS.md`
   (bagian "Verifikasi" + "Celah").
5. **Tidak menyentuh pekerjaan yang sedang berjalan** (D11 pendaftaran/foto/dokumen).

---

## 3. Butir 3 — Notifikasi order baru untuk driver (P1) — 🚧 sebagian selesai 1 Okt 2026

**Masalah.** Driver hanya melihat order baru bila aplikasinya terbuka dan kanalnya tersambung.
Begitu aplikasi diletakkan di latar belakang atau ditutup, order lewat tanpa satu pun tanda.

### Yang sudah dieksekusi

- **Backend lengkap**: tabel `driver_devices` (+ migrasi `0009`), `device.service.ts`
  (register/remove/list, upsert pada token), endpoint `POST`/`DELETE /api/v1/driver/devices`,
  dan `push.service.ts` — pengiriman FCM HTTP v1 (OAuth service account lewat `jose`) dengan
  cache access token per-isolate dan pembersihan token yang ditolak (`UNREGISTERED`).
- **Pemicu menempel di jalur tawaran**: `request-feed.service.ts` menghitung jarak sekali, lalu
  daftar penerima event realtime yang sama dipakai untuk notifikasi — radius tidak dihitung dua
  kali.
- **Tanpa kredensial = gagal-diam**: `FCM_SERVICE_ACCOUNT` kosong membuat `push.service` tidak
  mengirim apa pun (level debug), dan pendaftaran perangkat tetap berhasil. Fitur inti (kanal
  realtime) tidak berubah sama sekali.
- **`driver_app` jalur pendaftaran**: `DriverRepository.registerDevice/forgetDevice`,
  `DeviceRegistrar`, dan `DeviceTokenSource`. Sumber tokennya masih **id pemasangan lokal**
  (`install_…`) sebagai ganti token FCM — menggantinya nanti tidak mengubah endpoint maupun
  bentuk data di server. Pendaftaran terjadi saat masuk/daftar; perangkat dilupakan saat keluar.

### Yang sudah dieksekusi (R4b)

- **Dependensi**: `firebase_core`, `firebase_messaging`, `flutter_local_notifications`
  (ditulis alasannya di `pubspec.yaml`).
- **`lib/core/notifications/push_notifications.dart`** — `PushNotifications` menyiapkan Firebase,
  membuat kanal Android `connect_orders` (id-nya **sama** dengan `DRIVER_OFFER_CHANNEL_ID` di
  server), menyimak rotasi token, dan membuka beranda saat notifikasi diketuk. Ia juga
  mengimplementasikan `DeviceTokenSource`, jadi token FCM otomatis dipakai jalur pendaftaran yang
  sudah ada.
- **Izin di momen yang tepat**: `initialize()` sengaja **tidak** meminta izin; izin diminta saat
  driver menyalakan Online (`AvailabilityController`).
- **Tanpa notifikasi ganda**: saat aplikasi di depan, kanal realtime sudah menampilkan tawarannya,
  jadi `setForegroundNotificationPresentationOptions(alert: false, …)` dan `onMessage` tidak
  dipakai untuk memunculkan apa pun.
- **Aman tanpa konfigurasi**: `Firebase.initializeApp()` dibungkus try/catch; tanpa
  `google-services.json`, fitur push mati dengan tenang dan aplikasi tetap berjalan.
- **Android**: izin `POST_NOTIFICATIONS` + `RECEIVE_BOOT_COMPLETED` di manifest, dan plugin
  `com.google.gms.google-services` diterapkan **hanya bila** `android/app/google-services.json`
  ada — supaya membangun aplikasi tanpa konfigurasi Firebase tetap mungkin.
- **`.gitignore`**: ketiga berkas konfigurasi Firebase diabaikan (rahasia per project).

### Notifikasi kedua: saldo bertambah (1 Okt 2026)

**Masalah.** Saldo driver bisa bertambah tanpa ia menyentuh aplikasinya — notifikasi gateway yang
datang terlambat (Worker sedang diperbarui, URL notifikasi belum dipasang), atau staf menekan
**Sinkronkan** di `/dashboard/topups`. Sampai ini ada, satu-satunya cara driver tahu adalah
membuka ulang layar dompetnya; sebelum itu beranda terus menampilkan saldo lama, dan staf yang
baru menyinkronkan tidak melihat angka apa pun berubah.

- **Kanal Android terpisah** `connect_wallet` (server: `DRIVER_WALLET_CHANNEL_ID`). Kalau kabar
  uang menumpang di kanal `connect_orders`, mematikan notifikasi tawaran berarti juga tidak
  diberi tahu soal saldo.
- **`notifyDriverTopUpCredited({driverId, amount, balance})`** memakai pengiriman FCM yang sama
  dengan tawaran. Isi `data`-nya `type: wallet.topup_credited` + `amount` + `balance`, jadi
  aplikasi menyegarkan dompet dari **angka yang benar** — bukan menebak dari teks notifikasi.
- **Pemicu menempel di penyelesaian top up** (`settleDriverTopUpFromNotification`), jalur yang
  sama dengan webhook — jadi sync manual dan notifikasi gateway sama-sama mengabarkan. Kirimannya
  diletakkan **di luar** blok yang bisa mengembalikan niat ke `pending`, supaya kegagalan
  notifikasi tidak pernah membatalkan saldo yang sudah masuk.
- **`driver_app`**: `PushNotifications.walletUpdated` (stream) disimak `walletProvider`; dompet
  dibaca sekali lagi begitu kabar tiba, dan ketukan notifikasi membuka layar dompet — bukan
  beranda. `main.dart` meng-override `pushNotificationsProvider` dengan instance yang sudah
  diinisialisasi supaya stream itu benar-benar didengarkan.
- **Di depan, banner tetap disembunyikan** (aturan yang sama dengan tawaran): yang berubah adalah
  angka saldo di layar, bukan munculnya banner kedua.

### “Notifikasi belum muncul” — urutan pemeriksaannya (1 Okt 2026)

Diperiksa berurutan; yang pertama masih berlaku menghentikan sisanya.

| # | Periksa | Kalau gagal |
| --- | --- | --- |
| 1 | `driver_devices` ada barisnya untuk driver itu (atau lihat kolom **Perangkat notifikasi** di detail driver) | Server tidak punya alamat tujuan: tidak ada yang dikirim, dan tidak ada galat — lihat dua sebab di bawah |
| 2 | Driver pernah menekan **Masuk** sejak fitur ini ada | Perangkat hanya didaftarkan saat masuk/daftar → ini dulunya celah nyata; sekarang `restore()` juga mendaftar |
| 3 | Izin notifikasi diberikan (Android 13+) | OS membuang notifikasinya tanpa galat; dulunya izin hanya diminta **setelah** server menyetujui Online → sekarang diminta saat niatnya |
| 4 | Driver benar-benar bisa Online | Tanpa Online, tidak ada tawaran yang dikirim ke siapa pun — **dan sejak aturan saldo minimum Rp10.000, driver bersaldo 0 tidak bisa Online sama sekali** (top up dulu) |
| 5 | Aplikasi sedang di latar belakang | Di depan, bannernya memang disembunyikan dengan sengaja; yang berubah adalah angka saldo di layar |
| 6 | Kredensial: `FCM_SERVICE_ACCOUNT` terisi, `MIDTRANS_SERVER_KEY` berisi *server key* | Tanpa kredensial FCM, pengiriman dilewati (level debug). Tanpa server key yang benar, top up tidak pernah lunas → tidak ada yang dikabarkan |

Bukti bahwa sisi server sehat: probe FCM (P25) membalas `400 INVALID_ARGUMENT` untuk token palsu — artinya autentikasi, project, dan HTTP v1 sudah benar.

#### Cara tercepat: tombol “Tes notif” di `/simulasi` (1 Okt 2026)

Langkah 1–3 di tabel itu adalah yang paling sering jadi penyebab, dan ketiganya tidak terlihat
dari aplikasi. Karena itu setiap baris armada di `/simulasi` punya tombol **Tes notif** — satu
notifikasi ke kanal tawaran, sekali klik, tanpa perlu menunggu order sungguhan dan tanpa
mencampur variabel lain (Online, saldo, radius).

Balasannya sengaja memisahkan sebabnya:

| Balasan | Artinya |
| --- | --- |
| “Server belum punya kredensial FCM” | `FCM_SERVICE_ACCOUNT` belum diisi / JSON-nya tidak sah (langkah 6) |
| “belum punya perangkat notifikasi terdaftar” | Langkah 1–2: aplikasi driver belum pernah mendaftarkan tokennya |
| “hanya terkirim ke N dari M perangkat” | Pengiriman ditolak FCM (token mati, atau izin/kanal diblokir) |
| “Notifikasi uji terkirim” | Server → perangkat sudah benar; sisanya ada di HP (izin, mode hemat baterai) |

Kiriman ini juga tercatat di audit log sebagai `driver.push_test`.

### Konfigurasi Firebase (R4c) — ✅ terpasang, kecuali kunci APNs

Tiga hal, semuanya rahasia per project sehingga tidak bisa ikut di repo:

1. ✅ `driver_app/android/app/google-services.json` + `driver_app/ios/Runner/GoogleService-Info.plist`
   (hasil `flutterfire configure`, project `connect-317df`, app `id.connect.driver`).
2. ✅ Secret Worker `FCM_SERVICE_ACCOUNT` (JSON service account project `connect-317df`).
3. ✅ Migrasi `0007`–`0009` diterapkan + Worker di-deploy.

Buktinya bukan sekadar secret tersimpan: service account berhasil ditukar menjadi access token
(200), dan `projects/connect-317df/messages:send` menjawab `400 INVALID_ARGUMENT` untuk token
palsu — autentikasi dan project sudah benar.

**Masih tersisa (butuh manusia):** kunci APNs iOS (langkah 6 runbook) dan uji di perangkat asli
(langkah 7). `driver_devices` masih 0 baris sampai aplikasi dijalankan dengan Firebase aktif.

Langkah detail beserta cara mengujinya ada di **[`firebase_setup.md`](firebase_setup.md)**.
Sesudah ketiganya selesai, token perangkat mengalir ke `/api/v1/driver/devices` dan pengiriman
berjalan sendiri — tanpa satu pun perubahan kode lagi.

### Rancangan awal (dipertahankan sebagai catatan — sudah dijalankan)

1. **Backend**
   - ✅ Tabel baru `driver_devices` (`driver_id`, `token`, `platform`, `last_seen_at`), aditif.
   - ✅ Endpoint baru: `POST /api/v1/driver/devices` (daftar/segarkan token), `DELETE
     /api/v1/driver/devices` (saat keluar). Firestore-free: token FCM disimpan di Postgres
     yang sudah ada.
   - ✅ **Pengiriman** ditempelkan di tempat yang **sudah** menentukan siapa yang dapat tawaran:
     `publishOrderOfferAvailable` (`request-feed.service.ts`). Karena penyaringan jarak sudah
     dihitung di sana, notifikasi otomatis menghormati radius yang sama — tidak ada perhitungan
     kedua.
   - Kredensial FCM lewat secret worker (HTTP v1 / service account), bukan di kode.
   - Notifikasi dikirim **hanya** saat order baru benar-benar muncul (bukan pengulangan tiap
     driver bergerak), sehingga tidak ada banjir notifikasi.
2. **`driver_app`**
   - Dependensi baru: `firebase_messaging` + `flutter_local_notifications` (perlu alasan tertulis
     di README/PROGRESS sesuai kebiasaan repo).
   - Kanal notifikasi Android + kategori iOS; izin diminta **setelah** login dan saat driver
     Online, bukan saat aplikasi pertama dibuka (izin yang diminta di momen yang tepat lebih
     sering diterima).
   - **Ketukan notifikasi** hanya membuka beranda dan memicu `offersProvider` menyegarkan
     snapshot (`offers_data.refresh()` lewat sinyal `PushNotifications.orderTapped` — ✅
     diimplementasikan; penyorotan kartu order tersebut belum dibuat, kartunya sudah tampil di
     daftar karena urut jarak). Tidak ada logika baru yang menyimpan daftar tawaran sendiri —
     satu sumber tetap kanal + snapshot.
   - Notifikasi **tidak ditampilkan** bila aplikasi sedang terbuka di depan dan kanal sudah
     menyampaikan tawaran (menghindari notifikasi ganda).
3. **Fallback**: bila izin notifikasi ditolak, perilaku hari ini tetap berlaku (kanal saat
   aplikasi terbuka). Fitur tidak boleh mati karena izin ditolak.

**Tidak menyenggol apa pun karena**: tabel & endpoint baru; pengiriman menempel di jalur tawaran
yang sudah ada; klien hanya menambah **satu sumber pemicu** (`refresh()`) yang memang sudah ada.
Driver versi lama tanpa token perangkat tidak terpengaruh.

**Risiko**: memori & baterai (mitigasi: token didaftarkan sekali, bukan tiap buka aplikasi),
kebocoran token perangkat (mitigasi: hapus saat logout, rotasi bila FCM menolak), dan biaya
(FCM gratis; yang mahal hanya jumlah notifikasi — dibatasi radius).

---

## 4. Keputusan: FCM Firebase sebagai jalur jangka panjang

**Diputuskan 1 Okt 2026: notifikasi order ke driver memakai FCM (Firebase Cloud Messaging).**
Sempat dipertimbangkan apakah bisa tanpa Firebase; jawabannya **bisa**, tetapi setiap alternatif
punya batas yang membuatnya tidak layak menjadi **jalur utama**. Tabel di bawah adalah alasannya —
supaya pertanyaan yang sama tidak perlu ditinjau ulang setiap kali muncul.

| Alternatif tanpa Firebase | Kenapa tidak dipilih |
| --- | --- |
| Notifikasi lokal dari WebSocket yang sudah ada (`flutter_local_notifications`) | Tidak butuh server sama sekali, tetapi hanya memunculkan notifikasi selama **proses aplikasi masih hidup**. Begitu OS membunuh aplikasi — justru kasus yang ingin ditutup — tidak ada notifikasi. Berguna sebagai pelengkap, bukan solusi. |
| Foreground service Android + socket tetap hidup | Menjaga kanal tetap tersambung di latar belakang, tetapi menambah notifikasi permanen, tipe `foregroundService` Android 14, dan konsumsi baterai; iOS tetap membatasi socket latar belakang. |
| UnifiedPush (self-host, tanpa Google) | Mengharuskan aplikasi *distributor* terpasang di perangkat pengguna, dan **tidak didukung iOS** — friksi besar untuk aplikasi ojek. |
| APNs langsung (tanpa Firebase) | Hanya untuk iOS; Android tetap butuh kanal lain, sehingga satu fitur menjadi dua integrasi. |
| Layanan pihak ketiga (OneSignal, Pusher, AWS SNS, …) | Di Android tetap memakai FCM di baliknya — bukan alternatif bebas-Firebase, hanya menambah lapisan dan biaya. |

**Konsekuensi keputusan**

1. **Satu jalur pengiriman, satu berkas yang tahu.** `push.service.ts` adalah satu-satunya tempat
yang berbicara FCM; `driver_devices.token` sengaja opaque. Karena itu mengganti provider kelak
hanya menyentuh `push.service.ts` — tabel, endpoint, dan `driver_app` tidak ikut berubah.
2. **Siap, tetapi aman tanpa kredensial.** Tanpa `FCM_SERVICE_ACCOUNT`, pengiriman gagal-diam dan
kanal realtime tetap jalur utama. Fitur inti tidak boleh bergantung pada secret eksternal.
3. **Tidak ada jalur notifikasi kedua.** Notifikasi lokal / foreground service sengaja **tidak**
dibangun berdampingan: dua jalur notifikasi berarti dua perilaku yang harus dijaga sama, dan
salah satunya pasti tertinggal saat aturan berubah.
4. **Driver versi lama tidak terpengaruh.** Tanpa token perangkat, perilakunya persis seperti
sebelum butir ini ada (hanya kanal saat aplikasi terbuka).

---

## 5. Urutan rilis

| Langkah | Isi | Butuh migrasi? | Butuh deploy worker? | Butuh rilis app? |
| --- | --- | --- | --- | --- |
| R4a | ✅ Backend (tabel `driver_devices` + endpoint + `push.service`) + jalur pendaftaran `driver_app` | Ya (`driver_devices`, migrasi `0009`) | Ya (+secret `FCM_SERVICE_ACCOUNT`) | Tidak — perilaku app belum berubah (token masih id pemasangan) |
| R4b | ✅ `driver_app`: `firebase_messaging`, kanal `connect_orders`, izin saat Online, ketukan notifikasi | Tidak | Tidak | Ya (rilisnya baru berguna setelah R4c) |
| R4c | 🟡 Konfigurasi Firebase: ✅ `google-services.json`, ✅ `GoogleService-Info.plist`, ✅ secret `FCM_SERVICE_ACCOUNT`, ✅ migrasi `0007`–`0009` + deploy. Sisa: kunci APNs iOS & uji perangkat | Ya | Ya | Tidak (tanpa perubahan kode) |

---

## 6. Kriteria penerimaan

- Driver Online menerima notifikasi saat order baru masuk dalam radius.
- Ketukan membuka beranda dan menampilkan kartunya.
- Izin ditolak = perilaku lama tidak berubah.
- Regresi: `bun run check`, `bun run lint`, `bun run test`, `flutter analyze`, `flutter test`
  hijau.

---

## 7. Sengaja TIDAK dilakukan

- Tidak mengganti WebSocket dengan polling, dan tidak menambah pembacaan berkala (aturan §5.3).
- Tidak mengubah bentuk respons endpoint yang sudah dipakai kedua aplikasi.
- Tidak menyimpan daftar tawaran kedua di klien.
- Tidak membuat jalur notifikasi tanpa Firebase (notifikasi lokal, foreground service, UnifiedPush)
  sebagai pelengkap — lihat §4.

---

## Lampiran — berkas yang akan disentuh

| Butir | Berkas utama |
| --- | --- |
| 3 | ✅ `admin_api/src/server/request-feed.service.ts`, `admin_api/src/server/push.service.ts` (baru), `admin_api/src/server/device.service.ts` (baru), `admin_api/src/pages/api/v1/driver/devices.ts` (baru), `admin_api/src/db/schema/devices.ts` + migrasi `0009` (baru) |
| 3 | ✅ `driver_app/lib/core/notifications/device_registrar.dart` (baru), `driver_app/lib/core/repositories/driver_repository.dart`, `driver_app/lib/features/auth/data/auth_controller.dart` |
| 3 | ✅ `driver_app/lib/core/notifications/device_token_source.dart` (baru), `push_notifications.dart` (baru), `main.dart`, `app/app.dart`, `app/router/app_router.dart`, `features/driver/data/driver_data.dart`, `android/app/src/main/AndroidManifest.xml`, `android/settings.gradle.kts`, `android/app/build.gradle.kts` |
| 3 | ⏳ [`docs/firebase_setup.md`](firebase_setup.md) — bukan berkas kode, melainkan project Firebase + berkas konfigurasi + secret Worker |
