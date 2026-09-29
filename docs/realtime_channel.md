# Connect — Kanal Realtime (WebSocket + Durable Object)

Dokumen ini menjelaskan cara pembaruan **didorong** ke aplikasi driver & penumpang serta ke
dashboard, tanpa ada satu pun permintaan berkala, plus cara mengecek dan merawatnya.

Status: **live dan terverifikasi** di `https://connect-admin.faisaldwiki69.workers.dev`
(lihat §6).

**Tidak ada polling di sistem ini.** Endpoint baca (`GET /orders/{id}/track`,
`GET /driver/orders/available`, `GET /admin/simulation/requests`) semuanya adalah
**snapshot**: dipanggil sekali saat layar dibuka dan sekali lagi setiap kanal tersambung
(termasuk setelah putus). Klien yang memanggilnya berulang-ulang secara berkala adalah bug,
bukan pola.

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
    │◀── GET /driver/orders/available (snapshot saat sambung) │                        │
```

Kanal yang sama juga melayani **daftar**, bukan hanya satu perjalanan (§2.2): permintaan
penumpang baru sampai ke dashboard, dan order baru sampai ke driver yang posisinya di dekat
titik jemput — keduanya tanpa satu pun permintaan berkala.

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
(`customer`, `driver`, atau `staff`), ditandatangani HMAC-SHA256 (`src/realtime/channel-ticket.ts`).

| Kondisi | Respons |
| --- | --- |
| token salah/absen | `401 UNAUTHENTICATED` |
| bukan order milik penumpang itu / driver belum ditugaskan ke order itu | `404 NOT_FOUND` |
| order selesai/dibatalkan | tetap `200` (klien lama yang belum menutup layar masih boleh menyimak) |

Endpoint yang sama juga ada untuk **kanal feed** (§2.2):

```http
POST /api/v1/admin/simulation/requests/channel-ticket   (cookie sesi staf, izin `simulation:run`)
POST /api/v1/driver/orders/channel-ticket                (token driver)
```

**Peran `staff` (dashboard).** Browser dashboard tidak memegang bearer token, jadi staf menukar
tiket lewat **sesi cookie** dan endpoint berbeda:

```http
POST /api/v1/admin/orders/{id}/channel-ticket     (cookie sesi staf, izin `order:read`)
```

Tiketnya sama bentuknya (60 detik, satu order, HMAC), hanya `role`-nya `staff`. Yang boleh
menyimak: staf mana pun yang boleh membuka halaman order itu — `orderChannelAccess()` sengaja
mengembalikan `true` untuk peran ini karena dashboard memang menampilkan semua order, dan
otorisasinya dijaga di endpoint tiket lewat izin `order:read` (tanpa sesi → `401`). Kanal ini
**baca saja**: protokol v1 tidak punya perintah tulis, jadi staf tidak bisa mengubah order lewat
WebSocket — aksi tetap lewat endpoint HTTP yang diperiksa izinnya. Dipakai halaman `/simulasi`
untuk memantau posisi driver tanpa polling.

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

### 2.2b Kanal feed: satu DO untuk sebuah daftar

Kanal **order** melekat pada satu perjalanan. Dua daftar di sistem ini berubah karena
perbuatan pihak lain, dan keduanya punya kanal **feed** sendiri:

| Kanal | Kunci DO | Jalur socket | Peran | Isi |
| --- | --- | --- | --- | --- |
| Permintaan masuk | `staff:requests` | `/api/v1/admin/simulation/requests/channel` | `staff` | order `pending`/`searching_driver` tanpa driver |
| Tawaran driver | `driver:{id}:offers` | `/api/v1/driver/orders/channel` | `driver` | order baru di sekitar posisi driver itu |

```jsonc
// permintaan penumpang baru — kartunya ikut dikirim, jadi klien tidak perlu memanggil API
{ "type": "request.available", "request": { "id": "…", "code": "ORD-2026-0007",
  "status": "pending", "total": 18000, "customer": {…}, "pickup": {…}, "drop": {…},
  "created_at": "…", "waiting_seconds": 0 }, "at": "…" }

// permintaan hilang: diambil staf lain / dapat driver / dibatalkan penumpang
{ "type": "request.removed", "request_id": "…", "reason": "assigned|cancelled", "at": "…" }

