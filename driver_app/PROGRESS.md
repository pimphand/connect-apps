# Progres — Connect Driver App (Flutter)

> Terakhir diperbarui: 9 Okt 2026
> Sumber spesifikasi: `docs/flutter_driver_app_prompt.md` (backend §9 sudah live)
> Backend: worker `connect-admin` (`admin_api`, Astro 7 + Cloudflare Workers) —
> https://connect-admin.faisaldwiki69.workers.dev
> Titik awal: salinan `customer_app`, lalu disesuaikan untuk driver (lihat keputusan 1).

## Status ringkas

| Fase | Isi | Status | Bukti |
| --- | --- | --- | --- |
| D0 | Pondasi: struktur folder §4, tema, router go_router + guard status akun, `ApiClient` (envelope + refresh 401 single-flight), `TokenStore` | ✅ Selesai | `lib/app/**`, `lib/core/network/**`; `flutter analyze` 0 isu |
| D1 | Auth driver (§6): login telepon + sandi, hitung mundur `ACCOUNT_LOCKED`/`RATE_LIMITED`, restore sesi, logout | ✅ Selesai | `features/auth/data/auth_controller.dart`, `presentation/login_screen.dart` |
| D2 | Status akun (§10.3): `pending` → layar menunggu verifikasi + daftar dokumen, `suspended` → layar ditangguhkan + keluar, dijaga `redirect` router | ✅ Selesai | `presentation/account_status_screen.dart`, guard di `app/router/app_router.dart` |
| D3 | Online & lokasi (§12): toggle, izin lokasi sebelum Online, stream GPS, throttle 5 dtk / 10 m, single-flight | ✅ Selesai (foreground) | `features/driver/data/driver_data.dart`; background service **belum** (celah 2) |
| D4 | Order masuk (§10.3): kanal feed tawaran + snapshot sekali per sambungan, kartu tawaran, aksi Terima dengan seluruh guard error, pratinjau rute penumpang per kartu | ✅ Selesai | `features/offers/**`, `features/home/presentation/home_screen.dart` |
| D5 | Order aktif (§10.4): restore saat dibuka, 3 fase, 4 aksi (`arriving`/`pickup-complete`/`start`/`complete`), `409` → baca ulang dari server, ringkasan selesai | ✅ Selesai | `features/active_order/**` |
| D6 | Riwayat (§10.5): filter Semua/Selesai/Dibatalkan, gulir tak berujung (`next_cursor`), detail + timeline | ✅ Selesai | `features/history/**` |
| D7 | Profil & pengaturan (§10.6, §10.7): data diri, kendaraan, status akun + artinya, dokumen & verifikasi, keluar, preferensi jarak, kebijakan privasi | ✅ Selesai | `features/profile/**`, `features/settings/**` |
| D8 | Chat driver ↔ penumpang di kanal order yang sama + badge pesan belum dibaca | ✅ Selesai | `features/chat/**`; aturan §4.5 `docs/chat_api.md` |
| D9 | Pengujian & dokumentasi | ✅ Selesai | `flutter analyze` 0 isu; `flutter test` **82 lulus** (+1 uji live dilewati) |
| D10 | Dompet & top up (§10.7): saldo di beranda, layar Dompet (mutasi bergulir), alur top up lewat gateway pembayaran | ✅ Selesai | `features/wallet/**`; endpoint `admin_api/src/pages/api/v1/driver/wallet*`; `flutter analyze` 0 isu |
| D11 | Pendaftaran mandiri + foto profil + unggah dokumen: layar Daftar, avatar foto di Profil, kartu unggah KTP/SIM/STNK (layar menunggu verifikasi & Profil) | ✅ Selesai¹ | `features/auth/presentation/register_screen.dart`, `features/profile/**`; endpoint `driver/auth/register`, `driver/me/photo`, `driver/me/documents*`; `flutter analyze` 0 isu; `flutter test` **91 lulus** |
| D12 | Masuk dengan Google (register-or-login): tombol di layar masuk, formulir "Lengkapi pendaftaran" untuk akun baru, verifikasi ID token di server | ✅ Selesai | `core/auth/google_signin_service.dart`, `features/auth/**`, `app/router/app_router.dart`; endpoint `driver/auth/google`; panduan `docs/google_signin.md`; `flutter analyze` 0 isu; `flutter test` **184 lulus** (9 uji baru di `test/google_signin_test.dart`) |
| D13 | Ketukan notifikasi tawaran tidak menunjuk daftar kosong: sinyal `PushNotifications.orderTapped` memicu `offersProvider.refresh()` saat beranda dibuka dari notifikasi | ✅ Selesai | `core/notifications/push_notifications.dart`, `features/offers/data/offers_data.dart`; pasangan server `admin_api` P45 (snapshot kini menampilkan tawaran yang belum dijawab + `expires_at`); `flutter analyze` 0 isu; `flutter test` **186 lulus** (2 uji baru di `test/offer_notification_refresh_test.dart`) |
| D14 | Perjalanan ikon motor halus: durasi interpolasi mengikuti jarak waktu antar laporan GPS (±5 dtk, dijepit 400 ms–8 dtk), animasi baru mulai dari **posisi yang sedang tampil**, dan kamera mode ikuti motor bergerak **tiap frame** mengikuti ikon — bukan melompat sekali saat laporan tiba | ✅ Selesai | `lib/core/maps/ride_map.dart`; `flutter analyze` 0 isu; `flutter test` **189 lulus** (3 uji baru di `test/ride_map_smooth_follow_test.dart`) |
| D15 | Login Google diperbaiki dua sisi: server (`GOOGLE_CLIENT_IDS` kosong → 503 kini terisi, terverifikasi 401) + aplikasi (build APK dengan `--dart-define=GOOGLE_SERVER_CLIENT_ID` karena `google-services.json` masih `oauth_client: []`). Sisa langkah console (SHA-1 + unduh ulang JSON) terdokumentasi di `docs/google_signin.md` §3.2 | ✅ Selesai ( APK `build/app/outputs/flutter-apk/app-release.apk` ) | `wrangler.jsonc` var `GOOGLE_CLIENT_IDS`, README driver §Masuk dengan Google, `docs/google_signin.md` §Status konfigurasi |
| D16 | Tombol "Masuk dengan Google" **disembunyikan sementara** dari layar masuk (flag `googleLoginVisibleProvider` default mati) selama kredensial OAuth Firebase belum beres — kode, handler, dan alur kelanjutan pendaftaran tetap ada; menyalakan ulang = mengubah satu nilai provider | ✅ Selesai | `features/auth/presentation/login_screen.dart`; `flutter analyze` 0 isu; `flutter test` **190 lulus** (uji baru: tombol tersembunyi secara bawaan) |
| D17 | "Posisi kamu sudah lama tidak diperbarui" saat menerima order lagi setelah menyelesaikan perjalanan: pelapor lokasi bisa dimintai laporan **tepat waktu** (`ensureFresh`), ACC memakai posisi segar + satu percobaan ulang saat server menolak karena posisi, dan pesannya tidak lagi menyuruh menunggu | ✅ Selesai | `features/driver/data/driver_data.dart`, `features/offers/data/offers_data.dart`, `app/config/app_config.dart`; panduan `docs/fix_accept_order_posisi_basi.md`; `flutter analyze` 0 isu; `flutter test` **200 lulus** (10 uji baru di `test/offer_accept_position_test.dart`) |

