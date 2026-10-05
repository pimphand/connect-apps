# Flutter Driver App — Connect

> Dokumen spesifikasi untuk membangun aplikasi **driver** menggunakan **Flutter**,
> terhubung dengan aplikasi customer (`customer_app`) dan backend `admin_api`.
> Sumber kontrak API: kode `admin_api/src/pages/api/v1/**` (Astro + Cloudflare Workers).
> Terakhir diperbarui: 28 Sep 2026.

---

## 1. Tujuan

Buat aplikasi mobile **Driver** menggunakan **Flutter** yang menjadi pasangan dari
aplikasi customer (`docs/flutter_customer_app_prompt.md`). Aplikasi ini adalah
sisi driver dari layanan pemesanan transportasi/on-demand Connect.

Flow utama versi ini:

1. Driver masuk dengan **nomor telepon + password**.
2. Driver menyalakan status **Online** (dengan izin lokasi).
3. Aplikasi menampilkan **order masuk** di sekitar driver secara berkala.
4. Driver **menerima order** → menjadi driver yang ditugaskan.
5. Driver menuju titik jemput → **"Dalam perjalanan" → "Tiba" → "Mulai" → "Selesai"**.
6. Aplikasi mengirim **lokasi driver** secara berkala sehingga customer melihat pergerakan di peta.
7. Driver melihat **riwayat order** dan status akun (terverifikasi / menunggu verifikasi).

**Batasan utama saat ini: hanya kendaraan motor.** Aplikasi hanya melayani driver
dengan `vehicle_type: "motor"` dan hanya menawarkan order dengan
`service_type: "ojek"` atau `"motor"` (order `car` tidak ditampilkan/ditolak).

**Prinsip keterhubungan driver ↔ customer:** keduanya tidak bicara langsung.
Semua komunikasi lewat `admin_api`, dan customer "melihat" driver lewat **kanal WebSocket**
(`docs/realtime_channel.md`) — bukan lewat permintaan berkala.

---

## 2. Scope & Batasan v1

### Termasuk (MVP)

- [ ] Login / logout / refresh token (audience `connect-driver`).
- [ ] Toggle Online/Offline + kirim lokasi berkala.
- [ ] Daftar order masuk di radius sekitar (kanal feed tawaran) + aksi Terima.
- [ ] Alur order aktif: menuju jemput → tiba → mulai → selesai.
- [ ] Riwayat order driver + detail timeline.
- [ ] **Chat dengan penumpang** — API-nya sudah jadi, kontraknya di `docs/chat_api.md`.
- [ ] Profil: data diri, kendaraan, status verifikasi dokumen.
- [ ] Menampilkan status akun `pending` (menunggu verifikasi admin) tanpa bisa Online.

### Belum termasuk (tulis di README sebagai "berikutnya")

- Driver dengan kendaraan `car` / multi-kendaraan.
- Lampiran chat (bukti foto antar), pesan suara, rating & tip. **Chat teks sendiri sudah
  tersedia** — lihat `docs/chat_api.md`.
- Topup/dompet driver (skema `wallets` saat ini hanya untuk customer).
- WebSocket/realtime channel (lihat catatan di §5).
- Laporan pendapatan mingguan, insentif, kode referal.
- Reset password mandiri via SMS/OTP.

---

## 3. Tech Stack

Gunakan stack yang **sama dengan `customer_app`** agar satu tim bisa saling
menjaga kode (SDK, tema, dan pola networking seragam):

- Flutter stable (SDK `^3.13.2`), Dart null safety, Material 3.
- State management: **Riverpod** (`flutter_riverpod`).
- Routing: **go_router**.
- Networking: **Dio** + interceptor (auth, refresh, retry).
- Model serialization: `json_serializable` + `freezed`.
- Lokasi: `geolocator`, izin: `permission_handler`.
- Maps: `google_maps_flutter` (di balik abstraction layer agar bisa ganti provider).
- Storage aman: `flutter_secure_storage` (token) + `shared_preferences` (preferensi).
- Linting: `flutter_lints`; Testing: unit test + widget test.

Dependency tambahan khas driver (alasan wajib dicatat di PR):

| Paket | Alasan |
| --- | --- |
| `flutter_background_service` (+ `flutter_local_notification`) | Mengirim lokasi driver saat app di background, wajib untuk tracking order aktif. |
| `url_launcher` | Membuka aplikasi peta eksternal untuk navigasi (Google Maps/Waze). |

Hindari menaruh business logic langsung di Widget.

---

## 4. Architecture

Struktur feature-first, selaras dengan `customer_app`:

```text
lib/
├── app/
│   ├── app.dart                 # MaterialApp.router + ProviderScope
│   ├── config/                  # env (API_BASE_URL via --dart-define), feature flag
│   ├── router/                  # go_router + guard (sudah login? status driver?)
│   └── theme/                   # token warna brand, tipografi
├── core/
│   ├── constants/               # radius order, throttle lokasi, status label
│   ├── network/
│   │   ├── api_client.dart      # Dio + interceptors
│   │   ├── auth_interceptor.dart# Bearer + refresh single-flight saat 401
│   │   └── api_error.dart       # mapping envelope error -> exception tipenya
│   ├── models/                  # hasil generate dari json_serializable/freezed
│   ├── repositories/            # auth, driver, order, location
│   ├── storage/                 # secure storage token + prefs
│   ├── location/                # LocationService (permission, stream, throttling)
│   ├── realtime/                # kanal order + kanal feed tawaran, backoff reconnect, lifecycle
│   └── widgets/                 # tombol utama, status badge, empty/error state
├── features/
│   ├── splash/
│   ├── auth/                    # login, logout, force logout saat 401
│   ├── home/                    # peta, toggle online, panel order masuk
│   ├── offers/                  # kartu order masuk + aksi Terima
│   ├── active_order/            # 3 fase: jemput / tiba / perjalanan
│   ├── history/                 # riwayat + detail timeline
│   ├── profile/                 # data diri, kendaraan, status verifikasi
│   └── settings/                # preferensi, keluar
└── main.dart
```

Aturan:

- Widget hanya memanggil controller/provider; tidak ada panggilan Dio langsung di widget.
- Semua request melewati `core/network`; endpoint didefinisikan di satu tempat per fitur.
- Model DTO mengikuti nama field **snake_case persis seperti respons API** (jangan rename diam-diam).

---

## 5. Koneksi Driver ↔ Customer (alur ujung-ke-ujung)

Ini bagian terpenting dari dokumen ini: bagaimana dua aplikasi "saling terhubung".

### 5.1 Diagram alur

