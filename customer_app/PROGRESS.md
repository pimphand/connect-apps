# Progres — Connect Customer App (Flutter)

> Terakhir diperbarui: 12 Okt 2026
> Sumber spesifikasi: `docs/flutter_customer_app_prompt.md`
> Backend: worker `connect-admin` (`admin_api`, Astro 7 + Cloudflare Workers) —
> https://connect-admin.faisaldwiki69.workers.dev

## Status ringkas

| Fase | Isi | Status | Bukti |
| --- | --- | --- | --- |
| C0 | Pondasi UI (tema, routing go_router, widget dasar, bottom nav) | ✅ Selesai | 4 tab beranda/aktivitas/dompet/pengaturan (Promo jadi layar penuh sejak 12 Okt 2026); `flutter analyze` bersih |
| C1 | Layer jaringan: `ApiClient` (envelope, error Indonesia, refresh 401) + `TokenStore` | ✅ Selesai | `core/network/{api_client,api_exception,token_store,idempotency}.dart` |
| C2 | Model kontrak API (snake_case via `build.yaml`, konverter enum) | ✅ Selesai | `core/models/api_models.dart` + generated; `test/api_models_test.dart` |
| C3 | Auth penumpang: login, profil, logout, restore sesi | ✅ Selesai | `features/auth/**`, guard router, token di `flutter_secure_storage`; **login nyata ke worker ✅** |
| C3b | Layar **daftar akun** (validasi sejajar skema Zod server) | ✅ Selesai | `features/auth/presentation/register_screen.dart` + rute `/register` + tautan dari layar masuk; `test/register_screen_test.dart` (3 test) |
| C4 | Peta Leaflet: tile OSM, polyline rute, marker jemput/tujuan, ikon motor berotasi | ✅ Selesai | `core/maps/{ride_map,map_markers}.dart` (`flutter_map` 8.3.2) |
| C5 | Booking: pilih titik (peta/Nominatim/lokasi sekarang), estimasi tarif API, metode bayar, voucher, buat order idempoten | ✅ Selesai | `features/booking/**`; `POST /fare/estimate` → `POST /orders` (Idempotency-Key) |
| C6 | Pencarian driver + pelacakan realtime | ✅ Selesai | `features/order/**`, `features/driver_tracking/**`; kanal WebSocket, **tanpa polling** (snapshot sekali per sambungan) |
| C7 | Aktivitas: riwayat + detail + linimasa + pembatalan | ✅ Selesai | `features/activity/**`, `features/cancellation/**` |
| C8 | Promo (voucher) & pengaturan (profil, saldo, keluar) | ✅ Selesai | `features/promo/**`, `features/settings/**` |
| C8b | Bersihkan dependency peta lama | ✅ Selesai | `google_maps_flutter` **dihapus** (tidak terpakai lagi); peta 100% Leaflet/OSM |
| C9 | Pengujian + dokumentasi | ✅ Selesai | `flutter analyze` 0 isu; `flutter test` **60 lulus**; uji live **4 lulus** |
| C11 | **Chat penumpang ↔ driver** (kanal order yang sama) | ✅ Selesai | `features/chat/**`, rute `/order/:id/chat`, tombol Chat di layar pelacakan; `test/chat_test.dart` (15 test); kontrak server di `docs/chat_api.md` |
| C10 | Klien web bisa memakai API (CORS di worker) | ✅ Selesai | `docs/cors_web_clients.md`; worker versi `417d12d3`; `scripts/check-cors.ts` **19 PASS** |
| C12 | **Ikon motor di peta penumpang ikut bergerak** saat posisi driver mengalir | ✅ Selesai | `test/tracking_location_test.dart` (4 test); guard interpolasi di `core/maps/ride_map.dart`; `core/realtime/realtime_service.dart` + `order_tracking_data.dart` |
| C13 | **Peta mengikuti motor saat pengantaran** + header peta dirapikan (tanpa tumpang tindih, tanpa label realtime) | ✅ Selesai | `followVehicle`/`centerOnVehicle()` di `core/maps/ride_map.dart`; widget bersama `core/widgets/map_header.dart`; `test/map_follow_vehicle_test.dart` (3 test) + `test/map_header_test.dart` (3 test) |
| C14 | **Pembatalan ditutup begitu pengantaran dimulai** (status 5, `trip_started`) | ✅ Selesai | `customerCanCancel()` + `OrderTrackingState.canCancel` di `features/order/data/order_tracking_data.dart`, dipakai layar pelacakan/pencarian/detail; `test/tracking_location_test.dart` (+1 test). Validasi server sudah ada: `CANCELLABLE_STATUSES` + `409 ORDER_INVALID_STATUS` |
| C15 | **Badge pesan chat belum dibaca** di tombol Chat layar pelacakan | ✅ Selesai | `unreadChatProvider` di `features/chat/data/chat_data.dart` (aturan §4.5 `docs/chat_api.md`); `badgeCount` di `core/widgets/app_button.dart`; `test/chat_test.dart` +4 test (**28 test**) |
| C16 | **Pemulihan order aktif otomatis saat aplikasi dibuka** (§37.17: "Active order harus dapat dipulihkan setelah aplikasi restart") | ✅ Selesai | `_recoverActiveOrderOnStart()` di `lib/app/router/app_router.dart` + `firstOngoingOrder()` di `features/order/data/order_tracking_data.dart`; `test/active_order_restore_test.dart` (5 test) |

## Alur yang sudah tersambung ke API

| Aksi aplikasi | Endpoint |
| --- | --- |
| Masuk / daftar / sesi | `POST /api/v1/auth/login`, `POST /api/v1/auth/register`, `POST /api/v1/auth/refresh`, `POST /api/v1/auth/logout`, `GET /api/v1/me` |
| Saldo ConnectPay + layanan | `GET /api/v1/me` |
| Isi saldo ConnectPay | `GET /api/v1/wallet`, `POST /api/v1/wallet/topup`, `GET /api/v1/wallet/topup/{id}` |
| Estimasi tarif | `POST /api/v1/fare/estimate` |
| Metode bayar & voucher | `GET /api/v1/payment-methods`, `GET /api/v1/vouchers/available?fare=` (`fare` **opsional**; tanpa `fare` = daftar voucher layar Promo) |
| Buat order | `POST /api/v1/orders` (`Idempotency-Key` wajib) |
| Riwayat & detail | `GET /api/v1/orders?limit=&cursor=&status=`, `GET /api/v1/orders/{id}` |
| Pelacakan | `GET /api/v1/orders/{id}/track?include_route=` (**snapshot**: sekali saat layar dibuka + sekali setiap kanal tersambung), `GET /api/v1/orders/{id}/route` |
| Kanal realtime | `POST /api/v1/orders/{id}/channel-ticket` → `GET wss…/orders/{id}/channel?ticket=` |
| Chat dengan driver | `GET /api/v1/orders/{id}/messages?limit=&cursor=&after=` (snapshot + penambal celah), `POST /api/v1/orders/{id}/messages` |
| Pembatalan | `POST /api/v1/orders/{id}/cancel` (`Idempotency-Key` wajib) |

## Keputusan teknis penting

1. **Peta memakai Leaflet untuk Flutter (`flutter_map`) + tile OpenStreetMap.**
   Alasan: tidak butuh API key (app bisa jalan di semua target), dan sumber data
   sama dengan backend (OSM) sehingga garis di peta penumpang dan driver identik.
   Geocoding memakai Nominatim; pratinjau rute di layar booking memakai OSRM
   (`routing.openstreetmap.de/routed-car`, `overview=full&geometries=geojson`) —
   URL dan profil **sama** dengan `admin_api/src/lib/routing.ts` (profil ditentukan
   host, bukan path).
2. **Ikon motor gaya ojol.** `MotorcycleMarker`: lingkaran putih bergaris hijau
   dengan glyph motor yang **berputar** mengikuti `progress.bearing_degrees`
   (server yang menghitung arah), plus denyut halus. Posisi memakai
   `progress.snapped` (sudah menempel di jalan), bukan posisi GPS mentah.
3. **Gerakan tidak melompat.** `RideMap` menginterpolasi posisi & sudut dari
   pembaruan sebelumnya ke yang baru (default 1,2 detik), jadi motor terlihat
   mengalir walaupun data datang tiap beberapa detik.
4. **Realtime = WebSocket kanal order, tanpa polling di mana pun.** Klien mengambil
   **snapshot** dulu — sekali saat layar dibuka dan sekali **setiap kali kanal tersambung**
   (termasuk setelah putus) — baru menerapkan event. `next_poll_seconds` sudah dihapus dari
   kontrak; timer pembaca tidak ada lagi, dan socket yang putus hanya menandai layar
   "menyambung ulang". Geometri rute hanya diminta sekali (`include_route=true`) lalu
   dipertahankan saat snapshot lanjutan memakai `include_route=false`.
