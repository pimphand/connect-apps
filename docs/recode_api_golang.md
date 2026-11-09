# Connect — Recode API & WebSocket ke Go 1.27 (Echo v5 + GORM)

Dokumen kerja untuk menulis ulang **seluruh lapisan mesin** `admin_api` — REST API **dan**
WebSocket realtime — dari TypeScript/Astro + container `ws_gateway` menjadi **satu binary
Go 1.27** dengan **Echo v5** dan **GORM**, sekali cutover (_big-bang_).

Status: **rencana + kerangka F1**. Sudah ada `go_api/` (Go 1.27: tiga listener, `/api/health`,
`/healthz`, `/internal/health`), `go_api/Dockerfile`, dan service compose `go_api` (profil `go`)
di `admin_api/docker-compose.yml`. Handler bisnis, hub WebSocket (F6), dan `httpx` envelope
belum ada.

Gateway WebSocket yang sekarang berdiri sendiri (`ws_gateway/`, Go 1.24) **tidak dipertahankan
sebagai container terpisah**: kodenya diangkat ke `go_api`, `go.mod`-nya dinaikkan ke Go 1.27,
dan hop HTTP otorisasi/publish dihapus (§8).

Bacaan pendamping:

| Dokumen | Dipakai untuk |
| --- | --- |
| `admin_api/PROGRESS.md` | keadaan runtime sekarang (Node + Astro, VPS, Nginx, compose) |
| `docs/connect_admin_api_prompt.md` (CTX-5) | kontrak API yang jadi acuan klien Flutter |
| `docs/realtime_channel.md` | protokol kanal realtime, tiket, aturan snapshot |
| `docs/chat_api.md` | kontrak chat per order (termasuk gambar) |
| `docs/route_tracking_flow.md` | rute, progres, ETA |
| `docs/phase3_rating.md`, `docs/phase2_*` | aturan domain yang harus ikut pindah |
| `go_api/PROGRESS.md` | status pelaksanaan F0–F9: butir per fase, log verifikasi, blocker |

---

## 0. Ringkasan keputusan

| Aspek | Keputusan | Konsekuensi |
| --- | --- | --- |
| Cakupan | **API + WebSocket**: `/api/v1/*` (termasuk `/api/v1/webhooks/midtrans`), `/api/dashboard/*`, `/api/health`, `/internal/*`, dan kanal realtime `/api/v1/**/channel` | Halaman `/dashboard/*`, `/simulasi`, `/login`, aset statis, dan `/api/auth/*` tetap di Node/Astro |
| Strategi | **Big-bang** — semua endpoint ditulis dulu, lalu tukar upstream Nginx sekali | Tidak ada dua implementasi hidup berdampingan; jalur mundur = kembalikan upstream |
| Framework | **Echo v5** (`github.com/labstack/echo/v5`) | Handler `func(c *echo.Context) error`, binding struct-tag, middleware bergaya `net/http` |
| ORM | **GORM** (`gorm.io/gorm` + `gorm.io/driver/postgres`) | CRUD cepat; query berat tetap SQL mentah (§6.3) |
| Versi Go | **1.27.x** (rilis Agustus 2026) | Boleh memakai `uuid` stdlib, `encoding/json` berbasis v2, profil `goroutineleak`, `testing/synctest` |
| Skema & migrasi | **Tetap Drizzle** di `admin_api` (satu pemilik) | Go **tidak pernah** `AutoMigrate`; model mengikuti SQL yang ada |
| Gateway WS | **Digabung** ke binary `go_api` sebagai listener tersendiri; container `ws_gateway` pensiun | Otorisasi kanal menjadi pemanggilan fungsi (tanpa hop HTTP `x-internal-token`), `ws_gateway/` + Dockerfile-nya dihapus di F9 |
| Protokol kanal | **Tidak berubah**: versi 1, satu arah (klien hanya `ping`) | Klien Flutter tidak perlu di-deploy ulang; `ready`/`pong`/`error`, heartbeat 30 dtk, dan format tiket tetap (§8.2–8.3) |
| Penjadwal | Pindah ke Go (`time.Ticker` 60 detik + timer per order) | `AUTO_CRON` Node **wajib** dimatikan saat cutover |
| Sesi staf | Dibuat Node (`/api/auth/*`), **dibaca** Go dari tabel `dashboard_sessions` | Tidak ada perubahan pada cookie atau tabel; RBAC dijaga lewat kode generated (§5.8) |

---

## 1. Ruang lingkup

### 1.1 Yang pindah

Angka diambil dari `admin_api` pada 21 Okt 2026 — dipakai sebagai daftar periksa porting.

| Bagian | Jumlah | Keterangan |
| --- | --- | --- |
| Berkas handler | **97** | `src/pages/api/**/*.ts` → **107 operasi HTTP** (beberapa berkas punya `GET`+`POST`/`PATCH`/`DELETE`) |
| Service domain | **34** | `src/server/*.ts` → paket `internal/...` |
| Berkas gateway | **6** | `ws_gateway/*.go` (~800 baris) + `Dockerfile` — diangkat ke `internal/realtime`, bukan ditulis ulang dari nol |
| Tabel Postgres | **30** | 18 migrasi Drizzle (`0000`–`0017`) |
| Fungsi murni | 12 modul | `src/lib/*.ts` — paling rawan diam-diam berubah perilaku |
| Uji Vitest | **493** | Acuan paritas; tidak dipindah apa adanya, tapi setiap aturan wajib punya uji Go |
| Skrip verifikasi live | 6 | `scripts/check-*.{sh,ts}` — jadi gerbang paritas (§11) |
| Penjadwal | 2 | `runOfferScheduler` tiap 60 dtk + timer jendela tawaran per order |

Rincian per grup ada di **Lampiran A**.

### 1.2 Yang tidak pindah

| Bagian | Alasan |
| --- | --- |
| Halaman `/dashboard/*`, `/simulasi`, `/login`, `/adminer.php` | Masih dirender Astro/Vue; memindahkannya bukan bagian "recode API" |
| `/api/auth/login`, `/api/auth/logout` (staf) | Satu-satunya penulis `dashboard_sessions`; dimiliki dashboard |
| Penyajian aset `dist/client` | Milik `src/server/main.ts` Node |
| Skema database & berkas migrasi | Dimiliki Drizzle; lihat §1.3 |

Container `ws_gateway` bukan pengecualian: kodenya pindah ke `go_api` (§8). Yang dihapus hanya
image/Dockerfile dan service compose-nya; container lama tetap hidup sampai H+7 sebagai jalur
rollback.

### 1.3 Konsekuensi: dua proses, satu database

Ini keputusan yang paling menentukan keamanan migrasi, jadi ditulis eksplisit:

1. **Satu penulis per tabel.** Untuk setiap tabel API, hanya Go yang menulis setelah
   cutover. Pengecualian yang disengaja: `dashboard_sessions`, `staff_users.last_login_at`,
   dan `login_attempts` (login staf) tetap ditulis Node. Halaman dashboard **hanya membaca**
   lewat Drizzle; semua aksi dashboard (`POST /api/dashboard/*`) sudah pindah ke Go.
2. **Migrasi tetap satu arah.**   `bun run db:migrate` (Drizzle) tetap satu-satunya yang mengubah skema. Go membuka koneksi read/write tetapi tidak pernah mengubah DDL — **tanpa**
   `AutoMigrate` sama sekali.
3. **Perubahan skema harus additive.** Kalau sebuah fase butuh kolom baru, kolom itu
   ditambahkan lewat Drizzle **sebelum** deploy Go, dan tetap kompatibel dengan Node
   (supaya rollback tidak kehilangan data).
4. **Tidak ada migrasi data.** Kedua proses memakai tabel, tipe, dan nilai yang sama;
   periode big-bang tidak memindahkan baris apa pun.

---

## 2. Arsitektur target

```text
                    ┌──────────────────────────────────┐
   Internet ──TLS──▶│ Nginx (host)                     │
                    │  admin.<domain>   ws.<domain>    │
                    └───┬──────────────────────┬───────┘
             /api/ , /   │                      │ ws.<domain>
                         ▼                      ▼
                ┌───────────────────────┐  ┌───────────────┐
                │ go_api (Go 1.27)      │  │ admin_api     │
                │  :8080 REST + dash    │  │ (Node/Astro)  │
                │  :8090 WebSocket      │  │ :8787         │
                │  :8088 internal/health│  │ /dashboard    │
                │                       │  │ /simulasi     │
                │  hub + scheduler      │  │ /api/auth     │
                └──────────┬────────────┘  └──────┬────────┘
                           │                      │
                           └──────────┬───────────┘
                                      ▼
                             ┌─────────────────┐   ┌────────────────┐
                             │ Postgres        │   │ volume uploads │
                             │ (Supabase /     │   │ (Go)           │
                             │  compose)       │   └────────────────┘
                             └─────────────────┘
```

`ws_gateway` **tidak ada lagi** di diagram: koneksi WebSocket dipegang listener `:8090` milik
`go_api`. Selama jendela cutover, container lama masih hidup di host port `8090` sementara
listener Go memakai host port `8091` — keduanya bisa hidup bersamaan supaya rollback hanya
perlu menukar satu baris Nginx (§10.4).

| Listener | Port | Dipublikasikan | Isi |
| --- | --- | --- | --- |
| `go_api` REST | `8080` | loopback saja (`127.0.0.1:8080`) | `/api/v1/*` (termasuk webhook Midtrans), `/api/dashboard/*`, `/api/health` |
| `go_api` WebSocket | `8090` di container, `8091` di host selama cutover | loopback saja (publik lewat `ws.<domain>`) | kanal `/api/v1/**/channel`, `GET /healthz` |
| `go_api` internal | `8088` | **tidak** | `GET /internal/health`, pprof (tidak ada lagi `/internal/channel/authorize`) |
| `admin_api` (Node) | `8787` | loopback saja | halaman + `/api/auth/*` + aset |
| `ws_gateway` lama | `8090` host | loopback saja | hanya selama rollback, dipensiunkan di F9 |
| Postgres | `5433` | loopback saja | sama seperti sekarang |

