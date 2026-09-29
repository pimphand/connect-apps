# Connect — Kanal Realtime Order (WebSocket + Durable Object)

Dokumen ini menjelaskan cara pembaruan order **didorong** ke aplikasi driver &
penumpang tanpa menunggu polling 5 detik, plus cara mengecek dan merawatnya.

Status: **live dan terverifikasi** di `https://connect-admin.faisaldwiki69.workers.dev`
(lihat §6). Polling `GET /api/v1/orders/{id}/track` **tetap ada** dan tetap menjadi
fallback resmi.

## 1. Kenapa Durable Object

Worker biasa stateless: request `POST /driver/location` tidak bisa "mendorong" apa pun
ke koneksi yang dipegang isolate lain. Karena itu dipakai **satu Durable Object per
order** (`OrderChannel`, `idFromName(orderId)`) sebagai titik pertemuan:

```text
driver_app                Worker (REST)                OrderChannel (DO)         customer_app
    │                          │                             │                        │
    │ POST /driver/location ──▶│ simpan lat/lng + progres     │                        │
    │                          │ broadcast(driver.location) ─▶│──▶ semua socket ──────▶│ ikon motor bergerak
    │                          │                             │                        │
    │ POST /orders/{id}/accept▶│ transitionOrder()            │                        │
    │                          │ broadcast(order.status) ────▶│──▶ semua socket ──────▶│ status berubah
    │                          │                             │                        │
    │                          │◀── GET /orders/{id}/track (fallback polling 5 dtk) ────│
```

Yang penting: **semua perubahan data tetap lewat endpoint HTTP biasa** (ada guard,
rate limit, dan state machine). Kanal hanya menyiarkan hasilnya — klien tidak bisa
menulis apa pun lewat socket.

WebSocket Hibernation dipakai (`acceptWebSocket` + `ctx.getWebSockets()`): DO boleh
dibuang dari memori saat idle tanpa memutus socket, jadi koneksi nganggur tidak
membebani CPU (plan Free memakai DO ber-storage SQLite — kanal tidak menyimpan state).

## 2. Kontrak API

### 2.1 Menukar token dengan tiket kanal

```http
POST /api/v1/orders/{id}/channel-ticket
Authorization: Bearer <token penumpang atau driver>
```

```jsonc
{
  "data": {
    "url": "wss://connect-admin.faisaldwiki69.workers.dev/api/v1/orders/<id>/channel",
    "ticket": "eyJvIjoi….<hmac>",
    "ticket_header": "x-channel-ticket",
    "ticket_query_param": "ticket",
    "expires_in_seconds": 60,
    "heartbeat_seconds": 30,
    "protocol_version": 1
  },
  "meta": { "request_id": "req_…" }
}
```

Kenapa tiket, bukan token utama di URL: WebSocket tidak bisa membawa header
`Authorization` di semua klien, sedangkan token di URL ikut tercatat di log/proxy.
Tiket hanya berlaku **60 detik**, untuk **satu order**, dan untuk **satu peran**
(`customer` atau `driver`), ditandatangani HMAC-SHA256 (`src/realtime/channel-ticket.ts`).

| Kondisi | Respons |
| --- | --- |
| token salah/absen | `401 UNAUTHENTICATED` |
| bukan order milik penumpang itu / driver belum ditugaskan ke order itu | `404 NOT_FOUND` |
| order selesai/dibatalkan | tetap `200` (klien lama yang belum menutup layar masih boleh menyimak) |

### 2.2 Menyambung ke kanal

```text
GET /api/v1/orders/{id}/channel?ticket=<tiket>        (Upgrade: websocket)
atau
GET /api/v1/orders/{id}/channel                        (header: x-channel-ticket: <tiket>)
```

| Kondisi | Hasil |
| --- | --- |
| tiket valid + pemilik order | `101 Switching Protocols` |
| tanpa/kedaluwarsa/ salah tiket | handshake gagal (`401`, ditutup tanpa `ready`) |
| driver belum ditugaskan | handshake gagal (`404`) |
| request tanpa header `Upgrade` | `426 UPGRADE_REQUIRED` (JSON) |

