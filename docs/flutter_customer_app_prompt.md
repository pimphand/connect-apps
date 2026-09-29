# Flutter Customer App — Connect

## 1. Tujuan

Buat aplikasi mobile **Customer/User** menggunakan **Flutter** berdasarkan desain referensi yang diberikan.

Aplikasi adalah aplikasi pemesanan transportasi/on-demand seperti ojol. Fokus utama versi ini adalah flow:

1. Customer membuka Home.
2. Customer memilih layanan Ojek.
3. Customer menentukan titik jemput dan tujuan melalui peta.
4. Sistem menampilkan estimasi tarif sebelum order.
5. Customer memilih metode pembayaran.
6. Customer membuat order.
7. Customer melihat pencarian driver secara realtime.
8. Customer dapat membatalkan order.
9. Customer memilih alasan pembatalan.

Gunakan gambar referensi sebagai acuan visual utama. Pertahankan struktur, spacing, hierarchy, card style, warna, dan bottom navigation seperti desain referensi.

---

## 2. Tech Stack

Gunakan:

- Flutter stable terbaru yang kompatibel dengan project (SDK `^3.13.2`).
- Dart dengan null safety.
- Material 3.
- State management: **Riverpod**.
- Routing: **go_router**.
- Networking: **Dio**.
- Model serialization: `json_serializable` / `freezed` bila diperlukan.
- Local storage: `shared_preferences` atau Hive.
- Maps: **`flutter_map` (port Dart dari Leaflet) + tile OpenStreetMap** — dipilih di implementasi
  karena tidak butuh API key dan sejalan dengan sumber rute backend (OSM). Geocoding `Nominatim`, rute pratinjau `OSRM`.
  Provider tetap di belakang abstraction `MapService` supaya bisa diganti.
- Location: `geolocator` (sekaligus satu-satunya jalur izin: check + request).
- Permission: `permission_handler` — hanya untuk membuka Pengaturan sistem (`openAppSettings`).
  Deklarasi izin di kode native tetap wajib (lihat §22).
- Realtime order/driver tracking: WebSocket atau Socket.IO abstraction.
- Dependency injection: Riverpod providers.
- Linting: `flutter_lints`.
- Testing: Flutter unit test + widget test.

Hindari menaruh business logic langsung di Widget.

---

## 3. Architecture

Gunakan struktur feature-first yang scalable:

```text
lib/
├── app/
│   ├── app.dart
│   ├── router/
│   ├── theme/
│   └── config/
├── core/
│   ├── constants/
│   ├── network/
│   ├── storage/
│   ├── location/
│   ├── maps/
│   ├── realtime/
│   ├── utils/
│   └── widgets/
├── features/
│   ├── auth/
│   ├── home/
│   ├── booking/
│   ├── map/
│   ├── order/
│   ├── driver_tracking/
│   ├── cancellation/
│   ├── payment/
│   ├── promo/
│   ├── activity/
│   └── settings/
└── main.dart
```

Gunakan separation:

```text
Presentation
    ↓
Controller / StateNotifier / Notifier
    ↓
Repository
    ↓
Data Source / API
```

---

## 4. Visual Direction

Desain harus mengikuti referensi.

### Primary visual

- Background utama: off-white / very light gray.
- Primary brand: green.
- Dark green digunakan pada header/Home hero.
- Text utama: dark charcoal.
- Secondary text: muted gray.
- Card: white.
- Border: very light gray.
- Success: green.
- Danger/cancel: red.
- Radius card besar, sekitar 16–24 px.
- Button menggunakan rounded corners.
- Gunakan subtle shadow, jangan berlebihan.

### Typography

Gunakan font modern seperti Inter atau SF Pro-like fallback.

Hierarchy:

- Screen title: bold.
- Section title: semibold.
- Body: regular.
- Supporting text: small gray.
- Price: bold.

### General UI rules

- SafeArea wajib digunakan.
- Responsive untuk berbagai ukuran Android/iOS.
- Gunakan reusable spacing constants.
- Jangan hard-code ukuran secara berlebihan.
- Gunakan `MediaQuery` / `LayoutBuilder` jika diperlukan.
- Bottom sheet harus memiliki rounded top corners.
- Gunakan icon yang konsisten.
- Hindari terlalu banyak warna.
- Animasi harus subtle dan cepat.