// order baru di sekitar driver (jarak dihitung dari posisi driver saat event dibuat)
{ "type": "order.available", "offer": { "order_id": "…", "code": "…",
  "pickup": {…}, "drop": {…}, "total": 18000, "customer_name": "Ayu",
  "distance_to_pickup_meters": 812, "created_at": "…" }, "at": "…" }

// order di sekitar driver sudah tidak bisa diambil lagi
{ "type": "order.removed", "order_id": "…", "at": "…" }
```

Kunci kanal feed **diturunkan dari identitas di dalam tiket**, bukan dari URL: tiket feed
driver diberi kunci `driver:{id driver yang login}:offers`, jadi menebak URL tidak membuat
seorang driver bisa menyimak tawaran driver lain. Peran juga dikunci per jenis kanal
(`staff` hanya untuk feed permintaan, `driver` hanya untuk feed tawaran) — lihat
`expectedChannelKey()`/`channelAllowsRole()` di `src/realtime/channels.ts`.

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

// 4) pesan chat baru di percakapan order (penumpang ↔ driver)
{ "type": "chat.message", "order_id": "…",
  "message": { "id": "…", "sender_role": "driver", "sender_name": "Budi Santoso",
               "body": "Siap, saya berhenti di depan halte", "read_at": null, "created_at": "…" },
  "at": "…" }

// 5) lawan bicara membuka layar chatnya (satu event per pengambilan daftar, bukan per pesan)
{ "type": "chat.read", "order_id": "…", "reader": "driver",
  "last_read_message_id": "…", "read_at": "…", "at": "…" }

// 6) jawaban ping
{ "type": "pong", "at": "…" }

// 7) pesan klien tidak dikenal
{ "type": "error", "code": "CHANNEL_UNKNOWN_MESSAGE", "at": "…" }
```

Yang **tidak** ikut dikirim: geometri rute (`points`/`geometry`, ratusan titik).
Event hanya membawa `route.computed_at`; klien menggambar ulang polyline hanya bila
nilai itu berubah, dan mengambil geometrinya dari `GET /orders/{id}/track`
(lihat `docs/route_tracking_flow.md`).

Pesan dari klien hanya `{"type":"ping"}` (dijawab `pong`). Perintah tulis lewat socket
tidak ada di protokol v1 — termasuk chat: **menulis pesan tetap lewat HTTP**
(`POST /api/v1/orders/{id}/messages`), kanal hanya membawa `chat.message` hasilnya.
Kontrak chat lengkap ada di [`docs/chat_api.md`](./chat_api.md).

### 2.4 Kapan event dipancarkan

| Sumber | Event |
| --- | --- |
| `transitionOrder()` — satu-satunya jalur perubahan status | `order.status` |
| `driverAcceptOrder()` | `order.status: driver_assigned` |
| `assignDriverToOrder()` (staff menugaskan driver) | `order.status: driver_assigned` |
| `POST /api/v1/driver/location` | `driver.location` untuk **setiap order aktif driver itu** |
| `POST /orders/{id}/pickup-complete`, `complete`, `cancel`, `arrive`, `start`, `arriving` | lewat `transitionOrder` → `order.status` |
| `placeOrderForCustomer()` (penumpang memesan) | `request.available` ke feed staf **dan** `order.available` ke feed tiap driver online dalam radius (`DRIVER_OFFER_RADIUS_METERS`, default 5 km) |
| `assignDriverToOrder()` / `driverAcceptOrder()` | `request.removed` (reason `assigned`) + `order.removed` |
| `transitionOrder()` meninggalkan `pending`/`searching_driver` tanpa driver (mis. dibatalkan) | `request.removed` (reason `cancelled`) + `order.removed` |
| `sendOrderMessage()` — `POST /api/v1/orders/{id}/messages` | `chat.message` ke kanal order (termasuk kembali ke pengirim, yang membuangnya sebagai duplikat lewat `message.id`) |
| `listOrderMessages()` — `GET /api/v1/orders/{id}/messages` | `chat.read` untuk pesan lawan bicara yang baru saja ditandai terbaca |

Catatan penting: lokasi driver **tidak** disiarkan sebelum order di-ACC (driver belum
terikat ke order mana pun) — penumpang baru melihat pergerakan setelah `driver_assigned`.

Semua siaran feed bersifat **best-effort**: kegagalan RPC ke DO dicatat sebagai
`request_feed_publish_failed` / `driver_feed_publish_failed` dan tidak pernah menggagalkan
pembuatan atau pembatalan order. Klien menutup selisihnya dengan snapshot saat menyambung.