### 2.1 Perubahan Nginx

Tiga blok berubah: API, WebSocket, dan halaman. Sisanya tetap seperti
`docker/nginx.conf.example` sekarang.

```nginx
# vhost admin.<domain>
location /api/ {
    proxy_pass http://127.0.0.1:8080;
    proxy_set_header Host              $host;
    proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;   # dibaca Go, bukan Node
    proxy_read_timeout 60s;
}

# Jangan pernah meneruskan jalur internal ke publik
location /internal/ { return 404; }

# Halaman dashboard & login staf
location / {
    proxy_pass http://127.0.0.1:8787;
    proxy_set_header Host              $host;
    proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
}

# vhost ws.<domain> — sebelumnya ke ws_gateway:8090
location / {
    proxy_pass http://127.0.0.1:8091;            # listener WebSocket go_api
    proxy_http_version 1.1;
    proxy_set_header Upgrade    $http_upgrade;   # wajib: tanpa ini upgrade jadi 400
    proxy_set_header Connection "upgrade";
    proxy_set_header Host       $host;
    proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_read_timeout  3600s;                   # socket berumur panjang
    proxy_send_timeout  3600s;
}
```

Go **tidak** meniru trik `socket.encrypted` milik Node: protokol ditentukan dari
`X-Forwarded-Proto` (dipercaya hanya karena port 8080 loopback), dengan env `TRUST_PROXY`
(`true` bawaan) untuk mematikannya bila server dibuka langsung.

---

## 3. Stack & versi

Versi di bawah dicek langsung ke `proxy.golang.org` pada 21 Okt 2026, bukan dari ingatan.

| Komponen | Versi | Kenapa |
| --- | --- | --- |
| Go | **1.27.x** | `uuid` stdlib, `encoding/json` v2, profil `goroutineleak`, `testing/synctest` |
| Echo | `github.com/labstack/echo/v5` **v5.4.0** | Router cepat, binding struct-tag, kompatibel `net/http` (penting: upgrade WebSocket & `httptest`) |
| Middleware Echo | `echo/v5/middleware` (satu modul) | `RequestLogger`, `Recover`; batas badan & tenggat ditangani di `httpx` bila middleware bawaan tidak dipakai |
| GORM | `gorm.io/gorm` **v1.31.2** | ORM yang dipilih pemilik produk |
| Driver Postgres | `gorm.io/driver/postgres` **v1.6.3** | Berbasis pgx v5 (`github.com/jackc/pgx/v5` **v5.11.0**) |
| Validasi | `github.com/go-playground/validator/v10` **v10.30.5** | Echo v5 tidak memaksa satu validator; dipanggil manual di `internal/httpx` |
| JWT | `github.com/golang-jwt/jwt/v5` **v5.3.1** | HS256, issuer & audience sama dengan `jose` |
| JWKS Google | `github.com/lestrrat-go/jwx/v3` **v3.3.0** | `jwk.Cache` untuk `driver/auth/google` |
| WebSocket | `github.com/gorilla/websocket` **v1.5.3** | Sama seperti gateway sekarang, tetapi kini dimiliki `go_api`; `CheckOrigin` **tidak** lagi `true` (§8.4) |
| UUID | **`uuid` (stdlib, Go 1.27)** | `uuid.NewV4()` untuk id baru; tidak perlu `google/uuid` |
| Log | `log/slog` | JSON handler, field sama dengan logger Node (`request_id`, `route`, `status`, `duration_ms`) |
| Migrasi | Drizzle (tetap di Node) | §1.3 — `goose`/`golang-migrate` **tidak** dipakai di fase ini |

Catatan penggabungan gateway: `ws_gateway/` sekarang modul Go 1.24 tersendiri. Saat diangkat,
`hub.go`, `handlers.go`, dan bagian protokol pindah ke `internal/realtime/`; modulnya menjadi
satu `go_api` dengan `go 1.27.0`+; dan `authorize.go` **tidak** ikut sebagai klien HTTP —
logikanya diganti pemanggilan fungsi `channelAccess()` di proses yang sama (§8.4).

**Sengaja tidak dipakai**

| Kandidat | Alasan ditolak |
| --- | --- |
| `GORM AutoMigrate` | Akan bertabrakan dengan Drizzle dan bisa mengubah DDL diam-diam |
| SDK Firebase Admin / SDK Midtrans | Keduanya cukup HTTP + `crypto`: FCM v1 (JWT RS256) dan Snap (HTTP + SHA-512) |
| `encoding/json/v2` langsung | API v1 (yang kini di-backend v2) sudah cukup; v2 menolak UTF-8 tidak valid & kunci duplikat — perubahan perilaku yang tidak diminta klien |
| Fiber | Tidak memakai `net/http`; menyulitkan pemakaian ulang `gorilla/websocket` dan `httptest` |
| Redis | Belum perlu: satu VPS, satu replika (§8.4) |

---

## 4. Struktur repo

`go_api/` berdampingan dengan `admin_api/` dan `ws_gateway/` (bukan di dalam `admin_api`,
supaya `bun install` tidak menyentuhnya dan CI bisa memisahkan toolchain). Setelah F9,
`ws_gateway/` hilang dan hanya `go_api/` yang memegang realtime.

```text
go_api/
  Dockerfile                       # Go 1.27 build → alpine non-root, healthcheck /api/health
  .dockerignore                    # rahasia, artefak, dan data runtime tidak ikut konteks build
  PROGRESS.md                      # papan status F0–F9 (butir, log verifikasi, blocker)
  cmd/connect-api/main.go          # tiga listener + shutdown (penjadwal menyusul di F6)
  internal/config/config.go        # pembacaan env, validasi wajib
  internal/httpx/                  # envelope, error, request-id, middleware, binding, upload
  internal/auth/                   # jwt, refresh, session staf, password pbkdf2, rbac, tiket kanal
  internal/store/                  # koneksi, model GORM, tipe khusus (Timestamp, JSONB)
  internal/domain/order/           # state machine + service + DTO order
  internal/domain/driver/          # profil, dokumen, ketersediaan, lokasi, penawaran
  internal/domain/customer/        # akun, perangkat
  internal/domain/wallet/          # saldo penumpang + driver, ledger, top up
  internal/domain/payment/         # Midtrans, webhook, refund
  internal/domain/chat/            # pesan + gambar
  internal/domain/fare/            # tarif, voucher, estimasi
  internal/domain/rating/
  internal/domain/simulation/      # halaman /simulasi (API-nya)
  internal/domain/settings/        # radius, jendela tawaran, fare config
  internal/domain/admin/           # endpoint staf /api/v1/admin/*
  internal/realtime/               # hub socket, upgrade+otorisasi, tiket, protokol v1, scheduler tawaran
  internal/realtime/gateway/       # hasil angkat ws_gateway: hub, handler upgrade, event ready/pong
  internal/platform/osrm/          # routing + progres
  internal/platform/fcm/           # push (JWT RS256 → FCM v1)
  internal/platform/disk/          # unggahan (pengganti R2/disk Node)
  testdata/parity/                 # rekaman respons Node untuk uji paritas (§11)
  internal/contract/               # uji paritas + golden file
```

| Paket | Aturan |
| --- | --- |
| `httpx` | Satu-satunya tempat yang menulis `{"data":…}` / `{"error":…}`. Handler tidak boleh menyusun JSON error sendiri |
| `store` | Hanya model + query. Tidak ada aturan bisnis, tidak ada HTTP |
| `domain/*` | Aturan bisnis + transaksi. Tidak tahu Echo |
| `realtime` | Tiket, otorisasi kanal, hub socket, protokol v1, scheduler. Tidak ada hop HTTP ke gateway |
| `platform/*` | Klien pihak ketiga; selalu punya timeout & fallback seperti versi TS |

---

## 5. Kontrak API yang wajib identik

Bagian ini adalah daftar hal yang **tidak boleh berubah** walau bahasanya berubah. Klien
Flutter di lapangan tidak akan ikut di-deploy bersamaan.

### 5.1 Envelope sukses

```json
{ "data": { }, "meta": { "request_id": "req_..." } }
```

Daftar:

```json
{ "data": [], "meta": { "request_id": "req_...", "next_cursor": null, "has_more": false } }
```

Aturan:

- `Content-Type: application/json; charset=utf-8` dan `Cache-Control: no-store` pada
  **semua** respons JSON.
- `204` untuk logout/hapus: tanpa body, tetap `Cache-Control: no-store`.
- `meta.request_id` selalu ada; `next_cursor`/`has_more` hanya pada daftar.
- Slice kosong diserialisasi `[]`, **bukan** `null`.

### 5.2 Envelope error & kode

```json
{
  "error": { "code": "ORDER_INVALID_STATUS", "message": "…", "details": {} },
  "meta": { "request_id": "req_..." }
}
```

- `details` **selalu objek**, minimal `{}`.
- `message` berbahasa Indonesia dan tidak pernah membocorkan error driver SQL.
- `429` wajib menyertakan `Retry-After` (detik).
- `code` adalah kontrak publik: klien bercabang pada `code`, bukan `message`.

Kode yang sudah dipakai (dibekukan menjadi konstanta di `internal/httpx/codes.go`):
`VALIDATION_ERROR`, `INVALID_JSON`, `PAYLOAD_TOO_LARGE`, `UNAUTHENTICATED`, `FORBIDDEN`,
`NOT_FOUND`, `INTERNAL_ERROR`, `RATE_LIMITED`, `NOT_IMPLEMENTED`, `IDEMPOTENCY_KEY_REUSED`,
`ORDER_INVALID_STATUS`, `ORDER_ALREADY_ASSIGNED`, `DRIVER_BALANCE_INSUFFICIENT`,
`DRIVER_SUSPENDED`, `GOOGLE_PROFILE_REQUIRED`, `GOOGLE_TOKEN_INVALID`,
`GOOGLE_EMAIL_UNVERIFIED`, `GOOGLE_SIGNIN_UNAVAILABLE`, `GOOGLE_ACCOUNT_CONFLICT`,
`PHONE_TAKEN`, `CHANNEL_TICKET_INVALID`.

