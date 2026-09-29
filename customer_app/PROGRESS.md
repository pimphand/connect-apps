# Progres — Connect Customer App (Flutter)

> Terakhir diperbarui: 29 Sep 2026
> Sumber spesifikasi: `docs/flutter_customer_app_prompt.md`
> Backend: worker `connect-admin` (`admin_api`, Astro 7 + Cloudflare Workers) —
> https://connect-admin.faisaldwiki69.workers.dev

## Status ringkas

| Fase | Isi | Status | Bukti |
| --- | --- | --- | --- |
| C0 | Pondasi UI (tema, routing go_router, widget dasar, bottom nav) | ✅ Selesai | 4 tab beranda/promo/aktivitas/pengaturan; `flutter analyze` bersih |
| C1 | Layer jaringan: `ApiClient` (envelope, error Indonesia, refresh 401) + `TokenStore` | ✅ Selesai | `core/network/{api_client,api_exception,token_store,idempotency}.dart` |
| C2 | Model kontrak API (snake_case via `build.yaml`, konverter enum) | ✅ Selesai | `core/models/api_models.dart` + generated; `test/api_models_test.dart` |
| C3 | Auth penumpang: login, profil, logout, restore sesi | ✅ Selesai | `features/auth/**`, guard router, token di `flutter_secure_storage`; **login nyata ke worker ✅** |
| C3b | Layar **daftar akun** (validasi sejajar skema Zod server) | ✅ Selesai | `features/auth/presentation/register_screen.dart` + rute `/register` + tautan dari layar masuk; `test/register_screen_test.dart` (3 test) |
| C4 | Peta Leaflet: tile OSM, polyline rute, marker jemput/tujuan, ikon motor berotasi | ✅ Selesai | `core/maps/{ride_map,map_markers}.dart` (`flutter_map` 8.3.2) |
| C5 | Booking: pilih titik (peta/Nominatim/lokasi sekarang), estimasi tarif API, metode bayar, voucher, buat order idempoten | ✅ Selesai | `features/booking/**`; `POST /fare/estimate` → `POST /orders` (Idempotency-Key) |
| C6 | Pencarian driver + pelacakan realtime | ✅ Selesai | `features/order/**`, `features/driver_tracking/**`; kanal WebSocket + fallback polling `track` |
| C7 | Aktivitas: riwayat + detail + linimasa + pembatalan | ✅ Selesai | `features/activity/**`, `features/cancellation/**` |
| C8 | Promo (voucher) & pengaturan (profil, saldo, keluar) | ✅ Selesai | `features/promo/**`, `features/settings/**` |
| C8b | Bersihkan dependency peta lama | ✅ Selesai | `google_maps_flutter` **dihapus** (tidak terpakai lagi); peta 100% Leaflet/OSM |
| C9 | Pengujian + dokumentasi | ✅ Selesai | `flutter analyze` 0 isu; `flutter test` **21 lulus**; uji live **4 lulus** |
| C10 | Klien web bisa memakai API (CORS di worker) | ✅ Selesai | `docs/cors_web_clients.md`; worker versi `417d12d3`; `scripts/check-cors.ts` **19 PASS** |

## Alur yang sudah tersambung ke API