## 3. Aturan klien (wajib)

1. **Snapshot dulu, event kemudian.** Setelah tersambung (dan setiap kali tersambung
   ulang), panggil `GET /orders/{id}/track` sekali untuk mengambil snapshot lengkap
   (geometri rute, progres, status, data driver). Kanal **tidak menyimpan riwayat
   event**, jadi apa pun yang terlewat saat putus tidak dikirim ulang. Layar chat memakai
   aturan yang sama dengan `GET /orders/{id}/messages` — dan karena pesan punya id stabil,
   celah pesan ditambal dengan `?after=<id terakhir>` alih-alih mengambil seluruh riwayat
   (lihat [`docs/chat_api.md`](./chat_api.md)).
2. **Heartbeat.** Kirim `{"type":"ping"}` setiap `heartbeat_seconds` (30 dtk). Kalau
   tidak ada `pong` dalam 10 dtk, anggap koneksi mati lalu sambung ulang.
3. **Tiket selalu baru saat menyambung ulang.** Tiket hidup 60 dtk, jadi jangan
   disimpan lama — minta tiket baru sebelum setiap percobaan sambung.
4. **Backoff saat putus, tanpa polling.** Gagal sambung → coba lagi 1s, 2s, 5s, 15s, 30s
   (maks 30s). Selama socket belum tersambung, layar menandai dirinya sedang menyambung ulang
   dan **tidak meminta data berkala** — jangan menyalakan timer sebagai pengganti. Yang boleh:
   satu snapshot tepat setelah sambungan berikutnya berhasil (aturan 1).
5. **Snapshot saat reconnect, bukan timer.** Karena kanal tidak punya riwayat, snapshot setelah
   tersambung itulah satu-satunya mekanisme pemulihan: satu permintaan per sambungan, bukan
   "tiap N detik sampai socket kembali".
6. **Idempoten.** Event boleh datang berulang/berurutan berbeda (mis. sesudah snapshot):
   terapkan berdasarkan `status`/`computed_at`, bukan urutan kedatangan.
7. **Tutup socket** saat layar order ditutup atau order `completed`/`cancelled`.
8. **Jangan memakai laporan lokasi berkala untuk menggerakkan peta di dashboard.** `/simulasi`
   menggerakkan markernya di browser dan hanya melapor ke server saat driver **tiba**; server
   yang menentukan status, bukan denyut laporan.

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
| `src/realtime/order-channel.ts` | Durable Object `OrderChannel` — satu kelas untuk kanal order **dan** feed (hibernation, broadcast, ping/pong) |
| `src/realtime/channels.ts` | satu sumber kebenaran jalur kanal, kunci DO, peran yang sah, dan `mintChannelTicket()` |
| `src/realtime/channel-ticket.ts` | tiket HMAC 60 dtk (`issue`, `decode`, `verify`) |
| `src/realtime/channel-route.ts` | guard upgrade di entry: origin + tiket + kepemilikan order → DO |
| `src/realtime/publish.ts` | `publishOrderEvent()`, `publishStaffRequestsEvent()`, `publishDriverOffersEvent()` |
| `src/server/request-feed.service.ts` | isi event feed: snapshot permintaan, tawaran per driver, kapan dipancarkan |
| `src/types/realtime.ts` | tipe event + kunci feed + versi protokol + heartbeat |
| `src/pages/api/v1/orders/[id]/channel-ticket.ts` | endpoint penukar tiket (penumpang/driver) |
| `src/pages/api/v1/admin/orders/[id]/channel-ticket.ts` | endpoint penukar tiket untuk staf (sesi cookie) |
| `src/pages/api/v1/admin/simulation/requests/channel-ticket.ts` | endpoint tiket feed permintaan (staf) |
| `src/pages/api/v1/driver/orders/channel-ticket.ts` | endpoint tiket feed tawaran (driver) |
| `src/pages/api/v1/admin/orders/[id]/channel-stats.ts` | pemantauan socket (staff) |
| `tests/unit/channel-ticket.test.ts` | unit test tiket (tanda tangan, TTL, order lain, kunci feed) |
| `tests/unit/channel-routing.test.ts` | unit test jalur/kunci/peran kanal + `resolveChannelRequest()` |
| `scripts/check-realtime-channel.ts` | verifikasi end-to-end kanal order, kanal feed, dan chat |

## 6. Cara mengecek

### 6.1 Verifikasi otomatis