## Alur yang sudah tersambung ke API

| Aksi aplikasi | Endpoint |
| --- | --- |
| Masuk / keluar | `POST /api/v1/driver/auth/login`, `POST /api/v1/driver/auth/logout` |
| Daftar mandiri | `POST /api/v1/driver/auth/register` (nama, telepon, sandi, plat → status `pending`) |
| Profil + dokumen + ringkasan | `GET /api/v1/driver/me` |
| Foto profil | `POST /api/v1/driver/me/photo` (`photo`), `DELETE …/photo`, `GET …/photo` (penyajian dev) |
| Unggah dokumen | `POST /api/v1/driver/me/documents/{ktp\|sim\|stnk}` (`document`) |
| Berkas dokumen | `GET /api/v1/driver/me/documents/{kind}/file` (pemilik), `GET /api/v1/admin/drivers/{id}/documents/{kind}/file` (staf) |
| Toggle Online | `POST /api/v1/driver/availability` (`is_online`, `lat`, `lng`) |
| Lapor posisi | `POST /api/v1/driver/location` (throttle 5 dtk, single-flight) |
| Tawaran order di sekitar | `GET /api/v1/driver/orders/available?lat&lng&radius_meters&limit` |
| Kanal feed tawaran | `POST /api/v1/driver/orders/channel-ticket` → WS `/api/v1/driver/orders/channel?ticket=` |
| Riwayat & detail order | `GET /api/v1/driver/orders?status=&cursor=&limit=`, `GET /api/v1/driver/orders/{id}` |
| Terima order | `POST /api/v1/orders/{id}/accept` |
| Transisi perjalanan | `POST /api/v1/orders/{id}/arriving`, `…/pickup-complete`, `…/arrive`, `…/start`, `…/complete` |
| Rute (pratinjau & pelacakan) | `GET /api/v1/orders/{id}/route?leg=&include_route=` |
| Kanal order | `POST /api/v1/orders/{id}/channel-ticket` → WS `/api/v1/orders/{id}/channel?ticket=` |
| Chat | `GET /api/v1/orders/{id}/messages?limit=&after=&cursor=` (sekaligus menandai terbaca), `POST …/messages`, `POST …/messages/image` |
| Saldo dompet + aturan top up | `GET /api/v1/driver/wallet` |
| Mutasi saldo (bergulir) | `GET /api/v1/driver/wallet/ledger?cursor=&limit=` |
| Ajukan top up | `POST /api/v1/driver/wallet/topup` (`amount`) |
| Status satu niat top up | `GET /api/v1/driver/wallet/topup/{id}` |
| Notifikasi pembayaran (gateway) | `POST /api/v1/webhooks/midtrans` (tanpa auth; diverifikasi tanda tangan) |

## Keputusan teknis penting

1. **Titik awal salinan, lalu dibersihkan — bukan proyek baru.** `driver_app` dibuat dengan
   menyalin `customer_app` (tema, widget dasar, `ApiClient`, `TokenStore`, model hasil
   `freezed`, peta Leaflet) supaya dua aplikasi memakai sumber geometri rute dan gaya visual
   yang sama. Yang **dihapus** karena memang milik penumpang: `booking`, `promo`, `activity`,
   `driver_tracking`, `order` (layar pencarian), `cancellation`, layar daftar akun, dan
   `home_data.dart`. Yang **diganti**: repository (`DriverRepository` adalah satu-satunya pintu
   data driver), controller per fitur, seluruh layar, dan tema judul aplikasi.
2. **Tidak ada mode mock.** Aturan §18 poin 3 melarang memalsukan data order, jadi
   `AppConfig.useMockRepository` beserta seluruh mock (`core/data/*`, `mock_realtime_service`,
   `mock_map_service`) dihapus dan tidak ada flag yang bisa menyalakannya di rilis.
   Konsekuensinya pengujian memakai *fake* di dalam `test/` (adapter Dio tiruan), bukan jalur
   kode alternatif — sehingga pengujian tidak bisa berbeda perilaku dengan rilis.
3. **Router dikendalikan status akun, bukan hanya status sesi.** `redirect` bercabang tiga:
   belum masuk → `/login`; `pending` → `/pending`; `suspended` → `/suspended`; `active` bebas.
   Semua rute terdaftar di satu kelas `AppRoutes` (§16) supaya tidak ada layar yang menulis
   pathnya sendiri lalu berbeda satu karakter.
4. **Online gagal lebih dulu, bukan setengah jalan.** Menyalakan Online mengambil posisi
   perangkat lebih dulu; kalau izin ditolak, status **tidak** berubah dan pesannya keluar.
   Kalau urutannya dibalik, penumpang sempat melihat driver "online" yang posisinya tidak
   diketahui — persis yang dilarang §12.
5. **Pelaporan lokasi = data baru, bukan pertanyaan berkala.** `DriverLocationReporter`
   membaca stream GPS, mengirim paling cepat sekali per 5 detik, membuang laporan saat satu
   pengiriman masih berjalan (server hanya menyimpan posisi terakhir — antrean hanya akan
   mengirim posisi basi), dan berhenti begitu driver Offline tanpa order.
6. **Tawaran datang dari kanal, bukan dari bertanya tiap beberapa detik.** Snapshot
   `GET /driver/orders/available` diambil sekali saat kanal tersambung, setelah itu
   `order.available`/`order.removed` yang mendorong perubahannya. Provider-nya dikunci `bool`
   (`Online && tanpa order aktif`), jadi begitu syaratnya tidak lagi berlaku, socket feed-nya
   ikut tertutup tanpa logika tambahan di dalam controller.
7. **Pratinjau rute penumpang diambil sekali per kartu, lalu di-cache.** Rutenya (`leg=trip`)
   diambil dari server saat driver menekan *Lihat rute* dan disimpan di provider
   `offerRoutePreviewProvider`; membuka-tutup pratinjau berikutnya memakai geometri yang sama
   alih-alih mengunduh ulang. Mengambil untuk **semua** kartu sekaligus akan mengunduh
   polyline untuk pratinjau yang belum tentu dibuka, jadi yang diambil hanya yang diminta.
8. **Server sumber kebenaran, klien tidak menebak.** Tombol aksi berasal dari
   `ActiveOrderState.nextAction` (dihitung dari `status` server), dan `409 ORDER_INVALID_STATUS`
   tidak "diperbaiki" secara lokal: order dibaca ulang lewat `GET /driver/orders/{id}` lalu rute
   disegarkan. Leg rute pun mengikuti `routeLegForStatus` yang sama dengan server, sehingga
   bahkan saat klien tidak mengirim `leg`, garis yang digambar tetap sama.