---

## 5. Main Navigation

Bottom navigation terdiri dari:

1. **Beranda**
2. **Promo**
3. **Aktivitas**
4. **Pengaturan**

State aktif:

- Icon dan label menggunakan primary green.
- Background icon aktif dapat menggunakan light green circular/rounded container.

---

## 6. Home Screen

Buat Home Screen mengikuti desain referensi.

### Header

Header menggunakan dark green background dengan:

- Greeting: `Selamat malam, Penumpang`
- Current location: **lokasi perangkat saat ini** hasil reverse geocode, nama
  singkat setingkat kecamatan/kota (mis. `Cikawao, Bandung`) — bukan nama kota
  yang dipatok di kode.
- Dropdown/location selector.
- Profile/avatar button di kanan.

Saat lokasi masih dibaca tampilkan `Mencari lokasi…`; kalau izin ditolak/GPS mati
tampilkan `Lokasi saat ini` (jangan pernah menampilkan koordinat mentah).

Di bawahnya terdapat promotional/service banner:

```text
CONNECT

Pesan ojek, tarif tampil
sebelum kamu memesan.
```

Tambahkan illustration/icon motor di sisi kanan.

### Wallet / Balance Card

Tampilkan:

```text
CONNECTPAY
Rp 90.000
```

Action:

- Bayar
- Isi saldo
- Lainnya

### Service Selection

Tampilkan grid layanan:

```text
Ojek
Motor, 1 orang
```

```text
Mobil
Sampai 4 orang
```

```text
Makanan
Antar dari warung
```

```text
Kirim
Paket & dokumen
```

Saved locations:

```text
Kantor
Gedung Prima, Lt. 8
```

```text
Rumah
Jl. Melati No. 14
```

Layanan Ojek menjadi selected state dengan green background dan contrast yang jelas.

Tambahkan badge `SEGERA` pada layanan yang belum tersedia jika diperlukan.

---

## 7. Booking Map Screen

Ketika user memilih Ojek, buka halaman booking.

Layout:

```text
Map
↓
Pickup & Destination Card
↓
Vehicle Selection
↓
Payment / Voucher
↓
Order CTA
```

Map harus memenuhi sebagian besar layar.

Tampilkan:

- Current location.
- Pickup marker.
- Destination marker.
- Route/polyline jika tersedia.
- Map controls.
- Back button.

---

## 8. Pickup & Destination Card

Floating card:

```text
TITIK JEMPUT
RS Agung                         ✎

TUJUAN
Kantor                           ✎
```

Pickup menggunakan titik abu-abu.

Destination menggunakan titik hijau.

User dapat tap masing-masing field untuk mengubah lokasi.

---

## 9. Vehicle Selection

Bottom sheet/card:

```text
Motor
Mobil [SEGERA]
```

Selected Motor menggunakan green border/background.

Service card:

```text
Connect Motor

Untuk 1 penumpang · 2,4 km ...

Rp 12.500
```

Harga harus berasal dari pricing state/API, bukan hard-coded pada business logic.

---

## 10. Voucher

Tambahkan row:

```text
🎟  Pakai voucher                         >
```

Tap membuka voucher selection screen/bottom sheet.

User dapat melihat voucher tersedia, memilih voucher, melihat discount, dan menghapus voucher.

---

## 11. Payment Method

Payment selector:

```text
Tunai                         Saldo
```

Supported payment methods minimal:

- Tunai
- Saldo / ConnectPay

Buat model `PaymentMethod`.

---

## 12. Order Summary

Tampilkan:

```text
Connect Motor

Rp 12.500
```

CTA:

```text
Pesan · Rp 12.500
```

Secondary button:

```text
Batal
```

CTA disabled jika pickup, destination, pricing, atau requirement order belum terpenuhi.

---

## 13. Create Order

Flow:

```text
validate booking
↓
request pricing confirmation
↓
create order
↓
receive order ID
↓
navigate to driver searching
```

Gunakan loading state dan prevent duplicate order submission.

Jangan menganggap order berhasil jika API belum memberikan response sukses.

---

## 14. Searching Driver Screen

Setelah order dibuat, tampilkan map dengan route/order area.

