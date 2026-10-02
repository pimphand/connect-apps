# Connect — Rute & Tracking Realtime (driver ↔ penumpang)

Dokumen ini menjelaskan **flow rute & tracking** yang dipakai bersama oleh aplikasi
driver (`driver_app`) dan aplikasi penumpang (`customer_app`), plus cara
**mengecek dan merawatnya** kalau ada masalah di kemudian hari.

Semua yang ditulis di sini sudah diverifikasi live terhadap
`https://connect-admin.faisaldwiki69.workers.dev` (lihat §7).

## 1. Flow yang diminta → apa yang terjadi di API

| # | Langkah flow | Yang dilakukan aplikasi | Endpoint | Efek di server |
| --- | --- | --- | --- | --- |
| 0 | — | Penumpang memesan | `POST /api/v1/orders` | Order lahir `pending` |
| 1 | **Driver melihat rute dari penumpang** | Driver membuka detail order masuk → minta rute | `GET /api/v1/orders/{id}/route?leg=trip` | Rute titik jemput → tujuan dihitung sekali lalu **disimpan** di `orders.drop_route` |
| 2 | **Di-ACC → driver mengirim rute titik awal driver → titik penumpang, realtime** | Driver menekan Terima | `POST /api/v1/orders/{id}/accept` | `driver_assigned`; **titik awal driver dibekukan** dan rute disimpan di `orders.pickup_route` |
| 2b | | Driver mengirim posisi berkala (5 dtk) | `POST /api/v1/driver/location` | `drivers.last_lat/last_lng` |
| 2c | | Kedua peta menggambar rute + ikon motor bergerak | `GET /api/v1/orders/{id}/route` (driver) / `GET /api/v1/orders/{id}/track` (penumpang) | Geometri + `progress` (posisi menempel di garis, sisa jarak, ETA, arah hadap) |
| 3 | **Driver menekan tombol "sudah sampai" → status pengantaran** | Satu tombol | `POST /api/v1/orders/{id}/pickup-complete` | `driver_assigned → driver_arriving → driver_arrived → trip_started` (satu panggilan, urutan tetap utuh) |
| 4 | **Peta penumpang & driver sama-sama menuju titik akhir** | Event kanal + snapshot saat sambung | `GET .../track` (penumpang), `GET .../route` (driver) | Pada `trip_started` leg otomatis menjadi `trip` (titik jemput → tujuan) dan rutenya sudah disiapkan saat tombol "sudah sampai" ditekan |

Yang membuat kedua peta **identik**: geometri rute disimpan di server, bukan
dihitung ulang di klien. Kedua aplikasi menerima `route.computed_at` yang sama
untuk leg yang sama (diverifikasi di script §7 langkah 6 dan 8).

Endpoint `arrive` dan `start` **tetap ada** untuk UI dua tombol. `pickup-complete`
hanya membungkus keduanya (plus `arriving` bila perlu) supaya satu tombol tidak
meninggalkan status di tengah jalan.

## 2. Model rute: dua leg

| Leg | Arti | Kapan dihitung | Tipenya |
| --- | --- | --- | --- |
| `pickup` | titik awal driver → titik jemput | dibekukan saat order di-ACC | bergerak: posisi driver selalu menempel ke garis ini |
| `trip` | titik jemput → titik tujuan | saat pertama kali diminta (pratinjau driver sebelum ACC / saat pengantaran mulai) | rute order itu sendiri |

Leg otomatis dipilih dari status order (`routeLegForStatus` di `src/server/route.service.ts`):

| Status order | Leg | Alasan |
| --- | --- | --- |
| `pending`, `searching_driver` | `trip` | penumpang & driver sama-sama belum punya rute penjemputan |
| `driver_assigned`, `driver_arriving`, `driver_arrived` | `pickup` | driver sedang di jalan menuju penumpang |
| `trip_started`, `completed`, `cancelled` | `trip` | rute menuju titik akhir |

Penyimpanan: dua kolom JSONB di `orders` (migration `drizzle/0002_orders_route_snapshots.sql`):