9. **Riwayat berhenti di ujung halaman.** Halaman berikutnya dimuat hanya ketika pengguna
   menggulir sampai ±320 px dari ujung daftar — bukan timer, dan bukan pada setiap frame
   (§5.3). Id yang sudah ada tidak diduplikasi bila sebuah order berpindah status di tengah
   pengambilan.
10. **Chat dan badge memakai kanal order yang sama.** Socket tetap milik
    `orderRealtimeProvider(orderId)` (dipakai bersama layar order aktif), jadi membuka chat
    tidak menambah koneksi kedua. Peran aplikasi adalah `driver`: `_myRole = driver`,
    `_counterpartRole = customer`, dan badge hanya menghitung pesan penumpang — pesan sendiri
    sudah terlihat saat dikirim. Membuka layar chat mereset badge lewat siklus hidup
    `chatProvider` (`open()`/`close()`), karena pembacaan `GET /messages` sendiri yang menandai
    terbaca di server.
11. **Order mobil dibuang dua kali.** `DriverOffer.tryFromJson` mengembalikan `null` untuk
    `service_type` di luar `{ojek, motor}`, dan `availableOrders` menyaring sekali lagi. Satu
    lapis saja akan cukup sampai ada jalur baru (kanal, riwayat, layar lain) yang lupa
    menyaringnya.
12. **Label status tetap satu sumber.** Diambil dari `orderStatusLabel()` di
    `core/models/models.dart` (§18 poin 8), sama dengan label yang dipakai dashboard, jadi
    driver dan admin menamai keadaan yang sama dengan kata yang sama. `OrderStatusBadge` adalah
    satu-satunya tempat warna status ditentukan.
13. **Preferensi jarak benar-benar dipakai.** Satuan km/mi disimpan di `SharedPreferences` dan
    dipakai beranda, order aktif, riwayat, serta detail riwayat lewat `formatDistanceIn()` —
    bukan sakelar yang tidak berefek apa-apa. Server tetap berbicara meter; konversinya hanya
    di tepi tampilan.
14. **Layar Pengaturan tidak lagi memuat hal milik penumpang.** Saldo ConnectPay, metode
    pembayaran, dan daftar alamat disingkirkan (itu milik `customer_app`); yang tersisa hanya
    preferensi, versi aplikasi, dan kebijakan privasi. Baris notifikasi sengaja ditandai
    **Belum aktif** alih-alih menjadi sakelar mati — v1 memang belum punya push (§14).
15. **Identitas platform dipisah dari aplikasi penumpang.** `applicationId`
    `id.connect.driver` (Android) dan bundle id yang sama (iOS/macOS), sementara `namespace`
    Android dibiarkan `com.example.owjek` supaya kelas R dan `MainActivity` tidak perlu
    dipindahkan. Kedua aplikasi jadi bisa dipasang berdampingan di satu perangkat untuk uji E2E
    (§19), dan penyimpanan aman token driver tidak bertabrakan dengan milik penumpang.
    `userAgentPackageName` peta OSM juga disesuaikan ke `id.connect.driver`.
16. **Versi aplikasi dipegang manual di `AppConfig.appVersion`.** Satu baris teks tidak
    sebanding dengan dependensi `package_info_plus` beserta izin platformnya (§18 poin 12);
    nilainya dijaga sinkron dengan `pubspec.yaml`.
17. **Gambar chat punya jalur cadangan, bukan hanya URL dari server.** URL produksi menunjuk ke
    bucket publik R2 (di luar Worker), jadi satu host publik yang tidak bisa dibuka dari
    perangkat membuat **semua** gambar tampil sebagai kotak "Gambar tidak bisa dimuat" —
    padahal berkasnya baik. `resolveChatImage` karena itu menyiapkan dua percobaan: URL yang
    dikirim server lebih dulu, lalu endpoint gambar Worker (`/api/v1/orders/{id}/messages/{messageId}/image`)
    yang menyajikan objek yang sama setelah hak akses diperiksa. Token sengaja **tidak**
    ditempelkan ke URL publik/CDN; ia hanya dipakai di jalur cadangan. Dikunci
    `test/chat_image_request_test.dart`.
18. **Logo Connect dipakai apa adanya, ikon aplikasi dari versi simbolnya.** Sumber tunggal ada
    di `assets/logo.png` (repo), lalu `assets/images/logo.png` (lockup lengkap, untuk splash &
    layar masuk) dan `brand/logo_mark.png` (simbolnya saja, dipotong persegi 1024×1024)
    menjadi sumber semua ikon aplikasi: `android/…/mipmap-*dpi/ic_launcher.png`,
    `ios/…/AppIcon.appiconset`, `macos/…/app_icon_*`, dan `web/icons` + `web/favicon.png`.
    Ukurannya diuji `test/brand_assets_test.dart` supaya ikon yang salah ukuran tidak lolos
    tanpa terlihat.

    Simbolnya **tidak berada di `assets/`**, dan itu disengaja: apa pun yang ada di dalam
    `assets/images/` ikut dibundel ke tiap perangkat, sedangkan simbol ini hanya dibaca saat
    ikon aplikasi dibuat — tidak pernah oleh aplikasi yang berjalan. Dulu ia 376 KB di APK
    yang tidak pernah dimuat siapa pun.
19. **Kegagalan gateway harus menjelaskan dirinya sendiri.** Pengalaman pertama memakai top up
    berhenti di `PAYMENT_GATEWAY_ERROR` dengan `{ status: 401 }` — angka yang tidak membedakan
    kunci salah ketik, client key, dan kunci tertukar antar-lingkungan. Sekarang badan balasan
    gateway dibaca (`error_messages`/`status_message`) dan dugaan penyebabnya ikut dilaporkan
    (`details.diagnostic`); penolakan kredensial (`401`/`403`) juga dipisahkan jadi
    `PAYMENT_GATEWAY_AUTH_FAILED` supaya aplikasi tidak menyuruh "coba lagi" untuk hal yang
    tidak akan berubah sampai konfigurasinya diperbaiki. Fungsi-fungsinya murni dan diuji,
    karena kesalahan konfigurasi tidak bisa direproduksi lewat jaringan.
20. **Saldo driver ditampilkan di beranda, tetapi yang bersumber dari server.** Baris saldo di
    kartu bawah `home_screen.dart` membaca `walletProvider` — bukan menghitung ulang dari
    mutasi. Angka yang salah di layar saldo adalah kesalahan yang paling mahal (driver
    mengira uangnya hilang), jadi tidak ada penjumlahan di klien: `GET /api/v1/driver/wallet`
    memberi `balance`, dan tiap baris mutasi membawa `balance_after` apa adanya. Aturan
    top up (`min_amount`/`max_amount`/`available`) pun ikut dari server supaya formulir tidak
    memvalidasi batas yang sudah berubah.