Top status bar:

```text
🔵 MENCARI DRIVER

ORD-20260830-0009
```

Map menampilkan pickup marker, destination marker, search radius/area, dan animated searching indicator.

Bottom card:

```text
Mencari driver terdekat

Order ditawarkan ke driver di sekitar kamu.
Kalau belum ada yang menerima, pencarian akan
dilanjutkan sendiri.
```

Summary:

```text
RS Agung
● Kantor

Tunai                       Rp 12.500
```

Button:

```text
Batalkan
```

---

## 15. Realtime Driver Search

Implementasikan:

```dart
enum OrderStatus {
  pending,
  searchingDriver,
  driverAssigned,
  driverArriving,
  driverArrived,
  tripStarted,
  completed,
  cancelled,
}
```

Realtime **sudah tersedia di server**: kanal WebSocket per order (Durable Object).
Kontrak lengkap + aturan reconnect: `docs/realtime_channel.md`. Ringkasnya:

```text
POST /api/v1/orders/{id}/channel-ticket   → { url (wss://…), ticket (60 dtk), heartbeat_seconds }
GET  {url}?ticket=…                       → WebSocket

event: ready            { protocol_version, role, heartbeat_seconds }
event: order.status     { status }                 // searching_driver, driver_assigned, …, completed
event: driver.location  { driver_location, route, progress }  // sama bentuknya dengan track
event: pong             {}                         // jawaban {"type":"ping"} tiap 30 dtk
```

Aturan: **snapshot dulu** (`GET /orders/{id}/track` sekali setiap kali tersambung,
karena kanal tidak menyimpan riwayat), lalu terapkan event. Kalau socket gagal/putus,
sambung ulang dengan backoff sambil meminta tiket baru (tiket hanya hidup 60 dtk) —
**jangan** menyalakan timer pengganti: tidak ada polling di aplikasi ini, dan layar cukup
menampilkan keadaan "menyambung ulang" sampai snapshot berikutnya datang.

Jika koneksi realtime terputus:

- Show reconnecting state.
- Retry connection.
- Jangan kehilangan current order state.

---

## 16. Driver Assigned Screen

Setelah driver menerima order:

```text
Driver ditemukan

[Nama Driver]
[Rating]

[Vehicle / Plate Number]

Estimasi tiba: 4 menit
```

Map menampilkan posisi driver secara realtime.

Driver marker harus bergerak smooth.

### 16.1 Rute & ikon motor (kontrak server)

Garis rute **tidak** dihitung di aplikasi: server sudah menyimpannya supaya peta
penumpang dan peta driver identik (dokumen lengkap: `docs/route_tracking_flow.md`).
Sumber snapshot: `GET /api/v1/orders/{id}/track`, dipanggil **sekali setiap kanal tersambung**
(termasuk setelah putus) — bukan berkala. Jalur utamanya kanal WebSocket — event
`driver.location` membawa `route` (tanpa `points`/`geometry`) + `progress` dengan bentuk
identik, jadi satu model data cukup untuk kedua jalur (lihat `docs/realtime_channel.md`).

```jsonc
{
  "status": "driver_arriving",
  "driver": { "name": "…", "phone": "…", "vehicle_type": "motor", "plate_number": "…" },
  "driver_location": { "lat": -8.5989, "lng": 116.1498, "updated_at": "…" },
  "route": {
    "leg": "pickup",              // "pickup" (driver ke titik jemput) | "trip" (menuju tujuan)
    "provider": "osm",            // "osm" | "fallback" (garis lurus bila penyedia rute gagal)
    "origin": { "lat": …, "lng": … }, "destination": { "lat": …, "lng": … },
    "distance_meters": 1712, "duration_seconds": 233,
    "computed_at": "…",            // berubah = geometri berganti, gambar ulang polyline
    "points": [ { "lat": …, "lng": … } ],                       // null bila include_route=false
    "geometry": { "type": "LineString", "coordinates": [[lng, lat], …] }  // urutan [lng, lat]!
  },
  "progress": {
    "snapped": { "lat": …, "lng": … },   // posisi ikon motor, sudah menempel di jalan
    "bearing_degrees": 93,                // rotasi ikon (0° = utara)
    "traveled_meters": 916, "remaining_meters": 796,
    "ratio": 0.535, "eta_seconds": 108
  }
}
```