```jsonc
// orders.pickup_route / orders.drop_route
{
  "provider": "osm",                       // "osm" | "fallback"
  "origin":      { "lat": -8.603581, "lng": 116.144842 },
  "destination": { "lat": -8.593581, "lng": 116.154842 },
  "distance_meters": 1712,
  "duration_seconds": 233,
  "points": [ { "lat": -8.603581, "lng": 116.144842 }, /* … ratusan titik … */ ],
  "computed_at": "2026-09-29T02:34:45.620Z"
}
```

Mengapa disimpan, bukan dihitung tiap request:

1. Titik awal driver **tidak bergerak** walau driver sudah berjalan — kalau dihitung
   ulang, garis rute penumpang akan melompat-lompat.
2. Penyedia rute publik tidak dibanjiri (rute hanya dihitung saat cache kosong).
3. Peta driver & penumpang menerima data yang identik.

## 3. Endpoint

### 3.1 `GET /api/v1/orders/{id}/route`

Auth: token **penumpang** (order miliknya) **atau** token **driver**
(order yang ditugaskan padanya; untuk order motor yang masih terbuka boleh
`leg=trip` saja sebagai pratinjau sebelum ACC).

| Query | Nilai | Default |
| --- | --- | --- |
| `leg` | `pickup` \| `trip` | dari status order (§2) |
| `include_route` | `true` \| `false` | `true` |

```jsonc
{
  "data": {
    "route": {
      "order_id": "…", "status": "driver_assigned", "leg": "pickup",
      "label": "Menuju titik jemput",
      "provider": "osm",
      "origin":      { "lat": -8.603581, "lng": 116.144842 },
      "destination": { "lat": -8.593581, "lng": 116.154842 },
      "distance_meters": 1712, "duration_seconds": 233,
      "computed_at": "2026-09-29T02:34:45.620Z", "cached": true,
      "points": [ { "lat": -8.603581, "lng": 116.144842 }, /* … */ ],
      "geometry": { "type": "LineString", "coordinates": [[116.144842, -8.603581], /* … */] }
    },
    "progress": {
      "index": 42,
      "snapped": { "lat": -8.5989, "lng": 116.1498 },
      "traveled_meters": 916, "remaining_meters": 796,
      "ratio": 0.535, "bearing_degrees": 93, "eta_seconds": 108
    }
  },
  "meta": { "request_id": "req_…" }
}
```

Kegagalan yang mungkin:

| Kode | Status | Arti | Tindakan klien |
| --- | --- | --- | --- |
| `UNAUTHENTICATED` | 401 | token kosong/realm salah | refresh token |
| `NOT_FOUND` | 404 | bukan order penumpang ini / bukan order driver ini | hapus kartu |
| `ROUTE_UNAVAILABLE` | 422 | leg `pickup` tapi posisi driver belum pernah dikirim | tampilkan peta tanpa garis, coba lagi saat lokasi terkirim |
| `RATE_LIMITED` | 429 | > 30 permintaan/menit untuk order+leg yang sama | ikuti `Retry-After` |

### 3.2 `POST /api/v1/orders/{id}/pickup-complete`

Auth driver. **Idempoten**: dipanggil dua kali tetap `200` dengan status
`trip_started`.

- Dari `driver_assigned`: menulis tiga event berurutan `driver_arriving`,
  `driver_arrived`, `trip_started`.
- Dari `driver_arriving` / `driver_arrived`: melanjutkan dari status saat itu.
- Dari `trip_started`: tidak mengubah apa pun.
- Status lain (mis. `completed`) → `409 ORDER_INVALID_STATUS`.

Saat transisi ke `trip_started` berhasil, rute `trip` ikut disiapkan (best-effort)
supaya peta pengantaran langsung siap di kedua aplikasi.

### 3.3 `GET /api/v1/orders/{id}/track` (penumpang, snapshot)

Isi respons (semua yang dibutuhkan peta penumpang):