21. **Top up memakai gateway, dan saldo hanya berubah dari notifikasinya.** Aplikasi tidak
    pernah mengklaim pembayaran berhasil sendiri. `POST /driver/wallet/topup` membuat **niat**
    (baris `driver_topup_intents`) lalu tagihan di Midtrans; saldo baru bertambah ketika
    gateway mengabarkan ke `POST /api/v1/webhooks/midtrans` dan tanda tangannya terverifikasi
    (SHA-512 `order_id`+`status_code`+`gross_amount`+server key, dibandingkan konstan-waktu).
    Penambahan saldo tetap lewat **satu jalur** yang sama dengan penghasilan perjalanan
    (`applyDriverMutation`), jadi tidak ada aturan uang kedua. Idempotensinya dari klaim baris
    niat (`pending → paid` lewat satu UPDATE bersyarat), bukan dari ledger — top up tidak punya
    `order_id`. Klien hanya memeriksa status saat pengguna **kembali** dari halaman pembayaran
    (`didChangeAppLifecycleState`) atau menekan "Saya sudah bayar" — sekali per tindakan,
    bukan timer (§5.3).
22. **Kegagalan top up tidak pernah menyerap uang.** Urutan backend sengaja "baris dulu,
    tagihan kemudian": kalau pembuatan tagihan gagal, yang tertinggal cuma baris `failed` yang
    bisa ditelusuri — bukan tagihan tanpa catatan. Sebaliknya, kalau notifikasi sudah masuk
    tetapi penambahan saldo melempar, statusnya dikembalikan ke `pending` supaya notifikasi
    ulang dari gateway bisa memprosesnya lagi. Yang tidak boleh terjadi adalah saldo bertambah
    dua kali, dan itu tertutup karena setiap sukses meninggalkan status `paid` yang tidak bisa
    diklaim lagi.
23. **"Ukuran build sangat besar" itu build debug, bukan aplikasinya.** Angka yang dilaporkan
    berasal dari `flutter build apk` polos:

    | Build | Ukuran |
    | --- | --- |
    | `flutter build apk` (debug) | **132 MB** |
    | `flutter build apk --release --split-per-abi` | **19,3–23,2 MB** per ABI |

    Selisihnya bukan dari kode aplikasi: `kernel_blob.bin` (110 MB) dan
    `libVkLayer_khronos_validation.so` (15 MB) hanya ada di debug — build debug membawa seluruh
    kernel Dart untuk JIT, sedangkan rilis dikompilasi AOT ke `libapp.so`. Debug juga memuat
    ketiga ABI sekaligus, sementara `--split-per-abi` memisahkannya.

    Isi APK rilis arm64 (23,2 MB) sudah wajar: `libflutter.so` 11,7 MB (mesin Flutter, biaya
    tetap), `libapp.so` 7,7 MB (kode Dart hasil AOT), `classes.dex` 2,6 MB, lalu resource dan
    satu berkas logo 0,34 MB. Yang masih bisa dikurangi hanya bagian terakhir — karena itu
    `logo_mark.png` dikeluarkan dari `assets/`, dan `cupertino_icons` dihapus dari `pubspec.yaml`
    (tidak ada pemakaian `CupertinoIcons` di `lib/`; yang dipakai hanya
    `GlobalCupertinoLocalizations` dari `flutter_localizations`, dan fontnya toh ter-*tree-shake*
    jadi 848 B).

    Hasilnya terukur, bukan perkiraan: tiap ABI turun **0,4 MB** (arm64 22,1 → 21,7 MB,
    armeabi-v7a 19,7 → 19,3 MB, x86_64 23,6 → 23,2 MB) — persis sebesar berkas yang tidak pernah
    dimuat itu.

    Langkah membangun rilis ada di `README.md`; `tool/build_release.sh` menjalankan appbundle
    (untuk Play Store) dan APK per-ABI (untuk dibagikan langsung).

24. **Pendaftaran mandiri (D11) — keputusan eksplisit pengguna, mengubah §6 spesifikasi.** Dokumen
    awal `docs/flutter_driver_app_prompt.md` §6 menyatakan akun driver dibuat admin dan aplikasi
    **tidak** memuat registrasi. Atas permintaan pengguna, itu diubah: driver boleh mendaftar
    sendiri (`POST /api/v1/driver/auth/register`) dengan nama, nomor telepon, kata sandi, dan plat.
    Kendaraannya dipatok `motor` di skema server — aplikasi ini hanya melayani motor, jadi
    membiarkan pendaftar memilih mobil hanya akan menghasilkan akun yang tidak pernah bisa
    menerima order. Akun baru lahir `pending` dan sesinya **langsung** diberikan: tanpa itu,
    driver yang baru mendaftar akan dipantulkan ke layar masuk alih-alih ke langkah berikutnya.
    Karena router menahan akun `pending` di layar menunggu verifikasi, kartu unggah dokumen
    ditempatkan **di sana** — kalau tidak, tidak ada satu pun jalan untuk melengkapi KTP/SIM/STNK.
    Plat dinormalkan di kedua sisi (klien memaksa huruf besar, server menghapus spasi).
25. **Foto profil di R2; dokumen tidak pernah lewat alamat publik.** Foto memakai bucket yang
    sama dengan gambar chat (`CHAT_IMAGES`), tetapi **dokumen (KTP/SIM/STNK) tidak**. Kalau
    ditaruh di alamat publik, siapa pun yang pernah melihat tautannya bisa membuka identitas
    driver — dan tautan seperti itu tidak pernah kedaluwarsa. Jadi dokumen hanya keluar lewat
    Worker setelah hak akses diperiksa: jalur pemilik (`/api/v1/driver/me/documents/{kind}/file`)
    untuk driver, jalur staf (`/api/v1/admin/drivers/{id}/documents/{kind}/file`) untuk admin.
    Itu sebabnya satu baris `file_url` bisa berarti dua alamat berbeda: `toDriverDocumentDTO`
    menerima `{ asStaff }`, karena jalur pemilik selalu diartikan "dokumen **saya**" dan tidak
    boleh dipakai staf. Foto disimpan sebagai **kunci objek**, bukan URL penuh, supaya bucket
    boleh dipindah tanpa memigrasi baris. Unggahan baru mereset `verified_at` (isi yang berubah
    tidak boleh tetap dianggap sudah diperiksa) tetapi **tidak** menurunkan status driver yang
    sudah aktif. Urutan "unggah dulu, baru baris menunjuk yang baru, baru objek lama dibuang"
    disengaja: kalau dibalik dan unggahannya gagal, driver kehilangan fotonya tanpa gantinya.
26. **Dokumen tidak dikompresi seperti gambar chat.** Gambar chat dikompres habis (WebP ±70%,
    sisi 1600 px) karena hanya dilihat sebagai gelembung kecil. KTP/SIM/STNK berisi teks kecil
    yang harus tetap terbaca petugas verifikasi, jadi dokumen dikirim dengan mutu tinggi dan
    hanya dibatasi dimensinya (4000 px di klien, batas server 6000 px). Batas ukurannya pun
    terpisah: foto 5 MB, dokumen 8 MB (`admin_api/src/types/drivers.ts`).
