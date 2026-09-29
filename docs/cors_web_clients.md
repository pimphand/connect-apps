# CORS untuk Klien Web (aplikasi penumpang/driver versi browser)

> Terakhir diperbarui: 29 Sep 2026
> Kode: `admin_api/src/lib/http/cors.ts`, dipasang di `admin_api/src/middleware.ts`

## 1. Kenapa perlu

Klien native (Flutter Android/iOS/desktop) tidak mengirim header `Origin` dan tidak
tunduk pada kebijakan same-origin, jadi `/api/v1/*` sudah bisa dipakai tanpa konfigurasi
apa pun. Browser berbeda: **setiap** respons lintas origin wajib membawa header
`Access-Control-Allow-*`, dan setiap `POST` dengan header kustom
(`Authorization`, `Idempotency-Key`) memicu **preflight `OPTIONS`** lebih dulu.

Sebelum modul ini ada, satu-satunya yang menerima respons API dari browser adalah
halaman dashboard (same-origin). Aplikasi customer versi web selalu gagal dengan
error CORS di konsol browser.

## 2. Kebijakan

| Aturan | Nilai |
| --- | --- |
| Origin yang diizinkan | Hanya yang terdaftar di `CORS_ALLOWED_ORIGINS` (dipisah koma) |
| Origin lokal | `localhost`, `127.0.0.1`, `[::1]` dengan **port apa pun**, otomatis diizinkan |
| Wildcard `*` | Tidak pernah dikirim |
| `Access-Control-Allow-Credentials` | Tidak dikirim (API memakai Bearer token, bukan cookie) |
| Cakupan | Hanya path `/api/*`; halaman dashboard tetap same-origin |
| Origin asing | Tidak diberi header CORS **dan** ditolak `403` (aturan CSRF tetap berlaku) |
| Metode | `GET, POST, PATCH, DELETE, OPTIONS` |
| Header yang diizinkan | `authorization`, `content-type`, `idempotency-key`, `x-channel-ticket`, `x-request-id` |
| Cache preflight | `Access-Control-Max-Age: 86400` (24 jam) |
| Cache respons | `Vary: Origin` supaya cache tidak bocor antar origin |

Kenapa `localhost` (port apa pun) selalu diizinkan: `flutter run -d chrome` memilih port
acak setiap kali dijalankan, dan mengizinkannya tidak menambah risiko berarti — API ini
memakai token di header (tidak ada konteks otentikasi otomatis/cookie yang bisa dibajak
halaman lokal). Origin lain **harus** didaftarkan.

## 3. Konfigurasi

`CORS_ALLOWED_ORIGINS` diisi daftar origin, mis.:

```jsonc
// admin_api/wrangler.jsonc → "vars"
"CORS_ALLOWED_ORIGINS": "https://app.connect.id,https://connect-customer.pages.dev"
```

atau lewat `.env` untuk dev lokal (`CORS_ALLOWED_ORIGINS=http://localhost:8080`), atau
sebagai secret kalau daftarnya tidak ingin terlihat publik:

```bash
cd admin_api
CLOUDFLARE_ACCOUNT_ID=d3ee240835c197d74ed87d9b9dc034e8 \
  ./node_modules/.bin/wrangler secret put CORS_ALLOWED_ORIGINS
```

Kosong/`""` = hanya klien native + localhost yang diizinkan (perilaku aman bawaan).

## 4. Menjalankan aplikasi customer versi web

```bash
cd customer_app
flutter run -d chrome --dart-define=API_BASE_URL=https://connect-admin.faisaldwiki69.workers.dev
```

Tidak perlu mengatur apa pun lagi terhadap worker yang sudah di-deploy, karena origin
`localhost` sudah otomatis diizinkan.

## 5. Kanal WebSocket

Browser **tidak** menerapkan CORS pada WebSocket, jadi aturan origin diperiksa manual di
`handleChannelRequest` (`admin_api/src/realtime/channel-route.ts`): handshake dari origin
yang tidak diizinkan ditolak `403 ORIGIN_NOT_ALLOWED`. Klien tanpa `Origin` (native) tetap
lolos seperti sebelumnya. Tiket kanal tetap wajib dan tetap diperiksa kepemilikan order-nya.

## 6. Verifikasi

```bash
cd admin_api
BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bun run scripts/check-cors.ts
```

Skrip ini memeriksa (tanpa menulis data): preflight yang diizinkan lengkap header-nya,
preflight origin asing tanpa header CORS, `POST` login lintas origin yang diizinkan,
`POST` origin asing tetap `403`, serta kanal WebSocket menolak origin asing dan menerima
`localhost`.

Selain itu ada `tests/unit/cors.test.ts` (9 test) untuk kebijakannya, termasuk bahwa
domain seperti `http://localhost.evil.com` **tidak** dianggap lokal.