5. **Idempotensi di sisi klien.** Satu `Idempotency-Key` dibuat per tekanan tombol.
   Kalau gagal karena jaringan (tanpa respons), key yang sama dipakai ulang saat
   pengguna mencoba lagi; kalau server sudah menjawab (bisnis error), key dihanguskan
   supaya percobaan berikutnya benar-benar baru.
6. **Token** disimpan di `flutter_secure_storage`; `ApiClient` menukar refresh token
   sekali untuk semua request 401 yang berbarengan (single-flight), lalu mengulang
   request yang gagal.
7. **Mode mock tetap ada** (`--dart-define=USE_MOCK_REPOSITORY=true`) untuk
   mengembangkan UI tanpa backend: `MockBookingRepository`, `MockAuthRepository`,
   `MockRealtimeService` mengikuti kontrak API yang sama.
8. **Lokasi saat ini jadi default aplikasi, dibaca sekali.** Beranda (header) dan
   layar booking **sama-sama memakai `currentLocationProvider`**
   (`core/location/location_service.dart`) — bukan dua pembacaan GPS terpisah, jadi
   GPS dibaca sekali lalu hasilnya dipakai ulang (beranda tetap ter-mount di bawah
   rute booking yang di-push, sehingga nilai provider bertahan). Provider tidak
   pernah melempar error: izin ditolak → `CurrentLocation.errorMessage` (layar booking
   menampilkan snackbar + aksi *Pengaturan*), GPS/plugin mati → objek kosong.
   Layar booking mengisi titik jemput dari sana (urutan aman: lokasi yang tiba
   **setelah** pengguna memilih titik jemput manual tidak menimpanya) lalu memindahkan
   target aktif ke tujuan — perilaku seperti Gojek/Grab. `LocationResult` kini punya
   field opsional `label`: nama tempat singkat dari blok `address` Nominatim
   ("Cikawao, Bandung") khusus untuk header; kolom jemput/tujuan tetap memakai alamat
   lengkap. Kalau izin ditolak atau GPS
   mati, pengguna diberi pesan singkat (dengan tautan ke pengaturan) dan tetap
   bisa memilih titik secara manual. Konsekuensinya tarif bisa selesai dihitung
   sebelum daftar metode bayar tiba → `loadOptions` tidak lagi menurunkan status
   yang sudah lebih maju daripada `loadingOptions` (kalau tidak, tombol
   "Pesan sekarang" ikut terkunci).
10. **Izin lokasi dideklarasikan di kode native, dan peta tidak pernah dipaku ke
    kota tertentu.** Izin diminta lewat satu jalur saja (`geolocator` check+request;
    `permission_handler` tinggal untuk `openAppSettings`), tetapi deklarasi platform
    tetap wajib — tanpa itu Android/iOS menolak permintaan **tanpa pernah menampilkan
    dialog**: `ACCESS_FINE_LOCATION`/`ACCESS_COARSE_LOCATION` di `AndroidManifest.xml`,
    `NSLocationWhenInUseUsageDescription` di `ios/Runner/Info.plist`, dan untuk macOS
    `NSLocationUsageDescription` + entitlement `personal-information.location`
    (aplikasi macOS berjalan di sandbox). Dijaga test
    `test/location_permission_config_test.dart`. Sisi petanya: `RideMap` tidak lagi
    punya koordinat bawaan; pusat peta diambil dari titik/rute, lalu posisi perangkat,
    dan kalau posisi memang belum diketahui peta menampilkan `kUnknownLocationCenter`
    (pusat Indonesia) pada zoom negara — bukan jalan di kota yang salah. Posisi
    perangkat digambar sebagai penanda "Anda di sini" (`CurrentLocationMarker`)
    selama titik jemput belum ditetapkan. Pesan kegagalan GPS dibedakan: ditolak
    sekali, ditolak permanen (harus lewat Pengaturan), atau GPS perangkat mati.
11. **Chat memakai kanal order yang sama, dan socket-nya kini dipakai bersama.**
    Percakapan hidup di kanal order (`chat.message`/`chat.read`), bukan kanal baru, jadi
    membuka layar chat tidak boleh menambah koneksi kedua ke Durable Object yang sama —
    kalau tidak, satu order punya dua socket dan `driver.location` disiarkan dua kali.
    Karena itu kepemilikan socket pindah dari controller layar ke
    `orderRealtimeProvider(orderId)` (`features/order/data/order_tracking_data.dart`):
    dibuat sekali per order, disambungkan sekali, dan ditutup saat konsumen terakhirnya
    (pelacakan atau chat) dibuang. Layar chat dibuka sebagai halaman **di atas** pelacakan
    (`context.push`), sehingga peta dan status order tetap hidup di belakang.
12. **Membaca berarti menandai terbaca — jadi snapshot chat tidak boleh berkala.**
    `GET /orders/{id}/messages` menandai pesan driver sebagai sudah dibaca di server, dan
    `ChatController` hanya memanggilnya saat layar chat dibuka atau saat tombol "Coba
    lagi" ditekan. Penambalan setelah kanal tersambung ulang memakai `?after=<id terakhir>`
    (hanya selisihnya) — bukan mengambil ulang seluruh riwayat. Kalau `has_more` true,
    permintaan diulang maksimal 5 putaran supaya jawaban yang tidak menyusut tidak
    membuat klien berputar tanpa henti.
13. **Pesan digabung berdasarkan `id`, bukan ditambahkan.** Pengirim menerima pesannya
    sendiri dua kali — sebagai respons `POST` dan sebagai event `chat.message` dari kanal —
    jadi `mergeChatMessage()` mengganti baris dengan id yang sama dan mengurutkan ulang
    (lama → baru, pemecah seri `id` karena `List.sort` Dart tidak stabil).
14. **Kotak pesan mengikuti aturan server, bukan menebak sendiri.** Belum ada driver →
    kotak pesan diganti keterangan "Chat tersedia setelah driver mengambil pesananmu";
    perjalanan selesai/dibatalkan → percakapan baca-saja dengan riwayatnya tetap terbaca
    (kasus barang tertinggal). Alasan penutupan disimpan di `ChatState.closedReason` —
    satu tempat, bukan disimpulkan ulang di widget.
15. **Sheet pembatalan aman dari papan ketik.** `showModalBottomSheet` mengunci
   isinya di dasar layar dan **tidak** mengangkat apa pun saat papan ketik muncul.
   Karena itu sheet menambah padding setinggi `MediaQuery.viewInsets.bottom`,
   membatasi tingginya, dan menaruh **kolom alasan + tombol konfirmasi di luar
   area gulir** (hanya daftar alasan yang digulir). Hasilnya teks yang diketik dan
   tombol konfirmasi selalu terlihat di atas papan ketik, tanpa perlu menggulir.
16. **Gambar chat dikompres di perangkat, bukan di server.** `flutter_image_compress`
    menulis **WebP kualitas 70%**, sisi terpanjang 1600 px, lalu hasilnya diunggah sebagai
    `multipart/form-data` (`image_picker` → `core/media/chat_image.dart`). Perangkat yang
    encoder WebP-nya bermasalah mengirim JPEG dengan kualitas sama — server menerima
    keduanya. Angkanya dipilih setelah diukur: menambah plugin ini ke APK release hanya
    menambah **±14 KB** (lihat Temuan 19), sementara memindahkan kompresi ke Worker tidak
    mungkin di plan Free (batas CPU 10 ms/request) dan berisiko kena batas memori 128 MB
    untuk foto 12 MP.
17. **URL gambar diselesaikan di satu tempat, bukan di widget.** Server mengembalikan URL
    absolut (bucket publik) di produksi dan jalur relatif `/api/v1/...` saat dev — yang
    terakhir butuh bearer token, karena itulah satu-satunya cara gambar tersedia waktu
    objeknya baru ada di R2 lokal. `resolveChatImage()` di `features/chat/data/chat_data.dart`
    yang tahu bedanya; widget cukup bertanya. Mode mock memakai `data:` URI (tidak ada server
    tempat menyimpan berkas), jadi layar chat tetap utuh saat dijalankan offline.
18. **Pratinjau lokal selama unggahan, bukan layar diam.** `ChatState.pendingImage`
    menampilkan gambar yang barusan dipilih dengan penanda progres; begitu server menjawab
    ia dilepas dan digantikan pesan aslinya (termasuk salinan yang datang lewat kanal).
    Kalau gagal, pratinjaunya ikut hilang supaya tidak terlihat seperti terkirim.