27. **Keluar jalur: garis pengganti digambar di sisi driver, ikon lepas dari `snapped`.**
    Geometri rute server untuk leg `pickup` sengaja **dibekukan** saat ACC supaya peta penumpang
    tidak melompat (`docs/route_tracking_flow.md` §2), jadi "generate ulang jalur" tidak boleh
    mengubah geometri server — hanya tampilan driver. `OffRouteTracker`
    (`core/maps/off_route.dart`) membandingkan posisi GPS **mentah** (`positionStream`, bukan
    `progress.snapped`) dengan garis yang ditetapkan; melampaui ambang 60 m berarti keluar jalur.
    `ActiveOrderController` lalu menggambar ulang rute dari posisi saat ini ke titik tujuan leg
    lewat OSRM (`MapService.getRoute`). Selama keluar jalur ikon memakai posisi mentah dengan
    bearing yang dihitung lokal dari dua pembacaan, supaya ikon tidak membeku di titik terdekat
    garis lama. Setelah keluar jalur satu menit sambil **diam**, titik asal diambil dari titik
    diam terakhir (mis. berhenti di lampu merah) alih-alih posisi GPS yang masih bergeser;
    begitu kembali ke jalur, geometri    kanonik diambil ulang dari server. Diuji di `test/off_route_test.dart`.
28. **Tawaran berjendela: tombol Tolak + hilang sendiri saat 15 detik habis.** Kartu di
    "order di sekitar" kini punya tombol **Tolak** (`POST /orders/{id}/decline`); menolak tidak
    mengubah status order, tetapi server mencatatnya supaya order itu tidak ditawari lagi ke
    driver tersebut (dan penalti skor hanya bila tawarannya sedang aktif). Payload `order.available`
    ikut membawa `expires_at`, jadi `OffersController` menjadwalkan **satu** timer lokal untuk
    jendela terdekat dan membuang kartu yang sudah lewat — jaring pengaman tampilan, bukan polling
    ke server; yang menentukan tetap alarm Durable Object + event `order.removed`. Kartu tanpa
    `expires_at` (dari daftar/siaran radius) tidak ikut kedaluwarsa. Diuji di
    `test/offer_decline_test.dart`.
29. **Hitung mundur tawaran benar-benar berdetak, dan tombol Tolak terbaca sebagai tindakan.**
    Kartu tawaran sebelumnya memakai `_ticker` sebagai `late final Timer` yang **hanya** dibaca
    di `dispose()`; karena field `late` baru diinisialisasi saat pertama dibaca, timer-nya
    dibuat lalu langsung dibatalkan dan angka "15 dtk" membeku sepanjang umur kartu. Sekarang
    timer dibuat di `initState` (200 ms, lokal, tanpa jaringan). Hitung mundurnya dipindahkan ke
    **tepat di atas tombol Terima** dan dinyatakan lengkap: kalimat "Tersisa N detik", bilah
    kemajuan sisa jendela, dan warna/penegas bertingkat — hijau saat longgar, kuning di ≤ 5 detik
    ("Segera putuskan"), merah di ≤ 3 detik ("Hampir habis"). Ambang, pembulatan (ke atas:
    14,9 dtk → 15), kalimat, dan bagian bilahnya dihitung `OfferCountdownView` di
    `features/offers/data/offer_countdown.dart` supaya bisa diuji tanpa layar; panjang jendela
    diambil dari sisa waktu saat kartu muncul, bukan dipatok 15 detik yang bisa berubah dari
    dashboard. Tombol **Tolak** tidak lagi `ghost` (abu-abu yang tampak nonaktif saat justru
    aktif): ia memakai varian baru `dangerOutlined` (garis merah + ikon silang) sehingga terbaca
    sebagai tindakan yang bisa ditekan tanpa merebut peran tombol Terima. Dikunci
    `test/offer_countdown_test.dart`.
30. **Peta driver punya satu aturan isi: order aktif menang, dan perjalanan yang berakhir tidak
    meninggalkan apa pun.** Peta beranda dulu hanya mengenal pratinjau tawaran (`previewOffer`),
    yang isinya baru terisi kalau driver menekan "Lihat rute". Begitu order di-ACC, `previewOffer`
    menjadi `null` — dan pada kasus yang paling penting, driver yang ACC cepat tanpa sempat
    mempratinjau, peta kembali kosong walau ordernya sudah jadi miliknya. Sekarang beranda juga
    membaca `activeOrderProvider(orderId)` dan memakai rutenya sendiri (`includeRoute: true`),
    lengkap dengan ikon motor, lewat `routeMapContent()` di
    `features/active_order/data/route_map_content.dart` — satu fungsi yang dipakai beranda **dan**
    layar order aktif. Aturan di dalamnya: (a) order aktif mengalahkan pratinjau tawaran;
    (b) perjalanan yang sudah `completed`/`cancelled` menghasilkan konten kosong, karena garis
    terakhir + ikon motor yang berhenti di titik akhir itulah yang tampak "nyangkut" di peta
    setelah menekan Selesaikan — peta kembali hanya menandai posisi driver (`followVehicle` juga
    dimatikan saat tidak ada lagi yang diikuti); (c) pratinjau hanya digambar selama kartu
    tawarannya masih ada, supaya tawaran yang diambil driver lain tidak meninggalkan garisnya di
    beranda. Pilihan pratinjau direset saat order diambil supaya tidak "hidup kembali" setelah
    perjalanan selesai. Dikunci `test/route_map_content_test.dart`.
31. **Ikon di peta memakai ikon driver, tanpa lingkaran di belakangnya.** `MotorcycleMarker`
    dulu menggambar `Icons.two_wheeler` di dalam lingkaran berwarna brand + cincin putih;
    sekarang ia menggambar `assets/images/driver_marker.png` — salinan `assets/icon-driver.png`
    di akar repo (192 px, RGBA, latar transparan). Lingkaran, cincin, dan latarnya
    dihapus atas permintaan pengguna: yang tampil di peta hanya ikonnya sendiri, diputar
    mengikuti `bearing_degrees` dari server sebagai penanda arah. Parameter `iconColor` dihapus
    (tidak ada lagi glyph yang diwarnai), dan `badgeColor` dinamai ulang `pulseColor` —
    satu-satunya lingkaran yang tersisa adalah denyut penanda "posisi hidup" yang hanya muncul
    saat `showPulse` (layar order aktif).

    Sumbernya (`assets/icon-driver.png`) sudah berukuran 192 px, jadi tidak ada gambar besar yang
    ikut terkirim ke tiap perangkat hanya untuk ditampilkan ±46 px di peta. Salinan di
    `assets/images/` ada karena aset Flutter harus berada di dalam paket aplikasi. Dijaga
    `brand_assets_test.dart` — jalur aset yang salah ketik tidak muncul sebagai galat kompilasi;
    `Image.asset` baru mengeluh saat marker digambar, di perangkat.