Path kanal **sengaja ditangani worker entry** (`src/worker.ts`), bukan rute Astro:
respons upgrade harus diteruskan apa adanya, tanpa dibungkus middleware/pipeline.
Tiket diverifikasi dua kali (worker entry + DO) sebagai pertahanan berlapis, dan
kepemilikan order **selalu** dicek ulang dari database.

### 2.3 Event dari server

Semua pesan adalah JSON dengan field `type`:

```jsonc
// 1) dikirim sekali saat tersambung
{ "type": "ready", "protocol_version": 1, "order_id": "…", "role": "customer",
  "heartbeat_seconds": 30, "at": "2026-09-29T10:00:00.000Z" }

// 2) status order berubah (accept, tombol "sudah sampai", selesai, dibatalkan, …)
{ "type": "order.status", "order_id": "…", "status": "driver_assigned",
  "at": "2026-09-29T10:00:05.000Z" }

// 3) posisi driver baru + progres ikon motor (dikirim tiap driver kirim lokasi)
{ "type": "driver.location", "order_id": "…", "status": "driver_arriving",
  "driver_location": { "lat": -8.598, "lng": 116.149, "updated_at": "…" },
  "route": { "leg": "pickup", "label": "Menuju titik jemput", "provider": "osm",
             "origin": {…}, "destination": {…}, "distance_meters": 2973,
             "duration_seconds": 297, "computed_at": "…", "cached": true },
  "progress": { "index": 24, "snapped": {…}, "traveled_meters": 1083,
                "remaining_meters": 1890, "ratio": 0.36,
                "bearing_degrees": 93, "eta_seconds": 189 },
  "at": "2026-09-29T10:00:10.000Z" }

// 4) jawaban ping
{ "type": "pong", "at": "…" }

// 5) pesan klien tidak dikenal
{ "type": "error", "code": "CHANNEL_UNKNOWN_MESSAGE", "at": "…" }
```

Yang **tidak** ikut dikirim: geometri rute (`points`/`geometry`, ratusan titik).
Event hanya membawa `route.computed_at`; klien menggambar ulang polyline hanya bila
nilai itu berubah, dan mengambil geometrinya dari `GET /orders/{id}/track`
(lihat `docs/route_tracking_flow.md`).

Pesan dari klien hanya `{"type":"ping"}` (dijawab `pong`). Perintah tulis lewat socket
tidak ada di protokol v1.

### 2.4 Kapan event dipancarkan

| Sumber | Event |
| --- | --- |
| `transitionOrder()` — satu-satunya jalur perubahan status | `order.status` |
| `driverAcceptOrder()` | `order.status: driver_assigned` |
| `assignDriverToOrder()` (staff menugaskan driver) | `order.status: driver_assigned` |
| `POST /api/v1/driver/location` | `driver.location` untuk **setiap order aktif driver itu** |
| `POST /orders/{id}/pickup-complete`, `complete`, `cancel`, `arrive`, `start`, `arriving` | lewat `transitionOrder` → `order.status` |

Catatan penting: lokasi driver **tidak** disiarkan sebelum order di-ACC (driver belum
terikat ke order mana pun) — penumpang baru melihat pergerakan setelah `driver_assigned`.

## 3. Aturan klien (wajib)

1. **Snapshot dulu, event kemudian.** Setelah tersambung (dan setiap kali tersambung
   ulang), panggil `GET /orders/{id}/track` sekali untuk mengambil snapshot lengkap
   (geometri rute, progres, status, data driver). Kanal **tidak menyimpan riwayat
   event**, jadi apa pun yang terlewat saat putus tidak dikirim ulang.
2. **Heartbeat.** Kirim `{"type":"ping"}` setiap `heartbeat_seconds` (30 dtk). Kalau
   tidak ada `pong` dalam 10 dtk, anggap koneksi mati lalu sambung ulang.