19. **Ikon driver di peta memakai ikon sendiri, tanpa lingkaran.** `MotorcycleMarker` (dipakai
    peta beranda dan pelacakan driver) dulu menggambar `Icons.two_wheeler` di dalam lingkaran
    berwarna brand + cincin putih; sekarang menggambar `assets/images/driver_marker.png` — salinan
    `assets/icon-driver.png` di akar repo (192 px, RGBA, latar transparan). Lingkaran, cincin, dan
    latarnya dihapus atas permintaan pengguna: yang tampil hanya ikonnya sendiri, diputar
    mengikuti `bearing_degrees` dari server sebagai penanda arah. Medan `badgeColor` lalu dinamai
    ulang `pulseColor`, karena satu-satunya lingkaran yang tersisa adalah denyut "posisi hidup"
    yang hanya muncul saat `showPulse`. Aplikasi ini sebelumnya tidak punya aset gambar sama
    sekali, jadi bagian `assets:` di `pubspec.yaml` baru muncul di sini — dengan satu berkas yang
    ukurannya sudah pas untuk ditampilkan ±46 px, bukan gambar besar yang ikut terkirim ke tiap
    perangkat. Dijaga `app_icon_config_test.dart`.

20. **Pengaturan punya tujuan: Profil, Alamat tersimpan, Bantuan, dan Tentang aplikasi.** Empat
    baris yang tadinya `onTap: () {}` kini membuka halaman sungguhan. **Profil** menyunting nama
    & telepon lewat `PATCH /api/v1/me` (email tetap — ia identitas masuk), divalidasi di klien
    dengan pola yang sama seperti server supaya kesalahan isian tidak menunggu perjalanan
    jaringan. **Alamat tersimpan** hidup di perangkat (`SharedPreferences`, kunci
    `saved_addresses_v1`): titiknya dipilih lewat pemilih lokasi yang sama dengan alur
    pemesanan, jadi yang tersimpan memang bisa dipesan. Data dummy "Kantor"/"Rumah" yang dulu
    dipatok di `home_data.dart` **dihapus** — daftar mulai kosong dan beranda menampilkan ajakan
    menambah alamat. Pemetaan jenis → ikon ada di satu tempat (`saved_address_ui.dart`). Baris
    **Metode pembayaran**, **Notifikasi**, dan **Keamanan** belum punya halaman; diberi pesan
    "belum tersedia", bukan diam saat ditekan. **Tentang aplikasi** menggambar logo brand dari
    `assets/images/logo.png` yang kini benar-benar ikut dibundel — sebelumnya jalur asetnya
    dirujuk tanpa berkasnya, sehingga layarnya gagal dengan "Unable to load asset". Dijaga
    `saved_addresses_test.dart`, `profile_screen_test.dart`, dan `about_screen_test.dart`.

21. **Isi saldo ConnectPay tiga langkah, tanpa polling.** Tombol **Isi saldo** di kartu saldo
    beranda (dulu `_noop`) kini membuka `/topup`. Alurnya sama dengan driver: pilih nominal →
    buka halaman pembayaran Midtrans **di peramban** (instrumen pembayaran tidak pernah lewat
    aplikasi; `url_launcher`) → periksa status **sekali** saat aplikasi kembali ke depan atau
    saat tombol "Saya sudah bayar" ditekan. Saldo **tidak** bertambah di layar ini — yang
    bertambah adalah tagihan; saldo baru masuk ketika server menerima notifikasi gateway.
    Aturan nominal dibaca dari server (`GET /api/v1/wallet`), bukan disalin di klien. Idempotensi
    dan waktunya diatur server; klien hanya memeriksa sekali per tindakan. Modelnya ditulis
    tangan (`core/models/customer_wallet_models.dart`, toleran seperti `DriverWallet`), bukan
    `freezed`, karena aturan top up datang bersarang di field `topup`. Saat berhasil, layar
    menyegarkan dompet dan `homeProfileProvider` supaya angka di beranda ikut berubah. Dijaga
    `wallet_test.dart` (11 test: parsing, status tak dikenal, submit/check/reset, riwayat, dan
    tiga uji widget layar).

22. **Riwayat isi saldo + kabar saldo lewat push (auto-update saat admin menyetujui).** Layar
    **Isi saldo** punya tombol riwayat di app bar menuju `/topup/history`: daftar niat top up
    milik pengguna (nominal, status, waktu) dari `GET /api/v1/wallet/topups`, berkursor. Agar
    baris "Menunggu pembayaran" tidak tertinggal padahal admin sudah menyetujui, aplikasi
    memakai **push FCM** seperti driver — bukan polling (§5.3). `firebase_messaging` (+
    `flutter_local_notifications` hanya untuk menamai kanal Android `connect_wallet`) menyimak
    `data.type = "wallet.topup_credited"`; begitu kabar tiba, dompet, riwayat, dan kartu saldo
    beranda dibaca sekali lagi. Perangkat penumpang didaftarkan ke `POST /api/v1/devices` saat
    sesi terbentuk dan dilupakan saat keluar. Tanpa `google-services.json`, Firebase gagal
    dengan tenang dan fitur ini sekadar tidak aktif — aplikasi tetap jalan. Dijaga
    `push_notifications_test.dart` (3 test: pemetaan tujuan ketukan, tipe tak dikenal, sinyal
    dompet). Agar build Android tetap hijau, `android/app/build.gradle.kts` menyalakan **core
    library desugaring** (`java.time` yang dipakai `flutter_local_notifications`) plus `minSdk` 24
    dan `multiDexEnabled` — sama seperti `driver_app`; tanpa itu build gagal di
    `checkDebugAarMetadata`.

23. **Satu tagihan isi saldo berjalan; yang sudah ada ditampilkan, bukan formulir baru.**
    Server menolak tagihan kedua selama masih ada niat yang menunggu pembayaran
    (`422 TOPUP_ALREADY_PENDING`, niatnya ikut di `details.intent`), dan aplikasi memakai dua
    jalur supaya aturan itu tidak terasa sebagai galat. (a) Saat layar isi saldo dibuka,
    `TopUpController.loadActive` membaca `GET /api/v1/wallet/topup/active` **sekali** — bukan
    berkala (§5.3) — dan kalau ada tagihan berjalan, `TopUpState.intent` langsung diisi sehingga
    layar menampilkan tagihan itu beserta tombol "Buka halaman pembayaran" dan "Saya sudah
    bayar". (b) Kalau penolakan tetap terjadi (mis. pemeriksaan saat dibuka terlewat karena
    offline sesaat), `submit` mengenali kode `TOPUP_ALREADY_PENDING` dan memindahkan niat di
    `details.intent` ke state dengan pesan sekali-tampil — bukan galat yang menyuruh mengulang.
    Definisi "masih menunggu" ada di server (status `pending` **dan** belum lewat `expires_at`),
    jadi tagihan yang sudah kedaluwarsa tidak lagi memblokir tagihan baru. Dijaga
    `wallet_test.dart` (kini 15 test: ditambah `loadActive` memuat tagihan berjalan, penolakan
    submit memuat tagihan yang ada, dan uji widget layar dibuka saat masih menunggu).

24. **Label metode bayar `midtrans`.** Server kini memindahkan `orders.payment_method`
    menjadi `midtrans` saat pembayaran sebuah order benar-benar masuk lewat halaman Midtrans
    (staf yang membuat tautannya; lihat `PROGRESS.md` `admin_api` P40). Tanpa perubahan,
    order seperti itu tampil sebagai "ConnectPay" karena layar memakai
    `paymentMethod == 'cash' ? 'Tunai' : 'ConnectPay'`. Diganti satu fungsi
    `paymentMethodLabel` di `core/utils/formatters.dart` (`Tunai`/`ConnectPay`/`Midtrans`, nilai
    asing apa adanya) yang dipakai layar riwayat dan detail order — daftar metode di layar pemesanan
    tetap dari server dan tetap hanya menawarkan Tunai/ConnectPay.

25. **Rincian isi saldo dibuka dari baris riwayat, tanpa perjalanan jaringan kedua.** Baris
    riwayat hanya memuat nominal, status, satu waktu, dan nomor referensi belum terlihat di
    mana pun — padahal itu yang diminta admin/CS saat menanyakan tagihan yang tidak masuk.
    `CustomerTopUpIntentDTO` sebenarnya sudah membawa `provider`, `expires_at`, `paid_at`, dan
    `created_at` pada **daftar** `GET /api/v1/wallet/topups`, jadi rinciannya tidak perlu
    endpoint baru: baris riwayat dibuat bisa disentuh (`AppCard.onTap`, ditandai tanda panah)
    dan membuka `showTopUpDetailSheet`, yang menggambar apa yang sudah di tangan — tidak ada
    pembacaan ulang yang bisa gagal saat hanya ingin melihat. Satu kalimat penjelas mengikuti
    status (`paid` = saldo masuk, `expired` = tagihan mati, `pending` = tenggat bayar), dan
    nomor referensinya bisa disalin lewat `Clipboard` supaya tidak perlu diketik ulang.