32. **Ikon kecil notifikasi Android memakai siluet logo brand.** Sebelumnya
    `AndroidInitializationSettings` menunjuk `@mipmap/ic_launcher` dan tidak ada
    `default_notification_icon`, sehingga notifikasi digambar dengan ikon launcher berwarna —
    yang oleh Android diratakan menjadi bulatan putih kosong. Sekarang ikonnya drawable
    `res/drawable/ic_notification.png`: siluet putih yang diturunkan dari kanal alpha
    `brand/logo_mark.png` (simbol logo **tanpa** wordmark — teks "connect" tidak terbaca di
    ukuran 24 dp, jadi yang dipakai hanya simbolnya). Nama resource yang sama dipakai dua tempat:
    `androidNotificationIcon` di `push_notifications.dart` dan meta-data
    `com.google.firebase.messaging.default_notification_icon` di `AndroidManifest.xml`, supaya
    notifikasi yang digambar FCM sendiri (aplikasi di latar belakang/mati) memakai ikon yang
    sama alih-alih ikon launcher. Dijaga `push_notifications_test.dart` dan
    `notification_permission_config_test.dart` (meta-data ada **dan** berkasnya benar-benar ada —
    resource yang hilang tidak menggagalkan build, hanya membuat ikonnya diam-diam kembali ke
    launcher).

33. **Satu tagihan top up berjalan; yang sudah ada ditampilkan, bukan formulir baru.** Server
    menolak tagihan kedua selama masih ada niat yang menunggu pembayaran (`422
    TOPUP_ALREADY_PENDING`, niatnya ikut di `details.intent`), dan aplikasi memakai dua jalur
    supaya aturan itu tidak terasa sebagai galat. (a) Saat layar top up dibuka,
    `TopUpController.loadActive` membaca `GET /api/v1/driver/wallet/topup/active` **sekali** —
    bukan berkala (§5.3) — dan kalau ada tagihan berjalan, `TopUpState.intent` langsung diisi
    sehingga layar menampilkan tagihan itu beserta tombol "Buka halaman pembayaran" dan "Saya
    sudah bayar". (b) Kalau penolakan tetap terjadi (mis. pemeriksaan saat dibuka terlewat
    karena offline sesaat), `submit` mengenali kode `TOPUP_ALREADY_PENDING` dan memindahkan niat
    di `details.intent` ke state dengan pesan sekali-tampil — bukan galat yang menyuruh
    mengulang. Definisi "masih menunggu" ada di server (status `pending` **dan** belum lewat
    `expires_at`), jadi tagihan yang sudah kedaluwarsa tidak lagi memblokir tagihan baru. Dijaga
    `driver_repository_test.dart` (jalur `topup/active` dan `intent: null`).

34. **Label metode bayar `midtrans`.** Server memindahkan `orders.payment_method` menjadi
    `midtrans` saat pembayaran sebuah order masuk lewat halaman Midtrans (lihat `admin_api/PROGRESS.md` P40). Kartu tawaran, ringkasan order aktif, dan detail riwayat sebelumnya
    menyebut semua yang bukan tunai sebagai "ConnectPay — sudah terdebit", padahal untuk
    Midtrans uangnya dipegang platform dan driver tidak menagih penumpang. Ditambahkan
    `paymentMethodLabel` di `core/utils/formatters.dart` plus cabang `midtrans` pada dua teks
    penjelasan, jadi yang tampil: `Midtrans — sudah dibayar`.

35. **Riwayat top up driver akhirnya punya layarnya sendiri, dan rinciannya bisa dibuka.**
    Driver sebelumnya tidak punya tempat melihat "top up saya yang mana yang sudah masuk":
    layar Dompet hanya memuat **mutasi** saldo, dan server tidak punya endpoint daftar top up
    untuk aplikasi driver (yang ada hanya `listDriverTopUpIntents` milik dashboard, lengkap
    dengan identitas driver). Ditambahkan `listDriverTopUps` (terikat `driverId` pemanggil) +
    `GET /api/v1/driver/wallet/topups` (lihat `admin_api/PROGRESS.md` P42), lalu layar
    `TopUpHistoryScreen` dengan baris yang bisa disentuh untuk membuka `TopUpDetailSheet`
    (nominal, status, penyedia, dibuat/berlaku sampai/dibayar, nomor referensi yang bisa
    disalin). Dua hal ikut dirapikan: badge status dipindah ke `TopUpStatusBadge` bersama supaya
    warna satu status tidak pernah berbeda di dua layar, dan riwayat dibuka dari ikon di layar
    Top up maupun Dompet. Rinciannya tidak memanggil server lagi — seluruh isinya sudah ikut
    pada baris daftar.

36. **Mutasi dompet driver yang menyebut sebuah order bisa disentuh, dan layar dompet akhirnya
    punya uji widgetnya.** Setelah baris mutasi terbaca, pertanyaan berikutnya adalah "perjalanan
    yang mana?" — id order mentah tidak berarti apa-apa bagi driver. Baris ledger yang punya
    `ref_order_id` (penghasilan perjalanan, biaya layanan order tunai) kini membawa `onTap` ke
    `AppRoutes.historyDetail(orderId)` dan ditandai tanda panah; baris tanpa order (top up,
    penyesuaian admin) sengaja tidak bisa disentuh. Karena perilakunya baru salah saat disentuh,
    ditambahkan `test/wallet_widget_test.dart`: riwayat top up menampilkan nominal + status dan
    membuka rinciannya, tab kosong menjelaskan keadaannya, mutasi bertaut order membuka detail
    perjalanan, dan mutasi tanpa order tidak menawarkan apa pun. Repository tiruannya
    mengimplementasikan hanya tiga panggilan yang dipakai layar; sisanya **melempar** lewat
    `noSuchMethod` supaya uji gagal keras kalau ada panggilan endpoint lain yang tak disengaja.

37. **Rincian top up tidak lagi menyebut penyedia pembayaran.** Nama gateway tidak berarti
    apa-apa bagi driver — ia tidak pernah memilih penyedianya, jadi baris "Penyedia pembayaran"
    di `TopUpDetailSheet` dihapus (sejalan dengan app penumpang). Yang tersisa hanya hal yang
    driver perlu tahu saat menanyakan tagihannya ke admin: nominal, status, waktu, dan nomor
    referensi. Dikunci lewat assertion "tidak ada" di `wallet_widget_test.dart`.

38. **Aplikasi driver tidak lagi mengunci dirinya ke motor.** Layanan mobil dibuka di backend,
    jadi klien berhenti membuang order `car`: `DriverOffer.motorServiceTypes`/`isMotorService`
    diganti `supportedServiceTypes`/`isSupportedService` (`ojek`, `motor`, `car`) — server yang
    mencocokkan order ke kendaraan, klien hanya membuang layanan yang tidak dikenal. Jenis
    kendaraan kini **dipilih** di layar pendaftaran (chip Motor/Mobil) dan diteruskan lewat
    `register(vehicleType:)`; ikon kendaraan di beranda dan Profil mengikuti jenisnya. Uji:
    `driver_models_test.dart` membalik ekspektasi `car` (kini terbaca, `pesawat` yang dibuang),
    `driver_repository_test.dart` menambah uji penerusan `vehicle_type: 'car'` dan menukar
    "buang order mobil" menjadi "buang layanan tak dikenal".
