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
| C3 | Auth penumpang: login, register, profil, logout, restore sesi | ✅ Selesai | `features/auth/**`, guard router, token di `flutter_secure_storage`; **login nyata ke worker ✅** |
| C4 | Peta Leaflet: tile OSM, polyline rute, marker jemput/tujuan, ikon motor berotasi | ✅ Selesai | `core/maps/{ride_map,map_markers}.dart` (`flutter_map` 8.3.2) |
| C5 | Booking: pilih titik (peta/Nominatim/lokasi sekarang), estimasi tarif API, metode bayar, voucher, buat order idempoten | ✅ Selesai | `features/booking/**`; `POST /fare/estimate` → `POST /orders` (Idempotency-Key) |
| C6 | Pencarian driver + pelacakan realtime | ✅ Selesai | `features/order/**`, `features/driver_tracking/**`; kanal WebSocket + fallback polling `track` |
| C7 | Aktivitas: riwayat + detail + linimasa + pembatalan | ✅ Selesai | `features/activity/**`, `features/cancellation/**` |
| C8 | Promo (voucher) & pengaturan (profil, saldo, keluar) | ✅ Selesai | `features/promo/**`, `features/settings/**` |
| C8b | Bersihkan dependency peta lama | ✅ Selesai | `google_maps_flutter` **dihapus** (tidak terpakai lagi); peta 100% Leaflet/OSM |
| C9 | Pengujian + dokumentasi | ✅ Selesai | `flutter analyze` 0 isu; `flutter test` **18 lulus**; uji live **3 lulus** |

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
| `flutter test` | ✅ **18 lulus**, 3 dilewati (uji live, butuh opt-in) |
| `CONNECT_LIVE_API=1 flutter test test/live_api_smoke_test.dart` | ✅ **3 lulus** terhadap worker produksi — login `ayu@example.com`, `GET /me`, metode bayar, voucher, estimasi tarif, buat order (`ORD-…`, status `pending`), `track` (leg `trip`, `next_poll_seconds=5`), tiket kanal (`wss://…`, protokol 1), lalu **membatalkan order uji** dan membaca riwayat dengan paginasi |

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
6. **Web (browser) belum bisa memakai API ini**: worker belum mengirim header CORS,
   sehingga request dari origin `http://localhost:*`/web app akan diblokir browser.
   Target yang sudah benar hari ini: Android, iOS, macOS, Linux, Windows
   (klien native tidak mengirim `Origin`, jadi lolos aturan CSRF di `middleware.ts`).
7. **Satu order aktif per penumpang.** `POST /orders` menolak dengan
   `ACTIVE_ORDER_EXISTS` (409); app menampilkan pesan "Masih ada pesanan berjalan…".

## Celah / langkah berikutnya

1. **CORS di worker** kalau target web mau dipakai (`Access-Control-Allow-Origin`
   + preflight untuk `POST` dengan `Idempotency-Key`).
2. **Hubungi & Chat** masih placeholder — belum ada endpoint telepon/chat di API.
3. **Lokasi tersimpan** masih hard-coded di perangkat (`home_data.dart`); belum ada
   endpoint favorit/`saved places` di backend.
4. **Uji live tersambung ke `connect-admin` (data dev)** dan menulis satu order uji
   yang langsung dibatalkan. Kalau mau titik uji terpisah, sediakan URL worker
   staging lewat `--dart-define=API_BASE_URL=…`.
5. **Belum ada test widget untuk peta** (RideMap menarik tile OSM dari jaringan; perlu
   `tileProvider` palsu sebelum bisa diuji di CI).
6. **Belum ada layar daftar akun (register) di UI** — repository &
   `AuthController.register()` sudah siap dan teruji terhadap API, tinggal layarnya.
7. **Pemulihan order aktif setelah app ditutup** (aturan §37.17 dokumen spesifikasi)
   belum otomatis: riwayat menampilkan order berjalan, tetapi app belum melompat
   sendiri ke layar pelacakan saat dibuka kembali.