26. **Riwayat saldo punya dua tab: "Isi saldo" dan "Mutasi".** Riwayat sebelumnya hanya
    menampilkan niat isi saldo, sehingga perubahan saldo lain (pembayaran perjalanan,
    pengembalian dana, penyesuaian) tidak punya tempat sama sekali. Keduanya sengaja **tidak**
    digabung dalam satu daftar karena pertanyaannya berbeda — "isi saldo saya yang mana yang
    masuk" versus "kok saldo saya berubah" — dan dua daftar yang saling menimpa saat dimuat
    bersamaan lebih membingungkan daripada satu tab tambahan. Ledger penumpang sebelumnya hanya
    dibaca dashboard; sekarang ada `GET /api/v1/wallet/ledger` (lihat `PROGRESS.md` `admin_api`
    P42) dan `WalletLedgerController`/`walletLedgerProvider` terpisah dari `topUpHistoryProvider`.
    Tiap baris menampilkan alasan sebagai kalimat (`customerLedgerReasonLabel`), waktu, dan
    `balance_after` — angka yang ditampilkan adalah yang tercatat di server, bukan hasil hitung
    ulang klien.

27. **Mutasi saldo yang menyebut sebuah order bisa disentuh untuk membuka pesanannya.** Setelah
    tab "Mutasi", pertanyaan berikutnya hampir selalu "perjalanan yang mana?" — dan id order
    mentah tidak berarti apa-apa bagi penumpang. Baris ledger yang punya `ref_order_id`
    (pembayaran perjalanan atau pengembalian dana) kini membawa `onTap` ke
    `AppRoutes.activityDetail(orderId)` dan ditandai tanda panah; baris tanpa order (isi saldo,
    penyesuaian admin) sengaja tidak bisa disentuh. Data order yang dibuka diambil sekali oleh
    layar detailnya — tidak ada salinan baru di layar dompet.

28. **Rincian isi saldo tidak lagi menyebut penyedia, dan beranda hanya menyisakan "Isi saldo".**
    Nama gateway (`midtrans`) tidak berarti apa-apa bagi penumpang — ia tidak pernah memilih
    penyedia, jadi baris "Penyedia pembayaran" di lembar detail riwayat dihapus. Di kartu saldo
    beranda, tombol "Bayar" dan "Lainnya" juga dibuang: keduanya hanya `_noop` (tidak membawa ke
    mana-mana), dan tombol mati lebih membingungkan daripada tidak ada tombol. Yang tersisa satu
    aksi yang benar-benar berjalan, "Isi saldo", menuju `/topup`. Dikunci di
    `home_current_location_test.dart` dan `wallet_test.dart`.

29. **Kartu "Mobil" di beranda akhirnya bisa dipesan.** Sebelumnya `car` sengaja ditandai
    `available: false` dengan badge "SEGERA" karena tidak pernah ditawarkan ke driver. Setelah
    backend mencocokkan order ke jenis kendaraan, syarat itu hilang: `homeServicesProvider`
    menandai mobil tersedia, jadi kartunya bisa ditap dan membuka alur pemesanan biasa.
    Label layanan yang tadinya hanya membedakan motor/ojek (`activity_screen`, `booking_screen`)
    kini mengenal `car` juga — "Connect Mobil" di riwayat dan "MOBIL" di lencana pemesanan.
    Dikunci di `widget_test.dart` (mobil tampil, tidak ada badge "SEGERA").
30. **Perapian beranda (12 Okt 2026): header polos, aksi cepat baru, grid 7 butir,
    navbar full-bleed.** Gradien hijau dan lingkaran glow putih di atas beranda dihapus —
    `_HomeHeader` kini sapaan polos; `IgnorePointer` dan `Transform.translate(-32 px)`
    ikut hilang karena tidak ada bidang dekoratif yang menindih kartu saldo. Aksi cepat
    kartu saldo kini **Isi Saldo, Riwayat, Dompet, Profil** (Promo & Bantuan keluar —
    Promo tetap ada di grid dan tab nav). Grid layanan jadi 7 butir: Motor, Mobil, Food
    (lencana "Segera" di kanan atas ikon; tap menampilkan pesan "segera hadir" tanpa
    navigasi), Alamat, Promo, Pengaturan, Profil — Riwayat dan Dompet pindah ke aksi
    cepat. Bottom nav dibuat full-bleed: `SystemUiMode.edgeToEdge` di `main.dart` supaya
    latar putihnya menutup sampai tepi fisik bawah (area gesture bar), dengan
    `SafeArea(left: false, right: false)` di shell. Warna bar navigasi sistem juga
    diputihkan (`systemNavigationBarColor: AppColors.surface`): `SystemUiOverlayStyle.dark`
    bawaannya hitam (0xFF000000), yang pada mode 3-tombol/gesture tampil sebagai pita
    gelap di bawah bar putih. Sekaligus memperbaiki
    regresi: tab **Promo** hilang dari item nav padahal router tetap punya 5 branch —
    dua test (`home_redesign_test`, `active_order_restore_test`) gagal sebelum ini.
    Dikunci di `home_redesign_test.dart` (aksi cepat, grid 7 butir, Food "Segera") dan
    `home_current_location_test.dart` (aksi cepat hanya yang berjalan).
31. **Animasi dalam-layar dirapikan satu suara (12 Okt 2026, §5.2).** Umpan balik tekan
    0,98 dikumpulkan ke satu widget bersama `PressScale` (`core/widgets/press_scale.dart`)
    dan dipakai `AppButton` (refactor), `AppCard` yang bisa ditap, tile grid, aksi cepat,
    kartu voucher, dan kartu alamat beranda — semuanya mengecil halus saat disentuh,
    otomatis nol saat reduce-motion. Header beranda ikut masuk berjenjang `EnterIn`
    (0/30/60/90/120 ms — maks 6 elemen). Panel galat kartu saldo dan seksi promo
    (muat → galat → kosong → data) muncul/hilang lewat `AnimatedSwitcher` berkey, bukan
    tempes. Lingkaran tab aktif bottom nav muncul halus (fade + pop) tanpa berpindah
    lintasan. Promo resmi bukan tab: nav kini 4 item dan `/promo` jadi layar penuh di
    luar shell (pintasan grid & "lihat semua" voucher mendorongnya) — mengikuti edit
    pengguna yang mengeluarkan item Promo dari nav. Sekaligus memperbaiki guard
    pemulihan order aktif: kini memakai `matches.last.matchedLocation` (bukan `uri`),
    sehingga pengguna yang sedang membuka layar penuh yang di-*push* (Promo, Profil,
    alamat) tidak ditarik paksa ke pelacakan. Test baru: tekan `AppCard`/`PressScale`,
    stagger beranda, tekan tile grid; nav dikunci 4 tab.

## Hasil verifikasi terakhir