Aturan pemakaian:

- Ambil geometri **sekali** (`track` pertama), snapshot berikutnya (saat kanal tersambung
  ulang) boleh memakai `?include_route=false` supaya respons ringan; pertahankan polyline yang
  sudah ada dan gambar ulang hanya bila `route.leg` atau `route.computed_at` berubah.
- Taruh ikon motor di `progress.snapped` (bukan `driver_location` mentah) dan putar sesuai
  `progress.bearing_degrees`, lalu **interpolasikan** gerakannya selama ±1 detik agar halus
  (antar-event, bukan antar-polling). Teks sisa jarak/waktu memakai
  `remaining_meters`/`eta_seconds`.
- Saat status menjadi `trip_started`, `route.leg` berubah ke `trip` (titik jemput → tujuan):
  ganti polyline dan reset animasi. Sebelum itu, garis yang tampil adalah rute driver
  menuju titik jemput.
- `route` bisa bernilai `null` (mis. driver belum pernah mengirim lokasi) → tampilkan peta
  tanpa garis, jangan crash.

---

## 17. Cancellation Flow

Saat user menekan `Batalkan`, jangan langsung membatalkan.

Tampilkan bottom sheet:

```text
Kenapa dibatalkan?
```

Options:

```text
Driver terlalu lama
Salah titik jemput
Berubah pikiran
Driver minta dibatalkan
Alasan lain
```

Jika `Alasan lain`, tampilkan text field (min. 5 karakter, sesuai validasi server).

Button:

```text
Konfirmasi pembatalan
```

Catatan layout (wajib): `showModalBottomSheet` mengunci isinya di dasar layar dan
**tidak** mengangkat apa pun saat papan ketik muncul. Jadi sheet ini: (a) menambah
padding setinggi `MediaQuery.viewInsets.bottom`, (b) membatasi tinggi maksimum, dan
(c) menaruh **text field + tombol konfirmasi di luar area gulir** — hanya daftar
alasan yang digulir. Jangan mengandalkan `autofocus`/`ensureVisible`: pada fokus
pertama `EditableText` hanya menjadwalkan penggulingan bila seleksi sudah valid,
sehingga field di dalam area gulir bisa tetap tersembunyi di balik papan ketik.

---

## 18. Cancellation Rules

Flow:

```text
Cancel button
    ↓
Cancellation reason
    ↓
User selects reason
    ↓
Confirm
    ↓
API cancel order
    ↓
Order status = cancelled
    ↓
Return to Home / Order Detail
```

Jika API gagal:

- Jangan mengubah local status menjadi cancelled.
- Tampilkan error.
- Biarkan user retry.

---

## 19. Activity Screen

Buat Activity screen:

```text
Semua
Berlangsung
Selesai
Dibatalkan
```

Order item:

```text
Connect Motor
RS Agung → Kantor

Rp 12.500

Selesai
```

Tap order membuka Order Detail.

---

## 20. Promo Screen

Promo page berisi:

- Available vouchers.
- Promo banner.
- Voucher code.
- Expiration.
- Minimum transaction.
- Discount.

Daftar ini diambil **tanpa** `?fare=`: di layar Promo pengguna belum memilih rute, jadi server
belum bisa menghitung diskon rupiah. Server membalas `discount: null` dan daftar mencakup
voucher berminimum transaksi. Karena itu:

- tampilkan manfaat voucher **apa adanya** ("Rp 5.000" untuk `fixed`, "20%" untuk `percent`)
  lewat `formatVoucherBenefit` — jangan pernah membaca `value` voucher persentase sebagai
  nominal rupiah, dan jangan menampilkan `discount` mentah tanpa memeriksa null;
- minimum transaksi tetap ditulis di kartu ("Min. transaksi Rp 25.000");
- `?fare=` hanya dipakai di alur pemesanan, ketika tarif sudah diketahui.

---

## 21. Settings Screen

Minimal:

```text
Profil
Alamat tersimpan
Metode pembayaran
Notifikasi
Keamanan
Bantuan
Tentang aplikasi
Logout
```

---

## 22. Location Permission

