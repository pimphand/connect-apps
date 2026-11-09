# Progres — Connect Go API (recode F0–F9)

> Terakhir diperbarui: 21 Okt 2026
> Sumber spesifikasi: `docs/recode_api_golang.md` §9 (fase, gerbang keluar, estimasi)
> Runtime yang masih produksi: `admin_api` (Node/Astro) + `ws_gateway` (Go 1.24)
> Branch kerja: `feat/go-api`

Dokumen ini adalah **papan status**, bukan spesifikasi. Aturan yang mengikat tetap ada di
`docs/recode_api_golang.md`; kalau keduanya berbeda, dokumen spesifikasi yang menang dan
baris di sini harus dikoreksi.

Cara memperbarui:

1. Kerjakan butir di dalam fase, centang **hanya** kalau ada bukti (perintah + hasil, atau artefak).
2. Ubah kolom Status fase: ⬜ Belum → 🟡 Sebagian → ✅ Selesai → ⏸ Tertahan.
3. Tambahkan satu baris di **Log verifikasi** setiap kali menjalankan pemeriksaan.
4. Fase boleh ✅ hanya kalau **seluruh** butirnya tercentang dan gerbang keluarnya terbukti.

## Status ringkas

| Fase | Isi | Status | Bukti |
| --- | --- | --- | --- |
| F0 | Harness paritas (rekam Node → putar ulang di Go) | ⬜ Belum | `testdata/parity/` belum ada |
| F1 | Kerangka: tiga listener, health, Docker, compose | 🟡 Sebagian (10/15 butir) | `go_api/**`; `go test -race` 7 uji hijau; `docker compose --profile go config` valid; **image belum dibangun** (daemon mati) |
| F2 | Auth & akun (JWT, refresh, PBKDF2, sesi staf, Google) | ⬜ Belum | — |
| F3 | Order (state machine, DTO, aksi, rute, rating) | ⬜ Belum | — |
| F4 | Uang & pembayaran (ledger, top up, Midtrans, refund) | ⬜ Belum | — |
| F5 | Chat & unggahan (pesan, gambar, dokumen, foto) | ⬜ Belum | — |
| F6 | Realtime & merge gateway (`ws_gateway` → `go_api`) | ⬜ Belum | Sumber siap diangkat: `ws_gateway/*.go` + 6 ujinya |
| F7 | Admin & dashboard API (+ simulasi) | ⬜ Belum | — |
| F8 | Paritas penuh & cutover Nginx | ⬜ Belum | — |
| F9 | Pembersihan (hapus API Astro & `ws_gateway`) | ⬜ Belum | — |

**Ringkasan:** 0 dari 10 fase selesai; F1 berjalan. Tidak ada endpoint bisnis yang boleh
dinyatakan "jadi" sebelum F0 punya rekaman paritas — lihat gerbang F0.

---

## F0 — Harness paritas

Tujuan: punya rekaman respons Node yang bisa diputar ulang ke Go, supaya big-bang bisa
dibuktikan, bukan ditebak.

- [ ] `scripts/parity/record.sh` (atau `.ts`) menjalankan urutan permintaan tetap ke Node
- [ ] Rekaman ±60 permintaan: auth, order, wallet, chat, admin (`testdata/parity/*.json`)
- [ ] 1 sesi WebSocket direkam: `ready`, `pong`, satu event siaran, dan status `401/403/404/426`
- [ ] Normalisasi: `request_id`, `at`, waktu "sekarang", id yang dibuat, urutan kunci JSON
- [ ] `internal/contract` bisa memutar ulang rekaman ke `go_api`
- [ ] File pengecualian (perbedaan yang disengaja) punya alasan tertulis
- [ ] Rekaman diputar ulang ke Node sendiri → 100% lolos (bukti harness tidak rusak)

Gerbang: rekaman bisa diputar ulang ke Node dan lolos 100%.

## F1 — Kerangka