39. **Laporan posisi bisa diminta tepat waktu, dan ACC-lah yang memintanya.** Stream GPS memakai
    `distanceFilter` 10 m, jadi driver yang **diam** — keadaan normal setelah satu perjalanan
    selesai — tidak menerima satu pun pembacaan dan berhenti melapor; setelah 5 menit server
    menolak ACC dengan `DRIVER_POSITION_STALE` (batas di `admin_api/src/lib/offer-radius.ts`).
    Menunggu tidak menolong, jadi `DriverLocationReporter.ensureFresh` membaca posisi sekali lalu
    mengirimnya, dan `OffersController.accept` memakainya **sebelum** meminta order — plus satu
    percobaan ulang dengan laporan **paksa** kalau server tetap menolak karena posisi (laporan
    sebelumnya bisa saja tidak sampai). Yang dikirim selalu posisi **saat ini**, bukan titik lama
    berstempel baru: itu akan membuat server mempercayai posisi yang salah, persis yang dicegah
    pemeriksaan basi. Tidak ada timer baru — pengiriman hanya terjadi saat ada aksi yang
    membutuhkannya (§5.3), dan pada driver yang bergerak pemeriksaan ini gratis karena stream
    sudah melapor tiap ±5 detik. Dikunci `test/offer_accept_position_test.dart`; rinciannya di
    `docs/fix_accept_order_posisi_basi.md`.

## Hasil verifikasi terakhir

| Perintah | Hasil |
| --- | --- |
| `flutter pub get` | ✅ `Got dependencies!` (nama paket berubah menjadi `connect_driver`) |
| `flutter analyze` | ✅ **No issues found** (termasuk 2 temuan `use_null_aware_elements` yang ikut diperbaiki) |
| Perbaikan peta beranda | ✅ Posisi GPS selalu tiba **setelah** peta dibangun; sebelumnya kedatangan itu tidak menggerakkan kamera (tanda tangan konten mengabaikan `currentLocation`) sehingga peta tertahan di tampilan netral. `RideMap` kini memusatkan kamera ke posisi perangkat saat konten masih kosong (`centerOnCurrentLocation`), dan hanya berhenti mengikuti saat sudah ada rute/titik. Dikunci `test/map_current_location_test.dart` |
| Pergerakan ikon motor halus (D14) | ✅ Laporan GPS tiba tiap ±5 dtk sedangkan animasi lama hanya 1.200 ms → ikon berhenti 3,8 dtk tiap laporan; kamera follow hanya dipindah saat laporan tiba → peta melompat. `RideMap` kini: durasi interpolasi mengikuti jarak antar laporan (dijepit 400 ms–8 dtk), animasi dimulai dari posisi yang sedang tampil (laporan baru di tengah animasi tidak membuat ikon lompat), dan `_onVehicleTick` menggerakkan kamera tiap frame selama follow aktif (lewatan saat yang berubah hanya bearing). Dikunci `test/ride_map_smooth_follow_test.dart` (3 uji) |
| `bun run check` (admin_api) | ✅ **0 errors** (246 berkas) — termasuk rute baru `driver/auth/register.ts`, `driver/me/photo.ts`, `driver/me/documents/[kind].ts`, `driver/me/documents/[kind]/file.ts`, `admin/drivers/[id]/documents/[kind]/file.ts` |
| `bun run lint` (admin_api) | ✅ bersih |
| `bun run test` (admin_api) | ✅ **26 berkas, 279 uji lulus** — termasuk `tests/unit/driver-assets.test.ts` (skema register, normalisasi plat, alamat aset, `toDriverDocumentDTO` pemilik vs staf) dan `tests/unit/driver-topup.test.ts` (tanda tangan & tamper, pemetaan status notifikasi, nominal, validasi, diagnostik kunci, pembacaan pesan gateway) |
| Uji langsung ke worker | ✅ `POST /api/v1/driver/wallet/topup` → `PAYMENT_GATEWAY_AUTH_FAILED` dengan `details.diagnostic` = "Kunci yang terpasang adalah CLIENT key…" — penyebab `401` teridentifikasi tanpa menebak |
| `flutter test` | ✅ **200 lulus**, 1 dilewati (D17 menambah `offer_accept_position_test.dart` — `ensureFresh` mengirim saat belum ada laporan/tidak mengirim saat masih segar/selalu mengirim saat `force`/tidak menganggap laporan gagal sebagai segar, ACC mengirim posisi sebelum order diminta, `DRIVER_POSITION_STALE`+`DRIVER_POSITION_UNKNOWN` diulang sekali dengan laporan paksa lalu berhasil, penolakan posisi yang menetap berhenti di dua percobaan dengan pesan yang tidak menyuruh menunggu, kode lain tidak diulang, dan hanya kode posisi yang menandai `retryWithFreshPosition`; D14 menambah `ride_map_smooth_follow_test.dart` — kamera follow bergerak bertahap di tengah animasi (bukan 0% lalu 100%), laporan baru di tengah animasi dimulai dari posisi tampil tanpa lompat ke tujuan lama, dan perubahan bearing saja tidak menggeser kamera; D13 menambah `offer_notification_refresh_test.dart` — ketukan notifikasi `order.available` memicu refresh snapshot daftar, ketukan non-tawaran tidak; D38 menambah uji `car` di `driver_models_test.dart` dan uji penerusan kendaraan mobil di `driver_repository_test.dart`; D36 menambah `wallet_widget_test.dart` — 5 uji widget: riwayat top up menampilkan nominal/status dan membuka rinciannya, tab kosong, mutasi bertaut order membuka detail perjalanan, dan mutasi tanpa order tidak bisa dibuka; D35 menambah uji path/query `listTopUps` di `driver_repository_test.dart` dan dua uji `TopUpHistoryState` di `driver_state_logic_test.dart`; D11 menambah uji `register`/`uploadPhoto`/`deletePhoto`/`uploadDocument`, `photoUrl` + `copyWith`, `AppConfig.absoluteUrl`) — `driver_models_test.dart` (parsing toleran: field hilang, `car` dibuang, payload kanal, sesi bersarang/datar), `driver_repository_test.dart` (path/metode/query/body tiap endpoint, bearer token, `409`/`429` → `ApiException`, logout tetap bersih saat server menolak), `driver_state_logic_test.dart` (mesin fase `nextAction`, leg per status, urutan tawaran, salinan `copyWith`, filter riwayat, konversi jarak), `map_current_location_test.dart` (peta berpusat di posisi yang tiba setelah peta dibangun; posisi tidak diketahui → tampilan netral; ada rute → kamera tidak digeser posisi), `chat_image_request_test.dart` (URL absolut dapat jalur cadangan endpoint Worker tanpa membocorkan token ke CDN; jalur relatif dev langsung ke API; `data:` URI lokal), `brand_assets_test.dart` (logo terdaftar dan bisa didekode; simbolnya **tidak** ikut dibundel — 376 KB yang dulu terkirim ke tiap perangkat tanpa pernah dimuat; simbol berbentuk persegi; ikon Android/iOS/macOS berukuran pas), dompet di `driver_repository_test.dart` (path/metode/body `topup`, kursor ledger, `503 PAYMENT_GATEWAY_UNAVAILABLE` → `ApiException`) dan `driver_state_logic_test.dart` (label mutasi, `DriverWallet` tanpa blok `topup`, `DriverTopUpStatus.fromWire`, `hasPaymentPage`, `WalletState`/`TopUpState`), serta `off_route_test.dart` (jarak titik ke segmen rute, bearing mata angin, keputusan keluar-jalur: langsung gambar ulang, jeda, titik diam terakhir setelah satu menit, kembali ke jalur, `resetStint`, dan pemilihan posisi ikon mentah vs `snapped`), serta `offer_countdown_test.dart` (pembulatan sisa detik, ambang tenang/mendesak/kritis, kalimat penegas, dan bagian bilah kemajuan yang tidak pernah melewati batas), serta `route_map_content_test.dart` (order aktif mengalahkan pratinjau, perjalanan selesai/dibatalkan tidak menyisakan rute maupun ikon motor, dan pratinjau yang kartunya sudah hilang tidak meninggalkan garisnya), serta `brand_assets_test.dart` (ditambah uji: ikon driver peta terdaftar sebagai aset dan bisa didekode), serta `push_notifications_test.dart` + `notification_permission_config_test.dart` (ikon notifikasi: nama drawable dikunci dan meta-data `default_notification_icon` menunjuk berkas yang benar-benar ada), serta `ride_map_vehicle_reset_test.dart` (ikon motor tidak tertinggal di titik order lama setelah Selesaikan — dibuktikan **gagal** kalau perbaikannya dilepas) dan `google_signin_test.dart` (kontrak HTTP masuk/daftar Google, formulir kelanjutan, tombol Google di layar masuk) |
| `flutter test test/live_driver_api_smoke_test.dart` | ⏭️ **belum dijalankan** — opt-in (`--dart-define=CONNECT_LIVE_API=true`) karena menulis status Online + laporan posisi ke data dev (celah 1) |
| `flutter build apk --release` / `flutter build web` | ⏭️ belum dijalankan untuk `driver_app` |