```text
CUSTOMER (customer_app)          API (admin_api)                DRIVER (driver_app)
────────────────────────         ─────────────────────          ─────────────────────
POST /api/v1/orders
  header Idempotency-Key   ───▶  createOrder()
  service_type: ojek/motor       status = "pending"
                                 order_events: "Order dibuat"

                                              WS /api/v1/driver/orders/channel
                                              (order.available / order.removed)
                                          ◀─────────────────────────
                                 offer: {order, distance_to_pickup_meters}

GET /api/v1/orders/{id}/track    ◀── snapshot saat sambung ──     POST /api/v1/orders/{id}/accept
  → status: "pending"                                                    │
  → driver: null                            status = "driver_assigned"  │
  → driver_location: null                   driver terisi               ▼

GET /orders/{id}/track (5 dtk)   ◀──────────────────────────  kirim lokasi berkala
  → driver: {name, phone,                            POST /api/v1/driver/location (5 dtk)
     vehicle_type, plate_number}                     ▲
  → driver_location: {lat, lng, ─── terlihat customer │ (sumber: driver.last_lat/lng)
     updated_at}                                     │

                                                                   POST /orders/{id}/arriving
                                 status = "driver_arriving"       (driver_assigned → driver_arriving)
                                 status = "driver_arrived"        POST /orders/{id}/arrive
  → customer melihat "Driver tiba"                                │
                                                                   POST /orders/{id}/start
                                 status = "trip_started"
  → customer melihat "Dalam perjalanan" + lokasi                  │
                                                                   POST /orders/{id}/complete
                                 status = "completed"
                                 (debit ConnectPay + payment)     ─ selesai ─▶ ringkasan
  → customer melihat "Selesai"
```

### 5.2 Tabel status: siapa yang memindahkan

Transisi hanya sah mengikuti `src/types/orders.ts` (satu-satunya sumber kebenaran):

| Dari | Ke | Dilakukan oleh | Endpoint |
| --- | --- | --- | --- |
| `pending` | `searching_driver` | sistem/ops (belum ada pemanggil di kode — order bisa berlama-lama di `pending`) | — |
| `pending` / `searching_driver` / `driver_assigned` | `driver_assigned` | **driver** (accept) / admin (assign) | `POST /orders/{id}/accept` |
| `driver_assigned` | `driver_arriving` | **driver** | `POST /orders/{id}/arriving` **(baru — lihat §9)** |
| `driver_arriving` | `driver_arrived` | **driver** | `POST /orders/{id}/arrive` |
| `driver_arrived` | `trip_started` | **driver** | `POST /orders/{id}/start` atau satu tombol **`POST /orders/{id}/pickup-complete`** (lihat §5.5) |
| `trip_started` | `completed` | **driver** | `POST /orders/{id}/complete` (memicu debit ConnectPay) |
| status apa pun yang boleh batal | `cancelled` | customer / admin | `POST /orders/{id}/cancel`, `POST /api/v1/admin/orders/{id}/cancel` |

Label Indonesia untuk UI (dari `src/lib/order-status.ts`):

`pending` = **Menunggu**, `searching_driver` = **Mencari driver**,
`driver_assigned` = **Driver ditugaskan**, `driver_arriving` = **Driver menuju lokasi**,
`driver_arrived` = **Driver tiba**, `trip_started` = **Dalam perjalanan**,
`completed` = **Selesai**, `cancelled` = **Dibatalkan**.

### 5.3 Kapan server dipanggil (tanpa polling)

**Tidak ada satu pun permintaan berkala.** Semua pembaruan datang dari kanal; endpoint HTTP hanya
dipanggil sebagai reaksi atas aksi pengguna atau atas satu kali sambungan kanal.

| Siapa | Endpoint | Kapan dipanggil |
| --- | --- | --- |
| Penumpang | `GET /api/v1/orders/{id}/track` | sekali saat layar order dibuka, dan sekali setiap kanal tersambung (termasuk setelah putus) |
| Driver (online, tanpa order aktif) | `POST /api/v1/driver/orders/channel-ticket` → WebSocket `/api/v1/driver/orders/channel` | sekali saat toggle online; `order.available`/`order.removed` membawa kartu masuk & keluarnya |
| Driver (online, tanpa order aktif) | `GET /api/v1/driver/orders/available` | **snapshot** sekali saat aplikasi dibuka / kanal tersambung ulang |
| Driver (melapor posisi) | `POST /api/v1/driver/location` | berkala saat ada order aktif: **5 dtk** foreground, **15 dtk** background |
| Driver | `POST /api/v1/driver/availability` | sekali saat user menekan toggle |
| Driver (fase penjemputan) | `GET /api/v1/orders/{id}/route` | sekali saat masuk fase, lalu **hanya** bila `route.computed_at` berubah |
| Driver (pratinjau sebelum ACC) | `GET /api/v1/orders/{id}/route?leg=trip` | sekali saat kartu order dibuka |
| Driver (order aktif) | `GET /api/v1/orders/{id}/channel-ticket` → WebSocket `/orders/{id}/channel` | tiket sekali per percobaan sambung (60 dtk); ping 30 dtk |
| Driver (chat) | `GET /api/v1/orders/{id}/messages` | sekali saat layar chat dibuka, dan sekali setiap kanal tersambung ulang — saat menyambung ulang pakai `?after=<id pesan terakhir>` supaya hanya selisihnya yang diambil |
| Driver (chat) | `POST /api/v1/orders/{id}/messages` | hanya saat pengguna menekan kirim |

Aturan teknis:

- **Tidak boleh ada `Timer.periodic` yang meminta data.** Timer yang sah hanya tiga: heartbeat
  ping, backoff sambung ulang, dan throttle pengiriman lokasi. Daftar order masuk tidak pernah
  "menunggu refresh" — feed tawaran yang mendorongnya.
- **Melapor posisi bukan polling.** `POST /driver/location` mengirim **data baru** yang dihasilkan
  perangkat (lokasi bergerak), bukan pertanyaan "ada yang berubah?". Yang dilarang adalah timer
  yang **membaca** daftar/status berkala.
- `POST /driver/location` dibatasi **240 request/60 detik per driver** — interval 5 dtk jauh di
  bawah batas; jangan kirim lebih dari satu request yang tumpang tindih (single-flight).
- Selalu kirim **satu** update lokasi terbaru, bukan antrean panjang: buang data lokasi lama
  yang belum terkirim (customer hanya butuh posisi terbaru).
- 401 pada endpoint mana pun → hentikan pengiriman, refresh token sekali, lalu lanjut; jangan
  mencoba ulang berkala (itu polling dengan nama lain).

### 5.4 Apa yang saling terlihat

- Customer melihat dari `track`: `driver.name`, `driver.phone`, `driver.vehicle_type`,
  `driver.plate_number`, `driver_location.{lat,lng,updated_at}`.
- Driver melihat dari order/offer: nama customer, alamat jemput/tujuan, jarak, tarif,
  metode pembayaran, kode order.
- **Privasi:** nomor telepon customer **tidak** dikirim pada daftar order masuk
  (endpoint baru di §9 harus mengembalikan hanya `customer.name`); nomor baru terbaca
  setelah order `driver_assigned` lewat `GET /driver/orders/{id}`.

### 5.5 Rute & ikon motor (dokumen lengkap: `docs/route_tracking_flow.md`)

Driver dan penumpang menggambar **garis rute yang sama** karena geometrinya dihitung
dan disimpan server (`orders.pickup_route`, `orders.drop_route`), bukan dihitung di klien.

| Leg | Isi | Kapan dipakai |
| --- | --- | --- |
| `trip` | titik jemput → tujuan | pratinjau sebelum ACC (`?leg=trip`) dan seluruh fase pengantaran |
| `pickup` | titik awal driver → titik jemput | fase penjemputan (`driver_assigned`…`driver_arrived`) |