```jsonc
{
  "data": {
    "order_id": "…", "status": "driver_arriving",
    "driver": { "id": "…", "name": "Wahyu Hidayat", "phone": "08…",
                "vehicle_type": "motor", "plate_number": "D 1234 ABC",
                "status": "active", "is_online": true },
    "driver_location": { "lat": -8.5989, "lng": 116.1498, "updated_at": "2026-09-29T02:35:10.000Z" },
    "route":  { /* sama seperti §3.1 */ },
    "progress": { /* sama seperti §3.1 */ },
    "channel": {
      "path": "/api/v1/orders/<id>/channel",        // kanal WebSocket realtime
      "ticket_path": "/api/v1/orders/<id>/channel-ticket",
      "ticket_query_param": "ticket", "ticket_header": "x-channel-ticket",
      "protocol_version": 1, "heartbeat_seconds": 30
    },
  }
}
```

Sejak kanal realtime aktif (`docs/realtime_channel.md`), endpoint ini **hanya** satu hal:
**snapshot** — dipanggil sekali saat layar order dibuka dan sekali lagi **setiap kali socket
kanal tersambung** (termasuk setelah putus). Tidak ada polling: kalau socket sedang putus,
layar menunggu sambungan berikutnya alih-alih meminta data berkala. Kanal hanya mengirim delta
(`order.status`, `driver.location`), jadi `include_route=false` tetap disarankan untuk
snapshot lanjutan — geometrinya sudah dipegang klien.

Bagian ini **tidak berubah** untuk kanal realtime: event kanal memakai bentuk `route`
yang sama (tanpa `points`/`geometry`) dan `progress` yang sama, sehingga model data
klien hanya perlu satu reducer untuk kedua jalur.

- `include_route=false` → `route.points` dan `route.geometry` bernilai `null`
  (geometri dari panggilan pertama dipakai terus oleh klien) — hemat ~10 KB per snapshot.
- `route: null` terjadi kalau rute belum bisa dibuat (mis. posisi driver belum ada);
  peta tetap boleh menggambar titik jemput & tujuan.
- Rute diperbarui menjadi `leg=trip` tepat setelah status `trip_started`: klien harus
  mengganti polyline-nya saat `route.leg` berubah.

## 4. Menggerakkan ikon motor (panduan klien)

Server sengaja mengirim `progress` supaya kedua aplikasi tidak menghitung sendiri:

| Field | Arti | Pemakaian UI |
| --- | --- | --- |
| `snapped` | posisi driver **yang sudah ditempelkan ke garis rute** | letak ikon motor (bukan `driver_location` mentah, supaya ikon tidak keluar dari jalan) |
| `bearing_degrees` | arah hadap 0–360°, 0 = utara | rotasi ikon (`Transform.rotate(angle: bearing * pi / 180)`) |
| `traveled_meters` / `remaining_meters` | jarak sudah ditempuh / sisa | teks "3,7 km lagi" |
| `eta_seconds` | perkiraan sisa waktu | teks "± 3 menit" |
| `ratio` | 0–1 sepanjang geometri | progress bar rute |
| `index` | indeks verteks tempat posisi menempel | interpolasi lokal antar-event |

Urutan render yang disarankan:

1. Ambil geometri sekali (`include_route=true`), gambar `Polyline` dari
   `route.geometry.coordinates` (GeoJSON: `[lng, lat]` — **perhatikan urutannya**).
2. Tempatkan ikon motor di `progress.snapped`, putar sesuai `bearing_degrees`.
3. Snapshot berikutnya (hanya saat kanal tersambung ulang) pakai `include_route=false`;
   animasikan ikon dari posisi sebelumnya ke `snapped` baru selama ±1 detik supaya
   gerakannya halus, bukan melompat mengikuti kedatangan event.
4. Jika `route.leg` berubah (penjemputan → pengantaran) atau `route.computed_at`
   berubah, ganti polyline dan reset titik interpolasi.
5. Kamera: `fitBounds` sekali di awal, lalu ikuti ikon (jangan fit ulang tiap event).

Ikon: pakai ikon kendaraan (motor) yang menghadap arah jalan; jangan memakai pin
peta biasa agar bedanya jelas dengan marker titik jemput/tujuan.

## 5. Penyedia rute (OpenStreetMap / OSRM)

```
https://routing.openstreetmap.de/routed-car/route/v1/driving/{lng},{lat};{lng},{lat}
    ?overview=full&geometries=geojson&alternatives=false&steps=false
```