Kode error **domain** (mis. `ORDER_*`, `WALLET_*`, `PAYMENT_*`) dikumpulkan ulang saat
porting: `grep -rho "'[A-Z][A-Z_]*'" src/server src/pages/api` lalu dibekukan menjadi daftar
yang diuji “tidak ada string kode error di luar konstanta”.

Validasi (`Zod` → `validator`) harus menghasilkan bentuk yang sama:

```json
{ "fields": { "fare": ["Expected number, received nan"] } }
```

Karena pesan Zod tidak mungkin sama kata per kata, aturannya: **bentuk dan nama field wajib
sama**, teks pesan boleh berbeda, dan klien tidak boleh bergantung pada teks.

### 5.3 `request_id`, header keamanan, CORS, CSRF

- `request_id` = header `x-request-id` masuk bila ada, kalau tidak `req_<32 hex>` (UUID tanpa
  tanda hubung). Dikembalikan di `X-Request-Id` dan `meta.request_id`.
- Header respons wajib menyamai middleware Node: `X-Content-Type-Options: nosniff`,
  `Referrer-Policy: strict-origin-when-cross-origin`, `X-Frame-Options: DENY`,
  `Permissions-Policy: camera=(), microphone=(), geolocation=()`, dan
  `Strict-Transport-Security` saat produksi.
- CORS: allowlist `CORS_ALLOWED_ORIGINS`, `localhost`/`127.0.0.1`/`::1` port apa pun
  diizinkan, **tanpa** `Access-Control-Allow-Credentials`, expose `x-request-id`, preflight
  `OPTIONS` dijawab `204` dengan `Access-Control-Max-Age: 86400`. Origin asing tidak diberi
  header CORS sama sekali.
- CSRF: method tidak aman **dengan** header `Origin` harus same-origin atau origin CORS
  terdaftar; tanpa `Origin` (klien native) diizinkan. Ini pengganti `security.checkOrigin`
  Astro; jangan diganti dengan proteksi berbasis cookie tambahan.
- WebSocket: origin diperiksa di handler upgrade dengan allowlist yang sama
  (`WS_ALLOWED_ORIGINS` + host sendiri). Gateway lama memakai `CheckOrigin: true` karena
  origin sudah diputuskan Node; setelah digabung, **tidak ada pihak lain** yang memeriksanya,
  jadi handler upgrade Go wajib memeriksa sendiri — bukan mewarisi `true` itu.
- `TRUST_PROXY=true` bawaan: percaya `X-Forwarded-Proto` untuk menentukan `https` (cookie
  `Secure`, URL tiket `wss://`).

### 5.4 Waktu & angka

| Hal | Node | Go |
| --- | --- | --- |
| Waktu | `Date.toISOString()` → `2026-09-29T05:00:00.000Z` | tipe `store.Timestamp` dengan layout `2006-01-02T15:04:05.000Z`, selalu UTC |
| Uang | `number` integer rupiah | `int64`, JSON `number` |
| Koordinat | `double precision` → `number` | `float64` |
| Rating | `number \| null` (rata-rata) | `*float64` |
| Null | field nullable dikirim `null` | wajib pointer atau `sql.Null*` **tanpa** `omitempty`; `omitempty` akan menghilangkan field, bukan mengirim `null` |

```go
// internal/store/types.go
type Timestamp struct{ time.Time }

func (t Timestamp) MarshalJSON() ([]byte, error) {
	return []byte(`"` + t.UTC().Format("2006-01-02T15:04:05.000Z") + `"`), nil
}

func (t *Timestamp) UnmarshalJSON(b []byte) error {
	s := strings.Trim(string(b), `"`)
	if s == "null" || s == "" {
		return nil
	}
	parsed, err := time.Parse(time.RFC3339Nano, s)
	if err != nil {
		return err
	}
	t.Time = parsed.UTC()
	return nil
}
```

> Kenapa bukan `time.Time` langsung: `time.Time` menulis `2026-09-29T05:00:00Z` (tanpa
> milidetik) atau `…00.123456Z` (6 digit). Itu masih bisa dibaca `DateTime.parse`, tetapi
> membuat uji paritas berisik dan menyulitkan pembandingan golden file.

**Pengecualian yang disengaja:** event WebSocket `ready`/`pong`/`error` yang dicetak gateway
memakai `time.RFC3339Nano` (mis. `2026-10-21T10:00:00.123456789Z`), bukan ISO milidetik.
Pertahankan begitu saat kode gateway diangkat — klien sudah menerima dua format dari dua jalur,
dan menyeragamkannya diam-diam adalah regresi kontrak.

### 5.5 Kursor & paginasi

- Kursor = `base64url(JSON.stringify({created_at, id}))` — **format byte-identik** supaya
  kursor yang sedang dipegang klien saat cutover tetap sah.
- `created_at` di dalam kursor memakai format ISO milidetik (§5.4).
- `limit` bawaan **20**, maksimum **100**, nilai di luar rentang di-clamp; `limit` bukan
  angka → `VALIDATION_ERROR` (bukan default diam-diam) untuk schema yang memakai
  `z.coerce.number()`.
- Query memakai perbandingan tuple `(created_at, id) < (?, ?)` dengan urutan menurun, dan
  mengambil `limit+1` baris untuk menentukan `has_more`.
- **Semua parameter query opsional wajib menerima string kosong** (`?status=&limit=`) —
  aturan `optionalQuery()` di `src/schemas/orders.ts`. Ini pernah jadi bug tiga kali; di Go
  diterjemahkan menjadi: field kosong = tidak dikirim, dan ada uji tabel untuk setiap schema.

### 5.6 Idempotency

- Header `Idempotency-Key` wajib pada `POST /api/v1/orders`, `cancel`, `rating` (perilaku
  sekarang); tanpa header → `VALIDATION_ERROR`.
- Simpan di `idempotency_keys` (tabel yang sama, kolom sama): key + endpoint + `request_hash`
  + body + status, retensi 24 jam.
- Key sama + hash sama → balas ulang respons tersimpan (status sama, `replayed` internal).
- Key sama + hash beda → `409 IDEMPOTENCY_KEY_REUSED`.
- **Hash**: `sha256(body mentah)` di Go. Node memakai `sha256(JSON.stringify(parsed))`;
  perbedaannya hanya berarti bila key yang sama dipakai sebelum dan sesudah cutover dengan
  body yang sama — kemungkinan sangat kecil, dan konsekuensinya hanya `409` (aman). Jangan
  mencoba mereproduksi urutan kunci `JSON.stringify`.

### 5.7 Rate limit

Port apa adanya (bukan pindah ke middleware in-memory):

1. `INSERT` satu baris hit ke `rate_limit_hits` (bucket);
2. `SELECT count(*)` baris bucket dalam jendela;
3. hapus baris lebih tua dari 24 jam;
4. jika `count > limit` → `429 RATE_LIMITED` + `Retry-After: <windowSeconds>`.

Bucket harus dibentuk dengan string yang sama (`auth:login:ip:1.2.3.4`,
`orders:create:user:<uuid>`, `chat:send:<order>:<role>:<id>`), karena operator membaca tabel
itu saat investigasi.

### 5.8 Auth

| Hal | Detail yang wajib sama |
| --- | --- |
| JWT akses | HS256, `JWT_SECRET`, `iss=JWT_ISSUER`, `aud` `connect-mobile` (penumpang) / `connect-driver` (driver), klaim `sub` + `role`, TTL **15 menit** |
| Refresh | 32 byte acak `base64url`, disimpan sebagai `sha256` hex di `refresh_tokens`, TTL 30 hari, rotasi saat refresh, **semua** token subjek dicabut saat login baru |
| Password | Format `pbkdf2-sha256$<iterasi>$<salt-b64>$<hash-b64>`; verifikasi harus membaca iterasi dari hash (100.000), PBKDF2-HMAC-SHA256, 32 byte, perbandingan waktu-konstan |
| Sesi staf | Cookie `SESSION_COOKIE_NAME` berisi token acak; lookup `sha256(token)` di `dashboard_sessions` join `staff_users`, syarat `revoked_at IS NULL` & `expires_at > now`; perpanjangan geser hanya bila sisa umur < 25% dari TTL |
| Cookie | `HttpOnly`, `SameSite=Lax`, `Path=/`, `Secure` saat produksi, `COOKIE_DOMAIN` opsional |
| Tiket kanal | §8.2 |
| Google | Verifikasi `id_token` lewat JWKS Google; periksa `aud` ∈ `GOOGLE_CLIENT_IDS`, `iss`, `exp`, `email_verified`; tiga kode error dipisah seperti sekarang |
| RBAC | Matriks izin **tidak boleh disalin manual** (§5.8.1) |

#### 5.8.1 RBAC tanpa dua sumber kebenaran

Dashboard (Node) dan API (Go) sama-sama memeriksa izin staf. Menyalin matriks ke Go berarti
dua daftar yang bisa berbeda diam-diam. Karena itu:

1. `src/lib/auth/rbac.ts` tetap satu-satunya sumber (dipakai halaman + endpoint Node).
2. Tambah skrip `bun run rbac:export` → menulis `go_api/internal/auth/rbac.generated.json`.
3. Go memuat file itu dengan `//go:embed` dan membangun map izin saat init.
4. CI menjalankan exporter lalu `git diff --exit-code` — matriks berubah tanpa regenerasi
   akan menggagalkan build.