Tanpa query `leg`, server memilih dari status order. Rute **dibekukan**: titik awal leg
`pickup` diambil dari posisi driver saat ACC, jadi garisnya tidak berubah-ubah saat driver
bergerak. `route.cached = true` berarti geometri lama dipakai ulang (normal).

`progress` (dikirim bersama `route` maupun `track`) yang dipakai UI:

- `progress.snapped` → letak **ikon motor** (posisi driver yang sudah ditempelkan ke garis;
  jangan pakai `driver_location` mentah agar ikon tidak keluar dari jalan).
- `progress.bearing_degrees` → rotasi ikon (0° = utara).
- `progress.remaining_meters`, `progress.eta_seconds`, `progress.ratio` → sisa jarak, ETA, progress bar.

Aturan pengambilan rute: ambil geometri **sekali** (`include_route=true`), panggilan berikutnya
pakai `include_route=false` dan pertahankan polyline yang sudah ada; ganti polyline hanya
bila `route.leg` atau `route.computed_at` berubah. Animasi ikon: interpolasi dari posisi
lama ke `progress.snapped` baru selama ±1 detik supaya halus.

**Tombol "sudah sampai"** (`POST /api/v1/orders/{id}/pickup-complete`) menggantikan dua aksi
terpisah: server menulis `driver_arriving → driver_arrived → trip_started` sekaligus
(idempoten). Dua-tombol (`arriving` → `arrive` → `start`) tetap sah bila UI memilih itu.

**Realtime tanpa polling sama sekali.** Server menyediakan kanal WebSocket per order
(Durable Object) — kontrak & aturan reconnect ada di `docs/realtime_channel.md`:

- `POST /orders/{id}/channel-ticket` (peran driver juga boleh) → `{ url, ticket, heartbeat_seconds }`.
- Sambung `GET {url}?ticket=…`; event: `ready`, `order.status`, `driver.location`
  (`driver_location` + `route` tanpa geometri + `progress`), `pong`.
- Setelah tersambung (dan setiap kali tersambung ulang) panggil `track` **sekali** sebagai
  snapshot — kanal tidak menyimpan riwayat event. Tidak ada permintaan berkala dalam keadaan
  apa pun.
- Putus/tidak tersedia → sambung ulang dengan backoff 1→2→5→15→30 dtk sambil meminta tiket
  baru (TTL tiket 60 dtk). **Tidak ada fallback polling**: layar menampilkan keadaan menyambung
  ulang, dan snapshot diambil sekali lagi begitu tersambung.
- Daftar order masuk punya kanal sendiri: feed tawaran (`docs/realtime_channel.md` §2.2b) —
  satu kanal per driver, kuncinya `driver:{id}:offers`.

---

## 6. Autentikasi Driver (telepon + password)

Keputusan desain: **driver masuk dengan nomor telepon + password**.

> **Diubah 30 Sep 2026 (D11).** Semula akun driver hanya dibuat admin, sehingga aplikasi tidak
> memuat registrasi. Atas permintaan pengguna, driver kini boleh **mendaftar sendiri** dari
> aplikasi (`POST /api/v1/driver/auth/register`: nama, telepon, sandi, plat motor). Akun baru
> berstatus `pending` dan sesinya langsung diberikan, lalu router menahannya di layar menunggu
> verifikasi — di sanalah unggah KTP/SIM/STNK tersedia. Kendaraannya dipatok `motor`.
> Endpoint lama (`login`, `logout`, `me`) tidak berubah.

### 6.1 Hal yang harus disiapkan backend (lihat daftar lengkap §9)

1. Kolom baru: `drivers.password_hash text` (format sama dengan customer/admin,
   `pbkdf2-sha256$<iter>$<salt>$<hash>` dari `src/lib/auth/password.ts`).
   **Penting:** batasi 100.000 iterasi — runtime Cloudflare menolak iterasi di atas itu.
2. `POST /api/v1/driver/auth/login`
3. `POST /api/v1/auth/refresh` dan `POST /api/v1/auth/logout` **sadar realm driver**
   (saat ini keduanya hanya melayani `subjectType: 'customer'`).
4. `GET /api/v1/driver/me`

### 6.2 Kontrak login

```http
POST /api/v1/driver/auth/login
Content-Type: application/json

{ "phone": "081298765401", "password": "rahasia123" }
```

```jsonc
// 200
{
  "data": {
    "driver": {
      "id": "uuid",
      "name": "Eko Saputra",
      "phone": "081298765401",
      "vehicle_type": "motor",
      "plate_number": "D 1234 ABC",
      "status": "active",          // pending | active | suspended
      "is_online": false,
      "last_seen_at": "2026-09-28T10:00:00.000Z",
      "created_at": "2026-09-01T08:00:00.000Z"
    },
    "access_token": "eyJhbGciOi...",
    "refresh_token": "base64url-32-bytes",
    "expires_in": 900               // 15 menit
  },
  "meta": { "request_id": "req_..." }
}
```

Error:

| Kode | Status | Arti / tindakan UI |
| --- | --- | --- |
| `VALIDATION_ERROR` | 400 | Form belum lengkap — tampilkan pesan field |
| `LOGIN_FAILED` | 401 | "Nomor telepon atau kata sandi salah" |
| `ACCOUNT_LOCKED` | 429 | 5× gagal berturut-turut — tampilkan sisa waktu |
| `RATE_LIMITED` | 429 | 10 percobaan/menit/IP — ikuti header `Retry-After` |
| `STAFF_INACTIVE` varian driver (`DRIVER_SUSPENDED`/`DRIVER_NOT_ACTIVE`) | 403/409 | Akun ditangguhkan — arahkan ke layar "Hubungi admin" |
| `INTERNAL_ERROR` | 500 | Retry dengan backoff |

### 6.3 Refresh & logout

```http
POST /api/v1/auth/refresh                 // sama seperti customer, tapi mendukung subjectType driver
{ "refresh_token": "..." }
→ 200 { "data": { "access_token", "refresh_token", "expires_in": 900 } }
```

- **Rotasi:** refresh token lama dicabut saat dipakai (perilaku `refreshCustomerSession`).
  Karena itu refresh harus **single-flight** ( satu goroutine/tunggangan untuk beberapa
  request 401 yang bersamaan ) — kalau tidak, request bisa saling menggagalkan.
- Refresh token disimpan di `flutter_secure_storage`, access token boleh di memori.
- `POST /api/v1/driver/auth/logout` body `{ "refresh_token": "..." }` → `204`.
  Logout juga dilakukan lokal saat menerima `401 UNAUTHENTICATED` berulang setelah refresh gagal.

### 6.4 Header & realm

- Semua endpoint driver: `Authorization: Bearer <access_token>`.
- Token driver beraudience `connect-driver` dan `role: "driver"`. Token customer
  (`connect-mobile`) **ditolak** `401 UNAUTHENTICATED` — jangan pernah memakai token customer
  di aplikasi ini.
- Access token 15 menit: segarkan berdasarkan waktu + reaktif terhadap 401, jangan menunggu kadaluarsa.

---

## 7. API Layer

### 7.1 Bentuk respons (envelope) — sama untuk semua endpoint