| Perintah | Hasil |
| --- | --- |
| `flutter pub add flutter_map latlong2 web_socket_channel intl` | ✅ `flutter_map 8.3.2`, `latlong2 0.10.1`, `web_socket_channel 3.0.3` |
| `flutter build apk --release` (setelah `-dontwarn com.google.android.play.core.**`) | ✅ **58,9 MB** (universal, 4 ABI) — sebelumnya build release **gagal** di R8 (Temuan 19) |
| Ukur dampak `image_picker` + `flutter_image_compress` | ✅ `+53 KB` (picker) dan `+14 KB` (kompresor) pada APK release: dex terkompresi tumbuh 13.646 B dan berkasnya sendiri +233 B karena padding blok tanda tangan ikut menyusut. `commons-io` & `androidx.heifwriter` di-strip R8; hanya `ExifInterface` dan jalur kompresi yang tersisa |
| `flutter test test/chat_test.dart` | ✅ **24 lulus** (8 baru): URL absolut dipakai apa adanya, jalur relatif + bearer token, tanpa token tanpa header, `data:` URI dibaca sebagai byte, gambar terkirim lewat repository & pratinjau dilepas, pratinjau ada **selama** unggahan lalu hilang, tanpa lawan bicara tidak dikirim, tombol lampiran menawarkan galeri/kamera, dan pesan bergambar digambar sebagai gambar |
| `dart run build_runner build` | ✅ `api_models.freezed.dart` + `api_models.g.dart` (field snake_case) |
| `flutter analyze` | ✅ **No issues found** |
| `flutter build web` | ✅ sukses (`build/web`) — seluruh app + dependency peta baru terkompilasi |
| `flutter test` | ✅ **129 lulus**, 5 dilewati (uji live, butuh opt-in) — termasuk `wallet_test.dart` (18: aturan top up bersarang, field hilang memakai nilai aman, status tak dikenal jatuh ke `pending`, halaman pembayaran hanya berarti saat menunggu, submit/check/reset controller, riwayat memuat niat yang selesai, dan lima uji widget layar isi saldo serta riwayat — termasuk "menyentuh satu riwayat membuka rinciannya", lembar detail, tab "Mutasi" yang menampilkan perubahan saldo beserta arahnya, dan mutasi yang menautkan order membuka detail pesanannya lewat `GoRouter`) dan `push_notifications_test.dart` (3: pemetaan tujuan ketukan notifikasi, tipe tak dikenal, dan sinyal dompet saat notifikasi dibuka), `map_follow_vehicle_test.dart` (3: pandangan dipusatkan ke motor saat `followVehicle`, posisi berikutnya tetap diikuti, dan tanpa mode itu kamera kembali memasang seluruh rute) dan `map_header_test.dart` (3: satu baris judul/subjudul/tombol kembali, tombol tidak menimpa judul, tidak ada label realtime), `tracking_location_test.dart` (5: event menggeser `vehicle`, posisi tetap bergerak saat `progress` server `null`, ganti leg hanya mengambil geometri 1×, sambung ulang membuat 1 snapshot per sambungan, pembatalan ditutup saat `trip_started` datang dari kanal), `chat_test.dart` (24: parser `chat.message`/`chat.read` + payload tak dikenal diabaikan, penggabungan tanpa duplikat, tanda dibaca, aturan kapan boleh menulis, satu socket dibagi dua penyimak, penyelesaian URL gambar (absolut/relatif+token/`data:`), pengiriman gambar + daur hidup pratinjau, dan 7 uji widget layar chat: riwayat + centang dibaca, kirim tanpa duplikat, `?after=` saat menyambung ulang, baca-saja setelah selesai, kotak pesan hilang sebelum ada driver, tombol lampiran, dan pesan bergambar), `booking_default_pickup_test.dart` (4: GPS→jemput, izin ditolak, tarif, pilihan manual tidak ditimpa), `cancellation_sheet_keyboard_test.dart` (3), `home_current_location_test.dart` (4: label lokasi, kartu saldo beranda hanya menawarkan "Isi saldo", izin ditolak, satu pembacaan GPS untuk beranda+booking), `map_current_location_test.dart` (3: peta berpusat di posisi perangkat, tidak ada kota bawaan, posisi tak diketahui), `location_permission_config_test.dart` (3: deklarasi izin Android/iOS/macOS), dan `promo_screen_test.dart` (4: voucher tanpa tarif, nominal diskon saat tarif diketahui, daftar kosong, pesan error server), serta `app_icon_config_test.dart` (4: ukuran ikon launcher Android tiap kerapatan, ikon iOS/macOS, simbol brand 1024 px, dan ikon driver di peta yang terdaftar sebagai aset + bisa didekode), serta `saved_addresses_test.dart` (7: codec JSON model, jenis tak dikenal jatuh ke `other`, controller menulis ulang penyimpanan saat tambah/ganti/hapus, dan layar menampilkan serta menghapus alamat) dan `profile_screen_test.dart` (2: simpan mengirim nama & telepon ke server, nomor telepon tidak valid ditolak sebelum ke server), serta `app_icon_config_test.dart` (ditambah uji: logo brand terdaftar sebagai aset dan bisa didekode) dan `about_screen_test.dart` (layar Tentang aplikasi memuat logonya — aset yang tidak terdaftar tidak menggagalkan kompilasi) |
| Uji live `GET /api/v1/vouchers/available` | ✅ tanpa `fare` → `200` + `discount: null` (voucher `min_fare` 25.000 tetap tampil); `?fare=25000` → `200` + `discount: 3750`; tanpa token → `401` |
| Uji geometry papan ketik (viewport 400×800, `tester.view.viewInsets = 300`) | ✅ kolom alasan & tombol konfirmasi berakhir di y ≤ 500 (batas papan ketik); tanpa perbaikan keduanya berada di y ≈ 800/784 |
| `CONNECT_LIVE_API=1 flutter test test/live_api_smoke_test.dart` | ✅ **4 lulus** terhadap worker produksi — login `ayu@example.com`, `GET /me`, metode bayar, voucher, estimasi tarif, buat order (`ORD-…`, status `pending`), `track` (leg `trip`, blok `channel` protokol 1), tiket kanal (`wss://…`), **chat** (`GET /messages` → daftar kosong; `POST /messages` ditolak `409 ORDER_DRIVER_NOT_ASSIGNED` karena order uji belum punya driver), **daftar akun baru + penolakan email duplikat**, lalu **membatalkan order uji** dan membaca riwayat dengan paginasi |
| `BASE_URL=… bun run scripts/check-cors.ts` (di `admin_api`) | ✅ **19 PASS** — preflight lengkap, origin asing tanpa header CORS, `POST` lintas origin diizinkan hanya untuk allowlist, `403` untuk origin asing, kanal WebSocket menolak origin asing & menerima `localhost` |
| `CONNECT_LIVE_API=1 flutter test test/live_realtime_test.dart` | ✅ **1 lulus** memakai `WebSocketRealtimeService` aplikasi sendiri terhadap worker produksi: `disconnected → connecting → connected` lalu menerima `ChannelReadyEvent` (protokol 1, heartbeat 30 dtk) |
| `BASE_URL=… bun run scripts/check-realtime-channel.ts` (di `admin_api`, worker `f7d44df9`) | ✅ seluruh 9 bagian lolos, termasuk `driver.location` dua arah dengan `progress` pada leg `pickup` & `trip` — bukti posisi driver benar-benar mengalir ke penumpang |
| `flutter test test/map_follow_vehicle_test.dart test/map_header_test.dart` | ✅ 6 lulus — kamera mengikuti motor (jarak pusat pandangan ke motor < 600 m pada zoom ikuti 16, sedangkan tanpa mode itu rute 5 km dipasang penuh di zoom < 15) dan tata letak header baru |
| `flutter analyze` + `flutter test` (12 Okt 2026 — beranda diperapikan, animasi §5.2, Promo jadi layar penuh) | ✅ analyzer **No issues found**; **173 lulus, 5 dilewati** (uji live), exit 0 dengan pipefail — termasuk 4 test baru (tekan `AppCard`/`PressScale`, stagger `EnterIn` beranda, tekan tile grid) dan nav dikunci **4 tab** |

## Temuan penting

1. **Profil rute OSM ditentukan host, bukan path.** `routing.openstreetmap.de/routed-car/...`
   selalu memakai profil mobil walau path ditulis `foot`, dan tanpa
   `overview=full&geometries=geojson` polyline-nya terpotong. Aturan ini disalin dari
   backend supaya peta app dan garis tersimpan di server tidak berbeda.
2. **`GET /orders/{id}/track` tidak memuat alamat & tarif.** Snapshot pelacakan hanya
   membawa status, driver, posisi, rute, progres. Karena itu layar pelacakan juga
   memanggil `GET /orders/{id}` — dua panggilan ini yang mengisi seluruh layar.
3. **Order baru lahir sebagai `pending`**, bukan langsung `searching_driver`. Layar
   pencarian memperlakukan keduanya sama; uji live memverifikasi perilaku nyata ini.
4. **Kontrak `ChannelRouteSummary` tidak memuat `order_id`/`status`/geometri.** Event
   `driver.location` hanya membawa identitas rute; geometri tetap milik snapshot
   `track`. Parser klien dibuat defensif agar perubahan wire tidak menjatuhkan app.
5. **`OrderDriverDTO` tidak punya rating.** UI menampilkan nama, nomor telepon, jenis
   kendaraan, dan plat — tanpa angka rating palsu.
6. **Klien web sekarang didukung.** Worker mengirim header CORS untuk allowlist
   (`CORS_ALLOWED_ORIGINS`) dan selalu mengizinkan `localhost`, jadi
   `flutter run -d chrome --dart-define=API_BASE_URL=…` langsung jalan. Kanal WebSocket
   memeriksa `Origin` terpisah karena browser tidak menerapkan CORS pada WebSocket.
   Rincian: `docs/cors_web_clients.md`.
7. **Kartu saldo di beranda diperbaiki**: kolom teks kini `Expanded` dan label aksi
   lebarnya dipatok, sehingga tidak ada lagi `RenderFlex overflow` di layar sempit
   (diuji pada lebar logis 360 px).
8. **Validasi layar daftar menyalin skema Zod server** (nama ≥3, email, pola nomor
   Indonesia, sandi ≥8) dan nomor dinormalkan dulu (spasi/tanda hubung dibuang),
   supaya pengguna tidak menunggu perjalanan jaringan hanya untuk salah ketik.