- [x] Modul `connect/go_api`, `go 1.27.0`, pgx v5.11.0 (`go.mod`, `go.sum`)
- [x] Tiga listener: REST `:8080`, WebSocket `:8090`, internal `:8088` + shutdown rapi
- [x] `GET /api/health` bentuk paritas `health.ts` (200 up / 503 degraded, `checked_at` ms, `latency_ms`)
- [x] `/healthz` (WS) dan `/internal/health` (internal)
- [x] `X-Request-Id`: hormati header masuk, hasil generate `req_<32 hex>`
- [x] Header keamanan: `nosniff`, `Referrer-Policy`, `X-Frame-Options`, `Permissions-Policy`, HSTS saat production
- [x] `go_api/Dockerfile` (Go 1.27 → alpine, non-root, healthcheck) + `.dockerignore` + `.gitignore`
- [x] Service compose `go_api` profil `go` (host 8081/8091, `AUTO_CRON=false`) + `.env.example`
- [x] `go test -race`, `go vet`, `gofmt` hijau (7 uji)
- [x] Cross-compile `linux/amd64` statis (11 MB) — perintah build sama dengan Dockerfile
- [ ] `config` package dengan validasi env wajib
- [ ] `httpx`: envelope sukses/daftar, `AppError`, kode error beku (§5.1–5.2)
- [ ] CORS + CSRF + preflight `OPTIONS 204` (§5.3)
- [ ] `store`: pool limits + 30 model GORM (tanpa `AutoMigrate`)
- [ ] Image dibangun & health container hijau di VPS/lokal

Gerbang: `GET /api/health` sama bentuknya; uji `httpx` hijau; image terbangun dan health
container hijau.

## F2 — Auth & akun

- [ ] Verifikasi JWT HS256 (`iss`, `aud` `connect-mobile`/`connect-driver`, TTL 15 menit)
- [ ] Refresh token: 32 byte `base64url`, simpan `sha256`, rotasi, cabut semua saat login baru
- [ ] PBKDF2-HMAC-SHA256 100.000 iterasi — **uji terhadap hash produksi nyata** (salinan DB)
- [ ] Sesi staf dibaca dari `dashboard_sessions` (tanpa menulis; milik Node)
- [ ] Register/login penumpang, register/login driver, logout, refresh
- [ ] Google Sign-In driver (JWKS, `aud`, `email_verified`, `GOOGLE_PROFILE_REQUIRED`)
- [ ] Perangkat penumpang & driver (`devices`), normalisasi nomor telepon
- [ ] Rate limit bucket auth memakai string bucket yang sama
- [ ] Uji tabel: token lintas realm, token kedaluwarsa, akun blocked/suspended

Gerbang: login penumpang/driver lama tetap berhasil dengan hash & token yang sudah tersimpan;
sesi staf yang sedang berjalan tetap diterima Go.

## F3 — Order

- [ ] Tabel transisi 8×8 + `can_cancel`/`can_cancel_staff` (hasil exporter, bukan salinan tangan)
- [ ] `transitionOrder`: `order_events`, `audit_logs`, siaran realtime, aturan aktor
- [ ] DTO order/detail/event/note dengan bentuk JSON identik (§5.4, §5.10)
- [ ] Daftar + filter + kursor tuple `(created_at, id)` + `limit` clamp
- [ ] Aksi driver: `accept`, `decline`, `arriving`, `arrive`, `pickup-complete`, `start`, `complete`
- [ ] Aksi penumpang/staf: `cancel` (Idempotency-Key), `rating` (Idempotency-Key)
- [ ] Rute & progres: OSRM timeout 8 dtk, fallback garis lurus, cache `orders.*_route`
- [ ] `track` + snapshot tanpa `next_poll_seconds`
- [ ] Idempotency: 24 jam, hash sama → replay, hash beda → `409 IDEMPOTENCY_KEY_REUSED`
- [ ] Nomor order `GREATEST(last_number+1, MAX(...)+1)` tanpa tabrakan
- [ ] Rekaman paritas order hijau (F0)

Gerbang: uji transisi 8×8 + rekaman paritas order hijau.

## F4 — Uang & pembayaran

- [ ] Dompet penumpang & driver, ledger append-only
- [ ] Klaim ledger `INSERT … ON CONFLICT DO NOTHING` pada `(ref_order_id, reason)`
- [ ] Saldo tidak pernah minus (`RowsAffected` diperiksa)
- [ ] `driverSettlementPlan` sebagai fungsi murni + uji 4 kombinasi metode × saldo
- [ ] Top up penumpang & driver (intent, status, kedaluwarsa)
- [ ] Midtrans Snap: buat transaksi, simpan `payment_url`, expiry 60 menit / 24 jam
- [ ] Webhook `POST /api/v1/webhooks/midtrans`: SHA-512 + idempoten
- [ ] Refund staf (`refund:approve`)
- [ ] `check-wallet-integrity` setara: saldo = jumlah ledger