```jsonc
// Sukses
{ "data": { }, "meta": { "request_id": "req_..." } }

// Daftar (list)
{ "data": [ ], "meta": { "request_id": "req_...", "next_cursor": "abc|123", "has_more": true } }

// Gagal
{ "error": { "code": "ORDER_TAKEN", "message": "...", "details": {} },
  "meta": { "request_id": "req_..." } }
```

- `429` selalu membawa header **`Retry-After`** (detik).
- Klien **wajib bercabang pada `error.code`**, tidak pernah pada `message` (pesan bisa berubah).

### 7.2 Endpoint yang SUDAH ADA dan dipakai aplikasi driver

Base URL: `--dart-define=API_BASE_URL=https://connect-admin.faisaldwiki69.workers.dev` (dev).

| # | Endpoint | Auth | Body / Query | Sukses | Catatan |
| --- | --- | --- | --- | --- | --- |
| 1 | `POST /api/v1/driver/availability` | driver | `{ is_online: bool, lat?: number, lng?: number }` | `200` `data: DriverDTO` | Menyala/mati online sekaligus menaruh posisi awal. `409 DRIVER_NOT_ACTIVE` bila `status != "active"` |
| 2 | `POST /api/v1/driver/location` | driver | `{ lat, lng }` | `204` no content | Rate limit **240/60 dtk** per driver |
| 3 | `POST /api/v1/orders/{id}/accept` | driver | — | `200` `data: OrderDetailDTO` | Lihat guard di bawah |
| 4 | `POST /api/v1/orders/{id}/arriving` | driver | — | `200` `data: OrderDetailDTO` | **Endpoint baru (§9)** — `driver_assigned → driver_arriving` |
| 5 | `POST /api/v1/orders/{id}/arrive` | driver | — | `200` `data: OrderDetailDTO` | `driver_arriving → driver_arrived` |
| 6 | `POST /api/v1/orders/{id}/start` | driver | — | `200` `data: OrderDetailDTO` | `driver_arrived → trip_started` |
| 7 | `POST /api/v1/orders/{id}/complete` | driver | — | `200` `data: OrderDetailDTO` | `trip_started → completed`, debit ConnectPay terjadi di sini |
| 8 | `GET /api/v1/orders/{id}/route` | driver/customer | `?leg=pickup\|trip&include_route=true\|false` | `200` `data: { route, progress }` | Rute + posisi motor (§5.5). Tanpa `leg` server memilih dari status. `422 ROUTE_UNAVAILABLE` bila posisi driver belum ada; `404` bila bukan order driver ini |
| 9 | `POST /api/v1/orders/{id}/pickup-complete` | driver | — | `200` `data: OrderDetailDTO` | Tombol **"sudah sampai"**: `driver_assigned/driver_arriving → driver_arrived → trip_started` (idempoten) |
| 10 | `POST /api/v1/orders/{id}/channel-ticket` | driver/penumpang | — | `200` `data: { url, ticket, expires_in_seconds, heartbeat_seconds, protocol_version }` | Tiket kanal realtime (60 dtk); `404` bila driver belum ditugaskan ke order itu |
| 11 | `GET /api/v1/orders/{id}/channel` | driver/penumpang | `?ticket=` (atau header `x-channel-ticket`) | `101` WebSocket | Kanal realtime: event `ready`/`order.status`/`driver.location`/`chat.message`/`chat.read`/`pong` (`docs/realtime_channel.md`) |
| 12 | `GET /api/v1/orders/{id}/messages` | driver/penumpang | `?limit=&cursor=&after=` | `200` `data: ChatMessageDTO[]` + `meta.next_cursor/has_more` | Riwayat chat (§**docs/chat_api.md**). Juga menandai pesan lawan bicara sebagai sudah dibaca |
| 13 | `POST /api/v1/orders/{id}/messages` | driver/penumpang | `{ body }` (1–500 karakter) | `201` `data: ChatMessageDTO` | Kirim pesan. `409 ORDER_DRIVER_NOT_ASSIGNED` sebelum ada driver, `409 CHAT_CLOSED` setelah perjalanan selesai, `429 RATE_LIMITED` (30 pesan/menit) |

Guard `accept` (urutan pemeriksaan di `driverAcceptOrder`):

| Kode | Status | Pesan | UI driver |
| --- | --- | --- | --- |
| `DRIVER_NOT_ACTIVE` | 409 | Akun driver belum aktif | Kunci aksi Terima + arahkan ke layar verifikasi |
| `NOT_FOUND` | 404 | Order tidak ditemukan | Hapus kartu dari daftar |
| `ORDER_TAKEN` | 409 | Order sudah diambil driver lain | Hapus kartu + toast "Kecepatan, sudah diambil" |
| `ORDER_INVALID_STATUS` | 409 | Order sudah tidak bisa diambil | Refresh daftar |

Guard aksi `arrive/start/complete` (driverCanActOnOrder): order tidak ada **atau bukan milik
driver ini** → `404 NOT_FOUND` (sengaja 404 supaya tidak bocor), transisi tidak sah →
`409 ORDER_INVALID_STATUS`.

> **Catatan bug yang harus diperbaiki backend (§9):** endpoint `arrive` saat ini memanggil
> `transitionOrder(..., 'driver_arrived')` langsung dari `driver_assigned`, padahal daftar
> transisi mengizinkan `driver_assigned → driver_arriving` saja. Tanpa endpoint `arriving`,
> aksi "Tiba" selalu `409`.

### 7.3 Endpoint BARU yang wajib dibuat untuk aplikasi driver

| # | Endpoint | Method | Auth | Tujuan |
| --- | --- | --- | --- | --- |
| A | `/api/v1/driver/auth/login` | POST | publik | Masuk (§6.2) |
| B | `/api/v1/driver/auth/logout` | POST | driver | Keluar |
| C | `/api/v1/driver/me` | GET | driver | Profil + status verifikasi saat dibuka app |
| D | `/api/v1/driver/orders/available` | GET | driver | Snapshot daftar order masuk (dipanggil sekali per sambungan, bukan berkala) |
| E | `/api/v1/driver/orders` | GET | driver | Order aktif + riwayat milik driver |
| F | `/api/v1/driver/orders/{id}` | GET | driver | Detail order milik driver (restore setelah app dibuka ulang) |
| G | `/api/v1/orders/{id}/arriving` | POST | driver | Transisi `driver_assigned → driver_arriving` |
| H | `/api/v1/orders/{id}/route` | GET | driver/customer | Rute peta + `progress` ikon motor (§5.5) |
| I | `/api/v1/orders/{id}/pickup-complete` | POST | driver | Tombol "sudah sampai" → `trip_started` sekali tekan |
| J | `/api/v1/orders/{id}/channel-ticket` + `/channel` | POST/WS | driver/customer | Kanal realtime WebSocket (Durable Object) — `docs/realtime_channel.md` |

**D — daftar order masuk**

```http
GET /api/v1/driver/orders/available?lat=-6.914&lng=107.601&radius_meters=5000&limit=20
Authorization: Bearer <driver token>
```

Filter wajib di server (dasar: `listAvailableOrdersForDrivers` yang sudah ada):