### Deklarasi izin di kode native (wajib)

Izin **tidak cukup diminta dari Dart**. Tanpa deklarasi di kode native, Android/iOS
menolak permintaan **tanpa pernah menampilkan dialog**, sehingga pembacaan lokasi
selalu gagal secara senyap dan peta jatuh ke titik tengah bawaan:

| Platform | Yang wajib ada |
| --- | --- |
| Android | `android.permission.ACCESS_FINE_LOCATION` + `ACCESS_COARSE_LOCATION` di `android/app/src/main/AndroidManifest.xml` |
| iOS | `NSLocationWhenInUseUsageDescription` (string berisi alasan, tidak boleh kosong) di `ios/Runner/Info.plist` |
| macOS | `NSLocationUsageDescription` di `macos/Runner/Info.plist` + entitlement `com.apple.security.personal-information.location` di `DebugProfile.entitlements` & `Release.entitlements` (sandbox) |

Dijaga test `test/location_permission_config_test.dart` supaya deklarasi ini tidak
hilang lagi tanpa ketahuan.

### Alur

Satu jalur izin saja: **`geolocator`** untuk `checkPermission`/`requestPermission`.
`permission_handler` hanya untuk `openAppSettings()`. Saat user membutuhkan lokasi:

1. Request location permission.
2. Jika granted → ambil current location.
3. Jika denied → tampilkan explanation.
4. Jika permanently denied → arahkan ke system settings.
5. Jika GPS perangkat mati → beri pesan sendiri (bukan pesan izin).

Jangan crash jika permission tidak diberikan.

Koordinat yang sudah terbaca **jangan dibuang** kalau reverse geocode gagal; peta
harus tetap berpusat di posisi asli pengguna.

---

## 23. Map Interaction

Support:

- Current location.
- Search location.
- Select pickup.
- Select destination.
- Move marker.
- Reverse geocoding.
- Route calculation.
- Distance calculation.

Aturan pusat peta:

- **Jangan patok kota apa pun di kode.** Pusat peta berurutan: geometri rute → titik
  jemput/tujuan → posisi perangkat saat ini. Kalau posisi memang belum diketahui, peta
  menampilkan pusat Indonesia pada zoom negara (`kUnknownLocationCenter`) — lebih baik
  daripada menampilkan jalan di kota yang salah.
- Tandai posisi perangkat dengan penanda "Anda di sini" selama titik jemput belum
  ditetapkan; setelah pin jemput muncul, penanda itu dilepas supaya tidak dobel.

Gunakan abstraction:

```dart
abstract class MapService {
  Future<LocationResult> searchLocation(String query);

  Future<LocationResult> reverseGeocode(
    double latitude,
    double longitude,
  );

  Future<RouteResult> getRoute({
    required LocationResult origin,
    required LocationResult destination,
  });
}
```

---

## 24. Data Models

Minimal models:

```dart
class User {
  String id;
  String name;
  String phone;
  String? avatarUrl;
}

class LocationPoint {
  double latitude;
  double longitude;
  String address;
}

class ServiceType {
  String id;
  String name;
  String description;
  bool available;
}

class FareEstimate {
  String serviceId;
  int distanceMeters;
  int durationSeconds;
  int baseFare;
  int discount;
  int totalFare;
}

class PaymentMethod {
  String id;
  String name;
  bool available;
}

class Order {
  String id;
  OrderStatus status;
  LocationPoint pickup;
  LocationPoint destination;
  FareEstimate fare;
  PaymentMethod paymentMethod;
  Driver? driver;
}

class Driver {
  String id;
  String name;
  double rating;
  String vehicleName;
  String plateNumber;
  LocationPoint currentLocation;
}
```

---

## 25. API Layer

Buat repository abstraction. Interface di bawah adalah **kontrak yang sudah
terpasang** di `customer_app` (lihat `core/repositories/`):