9. **Satu order aktif per penumpang.** `POST /orders` menolak dengan
   `ACTIVE_ORDER_EXISTS` (409); app menampilkan pesan "Masih ada pesanan berjalan…".
10. **`ListTile` di dalam `Container` berwarna memicu peringatan Flutter.** Saat sheet
    pemilih lokasi, sheet voucher, dan kartu pengaturan dirender, framework menegur
    "ListTile background color or ink splashes may be invisible" karena `DecoratedBox`
    menutupi Material. Ketiganya kini dibungkus `Material(type: MaterialType.transparency)`
    — ketemu justru dari uji widget layar booking (uji lain tidak menyentuh layar itu).
11. **Uji live ke worker bisa kena `429 RATE_LIMITED`** kalau dijalankan berulang dalam
    waktu singkat (auth punya pembatas laju — perilaku server yang benar). Jalankan ulang
    setelah jeda sebentar; satu kali jalan normal masih **4 lulus**.
12. **`EditableText` tidak menjamin menggulir sendiri ke area pandang.** Pada fokus
    pertama ia hanya menjadwalkan `ensureVisible` bila seleksi sudah valid, sehingga
    kolom di dalam area gulir bisa tetap tersembunyi di balik papan ketik. Karena itu
    kolom alasan **tidak** diletakkan di area gulir (lihat keputusan teknis no. 15),
    bukan mengandalkan `autofocus`. Perilaku ini dikunci lewat test dengan
    `tester.view.viewInsets`.
13. **Layar Promo memanggil endpoint voucher tanpa `fare`, padahal server mewajibkannya.**
    `availableVouchersQuerySchema` mula-mula menuntut `z.coerce.number()` untuk `fare`,
    jadi `GET /api/v1/vouchers/available` **tanpa** query (persis yang dikirim menu Promo;
    `query: {'fare': ?fare}` menghilangkan key saat `fare` null) selalu dibalas
    `400 VALIDATION_ERROR` dengan pesan "Data yang dikirim tidak lengkap atau tidak
    valid." Menambal di sisi klien dengan `fare=0` bukan solusi: filter
    `min_fare <= fare` akan menyembunyikan semua voucher berminimum transaksi.
    Perbaikan di server: `fare` opsional — tanpa `fare` filter `min_fare` dilewati dan
    `discount` dikirim `null`, sehingga klien menampilkan manfaat voucher apa adanya
    ("Rp 5.000" / "20%", lihat `formatVoucherBenefit`). `ApiVoucher.discount` jadi
    `int?`; UI **tidak boleh** memakai `value` voucher persentase sebagai nominal rupiah.
    Saat `fare` dikirim (layar booking) perilakunya tidak berubah.
14. **Izin lokasi yang tidak dideklarasikan membuat GPS gagal secara senyap.**
    Android mengembalikan `deniedForever` tanpa dialog saat izin tidak ada di
    manifest, jadi `getCurrentLocation()` selalu gagal — dan karena titik jemput
    tak pernah terisi, peta berhenti di titik tengah bawaan. Gejalanya berlapis:
    yang terlihat di UI cuma "peta ada di kota lain", padahal akar masalahnya ada
    di file native. Perbaikan: deklarasi izin (Android/iOS/macOS) **dan** menghapus
    titik tengah bawaan dari kode peta.
15. **Kegagalan reverse geocode tidak boleh membuang koordinat GPS.** `CurrentLocation`
    kini membawa koordinat mentah (`point`) di samping `place`, sehingga saat
    Nominatim tidak bisa dihubungi peta tetap berpusat di posisi asli pengguna,
    bukan jatuh ke titik bawaan. Sebelumnya `catch` di provider mengembalikan
    `CurrentLocation()` kosong.
16. **`MockRealtimeService` memakai `Timer.periodic`, jadi uji widget layar chat tidak bisa
    memakainya.** `pumpAndSettle` menunggu semua timer berhenti: ticker 2 detik di layanan
    mock tidak pernah berhenti, sehingga uji akan berakhir dengan "pumpAndSettle timed out".
    `test/chat_test.dart` karena itu memakai penyimak palsu tanpa timer
    (`_FakeRealtime` yang mencatat jumlah `subscribeToOrder` dan bisa memancarkan event
    sendiri) — sekaligus membuat aturan "satu socket per order" bisa diperiksa angkanya.
17. **Timer `flutter_map` tertinggal di test widget.** `TileLayer` menyisakan timer
    pemuatan tile, dan binding menolak test yang masih menyisakan timer
    ("A Timer is still pending…"). Pola yang dipakai di
    `test/map_current_location_test.dart`: ambil dulu yang mau diperiksa dari widget
    tree, lalu lepas peta dengan `pumpWidget(SizedBox())` sebelum test berakhir.

18. **"Ikon motor diam" ternyata dua cacat berbeda, bukan satu.** Gejalanya sama (motor tidak
    bergerak di peta pelacakan), tetapi penyebabnya berlapis dan hanya satu yang ada di
    aplikasi ini.

    - **Sisi server (sumber data).** Penumpang **hanya** tahu posisi driver dari laporan
      `POST /api/v1/driver/location` (halaman staf `/simulasi`), dan laporan berkala itu pernah
      dihapus sehingga server tidak pernah punya posisi baru untuk disiarkan sebagai
      `driver.location`. Socket-nya sehat — uji klien tidak akan menemukan ini, karena tidak ada
      yang perlu diperbaiki di klien kalau datanya memang tidak datang. Perbaikannya di
      `admin_api` (laporan tiap 5 detik; lihat `admin_api/PROGRESS.md` bagian P9).
    - **Sisi klien (snapshot).** `OrderTrackingController._onEvent` menyimpan
      `progress: progress ?? current.progress`, jadi event yang datang **tanpa** `progress`
      (rute gagal di-ensure, mis. OSRM timeout) menahan `vehicle` di titik lama walau
      `driver_location`-nya baru. Sekarang progres lama hanya dipakai bila event **tidak**
      membawa lokasi sama sekali: `progress ?? (driverLocation == null ? current.progress : null)`.
      Ini penting karena `progress: null` **bukan** "tidak ada kabar", melainkan "posisi baru,
      tapi tanpa potongan rute" — posisi mentahnya tetap harus dipakai.
    - **Interpolasi peta.** `RideMap` menggerakkan ikon lewat `AnimationController _vehicle`
      dengan pasangan `_from → _to`. Saat animasi lama dibatalkan oleh animasi baru,
      `whenComplete`-nya masih sempat menulis `_snapshot = _to; _from = null` untuk animasi
      **baru** — ikon bisa membeku atau melompat. Kini `whenComplete` berhenti lebih awal bila
      `_vehicle.value < 1` (animasi memang belum/tidak selesai karena digantikan).

    Pelajaran yang bisa dipakai lagi: keluhan "realtime tidak jalan" harus dibedakan dulu
    antara **kanal mati** dan **data tidak ada**. Alat pembedanya sudah ada dan murah —
    `test/live_realtime_test.dart` membuktikan kanal hidup dengan klien aplikasi sendiri;
    kalau uji itu hijau sedangkan ikon diam, masalahnya di sumber data, bukan di socket.

19. **Leg `trip` dibekukan server, jadi kamera peta harus mengikuti motor.** Geometri rute
    hanya dihitung ulang saat leg berganti: leg `pickup` dibekukan dari posisi driver saat
    order di-ACC, leg `trip` dari titik jemput (`warmOrderRoute`). Artinya tanda tangan
    konten yang dipakai `RideMap` untuk `autoFit` **berhenti berubah** begitu pengantaran
    dimulai — kamera diam di tempat sementara ikon motor pelan-pelan berjalan keluar layar.
    Perbaikannya bukan menambah pemanggilan `fitCamera` (itu me-zoom ulang seluruh rute
    setiap posisi masuk), melainkan mode khusus `followVehicle` di `core/maps/ride_map.dart`:
    kamera dipusatkan ke motor, zoom ditahan `followZoom` (16) supaya tetap skala jalan, dan
    `fitPadding` dipakai sebagai bingkai sehingga motor berhenti di tengah area yang tidak
    tertutup kartu bawah. Dikunci `test/map_follow_vehicle_test.dart`.

20. **Header peta tidak boleh disusun sebagai lapisan terpisah.** Dua layar peta dulu
    menaruh bar di `top: padding.top` lalu tombol kembali sebagai `Positioned` lain di
    `padding.top + AppSpacing.md` — tombolnya duduk di atas judulnya sendiri. Sekarang ada
    `core/widgets/map_header.dart` yang menyatukan tombol kembali, judul, subjudul, dan satu
    slot aksi; layar berikutnya tidak bisa mengulang kesalahan yang sama
    (`test/map_header_test.dart`). Indikator "Realtime" di header ikut dihapus: saat kanal
    sehat, penumpang tidak perlu tahu soal socket, dan kegagalan sambungan sudah tampil
    sebagai pesan kesalahan di kartu bawah.