- `status IN ('pending', 'searching_driver')` dan `driver_id IS NULL`.
- `service_type` harus sesuai jenis kendaraan driver (`drivers.vehicle_type`): driver motor melihat `ojek`/`motor`, driver mobil melihat `car`. Peta layanan↔kendaraan ada di `src/types/orders.ts` (`SERVICE_VEHICLE_TYPE`), dan penawaran gelombang/siaran memakai aturan yang sama supaya tidak ada dua definisi.
- Driver `status = 'active'`, kalau tidak → `409 DRIVER_NOT_ACTIVE`.
- Urutkan jarak titik jemput ke posisi driver, batasi `radius_meters` (default 5000, maks 20000),
  `limit` default 20, maks 50.
- Objek order memakai `OrderDTO` **kecuali** `customer` hanya berisi `{ "id", "name" }`
  (tanpa `phone`, lihat §5.4).

Contoh respons:

```jsonc
{
  "data": [
    {
      "id": "uuid", "code": "ORD-2026-0007", "status": "pending",
      "service_type": "ojek",
      "customer": { "id": "uuid", "name": "Ayu Lestari" },
      "driver": null,
      "pickup": { "address": "Pasteur Hyper Point, Jl. Dr. Djunjunan", "lat": -6.893693, "lng": 107.582257 },
      "drop":   { "address": "Jl. Riau, Bandung Wetan", "lat": -6.903444, "lng": 107.618221 },
      "distance_meters": 4115,
      "fare": 32575, "discount": 0, "total": 32575,
      "voucher_code": null, "payment_method": "cash",
      "cancel": null,
      "allowed_next_statuses": ["searching_driver", "cancelled"],
      "can_cancel": true,
      "created_at": "2026-09-28T10:00:00.000Z",
      "updated_at": "2026-09-28T10:00:00.000Z",
      "distance_to_pickup_meters": 1250
    }
  ],
  "meta": { "request_id": "req_...", "next_cursor": null, "has_more": false }
}
```

**E — daftar order driver (aktif + riwayat)**

```http
GET /api/v1/driver/orders?status=trip_started&cursor=<opsional>&limit=20
```

- `status` opsional (multi? cukup satu nilai `OrderStatus`; tanpa `status` = semua milik driver).
- Dasar implementasi: `findOrdersOwnedByDriver(driverId, statuses)` + kursor seperti `listOrders`.
- `401` bila token invalid.

**F — detail order driver**

```http
GET /api/v1/driver/orders/{id}
→ 200 data: OrderDetailDTO   // sama seperti respons aksi accept/arrive/...
→ 404 NOT_FOUND              // order tidak ada atau bukan milik driver
```

`OrderDetailDTO` = `OrderDTO` + `timeline: OrderEventDTO[]` + `notes: OrderNoteDTO[]`
dipakai untuk merender layar aktif dan riwayat.

### 7.4 Endpoint customer (referensi — untuk memastikan kedua aplikasi terhubung)

| Endpoint | Kegunaan bagi driver |
| --- | --- |
| `POST /api/v1/orders` (header **`Idempotency-Key` wajib**, rate 20/menit) | Sumber order masuk. Order lahir dengan `status: "pending"` |
| `GET /api/v1/orders/{id}/track` (customer, snapshot) | Membaca `driver_location` yang dikirim aplikasi driver |
| `POST /api/v1/orders/{id}/cancel` (customer, `Idempotency-Key`) | Order bisa dibatalkan customer kapan pun sebelum `completed` → feed tawaran mengirim `order.removed`, jadi kartunya hilang tanpa menunggu apa pun |
| `POST /api/v1/admin/orders/{id}/assign` | Admin menugaskan driver → order langsung `driver_assigned`, jadi **harus tampil sebagai "Order aktif"** di aplikasi (endpoint F) |

### 7.5 Model data server (dari `src/server/dto.ts`)

```text
DriverDTO    { id, name, phone, vehicle_type, plate_number, status, is_online, last_seen_at, created_at }
OrderDTO     { id, code, status, service_type, customer, driver, pickup, drop, distance_meters,
               fare, discount, total, voucher_code, payment_method, cancel,
               allowed_next_statuses, can_cancel, created_at, updated_at }
OrderDetail  = OrderDTO + timeline[] + notes[]
track        { order_id, status, driver: OrderDriverDTO|null,
               driver_location: {lat,lng,updated_at}|null,
               route: OrderRouteDTO|null, progress: RouteProgressDTO|null,
             }
OrderRouteDTO{ order_id, status, leg: "pickup"|"trip", label, provider: "osm"|"fallback",
               origin, destination, distance_meters, duration_seconds,
               computed_at, cached, points: RoutePoint[]|null,
               geometry: {type:"LineString",coordinates:[[lng,lat],…]}|null }
RouteProgress{ index, snapped: RoutePoint, traveled_meters, remaining_meters,
               ratio, bearing_degrees, eta_seconds }
RoutePoint   { lat, lng }
```

Semua angka rupiah adalah `int` (tanpa desimal). Waktu selalu ISO 8601 UTC.

---

## 8. Data Models (Dart)

```dart
enum OrderStatus {
  pending, searchingDriver, driverAssigned, driverArriving,
  driverArrived, tripStarted, completed, cancelled,
}

enum VehicleScope { motor, car } // server yang mencocokkan, bukan klien

class DriverProfile {
  final String id, name, phone, vehicleType, plateNumber;
  final String status;      // pending | active | suspended
  final bool isOnline;
  final DateTime? lastSeenAt;
}

class TokenSession {
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt; // dari expires_in
}

class OfferOrder {          // isi dari GET /driver/orders/available
  final String id, code;
  final OrderStatus status;
  final String serviceType; // ojek | motor (filter luar: jangan tampilkan 'car')
  final PartyRef customer;  // {id, name} saja
  final GeoPoint pickup, drop;
  final int distanceMeters, total;
  final String paymentMethod;
  final int distanceToPickupMeters;
  final DateTime createdAt;
}

class ActiveOrder { ... }   // OrderDetailDTO + turunan: fase (jemput/tiba/perjalanan)
class HistoryEntry { ... }  // ringkasan untuk list riwayat
```

Aturan parsing:

- Field `snake_case` → konstruktor JSON eksplisit (jangan `@JsonKey(name:)` tersembunyi
  di banyak tempat; satu file model per entitas).
- `status` di-`switch` **eksaustif**; status tak dikenal → state aman "Muat ulang"
  dan catat ke log, jangan crash.
- Uang: `int`, formatkan dengan `NumberFormat.currency(locale: 'id_ID', symbol: 'Rp')`.

---

## 9. Backend Tasks — status implementasi

Semua butir wajib (1–7) sudah dikerjakan di `admin_api` dan diverifikasi live di
`https://connect-admin.faisaldwiki69.workers.dev` (28 Sep 2026).