```dart
abstract class AuthRepository {
  Future<ApiAuthSession> login({required String email, required String password});
  Future<ApiAuthSession> register({required String name, required String email,
      required String phone, required String password});
  Future<ApiCustomerProfile> me();
  Future<void> logout();
}

abstract class BookingRepository {
  /// Tarif resmi selalu dari server (`POST /fare/estimate`).
  Future<ApiFareEstimate> calculateFare({
    required ApiLocation pickup,
    required ApiLocation drop,
    required String serviceType,
    String? voucherCode,
  });

  /// `idempotencyKey` wajib: satu key per tekanan tombol, dipakai ulang saat retry.
  Future<ApiOrder> createOrder({
    required ApiLocation pickup,
    required ApiLocation drop,
    required String serviceType,
    required String paymentMethod,
    required String idempotencyKey,
    String? voucherCode,
  });

  Future<ApiOrder> getOrder(String orderId);
  Future<ApiPage<ApiOrder>> getOrderHistory({String? status, String? cursor, int limit});

  /// Snapshot pelacakan: status, driver, posisi, geometri rute, progres ikon motor.
  /// Ambil `includeRoute: true` sekali; snapshot lanjutan memakai `false`.
  Future<ApiOrderTracking> trackOrder(String orderId, {bool includeRoute = true});

  /// Rute satu leg (opsional; `track` sudah membawa geometri).
  Future<ApiRoute> getOrderRoute(String orderId, {RouteLeg? leg, bool includeRoute = true});

  /// Tiket kanal realtime (60 dtk) untuk menyambung WebSocket order ini.
  Future<ApiChannelTicket> getChannelTicket(String orderId);

  Future<ApiOrder> cancelOrder({required String orderId, required String reason,
      required String idempotencyKey});

  Future<List<ApiPaymentMethod>> getPaymentMethods();
  Future<List<ApiVoucher>> getAvailableVouchers({int? fare});
}
```

Rincian implementasi (envelope `{data, meta}`, refresh token otomatis sekali saat
401, mode mock) ada di `customer_app/PROGRESS.md`; kanal realtime di
`docs/realtime_channel.md`.

API URL dan credential jangan hard-code di Widget: pakai `AppConfig`
(`--dart-define=API_BASE_URL=…`, `--dart-define=USE_MOCK_REPOSITORY=true`).

---

## 26. State Management

Gunakan Riverpod.

State minimal:

```text
HomeState
BookingState
LocationState
FareState
OrderState
DriverTrackingState
CancellationState
```

Booking state:

```text
idle
selecting_location
calculating_fare
ready_to_order
creating_order
searching_driver
driver_assigned
error
```

---

## 27. Loading / Empty / Error States

Semua screen wajib memiliki loading, empty, dan error state.

Contoh error:

```text
Terjadi kesalahan

Coba lagi
```

Jangan menampilkan raw exception ke user.

---

## 28. Reusable Components

Buat:

```text
AppButton
AppOutlinedButton
AppCard
AppTextField
LocationCard
ServiceCard
PaymentMethodCard
FareCard
VoucherCard
OrderStatusBadge
MapFloatingButton
BottomActionBar
AppBottomSheet
LoadingOverlay
EmptyState
ErrorState
```

---

## 29. Theme

Buat centralized theme:

```text
AppColors
AppSpacing
AppRadius
AppTypography
AppShadows
```

Semantic colors:

```text
primary
primaryDark
primaryLight
background
surface
textPrimary
textSecondary
border
success
warning
error
```

Jangan menyebarkan literal color values ke seluruh project.

---

## 30. Animation

Tambahkan animasi ringan untuk:

- Service selection.
- Bottom sheet transition.
- Fare update.
- Searching driver indicator.
- Driver marker movement.
- Order status transition.
- Button loading.

Hindari animasi berlebihan.

---

## 31. Responsive Design

Target:

- iPhone small.
- iPhone Pro/Pro Max.
- Android 6–7 inch.
- Devices with notch/dynamic island.
- Different screen densities.

Pastikan bottom action button tidak tertutup navigation bar.

---

## 32. Accessibility

Tambahkan:

- Semantic labels pada icon button.
- Touch target minimal sekitar 44–48 px.
- Contrast yang baik.
- Text tidak terlalu kecil.
- Support system text scaling sebisa mungkin.

---

## 33. Security

Jangan menyimpan API secret, private key, password, atau sensitive token secara plain text.

Gunakan secure storage untuk authentication token.

Validasi response API sebelum memasukkan data ke state.

### 33.1 Klien web (browser) & CORS