Gerbang: uji saldo & ledger; webhook tanda tangan valid; saldo tidak pernah minus.

## F5 — Chat & unggahan

- [ ] `GET/POST /api/v1/orders/{id}/messages` + `?after=<id>` (celah setelah kanal putus)
- [ ] Baca = tandai terbaca + siarkan `chat.read`; tulis hanya selama perjalanan berjalan
- [ ] Batas 500 karakter, 30 pesan/menit per pihak per order
- [ ] Gambar chat: multipart, deteksi byte (WebP/JPEG/PNG), dimensi ≤ 4096
- [ ] Penyimpanan disk `UPLOAD_DIR` + guard path traversal
- [ ] Dokumen driver + foto profil (unggah/tampil/hapus)
- [ ] Endpoint penyajian berkas: `Content-Type` hasil deteksi, cache dibaca ulang dari Node
- [ ] Uji: format salah, > batas, `../../etc/passwd`, gambar tanpa hak akses

Gerbang: unggah/tampil/hapus benar; guard path traversal; batas ukuran & format.

## F6 — Realtime & merge gateway

- [ ] Angkat `hub.go` → `internal/realtime/gateway` (Broadcast, Stats, write mutex per socket)
- [ ] Angkat `handlers.go` → handler upgrade + protokol v1 (`ready`, `pong`, `error`)
- [ ] `channelAccess()` in-process: tiket, peran, origin, kepemilikan order (ganti `authorize.go`)
- [ ] Tiket kanal 60 detik, format **tidak berubah** (`WS_TOKEN_SECRET`, `x-channel-ticket`)
- [ ] Path kanal: order, `staff:requests`, `driver:{id}:offers` (kunci dari tiket)
- [ ] Batas: heartbeat 30 dtk, read deadline 90 dtk, read limit 4 KB, write timeout 5 dtk
- [ ] Endpoint tiket: order (penumpang/driver), driver feed, staf (`order:read`)
- [ ] Publish in-process untuk `order.status`, `driver.location`, `chat.*`, feed request/offer
- [ ] `channel-stats` menjawab `{sockets, roles}` dari hub
- [ ] Push FCM v1 (JWT RS256 + HTTP, gagal-diam)
- [ ] Penjadwal 60 dtk + timer jendela 15 dtk (`time.AfterFunc`)
- [ ] 6 uji `gateway_test.go` pindah & hijau
- [ ] Uji penolakan `404/405/426/401/403` sebelum upgrade
- [ ] Beban 1.000 socket 10 menit + `goroutineleak` bersih

Gerbang: 6 uji gateway lama pindah & hijau; `scripts/check-realtime-channel.ts` lolos
terhadap Go.

## F7 — Admin & dashboard API

- [ ] `/api/v1/admin/*` 27 berkas: order, driver, payment, voucher, audit, settings, simulation
- [ ] `/api/dashboard/*` 12 berkas (aksi staf) — halaman baca tetap Drizzle di Node
- [ ] RBAC dari `rbac.generated.json` (exporter + CI diff), termasuk wildcard `order:*`
- [ ] Audit log setiap aksi staf (`before/after` jsonb)
- [ ] Simulasi: options, requests, attach, orders, actions, eligible-drivers, messages, topup
- [ ] `channel-ticket` staf (`order:read`) + `simulation:run`
- [ ] Skrip `check-staff-cancel.sh`, `check-simulation-flow.sh`, `check-route-flow.sh` hijau

Gerbang: ketiga skrip di atas hijau terhadap Go.

## F8 — Paritas penuh & cutover