Konstanta: `src/lib/routing.ts` (`ROUTING_ENDPOINT`, `buildRouteUrl`).
Tidak ada API key; permintaan dikirim server (Cloudflare Worker), bukan dari aplikasi.

**Temuan penting dari URL contoh yang diberikan:**

| Parameter | Contoh | Dipakai | Alasan |
| --- | --- | --- | --- |
| Profil | `…/routed-car/route/v1/foot/…` | `driving` | Profil ditentukan **host** (`routed-car` = mobil), segmen `foot` **diabaikan** server. Menulis `foot` di situ menyesatkan, jadi jalur ditulis `driving`. |
| `overview` | `false` | `full` | `overview=false` hanya mengembalikan geometri per langkah (±20 titik), tidak cukup untuk menggambar jalan. |
| `geometries` | _(tidak ada)_ | `geojson` | Bentuk `geometry.coordinates` langsung siap dipakai peta. |
| `steps` | `true` | `false` | Instruksi belok tidak dipakai; `false` membuat respons jauh lebih kecil. |
| `alternatives` | `true` | `false` | Klien hanya memakai rute pertama. |

Perilaku saat penyedia bermasalah (timeout 8 dtk, `AbortController`):

- Gagal / `code != "Ok"` / geometri < 2 titik → **fallback garis lurus** antara dua
  titik (`provider: "fallback"`, durasi memakai asumsi 25 km/jam). Peta tetap
  menggambar sesuatu, order tidak pernah gagal karena penyedia rute.
- Setiap kegagalan dicatat: `logger.warn('route_provider_failed', …)`.
- Batas hitung ulang: **30 panggilan / 60 detik per order+leg**
  (`ROUTE_PROVIDER_RATE_LIMIT`). Kalau batas tercapai, rute dibalas `null`
  (bukan 429) pada snapshot supaya pelacakan tidak mati; log: `route_rate_limited`.
- Saat ACC & mulai pengantaran, penyiapan rute memakai timeout 4 dtk
  (`WARMUP_TIMEOUT_MS`) dan **tidak pernah** menggagalkan aksi utama; kegagalannya
  tercatat sebagai `route_warmup_failed`.

> Kalau kelak pindah ke OSRM sendiri (self-host) atau penyedia lain, cukup ubah
> `ROUTING_ENDPOINT` + `parseOsrmPoints` di `src/lib/routing.ts`; sisa sistem
> (kolom JSONB, endpoint, `progress`) tidak perlu berubah.

## 6. Peta kode

| Berkas | Isi |
| --- | --- |
| `src/lib/routing.ts` | klien OSRM, fallback, `routeProgress` (snap ke garis, jarak, ETA, arah) |
| `src/types/routes.ts` | tipe bersama: `RouteLeg`, `StoredOrderRoute`, `RouteProgress` |
| `src/server/route.service.ts` | cache per leg, `ensureOrderRoute`, `resolveOrderRoute`, `routeLegForStatus` |
| `src/server/dto.ts` | `OrderRouteDTO`, `OrderTrackDTO`, `toOrderRouteDTO` |
| `src/pages/api/v1/orders/[id]/route.ts` | endpoint rute (§3.1) |
| `src/pages/api/v1/orders/[id]/pickup-complete.ts` | tombol "sudah sampai" (§3.2) |
| `src/pages/api/v1/orders/[id]/track.ts` | snapshot penumpang (§3.3) |
| `src/server/order.service.ts` | `driverAcceptOrder` (membekukan rute penjemputan), `completePickupAndStartTrip`, `orderForRouteViewer`, `getTrackedOrderForCustomer` |
| `src/db/schema/orders.ts` | kolom `pickup_route`, `drop_route` |
| `tests/unit/routing.test.ts` | unit test URL, fallback, progress, pemetaan leg |
| `scripts/check-route-flow.sh` | verifikasi end-to-end flow ini |
| `src/realtime/*` + `src/worker.ts` | kanal WebSocket realtime (`docs/realtime_channel.md`) |
| `scripts/check-realtime-channel.ts` | verifikasi end-to-end kanal realtime |