Aplikasi versi web memanggil API lintas origin, jadi worker harus mengizinkan origin-nya.
Kebijakan worker memakai **allowlist** (`CORS_ALLOWED_ORIGINS`) — bukan `*` — dan
`localhost` (port apa pun) sudah otomatis diizinkan supaya `flutter run -d chrome`
langsung jalan. Kanal WebSocket memeriksa `Origin` secara terpisah karena browser tidak
menerapkan CORS pada WebSocket. Detail: `docs/cors_web_clients.md`.

Implikasi untuk app: API memakai **Bearer token** (bukan cookie), jadi jangan sampai token
masuk URL/query (kecuali tiket kanal yang berumur 60 detik) dan selalu simpan token di
secure storage — bukan `shared_preferences`.

---

## 34. Offline / Network Handling

Jika internet putus:

```text
Tidak ada koneksi internet
Coba lagi
```

Untuk order yang sedang berjalan:

- Simpan current order ID secara lokal.
- Saat aplikasi dibuka kembali, fetch current order.
- Reconnect realtime channel.

---

## 35. Screen Routes

Gunakan go_router.

Minimal:

```text
/
├── /login
├── /home
├── /booking
├── /booking/location
├── /booking/voucher
├── /order/:id
├── /order/:id/searching
├── /order/:id/driver
├── /order/:id/cancel
├── /activity
├── /activity/:id
├── /promo
└── /settings
```

Jika user memiliki active order, Home harus mendeteksi active order dan mengarahkan user ke order tersebut.

---

## 36. Development Phases

### Phase 1 — Project Foundation

Implement:

- Flutter project.
- Theme.
- Routing.
- Riverpod.
- Dio.
- Folder architecture.
- Reusable components.
- Environment configuration.

Acceptance:

- App berjalan di iOS dan Android.
- Tidak ada business logic di UI.

### Phase 2 — Home UI

Implement seluruh Home screen berdasarkan referensi:

- Header.
- Greeting.
- Location.
- Promo banner.
- ConnectPay.
- Service grid.
- Saved locations.
- Bottom navigation.

Acceptance: visual mendekati referensi dan responsive.

### Phase 3 — Map & Location

Implement:

- Permission.
- Current location.
- Map.
- Pickup.
- Destination.
- Location search.
- Reverse geocoding.
- Route.

Acceptance: user dapat memilih pickup dan destination.

### Phase 4 — Fare & Booking

Implement:

- Service selection.
- Fare calculation.
- Voucher.
- Payment selection.
- Order summary.
- Create order.

Acceptance: user melihat tarif sebelum order dan tidak bisa submit order jika data belum lengkap.

### Phase 5 — Driver Searching

Implement:

- Searching state.
- Order ID.
- Search area.
- Realtime status.
- Cancel button.
- Reconnect handling.

Acceptance: user dapat melihat status searching secara realtime.

### Phase 6 — Driver Tracking

Implement:

- Driver assigned.
- Driver information.
- Driver marker.
- Realtime driver location.
- ETA.
- Order status.

Acceptance: driver marker bergerak secara smooth.

### Phase 7 — Cancellation

Implement:

- Cancellation bottom sheet.
- Reasons.
- Other reason.
- API cancellation.
- Error handling.

Acceptance: order hanya berubah cancelled setelah API sukses.

### Phase 8 — Activity

Implement:

- History.
- Filter status.
- Order detail.
- Completed/cancelled state.

### Phase 9 — Promo & Settings

Implement:

- Promo.
- Voucher.
- Profile.
- Saved addresses.
- Payment.
- Notification.
- Help.
- Logout.

### Phase 10 — Polish & Testing

Implement:

- Loading states.
- Empty states.
- Error states.
- Animations.
- Accessibility.
- Widget tests.
- Repository tests.
- Integration tests.
- Performance optimization.

---

## 37. Important Implementation Rules