21. **`can_cancel` dari server bisa basi di layar yang hidup lama.** Flag itu ikut snapshot
    `GET /orders/{id}`, dan snapshot **tidak** diambil ulang saat status berubah lewat kanal —
    layar pelacakan hanya menyalin status baru ke objek order yang sudah dipegang. Akibatnya
    order yang disetujui `can_cancel: true` saat masih dijemput tetap `true` selama pengantaran,
    jadi tombol "Batalkan pesanan" masih tampil padahal server pasti menolaknya
    (`409 ORDER_INVALID_STATUS`, karena `trip_started` bukan bagian `CANCELLABLE_STATUSES`).
    Aturan statusnya sekarang ada juga di klien (`customerCanCancel`) dan digabung dengan flag
    server di `OrderTrackingState.canCancel`; layar detail/pencarian memakai aturan yang sama.
    Pelajaran: flag yang dikirim server untuk **satu** keadaan tidak boleh dipakai sebagai
    kebenaran abadi di klien yang menyalin status dari kanal.
22. **APK release proyek ini memang belum bisa dibangun sebelum fitur ini.** `flutter build
    apk --release` gagal di `:app:minifyReleaseWithR8` dengan "Compilation failed to
    complete", dan pesan aslinya baru terlihat dengan `grep -B 40` pada output Gradle:
    R8 menolak kelas-kelas `com.google.android.play.core.*` yang direferensikan *Flutter
    embedding* (deferred components) tetapi tidak ada di classpath aplikasi. Di AGP 8+, kelas
    yang hilang adalah **error**, bukan peringatan seperti dulu — jadi proyek yang tidak
    pernah menambahkan `-dontwarn`-nya akan gagal begitu plugin Flutter-nya naik versi.
    Perbaikannya satu baris: `-dontwarn com.google.android.play.core.**` di
    `android/app/proguard-rules.pro` (isinya persis `missing_rules.txt` yang dihasilkan AGP).
    Efek sampingnya menguntungkan: karena R8 memang aktif, `commons-io` dan
    `androidx.heifwriter` yang dibawa `flutter_image_compress` ikut dibuang — itulah sebabnya
    pluginnya hanya menambah ±14 KB, bukan ratusan KB seperti dugaan awal.

23. **"Pesan belum dibaca" tidak punya penghitung di server — hanya bisa disimpulkan dari kanal.**
    `GET /orders/{id}/messages` memang menandai terbaca, tetapi tidak ada endpoint/DTO yang
    mengembalikan jumlah belum dibaca (`unread_count`), jadi badge tidak bisa di-*seed* saat
    layar dibuka; ia hanya tumbuh dari event yang lewat selama aplikasi menyimak. Yang dipakai
    adalah aturan §4.5 `docs/chat_api.md`: `chat.message` yang datang saat layar chat belum
    dibuka cukup ditandai belum dibaca. `unreadChatProvider` menyimak kanal order yang **sama**
    dengan pelacakan (`orderRealtimeProvider`, jadi tidak menambah socket kedua): pesan dari
    `driver` menambah hitungan, `id` yang sama tidak dihitung dua kali, dan pesan sendiri
    (`senderRole == customer`) tidak pernah masuk. Meresetnya bukan aksi terpisah — siklus hidup
    `chatProvider` (autoDispose, dibuat saat layar chat dibuka) yang memanggil `open()`/`close()`,
    sehingga membuka layar chat menghapus badge dan pesan yang masuk selama layar itu terbuka
    tidak menambahnya. Dua jebakan yang ketemu saat menulisnya: (a) `open()` menyentuh state
    provider lain, dan Riverpod melarang itu **sementara provider pemanggilnya masih dibangun**
    ("Providers are not allowed to modify other providers during their initialization") — jadi
    reset dijadwalkan lewat `scheduleMicrotask` dengan penjaga `chatClosed`; (b) provider badge
    ikut `autoDispose`, jadi ia harus tetap punya penyimak supaya hitungannya tidak hilang —
    diuji dengan `container.listen`. Badge-nya sendiri sengaja **tidak** mengubah tata letak
    tombol: `AppButton` menerima `badgeCount` opsional (`0` = tanpa badge) dan menaruh angkanya
    di `Stack` ber-`Clip.none` supaya tidak memotong sudut.

## Celah / langkah berikutnya

1. ~~CORS di worker~~ ✅ selesai — detail & konfigurasi di `docs/cors_web_clients.md`.
   Untuk web yang sudah di-deploy, daftarkan originnya di `CORS_ALLOWED_ORIGINS`
   (localhost sudah otomatis diizinkan).
2. ~~Chat~~ ✅ selesai — layar `/order/:id/chat` memakai `GET`/`POST /api/v1/orders/{id}/messages`
   dan event `chat.message`/`chat.read` di kanal order (kontrak: `docs/chat_api.md`).
   **Hubungi (telepon) masih placeholder** — nomor driver belum dibuka lewat endpoint
   terpisah, dan memanggil butuh `url_launcher` yang belum dipasang.
3. **Lokasi tersimpan** (Kantor/Rumah) masih hard-coded di perangkat
   (`home_data.dart`); belum ada endpoint favorit/`saved places` di backend.
   Catatan: header beranda **sudah** memakai lokasi sungguhan dari GPS — yang
   masih statis hanya daftar shortcut itu.
4. **Uji live tersambung ke `connect-admin` (data dev)**. Efek samping yang sudah
   diperhitungkan: satu order uji yang langsung dibatalkan, dan satu akun uji
   (`uji.<timestamp>@example.com`) per kali menjalankan uji pendaftaran — belum ada
   endpoint hapus akun, dan `db:seed` akan mereset keduanya. Kalau mau titik uji
   terpisah, sediakan URL worker staging lewat `--dart-define=API_BASE_URL=…`.
5. ~~Belum ada test widget untuk peta~~ ✅ ada di `test/map_current_location_test.dart`
   (pusat peta & penanda posisi). Tile OSM tetap dimuat dari jaringan, jadi test
   memakai pola lepas-peta sebelum berakhir; kalau nanti perlu memeriksa isi tile,
   suntikkan `tileProvider` palsu.
6. **Layar daftar akun** sudah ada (`/register`). Belum ada verifikasi email/OTP —
   server belum menyediakannya; akun langsung aktif setelah daftar.
7. **Pemulihan order aktif setelah app ditutup** (aturan §37.17 dokumen spesifikasi)
   belum otomatis: riwayat menampilkan order berjalan, tetapi app belum melompat
   sendiri ke layar pelacakan saat dibuka kembali.