- [ ] Seluruh rekaman paritas (HTTP + WS) lolos, pengecualian tercatat
- [ ] Enam skrip `check-*` lolos di salinan database seed
- [ ] Beban: `/api/health` 100 rps 5 menit, order/track p95 ≤ Node, 1.000 socket
- [ ] Image `go_api` + compose diuji di VPS (bukan hanya lokal)
- [ ] Runbook rollback diuji sekali di staging
- [ ] Jendela cutover §10.2 dijalankan (9 langkah), termasuk tukar `ws.<domain>` ke 8091
- [ ] Smoke test §10.3 (10 butir) lolos
- [ ] Monitor 30 menit: 5xx, p95, jumlah socket, `goroutineleak`

Gerbang: §10 selesai, monitor 30 menit bersih.

## F9 — Pembersihan

- [ ] Handler API di Astro dihapus (`src/pages/api/v1`, `src/pages/api/dashboard`)
- [ ] `/api/auth/*` tetap di Node (login staf) — jangan ikut dihapus
- [ ] `ws_gateway/` (kode + Dockerfile) dihapus; compose tinggal `db`, `admin_api`, `go_api`
- [ ] `WS_INTERNAL_TOKEN`, `ADMIN_API_INTERNAL_URL`, `WS_GATEWAY_URL` dihapus setelah H+7
- [ ] `AUTO_CRON` Node dimatikan permanen
- [ ] `admin_api/PROGRESS.md`, `docs/recode_api_golang.md`, runbook diperbarui
- [ ] Dokumen ini ditandai selesai

Gerbang: satu proses API; dokumentasi cocok dengan kenyataan.

---

## Log verifikasi

| Tanggal | Perintah / pemeriksaan | Hasil |
| --- | --- | --- |
| 21 Okt 2026 | `go vet ./...` + `gofmt -l .` | ✅ bersih |
| 21 Okt 2026 | `go test -race ./...` | ✅ 7 uji hijau (`connect/go_api/cmd/connect-api`) |
| 21 Okt 2026 | `CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build …` | ✅ ELF 64-bit statis, 11 MB |
| 21 Okt 2026 | Smoke runtime `:18080/:18090/:18088` tanpa DB | ✅ `/api/health` 503 degraded, `/healthz` 200, `/internal/health` 200, kanal tak dikenal 404, header & request-id ada, SIGTERM shutdown bersih |
| 21 Okt 2026 | `docker compose config` (default) | ✅ exit 0, `go_api` tidak ikut (profil) |
| 21 Okt 2026 | `docker compose --profile go config` | ✅ exit 0, `go_api` muncul, port host 8081/8091, `AUTO_CRON=false` |
| 21 Okt 2026 | Tag image `golang:1.27-alpine`, `alpine:3.21` di Docker Hub | ✅ ada |
| 21 Okt 2026 | `docker build -t connect-go-api:verify go_api` | ⏸ gagal: daemon Docker tidak berjalan di mesin ini |

## Blocker aktif

| Blocker | Dampak | Tindakan |
| --- | --- | --- |
| Daemon Docker mati di mesin pengembangan | F1 belum bisa ✅ (image & health container belum terbukti) | Nyalakan Docker, jalankan `docker compose --profile go up -d --build go_api`, catat di log |
| F0 belum dimulai | Semua endpoint bisnis berisiko menyimpang dari kontrak | Kerjakan F0 sebelum F2 (bukan sesudah) |
| `httpx` belum ada | Handler bisnis akan menulis JSON sendiri-sendiri | Selesaikan butir envelope + CORS/CSRF di F1 |

## Keputusan yang mengikat pelaksanaan

| Keputusan | Alasan |
| --- | --- |
| Migrasi skema tetap Drizzle di `admin_api` | Satu pemilik DDL; dashboard Node masih membaca database yang sama |
| Listener WS memakai `net/http` + `mux`, bukan Echo | Kode `ws_gateway` bisa diangkat hampir apa adanya; `httptest` lama tetap sah |
| Format tiket 60 detik tidak diubah | Tiket yang dicetak Node sebelum cutover tetap diterima Go |
| `CheckOrigin` tidak diwarisi `true` | Setelah digabung tidak ada Node yang memeriksa origin |
| FE Astro tetap satu container `admin_api` | Halaman memakai SSR; `/api/auth/*` staf masih di sana |
| Port host BE Go 8081 (REST) & 8091 (WS) selama transisi | 8090 tetap dipakai `ws_gateway` untuk rollback |
| Service `go_api` profile-gated | `docker compose up` yang sekarang tidak berubah perilakunya |