Hal yang sama berlaku untuk **tabel transisi status order**: exporter menulis
`go_api/internal/domain/order/transitions.generated.json` dari `src/types/orders.ts`, dan uji Go
memastikan perilakunya identik untuk 8×8 pasangan status.

### 5.9 Unggahan & gambar

- Multipart, satu berkas per field; batas ukuran diperiksa **dua kali** (header
  `Content-Length` lalu ukuran nyata) → `413 PAYLOAD_TOO_LARGE`.
- Format dideteksi dari **byte awal berkas**, bukan `Content-Type` klien: WebP/JPEG/PNG,
  dimensi maksimum 4096 px.
- Penyimpanan disk `UPLOAD_DIR` (volume `uploads`), nama objek tidak pernah memakai nama
  dari klien, guard path traversal tetap ada.
- Penyajian gambar tetap lewat endpoint ber-guard; `CHAT_IMAGE_PUBLIC_BASE_URL` hanya diisi
  bila ada Nginx/CDN di depan volume.
- Endpoint `GET .../documents/{kind}/file`, `.../photo`, `.../messages/{id}/image` harus
  mengirim `Content-Type` hasil deteksi byte dan `Cache-Control` yang **dibaca ulang** dari
  handler Node saat ini sebelum ditulis di Go — jangan menebak kebijakan cache untuk berkas
  pribadi.

### 5.10 Aturan JSON lain

- Nama field **snake_case**; jangan mengandalkan konversi otomatis GORM (tag `json` eksplisit).
- Urutan kunci tidak penting bagi klien, tetapi uji paritas menormalkannya (§11).
- `allowed_next_statuses` mengikuti urutan tabel transisi, bukan urutan alfabet.
- Bilangan bulat tidak boleh melewati 2^53 (uang rupiah aman, tetap dijaga `int64`).

### 5.11 Kerangka handler

```go
// internal/httpx/response.go
func OK(c *echo.Context, status int, data any) error {
	return c.JSON(status, map[string]any{
		"data": data,
		"meta": map[string]any{"request_id": RequestID(c)},
	})
}

func Fail(c *echo.Context, err error) error {
	app := AsAppError(err) // non-AppError → INTERNAL_ERROR 500 + log
	c.Response().Header().Set("Cache-Control", "no-store")
	if app.Status == http.StatusTooManyRequests {
		c.Response().Header().Set("Retry-After", strconv.Itoa(RetryAfterSeconds(app)))
	}
	return c.JSON(app.Status, map[string]any{
		"error": map[string]any{"code": app.Code, "message": app.Message, "details": app.Details},
		"meta":  map[string]any{"request_id": RequestID(c)},
	})
}
```

```go
// internal/domain/order/handler.go
func (h *Handler) Create(c *echo.Context) error {
	var in CreateInput
	if err := c.Bind(&in); err != nil {
		return httpx.Fail(c, httpx.Validation("_", "Body request tidak valid."))
	}

	principal, err := auth.Customer(c) // diisi middleware RequireCustomer
	if err != nil {
		return httpx.Fail(c, err)
	}

	out, err := h.svc.Create(c.Request().Context(), principal, in, httpx.IdempotencyKey(c))
	if err != nil {
		return httpx.Fail(c, err) // AppError dari domain, bukan string
	}

	return httpx.OK(c, http.StatusCreated, out)
}
```

---

## 6. Data & GORM

### 6.1 Peta tabel

| Kelompok | Tabel |
| --- | --- |
| Pengguna & auth | `users`, `staff_users`, `dashboard_sessions`, `refresh_tokens`, `login_attempts`, `customer_devices`, `driver_devices` |
| Driver | `drivers`, `driver_documents` |
| Order | `orders`, `order_events`, `order_notes`, `order_sequences`, `fare_configs`, `order_offers`, `order_ratings` |
| Uang | `payments`, `wallets`, `wallet_ledger`, `driver_wallets`, `driver_ledger`, `driver_topup_intents`, `customer_topup_intents` |
| Chat | `order_messages` |
| Voucher | `vouchers`, `voucher_redemptions` |
| Sistem | `idempotency_keys`, `rate_limit_hits`, `offer_settings` |

Detail tipe yang mudah salah:

| Kolom | Drizzle | Go |
| --- | --- | --- |
| `id`/`*_id` | `uuid` default `gen_random_uuid()` | `string`, diisi `uuid.NewV4().String()` saat membuat baris (tetap `type:uuid`) |
| `fare`/`discount`/`total`/`balance`/`amount` | `bigint` | `int64` |
| `*_lat`/`*_lng` | `double precision` | `float64` |
| `drivers.score_x10`, `order_ratings.stars` | `integer` | `int` (skor disimpan ×10, bukan pecahan) |
| Rata-rata rating (`AVG(stars)`) | `numeric` hasil agregat | **wajib** `::float8` di SQL lalu `*float64`; tanpa cast, driver pgx memberi `numeric` yang tidak bisa dipindai ke `float64` |
| `*_at` | `timestamptz` | `store.Timestamp` |
| `status` order | enum `order_status` | `type OrderStatus string` + `gorm:"type:order_status"` |
| `service_type` | `text` | `string` |
| `payment_method` (orders), `actor_type` (order_events) | enum `payment_method` / `actor_type` | string type dengan tag `gorm:"type:payment_method"` dsb. |
| `pickup_route`, `drop_route` | `jsonb` | `json.RawMessage` + `gorm:"type:jsonb"` (bukan `datatypes.JSON`, hindari dependensi baru) |

### 6.2 Aturan GORM

- **Tidak ada** `AutoMigrate`, tidak ada `gorm.Model` (kolom waktu sudah ada di skema, dan
  `deleted_at` hanya dipakai `users`/`drivers` — dikelola manual seperti di `requireCustomer`,
  bukan plugin soft-delete GORM).
- Tag kolom eksplisit: `gorm:"column:pickup_lat"`, `TableName()` eksplisit untuk setiap
  model. Konvensi jamak GORM tidak boleh menebak nama tabel.
- Pool disamakan dengan `src/db/client.ts` Node (jumlah koneksi, idle timeout, connect
  timeout). Set `NowFunc` ke `time.Now().UTC()` supaya `created_at` tidak bergantung zona
  proses.
- `Preload` hanya bila memang dipakai di respons; kalau tidak, join eksplisit. GORM melakukan
  query terpisah per relasi — N+1 mudah muncul di daftar order.
- `RowsAffected == 0` **selalu** diperiksa pada `UPDATE` bersyarat (saldo, transisi status).

### 6.3 Query yang wajib SQL mentah

| Kasus | Alasan |
| --- | --- |
| Kursor `(created_at, id) < (?, ?)` + `LIMIT` | Perbandingan tuple tidak bisa diekspresikan builder GORM tanpa string SQL |
| Nomor order (`order_sequences`, `GREATEST(last_number+1, MAX(...)+1)`) | Satu statement atomik; pernah jadi sumber `500 INTERNAL_ERROR` saat tabrakan |
| Klaim baris `driver_ledger` (`INSERT … ON CONFLICT DO NOTHING`) | Idempotensi uang bergantung pada unique index `(ref_order_id, reason)` |
| Pencarian driver dalam radius + urut jarak | Perlu ekspresi haversine/`earth_distance`; builder akan menyembunyikan bentuk query |
| Audit log dengan `jsonb` `before/after` | Nilai JSON harus dikirim sebagai satu parameter |

### 6.4 Pola transaksi uang

```go
err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
	claim := tx.Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "ref_order_id"}, {Name: "reason"}},
		DoNothing: true,
	}).Create(&driverLedger{ /* trip_earning / platform_fee */ })

	if claim.Error != nil {
		return claim.Error
	}
	if claim.RowsAffected == 0 {
		return nil // sudah pernah dibukukan: retry tidak boleh memotong dua kali
	}

	debit := tx.Model(&store.DriverWallet{}).
		Where("driver_id = ? AND balance >= ?", driverID, fee).
		Update("balance", gorm.Expr("balance - ?", fee))
	if debit.Error != nil {
		return debit.Error
	}
	if debit.RowsAffected == 0 {
		return wallet.ErrInsufficient // → DRIVER_BALANCE_INSUFFICIENT
	}
	return nil
})
```

Aturan pembagian uang tetap di **satu fungsi murni** (`driverSettlementPlan` → `SettlementPlan`)
yang diuji tanpa database, persis seperti sekarang.

---

## 7. Pemetaan modul

### 7.1 Service → paket

| Service TS | Paket Go | Catatan porting |
| --- | --- | --- |
| `auth.service`, `google-signin.service`, `staff.service` | `internal/auth`, `internal/domain/customer`, `internal/domain/driver` | register-or-login Google: jangan menautkan akun lewat nomor telepon |
| `order.service` | `internal/domain/order` | state machine + `transitionOrder` + audit + `order_events` + siaran — satu fungsi pusat |
| `offer.service`, `offer-scheduler.service`, `offer-advance/radius/ranking` | `internal/domain/driver`, `internal/realtime` | gelombang tawaran 15 detik, timer per order |
| `request-feed.service` | `internal/realtime` | feed staf & tawaran driver, radius 5 km |
| `fare.service`, `voucher.service`, `settings.service` | `internal/domain/fare`, `internal/domain/settings` | tarif mengikuti konfigurasi **saat order dibuat** |
| `driver-wallet.service`, `customer-topup.service`, `driver-topup.service` | `internal/domain/wallet` | unique index ledger = kunci idempotensi |
| `payment.service`, `payment-gateway.service` | `internal/domain/payment` | Snap + webhook SHA-512 |
| `chat.service`, `chat-image.service`, `chat-viewer` | `internal/domain/chat` | baca = tandai terbaca + siarkan `chat.read` |
| `route.service`, `lib/routing` | `internal/platform/osrm` + `internal/domain/order` | timeout 8 dtk, fallback garis lurus, cache rute di `orders.*_route` |
| `rating.service` | `internal/domain/rating` | idempotent lewat `Idempotency-Key` |
| `simulation.service`, `lib/simulation` | `internal/domain/simulation` | **tidak** menyalin logika; memanggil service produksi yang sama |
| `dashboard.service` | `internal/domain/admin` | hanya aksi/mutasi; pembacaan halaman tetap Drizzle |
| `driver.service`, `driver-asset.service` | `internal/domain/driver` | dokumen & foto |
| `device.service`, `push.service` | `internal/domain/customer` / `driver`, `internal/platform/fcm` | FCM v1: JWT RS256 + HTTP, gagal-diam |
| `audit.service`, `idempotency.service` | `internal/store`, `internal/httpx` | audit dari aksi staf + event order |
| `dto.ts`, `paging.ts` | `internal/domain/*/dto.go`, `internal/httpx` | bentuk JSON dikunci uji paritas |