| Aksi aplikasi | Endpoint |
| --- | --- |
| Masuk / daftar / sesi | `POST /api/v1/auth/login`, `POST /api/v1/auth/register`, `POST /api/v1/auth/refresh`, `POST /api/v1/auth/logout`, `GET /api/v1/me` |
| Saldo ConnectPay + layanan | `GET /api/v1/me` |
| Estimasi tarif | `POST /api/v1/fare/estimate` |
| Metode bayar & voucher | `GET /api/v1/payment-methods`, `GET /api/v1/vouchers/available?fare=` |
| Buat order | `POST /api/v1/orders` (`Idempotency-Key` wajib) |
| Riwayat & detail | `GET /api/v1/orders?limit=&cursor=&status=`, `GET /api/v1/orders/{id}` |
| Pelacakan | `GET /api/v1/orders/{id}/track?include_route=` (snapshot + polling), `GET /api/v1/orders/{id}/route` |
| Kanal realtime | `POST /api/v1/orders/{id}/channel-ticket` → `GET wss…/orders/{id}/channel?ticket=` |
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
4. **Realtime = WebSocket kanal order, polling `track` selalu jadi jaring pengaman.**
   Klien mengambil **snapshot** dulu, baru menerapkan event; saat socket tidak
   tersambung, `OrderTrackingController` otomatis polling tiap `next_poll_seconds`.
   Geometri rute hanya diminta sekali (`include_route=true`) dan dipertahankan saat
   polling lanjutan memakai `include_route=false`.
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

## Hasil verifikasi terakhir

| Perintah | Hasil |
| --- | --- |
| `flutter pub add flutter_map latlong2 web_socket_channel intl` | ✅ `flutter_map 8.3.2`, `latlong2 0.10.1`, `web_socket_channel 3.0.3` |
| `dart run build_runner build` | ✅ `api_models.freezed.dart` + `api_models.g.dart` (field snake_case) |
| `flutter analyze` | ✅ **No issues found** |
| `flutter build web` | ✅ sukses (`build/web`) — seluruh app + dependency peta baru terkompilasi |
| `flutter test` | ✅ **21 lulus**, 3 dilewati (uji live, butuh opt-in) |
| `CONNECT_LIVE_API=1 flutter test test/live_api_smoke_test.dart` | ✅ **4 lulus** terhadap worker produksi — login `ayu@example.com`, `GET /me`, metode bayar, voucher, estimasi tarif, buat order (`ORD-…`, status `pending`), `track` (leg `trip`, `next_poll_seconds=5`), tiket kanal (`wss://…`, protokol 1), **daftar akun baru + penolakan email duplikat**, lalu **membatalkan order uji** dan membaca riwayat dengan paginasi |
| `BASE_URL=… bun run scripts/check-cors.ts` (di `admin_api`) | ✅ **19 PASS** — preflight lengkap, origin asing tanpa header CORS, `POST` lintas origin diizinkan hanya untuk allowlist, `403` untuk origin asing, kanal WebSocket menolak origin asing & menerima `localhost` |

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

## Celah / langkah berikutnya

1. ~~CORS di worker~~ ✅ selesai — detail & konfigurasi di `docs/cors_web_clients.md`.
   Untuk web yang sudah di-deploy, daftarkan originnya di `CORS_ALLOWED_ORIGINS`
   (localhost sudah otomatis diizinkan).
2. **Hubungi & Chat** masih placeholder — belum ada endpoint telepon/chat di API.
3. **Lokasi tersimpan** masih hard-coded di perangkat (`home_data.dart`); belum ada
   endpoint favorit/`saved places` di backend.
4. **Uji live tersambung ke `connect-admin` (data dev)**. Efek samping yang sudah
   diperhitungkan: satu order uji yang langsung dibatalkan, dan satu akun uji
   (`uji.<timestamp>@example.com`) per kali menjalankan uji pendaftaran — belum ada
   endpoint hapus akun, dan `db:seed` akan mereset keduanya. Kalau mau titik uji
   terpisah, sediakan URL worker staging lewat `--dart-define=API_BASE_URL=…`.
5. **Belum ada test widget untuk peta** (RideMap menarik tile OSM dari jaringan; perlu
   `tileProvider` palsu sebelum bisa diuji di CI).
6. **Layar daftar akun** sudah ada (`/register`). Belum ada verifikasi email/OTP —
   server belum menyediakannya; akun langsung aktif setelah daftar.
7. **Pemulihan order aktif setelah app ditutup** (aturan §37.17 dokumen spesifikasi)
   belum otomatis: riwayat menampilkan order berjalan, tetapi app belum melompat
   sendiri ke layar pelacakan saat dibuka kembali.