## Celah / langkah berikutnya

> **SEBELUM D11 DIPAKAI:** migrasi `admin_api/drizzle/0007_drivers_photo_key.sql`
> (`ALTER TABLE "drivers" ADD COLUMN "photo_key" text`) **belum diterapkan**. Tanpa itu,
> kolom foto tidak ada dan unggah/penyajian foto profil akan gagal. Jalankan
> `bun run db:migrate` di `admin_api`, lalu deploy ulang worker (rute baru belum di-deploy).
> Unggah dokumen **tidak** butuh kolom baru — tabel `driver_documents` sudah ada.

1. **Uji asap live belum dijalankan.** Berkasnya sudah ada dan siap:
   `flutter test test/live_driver_api_smoke_test.dart --dart-define=CONNECT_LIVE_API=true`
   (akun `db:seed` `081298765401` / `Connect#2026`). Perlu dijalankan dengan sadar karena
   menulis status Online dan satu laporan posisi ke data dev — urutannya sudah disusun supaya
   berakhir Offline + logout.
2. **Lokasi background belum ada** (§12). Yang berjalan sekarang hanya foreground
   (`getPositionStream` + throttle 5 dtk), dan sejak D17 ada satu pembacaan tepat waktu saat
   driver menekan Terima — jadi "driver diam di depan aplikasi" sudah tertutup; yang **belum**
   tertutup adalah aplikasi di latar belakang/ditutup. Interval 15 dtk di background butuh
   `flutter_background_service` beserta notifikasi persisten dan izin tambahan
   (`ACCESS_BACKGROUND_LOCATION` / *location always* di iOS). Dependensi itu **belum**
   ditambahkan.
3. **Top up tinggal satu langkah: kunci Midtrans yang benar.** Migrasi
   `0006_driver_topup_intents.sql` sudah diterapkan dan `MIDTRANS_SERVER_KEY` sudah terpasang
   (`GET /driver/wallet` balas `topup.available = true`), tetapi isinya **client key** — Snap
   memerlukan **server key** (`SB-Mid-server-…`), sehingga pembuatan tagihan selalu ditolak
   `401`. Sudah diverifikasi langsung ke worker: `details.diagnostic` melaporkannya sendiri.
   Setelah kuncinya diganti, yang tersisa adalah memastikan URL notifikasi Midtrans menunjuk ke
   `https://<host-worker>/api/v1/webhooks/midtrans`. Lihat "Menyalakan top up" di `README.md`.
4. **Tombol "Buka di Google Maps"** (§10.4) belum ada — `url_launcher` sudah ditambahkan
   (dipakai top up), tinggal `LSApplicationQueriesSchemes` di iOS. Hal yang sama berlaku
   untuk tombol telepon penumpang di order aktif: nomornya **sudah** tampil (baru tersedia
   setelah order ditugaskan, §5.4), tetapi belum bisa ditekan.
5. **Notifikasi push belum ada** (v1 tidak memilikinya); tawaran hanya terdengar/dilihat selama
aplikasi terbuka dan Online.
6. **Dokumen hanya bisa dibaca.** Status verifikasi tampil di Profil dan layar menunggu
verifikasi, tetapi unggahan/perbaikan dokumen belum ada endpointnya.
7. **Uji widget layar belum ada** — pengujian saat ini unit test (model, repository, logika
fase). Layar login/beranda/order aktif belum dikunci oleh test widget.
8. **Uji E2E dua aplikasi** (§19 poin 5: penumpang memesan → driver menerima → penumpang
melihat lokasi → selesai) belum dijalankan. Kedua aplikasi sudah bisa dipasang berdampingan
karena identitas platformnya berbeda (keputusan 15).
9. **Top up belum diuji dengan pembayaran sungguhan** — hanya tanda tangan, pemetaan status,
   dan validasinya yang diuji unit. Alur ujung-ke-ujung (bayar di sandbox lalu saldo bertambah)
   perlu dicoba setelah kunci Midtrans diganti dengan server key yang benar.
10. **Kredensial OAuth Google belum dibuat.** Kode, endpoint, dan migrasi sudah siap, tetapi
    `GOOGLE_CLIENT_IDS` di Worker masih kosong dan build belum membawa
    `GOOGLE_CLIENT_ID`/`GOOGLE_SERVER_CLIENT_ID` (lihat `docs/google_signin.md`). Selama itu,
    tombol Google menjawab "Login Google belum aktif. Gunakan nomor telepon." — memang belum
    dinyalakan, bukan rusak. Uji di perangkat (dua jalur: akun lama & akun Google baru) juga
    belum dijalankan.