### 7.2 Fungsi murni yang paling rawan

| Modul TS | Uji TS sekarang | Uji Go wajib |
| --- | --- | --- |
| `src/types/orders.ts` (tabel `TRANSITIONS`, `CANCELLABLE_STATUSES`) | `order-transitions.test.ts` | 8×8 pasangan status + `can_cancel`/`can_cancel_staff` |
| `src/server/fare.service.ts` (tarif, voucher, pembulatan) | uji fare/booking | tabel kasus: min fare, diskon, tarif berubah setelah order dibuat |
| `src/server/driver-wallet.service.ts` (`driverSettlementPlan`) | `driver-wallet.test.ts` | 4 kombinasi metode × saldo cukup/kurang |
| `lib/simulation.ts` | `simulation-path.test.ts` | `advanceAlongPath` tidak pernah melewati ujung polyline; ambang tiba 20 m |
| `lib/routing.ts` (progres, snap, ETA) | `routing.test.ts` | angka identik untuk fixture rute yang sama |
| `lib/offer-ranking.ts`, `offer-radius.ts`, `offer-advance.ts` | uji tawaran | urutan kandidat, posisi basi 5 menit, radius |
| `lib/pagination.ts` | `query-filter.test.ts` | kursor byte-identik + clamp limit |
| `lib/image.ts` | uji unggahan | WebP/JPEG/PNG, dimensi > 4096 ditolak |
| `lib/money.ts` | — | format `Rp90.000` untuk notifikasi push |
| `lib/geo.ts` | — | haversine dengan radius bumi yang sama (selisih < 1 m) |

---

## 8. Realtime: gateway digabung, tiket, penjadwal

### 8.1 Satu proses, tiga listener

| Bagian | Sekarang | Sesudah recode |
| --- | --- | --- |
| Socket, ping/pong, siaran | container `ws_gateway` | listener `:8090` milik `go_api` |
| Tiket, peran, origin, kepemilikan order | `admin_api` via `POST /internal/channel/authorize` | fungsi `channelAccess()` di proses yang sama |
| Event masuk | Node `POST {WS_GATEWAY_URL}/internal/publish` | `hub.Broadcast(key, event)` langsung |
| Statistik kanal | `GET {WS_GATEWAY_URL}/internal/stats` | `hub.Stats(key)` untuk `…/channel-stats` |
| Timer tawaran + penjadwal 60 dtk | Node | Go |

Yang hilang: satu round-trip HTTP per upgrade, satu per event, ketergantungan
`WS_INTERNAL_TOKEN` untuk hop internal, dan kemungkinan `502 AUTHORIZE_UNAVAILABLE`.
Yang harus diterima: socket hidup di proses yang sama dengan REST & scheduler, jadi deploy /
restart memutus koneksi — persis pola yang sudah resmi di sistem ini (reconnect lalu ambil
snapshot sekali, §8.3).

Pemetaan berkas saat diangkat:

| Berkas lama | Tujuan |
| --- | --- |
| `ws_gateway/main.go`, `config.go` | `cmd/connect-api/main.go` + `internal/config` (tambah `WS_PORT`) |
| `ws_gateway/hub.go` | `internal/realtime/gateway/hub.go` (registry + `Broadcast` + `Stats`) |
| `ws_gateway/handlers.go` | `internal/realtime/gateway/upgrade.go` + `protocol.go` |
| `ws_gateway/authorize.go` | **dihapus** — diganti `internal/realtime/channelAccess()` |
| `ws_gateway/gateway_test.go` | `internal/realtime/gateway/*_test.go` (6 uji ikut pindah) |

Listener WebSocket sengaja tetap memakai `net/http` + `http.ServeMux` seperti gateway sekarang
(bukan Echo): kode hub/upgrade nyaris tidak berubah, dan uji `httptest` lama tetap sah. Listener
REST (`:8080`) dan internal (`:8088`) memakai Echo.

### 8.2 Format tiket (jangan diubah)

`<base64url(payload)>.<base64url(HMAC-SHA256(payload))>`, payload `{"o","r","s","e"}`,
TTL **60 detik**, secret `WS_TOKEN_SECRET` (fallback `JWT_SECRET`), header alternatif
`x-channel-ticket`.

**Jangan mengubah format ini saat penggabungan.** Tiket adalah nilai buram bagi klien, tetapi
tiket yang dicetak Node beberapa detik sebelum upstream ditukar masih dipakai untuk menyambung
ke Go. Karena secret dan formatnya sama, jendela 60 detik itu lolos tanpa satu pun koneksi
gagal — inilah satu-satunya alasan format dipertahankan, bukan karena Go tidak mampu membuat
yang baru.

Kunci kanal tetap: id order untuk kanal order, `staff:requests` untuk feed staf,
`driver:{id}:offers` untuk tawaran driver. Kunci **diturunkan dari tiket**, bukan dari URL.

### 8.3 Protokol event (v1, satu arah)

| Event | Arah | Isi |
| --- | --- | --- |
| `ready` | server → klien | `protocol_version: 1`, `order_id` (kunci kanal), `role`, `heartbeat_seconds: 30`, `at` |
| `pong` | server → klien | balasan `ping` klien |
| `error` | server → klien | `CHANNEL_UNKNOWN_MESSAGE` untuk tipe yang tidak dikenal |
| `order.status` | server → klien | `{type, order_id, status, at}` — hanya status, bukan DTO penuh |
| `driver.location` | server → klien | posisi, `route` tanpa geometri, `progress` |
| `chat.message`, `chat.read` | server → klien | pesan baru / tanda terbaca |
| `request.available`, `request.removed` | server → staf | feed permintaan |
| `order.available`, `order.removed` | server → driver | tawaran order |

Batas yang **wajib** dipertahankan (dari gateway sekarang): heartbeat 30 dtk, read deadline
90 dtk (dua ping terlewat), read limit 4 KB, write timeout 5 dtk, dan **tidak ada WriteTimeout
server** karena socket berumur panjang. Tidak ada perintah tulis lewat socket: lokasi, status,
dan chat tetap lewat endpoint HTTP ber-guard.

### 8.4 Alur upgrade (urutan ini bagian dari kontrak)

1. path harus salah satu kanal yang dikenal (`order`, feed staf, tawaran driver) → selain itu `404 CHANNEL_NOT_FOUND`;
2. method `GET` → selain itu `405 METHOD_NOT_ALLOWED`;
3. header `Upgrade: websocket` → selain itu `426 UPGRADE_REQUIRED`;
4. tiket dari `?ticket=` atau `x-channel-ticket` → tanda tangan/kedaluwarsa salah `401 CHANNEL_TICKET_INVALID`;
5. **in-process** `channelAccess()`: origin (allowlist + host sendiri) `403`, lalu kepemilikan order dibaca ulang dari database `404`;
6. baru `Upgrade` → `hub.Add` → kirim `ready` → loop baca.

Penolakan harus terjadi **sebelum** upgrade, supaya klien menerima status HTTP yang bisa
dibaca (dan `check-realtime-channel.ts` tetap bisa membedakan 401/403/404/426). Handler upgrade
memakai `CheckOrigin` yang memanggil pemeriksa yang sama — bukan `return true` seperti gateway
lama yang mengandalkan Node.

### 8.5 Penjadwal

| Hal | Node sekarang | Go |
| --- | --- | --- |
| Tick global | `setInterval` 60 dtk, jeda awal 10 dtk | `time.NewTicker(60 * time.Second)` + jeda awal 10 dtk |
| Jendela tawaran | `setTimeout` per order di `publish.ts` | `time.AfterFunc` per order; saat restart, tick global menyelesaikan yang kedaluwarsa |
| Shutdown | `clearInterval` + `process.exit` | hentikan ticker, tutup listener (REST lalu WS dengan close frame), tunggu request berjalan, tutup pool |
| Kegagalan | dicatat, tidak menggagalkan order | sama: publish best-effort, timeout 3 dtk |

`AUTO_CRON` harus **hanya** menyala di salah satu proses. Setelah cutover: Go `true`,
Node `false` (kalau tidak, tawaran & notifikasi bisa dobel).

### 8.6 Batas satu replika

Socket, timer, dan penjadwal sekarang ada di **satu proses**. Dua replika API akan memecah
socket (klien A tersambung ke replika 1, event lahir di replika 2) **dan** menggandakan
penjadwal. Selama satu VPS ini cukup. Bila kelak perlu lebih dari satu: `LISTEN/NOTIFY`
Postgres untuk publish + routing socket yang lengket (atau pub/sub), **bukan** dengan
menambah replika diam-diam.

### 8.7 Uji

- 6 uji `gateway_test.go` ikut pindah (pemetaan path, `secrets.env`, alur `ready`/`ping`/`pong`,
  siaran & stats, penolakan tiket/path, token internal, validasi event).
- Uji upgrade end-to-end dengan `httptest` + klien `gorilla/websocket`: `401/403/404/426`,
  `ready` (`protocol_version: 1`), `ping`→`pong`, tipe tak dikenal → `error`, read limit 4 KB.