1. Jangan membuat seluruh aplikasi dalam satu file.
2. Jangan menaruh API call langsung di Widget.
3. Jangan hard-code fare pada UI.
4. Jangan hard-code order status.
5. Jangan menganggap order sukses sebelum API berhasil.
6. Jangan mengubah order menjadi cancelled sebelum API cancel sukses.
7. Gunakan immutable state bila memungkinkan.
8. Semua async operation harus mempunyai loading/error handling.
9. Hindari duplicate API request.
10. Gunakan repository abstraction.
11. Gunakan dependency injection melalui Riverpod.
12. Buat reusable widgets.
13. Jangan menggunakan mock data sebagai permanent implementation.
14. Mock API hanya untuk development/testing.
15. Map provider harus dibuat abstraction agar mudah diganti.
16. Realtime connection harus mempunyai reconnect strategy.
17. Active order harus dapat dipulihkan setelah aplikasi restart.
18. UI harus mengikuti gambar referensi, bukan sekadar membuat UI booking generik.
19. Lokasi **saat ini** adalah default aplikasi dan **dibaca sekali**: satu provider
    (`currentLocationProvider`) dipakai beranda (nama tempat singkat di header) dan
    layar booking (titik jemput otomatis, lalu target aktif pindah ke tujuan). Jangan
    membaca GPS ulang di tiap layar. Lokasi yang tiba setelah pengguna memilih titik
    jemput manual tidak boleh menimpanya.
    Izin ditolak/GPS mati → teks/pesan fallback, pengguna memilih titik manual;
    jangan blokir layar dan jangan pernah menampilkan koordinat mentah.
20. Bottom sheet yang berisi input: geser isinya setinggi papan ketik, batasi
    tingginya, dan simpan kolom input + tombol aksi **di luar** area gulir.

---

## 38. Expected Final Result

Flow utama:

```text
HOME
  ↓
Pilih Ojek
  ↓
PICKUP + DESTINATION
  ↓
Lihat Tarif
  ↓
Pilih Voucher / Payment
  ↓
Pesan
  ↓
Mencari Driver
  ↓
Driver Ditemukan
  ↓
Driver Menuju Pickup
  ↓
Perjalanan
  ↓
Selesai
```

Cancellation flow:

```text
Mencari Driver
  ↓
Batalkan
  ↓
Pilih Alasan
  ↓
Konfirmasi
  ↓
Order Cancelled
  ↓
Home
```

---

# Final Instruction for AI Coding Agent

Bangun aplikasi secara bertahap berdasarkan phase di atas.

Sebelum coding:

1. Analisa struktur project Flutter yang sudah ada.
2. Jangan menghapus implementation existing yang masih digunakan.
3. Identifikasi dependency yang sudah tersedia.
4. Gunakan desain referensi sebagai source of truth untuk UI.
5. Implementasikan Phase 1 terlebih dahulu.
6. Setelah setiap phase selesai, pastikan project dapat di-build.
7. Jalankan formatter dan analyzer.
8. Tambahkan test untuk logic penting.
9. Jangan membuat placeholder UI jika fitur tersebut sudah didefinisikan pada specification.
10. Jika backend belum tersedia, buat repository interface + mock datasource yang mudah diganti dengan API production.

---

## 39. Status implementasi klien

Aplikasi `customer_app` **sudah tersambung ke API sungguhan** (worker
`connect-admin`): auth (masuk **dan daftar akun**) + simpan/refresh token, estimasi tarif,
pembuatan order idempoten, peta Leaflet dengan rute server + ikon motor berotasi, kanal
WebSocket order tanpa polling, riwayat & detail, serta pembatalan. Klien web juga
sudah didukung (CORS allowlist di worker). Header beranda dan titik jemput
default memakai lokasi perangkat saat ini (izin ditolak → fallback manual, tanpa koordinat
mentah), dan sheet pembatalan tetap terpakai saat papan ketik terbuka (kolom alasan +
tombol konfirmasi tidak tertutup).

Catatan status lengkap, keputusan teknis, hasil verifikasi (termasuk uji live ke
worker), dan celah yang tersisa ada di `customer_app/PROGRESS.md`.

Perintah cepat:

```bash
cd customer_app
flutter run                                        # pakai worker produksi
flutter run --dart-define=USE_MOCK_REPOSITORY=true # tanpa backend
flutter analyze && flutter test
CONNECT_LIVE_API=1 flutter test test/live_api_smoke_test.dart  # uji tulis-baca ke worker
```

Target utama: **pixel-accurate, production-ready, scalable Flutter Customer App** dengan flow booking ojek dan realtime driver tracking.