8. **Redesain tampilan (modern + halus + ikon seragam)** — spesifikasi di
   `docs/customer_app_redesign.md`; **fase R1 + gerak kendaraan (§5.3) sudah
   diimplementasi**: token animasi (`AppDuration`/`AppCurve`/`AppIconSize`) +
   `AppMotion` (reduce-motion), transisi rute kustom fade+geser 250 ms
   (`app_router.dart`), `AppIcons` (dipakai bottom nav), dan port pergerakan ikon
   motor/mobil adaptif dari `driver_app` ke `core/maps/ride_map.dart` (durasi ikut
   jarak laporan, restart dari posisi tampil, kamera follow per-frame, reset ikon
   saat order selesai, snap saat reduce-motion). Uji baru:
   `test/ride_map_smooth_follow_test.dart`, `test/ride_map_vehicle_reset_test.dart`,
   dan `test/route_transition_test.dart` (push memakai geser horizontal 250 ms — bukan
   transisi bawaan vertikal 300 ms — dan tab berganti tanpa geser halaman);
   `map_follow_vehicle_test` disesuaikan (kamera kini tiba bertahap, bukan lompat).
   Lanjutan (9 Okt): **R2 komponen** — `AppButton` tekan halus 0,98, `OrderStatusBadge`
   crossfade, `AppSkeleton` shimmer (uji: `test/app_components_test.dart`); **R4 sapu
   ikon** — 110 pemakaian `Icons.*` di `lib/features/**` kini lewat `AppIcons` (0 sisa);
   **skeleton daftar** — `AppListSkeleton` menggantikan spinner di loading Aktivitas,
   Promo, dan Riwayat isi saldo (4 titik); **teks attribution peta dihapus** (customer &
   driver). **Pin tengah gaya Gojek** menggantikan marker geser di layar booking:
   `CenterPinMarker` (hanya ikonnya — tanpa lingkaran/latar — dipaku di tengah layar, `core/maps/map_markers.dart`)
   + properti `centerPinIcon`/`centerPinColor`/`onPositionChanged` di `RideMap` — pin sudah
   terlihat saat peta dibuka, peta bergerak di bawahnya saat digeser, dan setelah peta
   berhenti ±2 detik pusat kameralah yang menjadi titik (reverse geocode sekali di akhir);
   kamera selalu dipusatkan ke titik yang sedang diedit (`autoFit` dimatikan di booking).
   **Ikon pin mengikuti target**: tujuan = pin merah (`AppIcons.locationPin` +
   `AppColors.error`), titik jemput = orang biru. Verifikasi: `flutter analyze`
   0 isu; `flutter test` **145 lulus** (uji baru `test/booking_map_idle_test.dart`;
   `draggable_marker_test` diganti — driver ikut diperiksa: analyze 0, 190 lulus).
   Sisa: R3 per layar lainnya (stagger masuk, skeleton di layar sisanya); indikator pill nav
   tidak dikerjakan (struktur bottom nav mengikuti gambar referensi).

   Lanjutan (9 Okt, R3 home): **beranda & bottom nav redesain sesuai gambar
   `docs/redesain/customer_app/app_customer_home.png`** (spesifikasi §6.1 dokumen redesain).
   **Header gradien** `primary → primaryLight → putih` + glow sunrise + sapaan tengah
   "Selamat pagi, {Nama}!" (nama tebal) tanpa baris lokasi — GPS tetap dibaca sekali di
   beranda (prewarm) supaya booking memakai pembacaan yang sama. **Kartu saldo menimpa
   header** (−32 px): baris Saldo + angka terformat (tap → tab Dompet) + 4 aksi cepat
   Isi Saldo/Riwayat/Promo/Bantuan dengan titik aksen. **Grid layanan 4 kolom lingkaran**
   8 pintasan (Motor, Mobil, Riwayat, Alamat, Promo, Dompet, Pengaturan, Profil) — lingkaran
   mengikuti tinggi sel supaya tidak overflow di layar sempit. **Seksi "Promo Untukmu"
   horizontal** dengan peek + skeleton transient, `ErrorState`, dan `EmptyState` saat kosong.
   Stagger masuk (maks 6 elemen, jeda 30 ms, `AppDuration.fast`, mati saat reduce-motion).
   **Bottom nav 5 tab** (Beranda · Aktivitas · **Dompet** · Promo · Pengaturan) — tab aktif
   lingkaran brand berisi ikon putih, gaya pindah ke `bottomNavigationBarTheme`;
   tab Dompet = layar `WalletScreen` baru (saldo + pintasan top-up/riwayat — tanpa logika
   bisnis baru). Uji: `home_redesign_test.dart` (6 uji: sapaan, kartu+aksi, grid 8 tujuan,
   nav 5 tab lingkaran, tap saldo → Dompet, promo kosong); `widget_test` +
   `home_current_location_test` disesuaikan. Verifikasi: `flutter analyze`
   0 isu (audit `Icons.` di `lib/features` = 0); `flutter test` **151 lulus** (driver ikut
   diperiksa: analyze 0, 190 lulus).

   Lanjutan (9 Okt, R3 seluruh layar §6): **sisa baris rencana per layar selesai** —
   `booking`: stepper alamat seragam `place_outlined` (jemput & tujuan satu varian ikon),
   baris alamat terpilih + opsi pembayaran ditandai `AnimatedContainer` (garis & latar),
   tarif/total/rincian lewat `CrossfadeText` baru (`core/widgets/crossfade_text.dart`);
   `tracking`: chip progres `AnimatedContainer` + label `CrossfadeText`, baris ETA (sisa
   jarak & waktu) `CrossfadeText`; `activity`: kartu masuk berjenjang lewat `EnterIn` (widget
   stagger dipindah dari home ke `core/widgets/enter_in.dart`, maks 6, jeda 30 ms), ikon
   status badge `check_circle`/`error_outline` untuk status terminal; `wallet` + `topup`:
   saldo `CrossfadeText` (beranda & tab Dompet), ikon baris diseragamkan (`wallet` untuk isi
   saldo, `receipt_long_outlined` untuk riwayat — sama dengan pintasan beranda, `history`
   dihapus dari baris riwayat); `profile`/`settings` diaudit — sudah outline + `chevron_right`
   dan tanpa toggle kustom, tidak ada perubahan; `auth`: pesan galat login & daftar muncul
   lewat `AnimatedSwitcher` (fade, bukan tempes); `chat`: gelembung terakhir masuk berjenjang
   `EnterIn` (maks 6, dari terbaru ke atas) + indikator kirim fade (spinner hanya hidup saat
   mengirim); `rating`: pop bintang (skala 1,15→1 keyed `filled`, `AppDuration.fast`);
   `promo`: kartu voucher `EnterIn` maks 6; `cancellation`: alasan terpilih
   `AnimatedContainer` + pesan galat fade. Uji baru: `booking_redesign_test` (4),
   `tracking_redesign_test` (2), `activity_redesign_test` (3), `wallet_redesign_test` (2),
   plus kunci `AnimatedSwitcher` di `register_screen_test` dan asersi crossfade di
   `home_redesign_test`. Verifikasi akhir: `flutter analyze` **0 isu** (customer & driver),
   `flutter test` customer **162 lulus** (5 skip bawaan `CONNECT_LIVE_API`), driver
   **190 lulus**; audit `Icons.*` langsung di `lib/features` = **0**. Sisa checklist §8:
   uji performa `--profile` + DevTools (butuh perangkat), 42 ukuran ikon lepas warisan
   (di luar cakupan R3), verifikasi visual menyeluruh terhadap gambar referensi.

9. **Detail harga order disembunyikan — tampilan total saja** (permintaan 9 Okt 2026,
   cakupan detail order + booking). Di **layar detail order** (`order_detail_screen`),
   bagian Pembayaran kini hanya berisi baris total (metode bayar + nominal) — baris
   Tarif/Diskon/Voucher dihapus. Di **booking** (`booking_screen`), rincian tarif
   (Tarif dasar/Jarak/Biaya platform/Diskon) disembunyikan; tersisa kartu ringkas
   berisi jarak + `Total` (tetap `CrossfadeText`), dan pemilihan voucher tetap
   berfungsi (menghitung ulang total). Yang ikut dirapikan: `_FareRow` di booking
   dihapus karena tidak terpakai, `_FareRow` di detail order kehilangan parameter
   `trailing` (hanya dipakai baris voucher yang dihapus). Uji baru
   `test/order_detail_price_test.dart` (total tetap, rincian tidak) + asersi
   tersembunyi di `booking_redesign_test`. Verifikasi: `flutter analyze` 0 isu;
   `flutter test` **163 lulus** (pipefail `EXIT=0`; 5 skip bawaan live-API).

10. **Order berjalan dipulihkan otomatis saat aplikasi dibuka** (12 Okt 2026,
   aturan §37.17 dokumen spesifikasi). Server hanya mengizinkan satu order aktif
   per penumpang (`ACTIVE_ORDER_EXISTS`), jadi penumpang yang menutup aplikasi
   di tengah perjalanan tetap terkunci pada order itu — tanpa pemulihan, app
   membukanya kembali ke beranda seolah tidak sedang memesan, dan ia harus
   mencari jalan sendiri lewat riwayat. Kini `appRouterProvider` memanggil
   `getOrderHistory` **sekali** setelah frame pertama (juga saat sesi baru terbentuk
   lewat login/daftar) dan membuka order berjalan lewat `activeOrderRoute()` —
   jalur yang sama dengan tombol banner lembar pesan: belum ada driver → layar
   pencarian, sudah ada → peta pelacakan. Tiga penjaga supaya tidak merepotkan:
   hanya berjalan bila pengguna masih di beranda/splash ketika jawaban tiba
   (sudah membuka layar lain → tidak ditarik paksa), kegagalan jaringan diabaikan
   dengan tenang (beranda tetap layak dipakai; banner riwayat tetap jalan
   cadangan), dan helper `firstOngoingOrder()` dipakai bersama `activeOrderProvider`
   supaya satu sumber kebenaran untuk "order mana yang masih berjalan".
   Uji baru `test/active_order_restore_test.dart` (5 test: langsung ke pelacakan,
   ke layar pencarian, tetap di beranda tanpa order, tidak menarik pengguna yang
   sudah memilih layar lain, gagal jaringan tanpa crash) — mock riwayat & snapshot
   track di-override supaya statusnya konsisten dengan test. Dua test beranda
   lama menambah pump penutup karena timer riwayat pemulihan kini ikut hidup.
   Verifikasi: `flutter analyze` **0 isu**; `flutter test` **168 lulus**
   (pipefail `EXIT=0`; 5 skip bawaan live-API).