- Isolasi kanal: event untuk `staff:requests` tidak sampai ke `driver:{id}:offers`; socket mati
  dilepas dari registry (tidak menumpuk).
- Timer diuji dengan `testing/synctest` (deterministik, tanpa `time.Sleep`).
- Profil `goroutineleak` (GA di Go 1.27) di listener internal
  (`/internal/debug/pprof/goroutineleak`) untuk memastikan tidak ada goroutine socket/timer
  yang tertinggal setelah order selesai atau klien putus.
- Beban: 1.000 socket bersamaan 10 menit (memori, goroutine, latensi siaran).

---

## 9. Rencana kerja

Semua fase dikerjakan di branch `feat/go-api`, dengan `admin_api` tetap menjadi produksi
sampai fase F8. Estimasi dalam hari-orang, satu pengembang yang sudah paham domain.

Status pelaksanaan (butir per fase, log verifikasi, blocker aktif) dicatat di
**`go_api/PROGRESS.md`**. Per 21 Okt 2026: F1 berjalan — kerangka tiga listener, health,
Docker/compose, dan 7 uji hijau sudah ada; image belum dibangun karena daemon Docker mati;
fase lain belum dimulai.

| Fase | Isi | Keluaran | Gerbang keluar | Est. |
| --- | --- | --- | --- | --- |
| **F0** | Harness paritas | `testdata/parity/*.json` hasil rekaman Node untuk ±60 permintaan (auth, order, wallet, chat, admin) + 1 sesi WebSocket, skrip normalisasi (`request_id`, `at`, waktu, urutan kunci) | Rekaman bisa diputar ulang ke Node dan lolos 100% | 2–3 |
| **F1** | Kerangka | `cmd/connect-api`, `go_api/Dockerfile`, service compose profil `go`, `config`, `httpx` (envelope, error, request-id, CORS/CSRF, header keamanan), `store` (pool, model 30 tabel), `/api/health` | `GET /api/health` sama bentuknya; uji `httpx` hijau; image terbangun & health container hijau | 3–4 |
| **F2** | Auth & akun | JWT, refresh, PBKDF2, sesi staf baca-saja, register/login penumpang & driver, Google Sign-In, perangkat | Login penumpang/driver lama tetap berhasil dengan hash & token yang sudah tersimpan; sesi staf yang sedang berjalan tetap diterima Go | 4–5 |
| **F3** | Order | state machine, `transitionOrder`, DTO, daftar/detail/riwayat, accept/arrive/arriving/pickup-complete/complete/decline/cancel, rute & track, rating | Uji transisi 8×8 + rekaman paritas order hijau | 8–10 |
| **F4** | Uang & pembayaran | dompet penumpang/driver, ledger, top up, Midtrans Snap, webhook, refund | Uji saldo & ledger; webhook tanda tangan valid; saldo tidak pernah minus | 6–8 |
| **F5** | Chat & unggahan | pesan, gambar, disk storage, dokumen driver, foto | Unggah/tampil/hapus; guard path traversal; batas ukuran & format | 3–4 |
| **F6** | Realtime & merge gateway | hub + handler upgrade dari `ws_gateway`, otorisasi in-process, tiket, protokol v1, feed staf & tawaran driver, push FCM, scheduler | 6 uji gateway lama pindah & hijau; `scripts/check-realtime-channel.ts` lolos terhadap Go | 7–8 |
| **F7** | Admin & dashboard API | `/api/v1/admin/*` (27 berkas), `/api/dashboard/*` (12 berkas), simulasi | `check-staff-cancel.sh`, `check-simulation-flow.sh`, `check-route-flow.sh` hijau | 6–8 |
| **F8** | Paritas & cutover | jalankan seluruh uji, beban, lalu tukar upstream Nginx | §10 selesai, monitor 30 menit bersih | 4–6 |
| **F9** | Pembersihan | hapus handler API dari Astro, matikan cron Node, perbarui PROGRESS & runbook | Satu proses API; dokumentasi cocok dengan kenyataan | 1–2 |

Total perkiraan: **44–58 hari-orang**. F0 dan F3 adalah fase yang paling menentukan; jangan
memotong F0 demi terlihat cepat — tanpa rekaman paritas, big-bang hanya tebakan.

### 9.1 Urutan porting yang disarankan di dalam fase

1. Baca handler TS → tulis DTO Go + schema validasi → baru service.
2. Untuk setiap handler, salin **semua** status/kode error yang mungkin keluar (termasuk
   `403`, `404`, `409`) ke uji tabel.
3. Baru sambungkan ke rute Echo. Handler tanpa uji kontrak dianggap belum jadi.

---

## 10. Cutover big-bang & rollback

### 10.1 Prasyarat (H-3)

- [ ] F0–F7 selesai; `go test -race ./...`, `go vet ./...`, `bun run check`, `bun run lint`, `bun run test` hijau.
- [ ] Seluruh `scripts/check-*.{sh,ts}` lolos terhadap `go_api` di **salinan** database
      (bukan produksi), dengan data seed yang sama.
- [ ] Rekaman paritas: semua respons identik setelah normalisasi.
- [ ] Beban: `/api/health` 100 rps 5 menit tanpa error; endpoint order & track p95 tidak
      lebih buruk dari Node pada beban yang sama.
- [ ] Tidak ada perubahan skema yang belum dijalankan lewat Drizzle.
- [ ] Image `go_api` sudah dibangun & dijalankan di VPS (bukan hanya lokal), dengan volume
      `uploads` yang sama, dan listener WebSocket `:8091` bisa dijangkau dari host.
- [ ] WebSocket: 1.000 socket stabil 10 menit; graceful shutdown mengirim close frame dan
      klien reconnect + snapshot tanpa error.
- [ ] Runbook rollback ditulis dan **diuji** sekali di staging.

### 10.2 Jendela cutover (±30 menit)

| # | Langkah | Perintah / bukti |
| --- | --- | --- |
| 1 | Umumkan jendela; tahan deploy lain | — |
| 2 | `docker compose up -d go_api` (belum menerima trafik) | `curl 127.0.0.1:8080/api/health` → `database: up`; `curl 127.0.0.1:8091/healthz` → `{"status":"ok"}` |
| 3 | Matikan cron Node: `AUTO_CRON=false`, recreate `admin_api` | log Node: “Penjadwal tawaran nonaktif” |
| 4 | Nyalakan cron Go (`AUTO_CRON=true`) | log Go: tick pertama tanpa error |
| 5 | Tukar upstream `/api/` ke `8080`, `nginx -t && systemctl reload nginx` | `nginx -T` menunjukkan upstream baru |
| 6 | Tukar `ws.<domain>` ke `127.0.0.1:8091` (gateway lama **tetap hidup** di `8090`), reload Nginx | koneksi baru menerima `ready`; socket lama ditutup klien lalu reconnect + snapshot |
| 7 | Jalankan smoke test (§10.3) | semua lolos |
| 8 | Pantau 30 menit: error rate, p95, jumlah socket, `goroutineleak`, log 5xx | `docker compose logs -f go_api` |
| 9 | Bekukan `admin_api` dan `ws_gateway` lama untuk rollback (jangan dihapus sampai H+7) | image lama tetap ada |

Yang **tidak** dilakukan saat cutover: migrasi database, penghapusan tabel, penghapusan
container `ws_gateway`, perubahan nama env. Semuanya sudah kompatibel sebelum dan sesudah.

### 10.3 Smoke test wajib

1. `GET /api/health` → `200`, database up.
2. Login penumpang lama (`POST /api/v1/auth/login`) → token; `GET /api/v1/me` → profil sama.
3. Login driver lama → `GET /api/v1/driver/orders/available` → snapshot.
4. Buat order (`Idempotency-Key` baru) → `201`; ulangi dengan key sama → respons sama.
5. ACC driver → `GET /api/v1/orders/{id}/track` menampilkan status baru; kanal WebSocket
   menerima `order.status` (bukti tiket & gateway masih cocok).
6. Chat: kirim pesan + gambar → terbaca lawan bicara.
7. Top up & order ConnectPay: saldo berpindah, ledger seimbang.
8. Dashboard: login staf, assign driver, batalkan order berjalan → audit log tertulis.
9. Origin asing ke API → `403`; tanpa `Origin` (curl) → lolos.
10. WebSocket: tiket staf → sambung ke `ws.<domain>` menerima `ready` (`protocol_version: 1`);
    `ping` → `pong`; `GET …/channel-stats` menghitung socket itu; origin asing → `403`.

### 10.4 Rollback

Pemicu: 5xx > 1% selama 5 menit, endpoint inti (order/wallet/auth) gagal, atau socket tidak
tersambung.

```bash
# 1. kembalikan REST ke Node
sudo sed -i 's|127.0.0.1:8080|127.0.0.1:8787|' /etc/nginx/sites-enabled/connect.conf
# 2. kembalikan WebSocket ke gateway lama (port 8090 masih hidup)
sudo sed -i 's|127.0.0.1:8091|127.0.0.1:8090|' /etc/nginx/sites-enabled/ws.conf
sudo nginx -t && sudo systemctl reload nginx
# 3. hidupkan lagi penjadwal Node
docker compose up -d --force-recreate admin_api   # AUTO_CRON=true
# 4. matikan penjadwal Go (socket yang tersisa putus → klien reconnect ke gateway lama)
docker compose stop go_api
```

Aman karena Go tidak menulis kolom/tabel baru dan tidak mengubah format data apa pun. Satu
hal yang perlu diperiksa saat rollback: order yang dibuat Go tetap sah karena id, kode, dan
nilai uang memakai domain yang sama — tidak ada konversi.

---

## 11. Verifikasi

### 11.1 Gerbang lokal

```bash
cd go_api
go build ./...
go vet ./...
go test -race -shuffle=on ./...
go test ./internal/contract -run TestParity -count=1   # rekaman Node (§11.2)

# Wiring container FE + BE tervalidasi tanpa daemon Docker:
cd ../admin_api && docker compose --profile go config >/dev/null
```