## 7. Cara mengecek (checklist pemeliharaan)

### 7.1 Verifikasi otomatis (paling cepat)

```bash
cd admin_api
BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bash scripts/check-route-flow.sh           # HTTP & data rute
BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bun run scripts/check-realtime-channel.ts   # kanal WebSocket
```

`check-route-flow.sh` menjalankan 11 pemeriksaan: login penumpang & driver, rute
pratinjau sebelum ACC, ACC + rute penumpang, kebekuan geometri, snapshot penumpang,
tombol "sudah sampai" (termasuk idempotensi + urutan `order_events`), rute bersama
saat pengantaran, progres ikon motor, batas akses, dan penutupan order.

`check-realtime-channel.ts` memeriksa kanal realtime: tiket & batas akses, sambung
WebSocket, heartbeat, event `driver.location`/`order.status`, siaran ke kedua peran,
serta fallback `track`.

Keduanya exit code `0` bila semua lolos.

Override yang bisa dipakai: `BASE_URL`, `CUSTOMER_EMAIL`, `CUSTOMER_PASSWORD`,
`OTHER_CUSTOMER_EMAIL`, `DRIVER_PHONE`, `DRIVER_PASSWORD`, `PICKUP_LAT/LNG`,
`DROP_LAT/LNG`. Script memakai akun seed (`ayu@example.com`, driver
`081298765401`, password `Connect#2026`) dan **membuat + menyelesaikan satu order
percobaan**; kalau berhenti di tengah, selesaikan order itu dulu sebelum mengulang.

### 7.2 Cek manual satu langkah

```bash
BASE=https://connect-admin.faisaldwiki69.workers.dev
CT=$(curl -sS -X POST $BASE/api/v1/auth/login -H 'content-type: application/json' \
     -d '{"email":"ayu@example.com","password":"Connect#2026"}' | jq -r .data.access_token)
DT=$(curl -sS -X POST $BASE/api/v1/driver/auth/login -H 'content-type: application/json' \
     -d '{"phone":"081298765401","password":"Connect#2026"}' | jq -r .data.access_token)

# 1) rute penumpang (pratinjau driver sebelum ACC)
curl -sS "$BASE/api/v1/orders/$ORDER_ID/route?leg=trip" -H "Authorization: Bearer $DT" \
  | jq '{leg:.data.route.leg, provider:.data.route.provider, titik:(.data.route.points|length), jarak:.data.route.distance_meters}'

# 2) posisi driver lalu rute penjemputan
curl -sS -X POST $BASE/api/v1/driver/location -H "Authorization: Bearer $DT" \
  -H 'content-type: application/json' -d '{"lat":-8.603581,"lng":116.144842}' -o /dev/null
curl -sS "$BASE/api/v1/orders/$ORDER_ID/route" -H "Authorization: Bearer $DT" \
  | jq '{leg:.data.route.leg, cached:.data.route.cached, origin:.data.route.origin, progress:.data.progress}'

# 3) tombol "sudah sampai"
curl -sS -X POST "$BASE/api/v1/orders/$ORDER_ID/pickup-complete" -H "Authorization: Bearer $DT" \
  | jq '{status:.data.status, timeline:[.data.timeline[].to_status]}'

# 4) peta penumpang (snapshot lanjutan tanpa geometri)
curl -sS "$BASE/api/v1/orders/$ORDER_ID/track?include_route=false" -H "Authorization: Bearer $CT" \
  | jq '{status:.data.status, leg:.data.route.leg, point:.data.progress.snapped, sisa:.data.progress.remaining_meters, eta:.data.progress.eta_seconds}'
```

### 7.3 Cek data di database

```bash
cd admin_api && bun -e "
const { Client } = require('pg');
const c = new Client({ connectionString: process.env.DATABASE_URL, ssl: { rejectUnauthorized: false } });
await c.connect();
const r = await c.query(\"select code, status, pickup_route is not null as ada_rute_jemput, drop_route is not null as ada_rute_tujuan from orders order by created_at desc limit 5\");
console.table(r.rows);
await c.end();
"
```

Yang perlu terlihat:

- setelah ACC: `ada_rute_jemput = true`;
- setelah pratinjau/selesai: `ada_rute_tujuan = true`;
- tidak ada order `pending` berumur lama yang gagal dibuat (lihat §8 soal penomoran).

### 7.4 Cek log Worker

```bash
cd admin_api
CLOUDFLARE_ACCOUNT_ID=d3ee240835c197d74ed87d9b9dc034e8 ./node_modules/.bin/wrangler tail --format json > /tmp/tail.log 2>&1 &
# jalankan aksi yang dicurigai, lalu:
sed 's/\\"/"/g' /tmp/tail.log | grep -o '"message":"route_[a-z_]*".\{0,200\}' | head
sed 's/\\"/"/g' /tmp/tail.log | grep -o 'request_failed.\{0,200\}' | head
```

| Pesan log | Arti | Tindakan |
| --- | --- | --- |
| `route_provider_failed` | OSRM timeout/gagal → dipakai garis lurus | cek konektivitas `routing.openstreetmap.de`; kalau sering, pertimbangkan self-host OSRM |
| `route_warmup_failed` | penyiapan rute saat ACC/start gagal (tidak fatal) | sama seperti di atas; ACC tetap berhasil |
| `route_rate_limited` | > 30 hitung ulang/menit untuk order+leg | cek klien mana yang memaksa hitung ulang (mis. selalu `include_route=true` dengan geometri hilang) |
| `request_failed` | 5xx tak terduga | lihat `error`/`stack` di log yang sama |

### 7.5 Memaksa rute dihitung ulang

```sql
-- hitung ulang rute penjemputan / pengantaran saat geometri terlihat salah
update orders set pickup_route = null where id = '<order-id>';
update orders set drop_route   = null where id = '<order-id>';
```

Panggilan rute berikutnya akan menghitung ulang (memakai posisi driver **saat itu**
untuk leg `pickup`) dan menyimpannya lagi.

### 7.6 Perubahan skema/rute baru

```bash
cd admin_api
bun run db:generate           # migration baru jika kolom berubah
bun run db:migrate            # terapkan ke database (DATABASE_URL di .env)
bun run check && bun run lint && bun run test
CLOUDFLARE_ACCOUNT_ID=d3ee240835c197d74ed87d9b9dc034e8 bun run deploy
bash scripts/check-route-flow.sh
```

## 8. Temuan audit lain (ikut diperbaiki)

**Penomoran order bisa bertabrakan (500).** `db:seed` menulis kode order
`ORD-<tahun>-0001…0005` langsung tanpa menyentuh tabel `order_sequences`, sehingga
order ke-4 yang dibuat lewat API memakai nomor yang sudah terpakai dan gagal pada
indeks unik `orders_code_idx` (muncul sebagai `500 INTERNAL_ERROR`, tanpa pesan
yang jelas ke klien).

Perbaikan:

- `nextOrderCode()` sekarang **melompati kode yang sudah ada**:
  `GREATEST(last_number + 1, MAX(nomor yang sudah dipakai) + 1)` — sequence yang
  tertinggal bisa menyembuhkan diri sendiri, juga setelah impor data manual.
- `db:seed` ikut menyetel `order_sequences` ke `5` supaya database baru langsung
  konsisten.

Kalau di produksi muncul order yang gagal dibuat, cek dengan:

```sql
select * from order_sequences;
select code from orders order by created_at desc limit 5;
```

## 9. Batasan v1 & rencana berikutnya

- Transport: **WebSocket lewat Durable Object** (`docs/realtime_channel.md`) — satu-satunya
  transport pembaruan. Snapshot `track` diambil sekali per sambungan kanal, tidak ada polling.
  Rute di-fetch ulang saat `route.computed_at` berubah (atau saat leg berganti).
- ETA memakai durasi rute dari OSRM (tanpa data lalu lintas realtime).
- Tidak ada geofence otomatis: `driver_arrived` dan `trip_started` tetap dipicu
  tombol driver (sesuai flow §1 langkah 3).
- Rute hanya dihitung untuk `pickup` dan `trip`; belum ada rute multi-titik
  (mis. perjalanan dengan beberapa pemberhentian) atau rute alternatif.