| # | Tugas | Status | Realisasi |
| --- | --- | --- | --- |
| 1 | Migration `drivers.password_hash` | ✅ | `drizzle/0001_drivers_password_hash.sql`; seed menyetel hash PBKDF2 100.000 iterasi untuk 4 driver |
| 2 | `POST /api/v1/driver/auth/login` | ✅ | `src/pages/api/v1/driver/auth/login.ts` + `loginDriver()`; nomor dinormalisasi (`+62`/`62`/`0`), rate limit 10/menit/IP, kunci 5× gagal, `pending` boleh masuk, `suspended` → `403 DRIVER_SUSPENDED` |
| 3 | Refresh/logout sadar realm | ✅ | `refreshSession()` melayani customer + driver (rotasi token); endpoint `POST /api/v1/auth/refresh` dipakai bersama; logout driver `POST /api/v1/driver/auth/logout` hanya mencabut token miliknya sendiri |
| 4 | `GET /api/v1/driver/me` | ✅ | `DriverDetailDTO` — profil, dokumen + status verifikasi, ringkasan order selesai/batal |
| 5 | `GET /api/v1/driver/orders/available` | ✅ | Radius (default 5 km, maks 20 km) diurut jarak, `service_type IN ('ojek','motor')`, customer hanya `{id, name}`, tambahan `distance_to_pickup_meters` |
| 6 | `GET /api/v1/driver/orders` + `/driver/orders/{id}` | ✅ | `listOrders({ scopeDriverId })` + `driverCanActOnOrder` (404 untuk order driver lain) |
| 7 | `POST /api/v1/orders/{id}/arriving` | ✅ | Menutupi bug `arrive` yang melompati `driver_arriving` |
| 8 | Rute & tracking realtime (`route`, `pickup-complete`, `track` + geometri) | ✅ | Migration `drizzle/0002_orders_route_snapshots.sql` (`orders.pickup_route`, `orders.drop_route`); klien OSRM `src/lib/routing.ts`; service `src/server/route.service.ts`; dokumen `docs/route_tracking_flow.md`; verifikasi `scripts/check-route-flow.sh` |
| 9 | Opsional: ganti password driver, auto `searching_driver` | ⏳ | Belum dikerjakan |

### Temuan operasional yang mempengaruhi klien

1. **CSRF ditangani middleware sendiri** (`src/middleware.ts`, `security.checkOrigin: false`).
   `checkOrigin` bawaan Astro menolak **semua POST tanpa header `content-type`** — padahal
   aksi driver (`accept`, `arriving`, `arrive`, `start`, `complete`) dikirim tanpa body,
   sehingga aplikasi native kena `403`. Aturan baru: request non-GET yang **membawa** header
   `Origin` wajib same-origin; request **tanpa** `Origin` (klien native Flutter/curl) diizinkan.
   Browser tetap terlindungi karena browser selalu mengirim `Origin` pada POST.
   → Aplikasi Flutter tidak perlu menambah header apa pun.
2. **Cache Hyperdrive dimatikan** (`wrangler hyperdrive update <id> --caching-disabled`).
   Bawaannya meng-cache SELECT 60 detik + SWR 15 detik, sehingga read-after-write basi:
   `accept` sukses di database tetapi responsnya membawa status lama. Aplikasi ini penuh
   read-after-write (login, sesi, mesin status order), jadi caching tidak dipakai.
3. Skrip `scripts/issue-driver-token.ts` dihapus — sudah ada login resmi; uji manual cukup
   dengan `POST /api/v1/driver/auth/login`.

### Bukti verifikasi live

- Login `+62…` → 200 (token audience `connect-driver`); salah password → `401 LOGIN_FAILED`;
  driver suspended → `403 DRIVER_SUSPENDED`; tanpa token → `401 UNAUTHENTICATED`.
- `/driver/me` → 200, dokumen ktp/sim/stnk terverifikasi.
- `/driver/orders/available`: radius 20 km → 1 order (ojek, 2.426 m ke jemput, tanpa
  `customer.phone`); radius 100 m → 0; order `car` tidak pernah muncul.
- Alur penuh `accept → arriving → arrive → start → complete` → 200 berurutan dengan
  read-after-write konsisten; `arrive` kedua → `409 ORDER_INVALID_STATUS`;
  detail order milik driver lain → `404`.
- Interop: `GET /api/v1/orders/{id}/track` (customer) menampilkan `driver.name` +
  `driver.plate_number` + `driver_location`, dan statusnya ikut berubah sampai `completed`.
- Refresh driver → 200 (token lama dicabut), logout → 204, refresh token bekas → `401`.
- CSRF: POST lintas-origin → 403; form tanpa `Origin` → lolos (klien native);
  `astro check` 0 error, `eslint` bersih, `vitest` 76/76.

**Flow rute & tracking (29 Sep 2026, `scripts/check-route-flow.sh` — 11 bagian, semua lolos):**

- Pratinjau sebelum ACC: `route?leg=trip` → `provider=osm`, 229 titik, 7.458 m, 338 dtk.
- Setelah `accept`: leg otomatis `pickup`, `origin` = posisi driver saat ACC, `destination` = titik jemput.
- Geometri dibekukan: `computed_at` tetap sama setelah driver bergerak (`cached=true`),
  sementara `progress.traveled_meters` bertambah 0 m → 916 m.
- Peta penumpang (`track`) menerima `route` + `progress` yang sama; `include_route=false`
  menghilangkan `points`/`geometry` tapi tetap mengirim `progress`.
- `pickup-complete` → `trip_started` dengan urutan event `driver_arriving, driver_arrived, trip_started`;
  panggilan ulang tetap `200`; setelah `completed` → `409 ORDER_INVALID_STATUS`.
- Saat pengantaran kedua aplikasi memakai `leg=trip` dengan `computed_at` identik;
  driver di tengah rute → `ratio=0,51`, sisa 3.668 m dari 7.458 m, ETA 166 dtk.
- Batas akses: tanpa token → `401`; penumpang lain → `404`.
- Temuan tambahan: `nextOrderCode()` diperbaiki karena order baru bisa bertabrakan dengan
  kode hasil `db:seed` (`500 INTERNAL_ERROR`) — lihat `docs/route_tracking_flow.md` §8.

---

## 10. Screens & Navigation

Bottom navigation 3 tab: **Beranda**, **Riwayat**, **Profil**.

### 10.1 Splash

Cek token di secure storage → refresh bila mendekati kadaluarsa → arahkan ke login / beranda.
Tampilkan `GET /driver/me` untuk state `pending` (layar tunggu verifikasi).

### 10.2 Login

- Field: nomor telepon (regex `^(\+62|62|0)8[1-9][0-9]{6,11}$`), kata sandi (min 8), tombol **Masuk**.
- State: idle / submitting (tombol nonaktif + spinner) / error inline per `error.code`
  (`LOGIN_FAILED`, `ACCOUNT_LOCKED` dengan hitung mundur, `RATE_LIMITED` + `Retry-After`).
- Ada tautan **Daftar sekarang** ke layar registrasi (`/register`); pendaftaran mandiri dijelaskan
  di §6 (diubah 30 Sep 2026).

### 10.3 Beranda (inti aplikasi)

- Peta (`google_maps_flutter`) dengan posisi driver sebagai marker; panah mengikuti heading GPS.
- **Kartu order masuk**: tampilkan rute penumpang sebagai pratinjau agar driver bisa menilai
  sebelum menerima — `GET /orders/{id}/route?leg=trip` (fetch sekali per kartu, bukan berkala),
  plus `distance_to_pickup_meters`, tarif, dan metode bayar.