### 11.2 Harness paritas

1. **Rekam** (sebelum cutover, terhadap Node): skrip `scripts/parity/record.sh` menjalankan
   urutan permintaan tetap ke database seed, menyimpan status, header penting, dan body.
2. **Normalisasi**: `request_id`, `X-Request-Id`, waktu “sekarang”, id yang dibuat, dan
   urutan kunci JSON.
3. **Putar ulang** ke `go_api` pada database seed yang identik; bandingkan per field.
4. **WebSocket**: dengan tiket yang sama, sambungkan klien ke gateway lama dan ke Go, lalu
   bandingkan `ready`/`pong`/satu event siaran (normalisasi `at`) — termasuk status penolakan
   `401/403/404/426`.
5. Perbedaan **disengaja** (mis. teks pesan validasi) dicatat di file pengecualian dengan
   alasan — bukan diabaikan diam-diam.

### 11.3 Skrip kontrak live (dipakai ulang apa adanya)

| Skrip | Yang membuktikan |
| --- | --- |
| `check-route-flow.sh` | rute pickup/trip, snapshot, tombol “sudah sampai” |
| `check-simulation-flow.sh` | simulasi 13 bagian, uang, ledger, audit |
| `check-staff-cancel.sh` | pembatalan staf, `can_cancel` vs `can_cancel_staff`, filter dashboard |
| `check-realtime-channel.ts` | tiket, 401/403/404/426, `ready`/`pong`, siaran feed staf & driver, `channel-stats` |
| `check-wallet-integrity.ts` | saldo = jumlah ledger |
| `check-cors.ts` | allowlist origin, preflight `204`, header CORS & `x-request-id` |

Skrip ini sudah menjadi bukti live versi Node; menjalankannya terhadap Go adalah definisi
"paritas" yang paling jujur.

### 11.4 Uji unit wajib per domain

| Domain | Minimal |
| --- | --- |
| Transisi order | 64 pasangan, aktor, `allowed_next_statuses` |
| Fare & voucher | min fare, diskon, tarif historis, voucher tanpa `fare` |
| Uang | idempotensi ledger, saldo minus ditolak, refund |
| Tiket & kanal | tanda tangan, kedaluwarsa 60 dtk, kunci turunan tiket, peran |
| Upgrade WS | `404`/`405`/`426`, origin `403`, kepemilikan `404`, `ready`, `pong`, `error`, read limit 4 KB |
| Hub & siaran | isolasi antar-kunci kanal, socket mati dilepas, `stats {sockets, roles}` terurut |
| Query | setiap schema menerima `{}` dan string kosong (warisan bug tiga kali) |
| Chat | batas 500 karakter, 30 pesan/menit, tandai terbaca |
| Unggahan | format salah, > batas, path traversal |
| Penjadwal | `synctest`: jendela 15 dtk, restart, tawaran kedaluwarsa |

### 11.5 Beban & observabilitas

- `hey`/`k6`: `/api/health`, `GET /api/v1/orders/{id}/track`, `GET /api/v1/driver/orders/available`.
- Bandingkan p95/p99 dengan Node pada beban sama; catat di PROGRESS.
- Log JSON dengan field sama seperti logger Node (`request_id`, `route`, `method`, `status`,
  `duration_ms`) supaya pencarian log tidak berubah.
- `/internal/debug/pprof/` hanya di listener internal.
- WebSocket: 1.000 socket bersamaan 10 menit (`k6`/`websocat`); ukur memori & goroutine, lalu
  pastikan `channel-stats` kembali `0` setelah semua klien putus.

---

## 12. Risiko & mitigasi

| Risiko | Dampak | Mitigasi |
| --- | --- | --- |
| Perbedaan bentuk JSON (null vs absen, slice `null`) | Klien Flutter crash halus | DTO eksplisit + uji paritas byte-level |
| Waktu beda format/ presisi | Pembandingan & hitung mundur meleset | `store.Timestamp` + uji golden |
| Hash password tidak kompatibel | Semua login lama gagal | Uji verifikasi terhadap hash produksi nyata (salinan) di F2 |
| Idempotency hash berbeda antar bahasa | `409` saat retry order | Hash body mentah; key berumur 24 jam; tidak ada key lintas cutover |
| RBAC/transisi tersalin dua kali | Izin atau status berbeda antara UI & API | Exporter + `go:embed` + CI diff (§5.8.1) |
| GORM N+1 di daftar order/driver | p95 memburuk | Query join eksplisit; uji jumlah query (logger GORM) |
| Query radius/kursor ditulis ulang salah | Order/driver tidak tampil | Uji dengan fixture yang sama seperti TS; SQL mentah dibaca ulang |
| Big-bang tanpa jalur paralel | Satu bug mematikan seluruh API & realtime | Rollback 2 baris Nginx, image Node + `ws_gateway` tetap hidup 7 hari |
| Socket digabung ke proses API | deploy/restart memutus koneksi; GC/CPU mengganggu ping | listener terpisah, close frame saat shutdown, klien reconnect + snapshot (socket bukan sumber kebenaran) |
| Origin WS tidak lagi diputuskan Node | kanal bisa dibuka halaman asing | `CheckOrigin` memanggil allowlist yang sama; uji `403` wajib (§11.4) |
| Port `8090` masih dipakai gateway lama | `go_api` gagal start | WS Go di host `8091` selama cutover; `8090` baru dipakai setelah `ws_gateway` dipensiunkan |
| Format `at` event WS diseragamkan tanpa sengaja | pembandingan waktu di klien | pertahankan `RFC3339Nano` untuk `ready`/`pong`/`error` (§5.4), kunci dengan uji event |
| Timer ganda Node+Go | Tawaran/notifikasi dobel | Satu `AUTO_CRON`; dicek di smoke test |
| Dua replika | Socket/timer terpecah | Batas satu replika didokumentasikan (§8.4) |
| Refresh token & sesi staf ditulis dua proses | Sesi acak | Sesi staf hanya ditulis Node; refresh token hanya Go setelah cutover |
| `uploads` tidak di volume | Gambar hilang saat recreate | Volume yang sama dengan Node sekarang |

---

## 13. Definition of Done

- [ ] 107 operasi HTTP + 3 kanal WebSocket punya pasangan Go, dan setiap pasangan punya uji kontrak.
- [ ] `go vet`, `go test -race`, `go build` hijau; tidak ada `TODO` di jalur uang/auth.
- [ ] Seluruh rekaman paritas lolos (dengan pengecualian yang tercatat).
- [ ] Enam skrip `check-*` lolos terhadap Go di salinan database.
- [ ] `AUTO_CRON` hanya menyala di satu proses; dibuktikan lewat log.
- [ ] Rollback diuji minimal sekali (bukan hanya ditulis).
- [ ] WebSocket berjalan dari binary yang sama: tiket, upgrade, `ready`/`pong`, siaran, dan
      `channel-stats` identik dengan gateway lama.
- [ ] Tidak ada hop HTTP internal tersisa (`/internal/channel/authorize`, `/internal/publish`,
      `/internal/stats`); otorisasi kanal adalah pemanggilan fungsi.
- [ ] `ws_gateway/` (kode + Dockerfile) dihapus; compose tinggal `db`, `admin_api`, `go_api`.
- [ ] Handler API di Astro dihapus (F9), `PROGRESS.md` dan runbook diperbarui.
- [ ] Tidak ada perubahan kontrak yang terlihat klien: kode error, bentuk envelope, waktu,
      kursor, header, dan arti status tetap sama.

---

## 14. Lampiran A — inventaris endpoint

Realm: **publik** (tanpa token), **penumpang** (JWT `connect-mobile`), **driver**
(`connect-driver`), **staf** (cookie sesi + izin RBAC), **internal** (header
`x-internal-token`).

Nama izin di kolom terakhir diambil apa adanya dari `assertPermission(...)` di `src/pages/api`,
bukan disusun ulang: `ops` memegang `order:*`/`driver:*`/`voucher:*` (wildcard), `finance`
memegang `payment:*`/`topup:*`/`refund:approve`, `support` hanya baca. Wildcard adalah bagian
dari kontrak — `hasPermission()` di Go harus meniru pencocokan `scope:*`.

### A.1 Dashboard, auth staf, internal

| Metode | Path | Realm | Catatan |
| --- | --- | --- | --- |
| POST | `/api/auth/login` | publik | **tetap Node** |
| POST | `/api/auth/logout` | staf | **tetap Node** |
| GET | `/api/health` | publik | `database: up/down` |
| POST | `/api/dashboard/orders/{id}` | staf | assign/cancel/note |
| POST | `/api/dashboard/drivers/{id}` | staf | verifikasi/suspend |
| POST | `/api/dashboard/drivers/{id}/photo` | staf | unggah foto |
| POST | `/api/dashboard/customers/{id}` | staf | blokir/ubah |
| POST | `/api/dashboard/vouchers` | staf | buat |
| POST | `/api/dashboard/vouchers/{id}` | staf | ubah/nonaktifkan |
| POST | `/api/dashboard/payments/{id}` | staf | refund |
| POST | `/api/dashboard/topups/{id}` | staf | setujui/tolak top up driver |
| POST | `/api/dashboard/customer-topups/{id}` | staf | setujui/tolak top up penumpang |
| POST | `/api/dashboard/fares` | staf | tarif |
| POST | `/api/dashboard/settings/radius` | staf | radius tawaran |
| POST | `/api/dashboard/settings/window` | staf | jendela tawaran |
| GET | `/internal/health` | internal | kesehatan listener internal (authorize kanal sudah in-process) |

Baris `/internal/*` berasal dari `src/server/main.ts`, bukan dari `src/pages/api` — jumlah
operasi `src/pages/api` tetap **107**. Di luar itu Go juga melayani **3 kanal WebSocket**
(order, feed staf, tawaran driver) + `/healthz` di listener WS. Total yang harus ada di Go:
**112 rute** (107 API + 1 internal + 3 kanal + 1 healthz).