3. **Tiket selalu baru saat menyambung ulang.** Tiket hidup 60 dtk, jadi jangan
   disimpan lama — minta tiket baru sebelum setiap percobaan sambung.
4. **Backoff + fallback.** Gagal sambung → coba lagi 1s, 2s, 5s, 15s, 30s (maks 30s).
   Selama socket tidak tersambung, jalankan polling `track` 5 dtk seperti sebelumnya.
5. **Idempoten.** Event boleh datang berulang/berurutan berbeda (mis. sesudah snapshot):
   terapkan berdasarkan `status`/`computed_at`, bukan urutan kedatangan.
6. **Tutup socket** saat layar order ditutup atau order `completed`/`cancelled`.

## 4. Konfigurasi Worker

```jsonc
// wrangler.jsonc
"main": "./src/worker.ts",                       // entry kustom, bukan entry adapter
"durable_objects": {
  "bindings": [{ "name": "ORDER_CHANNEL", "class_name": "OrderChannel" }]
},
"migrations": [{ "tag": "v1", "new_sqlite_classes": ["OrderChannel"] }]
```

`src/worker.ts` hanya melakukan dua hal: melayani kanal, dan meneruskan sisanya ke
handler Astro:

```ts
export { OrderChannel };

export default {
  async fetch(request, env, ctx) {
    if (isChannelRequest(request)) return handleChannelRequest(request, env);
    return handle(request, env, ctx);   // @astrojs/cloudflare/handler
  },
} satisfies ExportedHandler<Env>;
```

Hal yang perlu diingat saat mengubah:

- Setiap `class_name` baru **wajib** punya migration (`new_sqlite_classes` untuk plan
  Free). Tanpa itu deploy gagal.
- Setelah mengubah `wrangler.jsonc`, jalankan **`bun run types`** supaya
  `worker-configuration.d.ts` memuat binding baru (`ORDER_CHANNEL: DurableObjectNamespace<…>`).
- Pembuatan tiket memakai `WS_TOKEN_SECRET` bila diisi, kalau tidak `JWT_SECRET`.
  Untuk memisahkan rotasi, isi: `wrangler secret put WS_TOKEN_SECRET`.
- Versi protokol ada di `src/types/realtime.ts` (`CHANNEL_PROTOCOL_VERSION`). Ubah
  angkanya kalau bentuk event berubah, dan klien harus menolak versi yang tak dikenal.

## 5. Peta kode

| Berkas | Isi |
| --- | --- |
| `src/worker.ts` | entry Worker kustom: kanal + teruskan ke Astro |
| `src/realtime/order-channel.ts` | Durable Object `OrderChannel` (hibernation, broadcast, ping/pong) |
| `src/realtime/channel-ticket.ts` | tiket HMAC 60 dtk (issue + verify) |
| `src/realtime/channel-route.ts` | guard upgrade di entry: tiket + kepemilikan order → DO |
| `src/realtime/publish.ts` | `publishOrderEvent()` — dipanggil service setelah data berubah |
| `src/types/realtime.ts` | tipe event + versi protokol + heartbeat |
| `src/pages/api/v1/orders/[id]/channel-ticket.ts` | endpoint penukar tiket |
| `src/pages/api/v1/admin/orders/[id]/channel-stats.ts` | pemantauan socket (staff) |
| `tests/unit/channel-ticket.test.ts` | unit test tiket (tanda tangan, TTL, order lain) |
| `scripts/check-realtime-channel.ts` | verifikasi end-to-end kanal |

## 6. Cara mengecek

### 6.1 Verifikasi otomatis

```bash
cd admin_api
BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bun run scripts/check-realtime-channel.ts
```