- **Kartu status**: chip `Online` / `Offline` + sakelar. Saat Online: minta izin lokasi dulu
  (penolakan → panel edukasi + tombol ke pengaturan).
- **Panel order masuk** (hanya saat Online & tanpa order aktif): daftar `OfferOrder`
  sebagai kartu di atas peta — kode order, nama customer, jarak ke jemput, jarak total,
  tarif, metode bayar (tag `Cash`/`ConnectPay`), dan countdown umur order.
  Tombol **Terima** → `POST /orders/{id}/accept` (nonaktifkan tombol selama request;
  `409 ORDER_TAKEN`/`ORDER_INVALID_STATUS` → hapus kartu + SnackBar).
- **Keadaan kosong**: "Belum ada order di sekitar" + tips (perluas radius/online).
- Jika `status == 'pending'` → ganti isi beranda dengan **layar menunggu verifikasi**
  (dokumen KTP/SIM/STNK menunggu persetujuan) dan sakelar online dinonaktifkan.
- Jika `status == 'suspended'` → layar "Akun ditangguhkan" + tombol keluar.

### 10.4 Order aktif — 3 fase (satu rute `/active-order`)

**Fase A — Menuju titik jemput**

- Peta menggambar **polyline rute dari server** (`GET /orders/{id}/route`, leg otomatis `pickup`)
  dan menaruh **ikon motor** di `progress.snapped` (lihat §5.5); tombol **Buka di Google Maps**
  memakai `url_launcher` untuk navigasi suara.
- Info customer: nama, **telepon** (tombol telpon), alamat jemput/tujuan, tarif, metode bayar.
- Tombol aksi: **"Saya dalam perjalanan"** → `POST /orders/{id}/arriving`,
  lalu tombol berubah menjadi **"Sudah sampai"** → `POST /orders/{id}/pickup-complete`
  (satu tekan: `driver_arrived` + pengantaran langsung dimulai).
- Status ikon sesuai server (`driver_assigned` → "Driver ditugaskan", `driver_arriving` → "Driver menuju lokasi").

**Fase B — Menunggu penumpang**

- Bila UI memilih alur dua tombol: setelah `driver_arrived`, tombol **"Mulai perjalanan"**
  → `POST /orders/{id}/start`. Dengan `pickup-complete` (Fase A), fase ini dilewati.
- Timer tunggu (opsional) — jangan batalkan order sendiri (v1: pembatalan hanya customer/admin).

**Fase C — Dalam perjalanan** (`trip_started`)

- Leg rute otomatis berganti ke `trip` (titik jemput → tujuan): ganti polyline saat
  `route.leg`/`route.computed_at` berubah, tetap gerakkan ikon motor dari `progress.snapped`.
- Peta menuju drop + `progress.remaining_meters`/`eta_seconds`; tombol **"Selesai"** → `POST /orders/{id}/complete`
  → tampilkan **ringkasan**: kode order, tarif, diskon, total, metode bayar,
  status pembayaran (`completed` = ConnectPay terdebit).
- Tombol **"Order berikutnya"** → kembali ke Beranda; kanal feed tawaran sudah menyala lagi
  (kartu order baru datang sendiri).

Setiap aksi: optimistik nonaktifkan tombol, tampilkan spinner di tombol, tangani
`409 ORDER_INVALID_STATUS` dengan **refresh state dari server** (jangan menebak).

### 10.5 Riwayat

- Filter chip: Semua / Selesai / Dibatalkan; list kartu (kode, tanggal, rute, total, badge status).
- Infinite scroll memakai `next_cursor`/`has_more`.
- Detail → `GET /driver/orders/{id}` + timeline (`actor_name`, `note`, waktu).

### 10.6 Profil

- Data diri, kendaraan (jenis: **motor**, nomor polisi), status akun + artinya.
- Daftar dokumen & status verifikasi (dari `GET /driver/me`).
- Tombol **Keluar** (konfirmasi → logout → hapus token → ke Login).

### 10.7 Settings

Preferensi (jarak km/mi, notifikasi order), versi aplikasi, kebijakan privasi.

---

## 11. State Management & Polling

Provider utama (Riverpod):

```text
authProvider        AsyncNotifier<TokenSession?>  # login, refresh, logout, force-logout
driverProvider      AsyncNotifier<DriverProfile?> # /driver/me, diperbarui oleh availability
availabilityProvider Notifier<bool>               # state online lokal + sinkron ke server
offerProvider       StreamProvider<List<OfferOrder>>   # kanal feed tawaran + snapshot /driver/orders/available
activeOrderProvider AsyncNotifier<ActiveOrder?>   # accept/arrive/start/complete/restore
historyProvider     AsyncNotifier<Page<HistoryEntry>>  # kursor
locationProvider    StreamProvider<GeoPoint>      # geolocator + throttling 5 dtk
channelProvider     StreamProvider<ChannelEvent>  # WebSocket /orders/{id}/channel (order aktif)
```

Aturan:

- `offerProvider` aktif **hanya** jika `isOnline && activeOrder == null && appResumed`.
- `locationProvider` aktif jika `isOnline || activeOrder != null`.
- `channelProvider` aktif saat ada order aktif: minta tiket → sambung → `track` sekali
  sebagai snapshot → terapkan event `order.status`/`driver.location`. Saat socket tidak
  tersambung, hanya sambung ulang dengan backoff (tanpa `track` berkala) — lihat §5.5 & §5.3.
- Semua aksi order lewat satu `OrderRepository` yang me-return `OrderDetailDTO` — provider
  mengganti state dari response (server adalah sumber kebenaran), bukan patch lokal.
- Saat menerima `401` → interceptor refresh (single-flight) → ulangi request; refresh gagal →
  `authProvider` logout → router ke `/login`.
- Saat app kembali dari background: panggil `GET /driver/orders/{id}` (atau daftar aktif)
  untuk menyinkronkan status — bisa saja order dibatalkan customer selama app tidur.

---

## 12. Lokasi & Background

- Foreground: stream `geolocator` `desiredAccuracy: high`, kirim **setiap 5 dtk** (bukan setiap
  perubahan koordinat) dengan aturan: kirim jika jarak ≥ 10 m **atau** 5 dtk sudah lewat.
- Background: `flutter_background_service` + izin `ACCESS_FINE_LOCATION` (Android)
  / `location when in use + always` (iOS), interval 15 dtk, wajib ada notifikasi persisten
  yang menjelaskan fungsinya.
- Kirim hanya saat ada koneksi; **jangan menumpuk antrean** — buang posisi lama,
  kirim yang terbaru (server hanya menyimpan `last_lat/lng`).
- Izin lokasi ditolak saat Online: kembalikan status ke Offline agar customer tidak
  melihat driver "mundur" di peta.

---

## 13. Loading / Empty / Error / Offline

Tiga state wajib di setiap layar yang memuat data:

- **Loading**: skeleton (list, kartu) — jangan spinner kosong.
- **Empty**: `OfferOrder` kosong → "Belum ada order di sekitar"; riwayat kosong → "Belum ada perjalanan".
- **Error**: panel dengan pesan + tombol **Coba lagi**; bedakan `no internet`
  (banner offline di atas) vs error API (ikut `error.code`).