### A.2 Auth & akun v1

| Metode | Path | Realm |
| --- | --- | --- |
| POST | `/api/v1/auth/register` | publik |
| POST | `/api/v1/auth/login` | publik |
| POST | `/api/v1/auth/refresh` | publik (refresh token) |
| POST | `/api/v1/auth/logout` | penumpang |
| GET | `/api/v1/me` | penumpang |
| PATCH | `/api/v1/me` | penumpang |
| POST | `/api/v1/devices` | penumpang |
| DELETE | `/api/v1/devices` | penumpang |
| GET | `/api/v1/payment-methods` | penumpang |
| POST | `/api/v1/fare/estimate` | penumpang |
| GET | `/api/v1/vouchers/available` | penumpang |

### A.3 Order (dipakai penumpang & driver)

| Metode | Path | Realm |
| --- | --- | --- |
| POST | `/api/v1/orders` | penumpang (wajib `Idempotency-Key`) |
| GET | `/api/v1/orders` | penumpang |
| GET | `/api/v1/orders/{id}` | penumpang / driver |
| GET | `/api/v1/orders/{id}/track` | penumpang / driver |
| GET | `/api/v1/orders/{id}/route` | penumpang / driver |
| GET | `/api/v1/orders/{id}/history` | penumpang |
| POST | `/api/v1/orders/{id}/accept` | driver |
| POST | `/api/v1/orders/{id}/decline` | driver |
| POST | `/api/v1/orders/{id}/arriving` | driver |
| POST | `/api/v1/orders/{id}/arrive` | driver |
| POST | `/api/v1/orders/{id}/pickup-complete` | driver |
| POST | `/api/v1/orders/{id}/start` | driver |
| POST | `/api/v1/orders/{id}/complete` | driver |
| POST | `/api/v1/orders/{id}/cancel` | penumpang / staf (wajib `Idempotency-Key`) |
| POST | `/api/v1/orders/{id}/rating` | penumpang (`Idempotency-Key`) |
| GET | `/api/v1/orders/{id}/messages` | penumpang / driver |
| POST | `/api/v1/orders/{id}/messages` | penumpang / driver |
| POST | `/api/v1/orders/{id}/messages/image` | penumpang / driver |
| GET | `/api/v1/orders/{id}/messages/{messageId}/image` | penumpang / driver |
| POST | `/api/v1/orders/{id}/channel-ticket` | penumpang / driver |

### A.4 Dompet penumpang

| Metode | Path | Realm |
| --- | --- | --- |
| GET | `/api/v1/wallet` | penumpang |
| GET | `/api/v1/wallet/ledger` | penumpang |
| GET | `/api/v1/wallet/topups` | penumpang |
| POST | `/api/v1/wallet/topup` | penumpang |
| GET | `/api/v1/wallet/topup/{id}` | penumpang |
| GET | `/api/v1/wallet/topup/active` | penumpang |

### A.5 Driver

| Metode | Path | Realm |
| --- | --- | --- |
| POST | `/api/v1/driver/auth/register` | publik |
| POST | `/api/v1/driver/auth/login` | publik |
| POST | `/api/v1/driver/auth/google` | publik |
| POST | `/api/v1/driver/auth/logout` | driver |
| GET | `/api/v1/driver/me` | driver |
| POST | `/api/v1/driver/me/photo` | driver |
| GET | `/api/v1/driver/me/photo` | driver |
| DELETE | `/api/v1/driver/me/photo` | driver |
| POST | `/api/v1/driver/me/documents/{kind}` | driver |
| GET | `/api/v1/driver/me/documents/{kind}/file` | driver |
| POST | `/api/v1/driver/availability` | driver |
| POST | `/api/v1/driver/location` | driver |
| POST | `/api/v1/driver/devices` | driver |
| DELETE | `/api/v1/driver/devices` | driver |
| GET | `/api/v1/driver/orders` | driver |
| GET | `/api/v1/driver/orders/available` | driver |
| GET | `/api/v1/driver/orders/{id}` | driver |
| POST | `/api/v1/driver/orders/channel-ticket` | driver |
| GET | `/api/v1/driver/wallet` | driver |
| GET | `/api/v1/driver/wallet/ledger` | driver |
| GET | `/api/v1/driver/wallet/topups` | driver |
| POST | `/api/v1/driver/wallet/topup` | driver |
| GET | `/api/v1/driver/wallet/topup/{id}` | driver |
| GET | `/api/v1/driver/wallet/topup/active` | driver |

### A.6 Admin (staf)

| Metode | Path | Izin |
| --- | --- | --- |
| GET | `/api/v1/admin/orders` | `order:read` |
| POST | `/api/v1/admin/orders/{id}/assign` | `order:assign` |
| POST | `/api/v1/admin/orders/{id}/cancel` | `order:cancel` |
| POST | `/api/v1/admin/orders/{id}/channel-ticket` | `order:read` |
| GET | `/api/v1/admin/orders/{id}/channel-stats` | staf (tanpa izin khusus, seperti sekarang) |
| GET | `/api/v1/admin/drivers` | `driver:read` |
| POST | `/api/v1/admin/drivers/{id}/verify` | `driver:verify_document` |
| POST | `/api/v1/admin/drivers/{id}/suspend` | `driver:suspend` |
| GET | `/api/v1/admin/drivers/{id}/documents/{kind}/file` | `driver:read` |
| GET | `/api/v1/admin/payments` | `payment:read` |
| POST | `/api/v1/admin/payments/{id}/refund` | `refund:approve` |
| GET | `/api/v1/admin/vouchers` | `voucher:read` |
| POST | `/api/v1/admin/vouchers` | `voucher:create` |
| GET | `/api/v1/admin/audit-logs` | `audit:read` |
| GET | `/api/v1/admin/settings/fares` | `fare:read` |
| PATCH | `/api/v1/admin/settings/fares` | `fare:update` |
| GET | `/api/v1/admin/simulation/options` | `simulation:run` |
| GET | `/api/v1/admin/simulation/requests` | `simulation:run` |
| POST | `/api/v1/admin/simulation/requests/{id}/attach` | `simulation:run` |
| POST | `/api/v1/admin/simulation/requests/channel-ticket` | `simulation:run` |
| POST | `/api/v1/admin/simulation/orders` | `simulation:run` |
| GET | `/api/v1/admin/simulation/orders/{id}` | `simulation:run` |
| POST | `/api/v1/admin/simulation/orders/{id}/actions` | `simulation:run` |
| GET | `/api/v1/admin/simulation/orders/{id}/eligible-drivers` | `simulation:run` |
| GET | `/api/v1/admin/simulation/orders/{id}/messages` | `simulation:run` |
| POST | `/api/v1/admin/simulation/orders/{id}/messages` | `simulation:run` |
| POST | `/api/v1/admin/simulation/orders/{id}/messages/image` | `simulation:run` |
| POST | `/api/v1/admin/simulation/drivers/{id}` | `simulation:run` |
| POST | `/api/v1/admin/simulation/drivers/{id}/notify` | `simulation:run` |
| POST | `/api/v1/admin/simulation/topup` | `simulation:run` |

### A.7 Webhook

| Metode | Path | Realm | Catatan |
| --- | --- | --- | --- |
| POST | `/api/v1/webhooks/midtrans` | publik (tanda tangan SHA-512) | wajib idempoten; status order & top up dipetakan dari `transaction_status` |

---

## 15. Lampiran B — environment

Nama variabel **tidak berubah**, supaya `.env` dan `docker/entrypoint.sh` tetap berlaku:
`NODE_ENV`, `DATABASE_URL`, `JWT_SECRET`, `JWT_ISSUER`, `SESSION_COOKIE_NAME`,
`SESSION_TTL_HOURS`, `COOKIE_DOMAIN`, `CORS_ALLOWED_ORIGINS`, `UPLOAD_DIR`,
`CHAT_IMAGE_PUBLIC_BASE_URL`, `MIDTRANS_SERVER_KEY`, `MIDTRANS_CLIENT_KEY`,
`MIDTRANS_IS_PRODUCTION`, `FCM_PROJECT_ID`, `FCM_SERVICE_ACCOUNT`, `GOOGLE_CLIENT_IDS`,
`WS_PUBLIC_BASE_URL`, `WS_ALLOWED_ORIGINS`, `WS_TOKEN_SECRET`, `TRUST_PROXY`, `AUTO_CRON`,
`PUBLIC_APP_NAME`, `PUBLIC_TZ`, `DEFAULT_CITY`.

Tambahan hanya untuk Go: `PORT` (8080), `WS_PORT` (8090 di container), `WS_HOST_PORT` (8091
di host selama cutover), `INTERNAL_HOST`/`INTERNAL_PORT` (local `127.0.0.1`, compose `0.0.0.0` /
8088 — sekarang hanya `/internal/health` + pprof), `DB_MAX_CONNS`, `DB_CONN_TIMEOUT`.

Hanya dibaca compose (bukan aplikasi): `GO_API_PORT` (8081) dan `GO_WS_PORT` (8091) — port host
backend Go selama stack Node masih menjadi produksi.

Env yang **berhenti dipakai** setelah gateway digabung: `WS_INTERNAL_TOKEN` (hop HTTP
Node↔gateway), `ADMIN_API_INTERNAL_URL` (milik `ws_gateway`), dan `WS_GATEWAY_URL`
(Node → gateway). Ketiganya masih dibutuhkan hanya selama jendela rollback, jadi jangan
dihapus dari `.env` sebelum H+7. `WS_PUBLIC_BASE_URL`, `WS_ALLOWED_ORIGINS`, dan
`WS_TOKEN_SECRET` **tetap** — ketiganya milik tiket & klien, bukan hop internal.