Yang diperiksa: tiket ditolak untuk penumpang lain / driver belum ditugaskan / tanpa
token, `426` untuk request non-upgrade, sambung tanpa tiket & tiket palsu ditolak,
penumpang menerima `ready` + `pong`, event `driver.location` (lengkap dengan progres)
dan `order.status` sampai `completed`, kanal driver menerima siaran yang sama, dan
socket ditutup bersih. Exit code `0` = semua lolos.

### 6.2 Cek manual (WebSocket)

```bash
cd admin_api
BASE=https://connect-admin.faisaldwiki69.workers.dev
CT=$(curl -sS -X POST $BASE/api/v1/auth/login -H 'content-type: application/json' \
     -d '{"email":"ayu@example.com","password":"Connect#2026"}' | jq -r .data.access_token)
ORDER_ID=<uuid order milik penumpang itu>

curl -sS -X POST "$BASE/api/v1/orders/$ORDER_ID/channel-ticket" -H "Authorization: Bearer $CT" | jq
# → salin data.ticket, lalu sambung:
bun -e '
const ws = new WebSocket(process.argv[1] + "?ticket=" + process.argv[2]);
ws.onmessage = (e) => console.log(JSON.parse(e.data));
ws.onclose = (e) => console.log("closed", e.code, e.reason);
' "wss://connect-admin.faisaldwiki69.workers.dev/api/v1/orders/$ORDER_ID/channel" "<ticket>"
```

Sementara socket terbuka, jalankan dari terminal lain: `POST /driver/location` (driver)
atau `POST /orders/{id}/accept` — event harus muncul dalam hitungan detik.

### 6.3 Berapa socket yang sedang menyimak

```bash
# butuh cookie sesi dashboard (staff)
curl -s -b cookies.txt "$BASE/api/v1/admin/orders/$ORDER_ID/channel-stats" | jq
# → { "realtime_active": true, "sockets": 2, "roles": ["customer", "driver"] }
```

### 6.4 Log & gejala

```bash
cd admin_api
CLOUDFLARE_ACCOUNT_ID=d3ee240835c197d74ed87d9b9dc034e8 ./node_modules/.bin/wrangler tail --format json > /tmp/tail.log 2>&1 &
sed 's/\\"/"/g' /tmp/tail.log | grep -o 'realtime_[a-z_]*.\{0,200\}' | head
```

| Gejala | Arti | Tindakan |
| --- | --- | --- |
| `realtime_publish_failed` | RPC ke DO gagal (order tetap tersimpan) | cek binding `ORDER_CHANNEL` & version DO; event hilang tidak fatal — klien tetap sinkron lewat polling |
| Klien tidak dapat `ready` | tiket kedaluwarsa / order bukan miliknya | pastikan tiket diminta **tepat sebelum** sambung (TTL 60 dtk) |
| Klien terputus tiap ±1 menit | heartbeat tidak dikirim | kirim `ping` tiap 30 dtk |
| Event lokasi tidak muncul | lokasi dikirim saat order belum di-ACC, atau driver bukan pemilik order itu | lihat §2.4 |
| `CHANNEL_UNAVAILABLE` (501) | binding DO tidak ada di worker itu | pasang `durable_objects` + migration di `wrangler.jsonc`, jalankan `bun run types`, deploy ulang |
| Halaman dashboard/aset rusak | `main` di `wrangler.jsonc` salah (bukan `./src/worker.ts`) | kembalikan `main` dan deploy; smoke test `/login`, `/dashboard`, `/_astro/<file>` |

## 7. Batasan v1 & rencana berikutnya

- Kanal **tidak menyimpan riwayat**: klien wajib resync lewat `track` setiap kali
  tersambung ulang (protokol v1 sengaja sederhana).
- Belum ada siaran untuk penumpang yang **belum** punya driver (pratinjau sebelum ACC
  cukup satu panggilan `track`/`route`).
- Belum ada presence/typing, chat, atau push notification; kanal hanya status + posisi.
- Kalau nanti perlu chat dalam aplikasi atau banyak DO per order (mis. peran ops),
  pola yang sama bisa dipakai dengan binding DO tambahan + migration `v2`.