Aturan offline:

- Aksi **Terima/Selesai/Mulai** tidak boleh dianggap sukses tanpa respons server.
- Saat offline: putuskan kanal, tampilkan banner, sambung kembali saat jaringan pulih
  (snapshot sekali setelah tersambung).
- Form tidak ada di aplikasi ini selain login (input telepon boleh disimpan lokal, password tidak).

---

## 14. Security

- Token hanya di `flutter_secure_storage`; **jangan** mencetak token/refresh ke log rilis.
- Jangan simpan password (termasuk "ingat saya" yang menyimpan plaintext).
- `Authorization` selalu dari memori; header lain tidak mengandung data pribadi.
- Jangan menampilkan data customer (telepon) di notifikasi push yang muncul di lock screen (v1 belum ada push — bila ditambahkan, waspadai ini).
- Sertakan `X-Request-Id` hanya jika server memberikannya; jangan mengandalkan nilainya.
- Rilis Android: `minSdk` mengikuti `customer_app`; jangan menonaktifkan network security config.
- Skrip lokal (`bun run driver:token`) untuk pengujian saja — **tidak** pernah masuk aplikasi.

---

## 15. Theme & Visual

- Samakan token warna dengan `customer_app` (warna utama brand, sudut kartu, bayangan lembut,
  font system). Tarik dari shared design token bila ada; kalau belum, salin dari
  `customer_app/lib/app/theme`.
- Warna status order mengikuti makna: abu = menunggu, oranye = mencari, biru = menuju/tiba,
  hijau = selesai, merah = dibatalkan.
- Area sentuh minimal 44×44 dp; tombol aksi utama (Terima/Mulai/Selesai) selalu di posisi
  jangkau jempol (bawah layar) dan lebar penuh.
- Ikuti preferensi sistem (terang/gelap) dan skala teks OS (hingga 1.3× tanpa terpotong).

---

## 16. Screen Routes

| Rute | Layar | Guard |
| --- | --- | --- |
| `/splash` | Splash / pengecekan sesi | — |
| `/login` | Login telepon + password | hanya bila belum login |
| `/pending` | Menunggu verifikasi admin | `status == 'pending'` |
| `/` | Beranda (peta + order masuk) | login |
| `/active-order/:id` | Order aktif 3 fase | login + order aktif |
| `/history` | Riwayat | login |
| `/history/:id` | Detail riwayat + timeline | login |
| `/profile` | Profil | login |
| `/settings` | Pengaturan | login |

---

## 17. Development Phases

### Phase 1 — Fondasi
Init project (`flutter create`), folder struktur §4, `analysis_options`, tema, router + guard,
`ApiClient` (Dio, envelope decode, `ApiException{code,status,details,requestId}`).

### Phase 2 — Auth
Endpoint login/refresh/logout sesuai §6, secure storage, interceptor refresh single-flight,
layar Login lengkap dengan semua state error, force-logout.

### Phase 3 — Profil & status akun
`GET /driver/me`, layar pending/suspended, profil, logout.

### Phase 4 — Online & lokasi
Toggle online (`/driver/availability`), izin lokasi, stream GPS + kirim `/driver/location`,
background service + notifikasi.

### Phase 5 — Order masuk
Polling `/driver/orders/available`, kartu offer, aksi Terima + seluruh guard error,
kosong/loading/error.

### Phase 6 — Order aktif
Restore order aktif saat app dibuka, 3 fase aksi (`arriving/arrive/start/complete`),
penanganan `409`, layar ringkasan selesai.

### Phase 7 — Riwayat
List + filter + kursor + detail timeline.

### Phase 8 — Polish & testing
Unit test (model parsing, repository, state machine fase), widget test (login, offer, fase akses),
pemeriksaan aksesibilitas, profiling jank, uji end-to-end dua aplikasi (customer membuat order →
driver menerima → customer melihat lokasi → selesai).

---

## 18. Important Implementation Rules

1. **API adalah satu-satunya sumber kebenaran** — UI selalu mengikuti response, bukan asumsi lokal.
2. Semua pemanggilan lewat repository; **tidak ada URL hardcoded** di selain `app/config`.
3. `error.code` yang bercabang, bukan `message`.
4. Setiap tombol aksi punya state disabled/loading dan menangani timeout (Dio timeout 15 dtk).
5. Jangan menambah permintaan berkala apa pun (§5.3). Kalau butuh sesuatu yang bergerak terus,
   dorong dari kanal atau hitung di perangkat — bukan dengan meminta ulang ke server.
6. Hanya tampilkan `service_type` `ojek`/`motor`; order `car` tidak boleh muncul (v1 motor saja).
7. Jangan menampilkan `customer.phone` sebelum order ditugaskan (privasi §5.4).
8. Jangan menulis ulang label status — satu map label di `core/constants` dipakai semua layar.
9. Copy berbahasa Indonesia, konsisten dengan glosarium customer app.
10. Tidak ada `print`/`debugPrint` berisi PDI di rilis.
11. Fitur baru = menyertakan test minimal untuk model + repository.
12. Bila butuh dependency baru: tulis alasannya (tabel §3) di PR.

---

## 19. Expected Final Result

Aplikasi Flutter driver yang bisa:

1. Masuk dengan telepon + password, sesi tersimpan, refresh otomatis, keluar bersih.
2. Menyalakan/mematikan Online dan mengirim lokasi (foreground + background).
3. Melihat order masuk di sekitar setiap 5 detik dan menerima order dengan segala
   kondisi gagal (`ORDER_TAKEN`, `ORDER_INVALID_STATUS`, `DRIVER_NOT_ACTIVE`) ditangani rapi.
4. Menjalankan order melalui 4 aksi (`arriving`, `arrive`, `start`, `complete`) dengan
   status server yang selalu tercermin di UI.
5. **Terhubung dengan customer app**: customer melihat driver ditugaskan, nama/nomor/polisi,
   dan lokasi bergerak (lewat kanal), lalu status sampai `completed`.
6. Melihat riwayat + timeline, dan profil/status verifikasi.
7. Lulus `flutter analyze` tanpa warning baru, unit test hijau, dan uji E2E dua aplikasi.

---

# Final Instruction for AI Coding Agent

Bangun aplikasi driver Flutter sesuai dokumen ini.

Prioritas:

1. Pastikan backend `admin_api` memiliki endpoint di **§9** terlebih dahulu
   (migration `password_hash`, auth driver, `orders/available`, `orders` driver,
   endpoint `arriving`), lalu verifikasi dengan `bun run check && bun run lint && bun run test`
   dan uji endpoint memakai token driver.
2. Bangun aplikasi Flutter mengikuti fase **§17**, struktur **§4**, dan kontrak API **§7**
   apa adanya (jangan mengubah nama field respons).
3. Jangan memalsukan data: tidak ada mock/`hardcoded` data order di rilis — semua dari API.
4. Jangan mengubah state machine order di sisi klien; state mengikuti response server.
5. Selesaikan dengan `flutter analyze` bersih, test hijau, dan alur E2E dua aplikasi
   (customer membuat order → driver menerima → customer melihat lokasi driver → selesai).