```bash
cd admin_api
BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bun run scripts/check-realtime-channel.ts
```

Yang diperiksa: tiket ditolak untuk penumpang lain / driver belum ditugaskan / tanpa
token, `426` untuk request non-upgrade, sambung tanpa tiket & tiket palsu ditolak,
penumpang menerima `ready` + `pong`, event `driver.location` (lengkap dengan progres)
dan `order.status` sampai `completed`, kanal driver menerima siaran yang sama, **kanal staf**
(tiket lewat sesi cookie, `role=staff`) menerima `driver.location` + `order.status` yang sama
sementara tiket tanpa sesi ditolak `401`, socket ditutup bersih, dan — bagian **kanal feed** —
tiket feed tanpa sesi/token ditolak `401`, order baru yang dipesan penumpang muncul di feed staf
(`request.available`) **dan** di feed driver yang sedang online di dekat titik jemput
(`order.available` dengan jarak yang masuk radius), lalu pembatalannya menghapus keduanya
(`request.removed` / `order.removed`) — dan bagian **chat** — pesan penumpang sampai ke driver
lewat kanal order (dan balasannya sebaliknya), penolakan pesan kosong/kepanjangan dan order
milik orang lain, tanda "sudah dibaca" (`chat.read`) sampai ke pengirim, mode `?after=` hanya
memuat pesan yang lebih baru, serta penutupan tulis setelah perjalanan selesai. Exit code
`0` = semua lolos.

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
| `realtime_publish_failed` | RPC ke DO gagal (order tetap tersimpan) | cek binding `ORDER_CHANNEL` & version DO; event hilang tidak fatal — klien menyamakan diri lewat snapshot saat tersambung |
| `request_feed_publish_failed` / `driver_feed_publish_failed` | siaran daftar (permintaan masuk / tawaran driver) gagal | sama seperti di atas; kartu yang terlewat muncul pada snapshot berikutnya |
| Kartu permintaan tidak hilang di dashboard | kanal feed staf tidak tersambung (bukan bug siaran) | lihat badge **Realtime** di `/simulasi`: kalau "terputus", tekan "Muat ulang" atau cek tiket feed |
| Klien tidak dapat `ready` | tiket kedaluwarsa / order bukan miliknya | pastikan tiket diminta **tepat sebelum** sambung (TTL 60 dtk) |
| Klien terputus tiap ±1 menit | heartbeat tidak dikirim | kirim `ping` tiap 30 dtk |
| Event lokasi tidak muncul | lokasi dikirim saat order belum di-ACC, atau driver bukan pemilik order itu | lihat §2.4 |
| `CHANNEL_UNAVAILABLE` (501) | binding DO tidak ada di worker itu | pasang `durable_objects` + migration di `wrangler.jsonc`, jalankan `bun run types`, deploy ulang |
| Halaman dashboard/aset rusak | `main` di `wrangler.jsonc` salah (bukan `./src/worker.ts`) | kembalikan `main` dan deploy; smoke test `/login`, `/dashboard`, `/_astro/<file>` |

## 7. Batasan v1 & rencana berikutnya

- Kanal **tidak menyimpan riwayat**: klien wajib resync lewat snapshot setiap kali
  tersambung ulang (protokol v1 sengaja sederhana).
- Feed tawaran driver memakai radius tetap `DRIVER_OFFER_RADIUS_METERS` (5 km). Driver yang
  berada di luar radius tidak menerima event; kalau nanti perlu radius per driver, kuncinya
  sudah per driver sehingga tinggal diubah di `publishOrderOfferAvailable()`.
- `order.removed` dihitung **ulang** dari daftar driver online di sekitar titik jemput, bukan
  dari daftar penerima yang disimpan — driver yang berpindah jauh antar dua event tetap sinkron
  lewat snapshot saat menyambung, bukan lewat siaran.
- **Chat sudah memakai kanal ini** (`chat.message`, `chat.read`) — penulisannya lewat HTTP,
  dan kanal tidak menyimpan riwayat pesan sehingga penambalannya juga lewat snapshot
  (`?after=<id>`). Lihat [`docs/chat_api.md`](./chat_api.md).
- Belum ada presence/typing, lampiran pesan, atau push notification; kanal hanya status,
  posisi, dan pesan teks.
- Kalau nanti perlu kanal per pengguna (banyak order sekaligus di satu socket), pola yang
  sama bisa dipakai dengan binding DO tambahan + migration `v2`.
