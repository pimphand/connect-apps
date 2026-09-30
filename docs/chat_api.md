# Chat penumpang ↔ driver

Kontrak chat dalam aplikasi: **satu ruang percakapan per order**, dipakai dua pihak —
penumpang (`customer_app`) dan driver (aplikasi driver yang akan dibangun). Dokumen ini
adalah acuan tunggal untuk klien; ringkasan kanal realtime-nya ada di
[`docs/realtime_channel.md`](./realtime_channel.md).

Dua hal yang membentuk seluruh desainnya:

1. **Chat ini milik perjalanan, bukan milik pengguna.** Ruangannya adalah order itu
   sendiri, jadi riwayatnya ikut hilang bersama order (`ON DELETE CASCADE`) dan tidak
   pernah muncul sebagai daftar percakapan lintas order.
2. **Tidak ada polling.** Klien mengambil **satu snapshot** saat layar dibuka dan setiap
   kali kanal tersambung (ulang); setelah itu semua pesan baru datang lewat kanal
   WebSocket order yang sudah ada. Timer pembaca berkala dilarang sama seperti di layar
   pelacakan.

---

## 1. Endpoint

| Metode | Jalur | Untuk | Fungsi |
| --- | --- | --- | --- |
| `GET` | `/api/v1/orders/{order_id}/messages` | penumpang **dan** driver | Snapshot riwayat / menelusuri halaman lama / menambal celah setelah tersambung ulang |
| `POST` | `/api/v1/orders/{order_id}/messages` | penumpang **dan** driver | Mengirim satu pesan |
| `POST` | `/api/v1/orders/{order_id}/messages/image` | penumpang **dan** driver | Mengirim satu **gambar** (`multipart/form-data`, §3b) |
| `GET` | `/api/v1/orders/{order_id}/messages/{message_id}/image` | pemilik order **atau** staf (`order:read`) | Menyajikan isi berkas gambar (§3b) |
| `GET` | `/api/v1/admin/simulation/orders/{order_id}/messages` | dashboard staf (`simulation:run`) | Sama, tetapi dipandang sebagai **driver** order itu (lihat §8b) |
| `POST` | `/api/v1/admin/simulation/orders/{order_id}/messages` | dashboard staf (`simulation:run`) | Sama: pesannya dikirim **atas nama driver** order itu |
| `POST` | `/api/v1/admin/simulation/orders/{order_id}/messages/image` | dashboard staf (`simulation:run`) | Sama, untuk gambar |

Kedua peran memakai jalur yang **sama** — persis seperti aksi order lain (`accept`,
`arrive`, `pickup-complete`, `complete`) yang juga satu jalur untuk dua aplikasi. Realm
token yang menentukan sudut pandangnya:

- penumpang: `Authorization: Bearer <access_token>` dari `POST /api/v1/auth/login`
  (audience `connect-mobile`);
- driver: `Authorization: Bearer <access_token>` dari `POST /api/v1/driver/auth/login`
  (audience `connect-driver`).

Tidak ada jalur `/driver/...` terpisah untuk chat karena ini **satu ruangan**, bukan dua.
Yang membedakan hanya `sender_role` pada tiap pesan.

Penulisannya lewat HTTP, bukan lewat socket: kanal hanya membawa hasilnya. Protokol kanal
v1 tetap **satu arah** dari server (klien hanya mengirim `ping`), sama seperti perubahan
status dan posisi.

---

## 2. `GET /api/v1/orders/{order_id}/messages`

### Parameter

| Nama | Wajib | Keterangan |
| --- | --- | --- |
| `limit` | tidak | 1–100, bawaan **50**. Ini jendela pesan terbaru, bukan ukuran halaman daftar biasa. |
| `cursor` | tidak | Opaque. Isi `meta.next_cursor` dari respons sebelumnya untuk mengambil **pesan yang lebih lama** (menggulir ke atas). |
| `after` | tidak | **ID pesan**. Mengembalikan pesan yang **lebih baru** dari id itu, urut lama → baru — inilah penambal celah setelah kanal putus. |

`cursor` dan `after` menjawab dua kebutuhan berbeda dan tidak dipakai bersamaan. Tanpa
keduanya, responsnya adalah jendela terbaru. Parameter yang dikirim kosong
(`?limit=&cursor=&after=`) diperlakukan sama seperti tidak dikirim.

### Respons

```jsonc
{
  "data": [
    {
      "id": "9a1f8b2c-…",
      "order_id": "4f7d0f9e-…",
      "sender_role": "customer",          // "customer" | "driver"
      "sender_id": "3b2c1d0e-…",          // id users (penumpang) atau id drivers
      "sender_name": "Ayu Lestari",
      "body": "Saya tunggu di depan halte, pakai jaket biru",
      "read_at": "2026-09-29T10:02:11.000Z", // null = lawan bicara belum membuka
      "created_at": "2026-09-29T10:01:40.000Z"
    }
  ],
  "meta": {
    "request_id": "req_…",
    "next_cursor": "eyJjcmVhdGVkX2F0Ijoi…",  // null kalau tidak ada halaman lama lagi
    "has_more": false
  }
}
```

Urutan `data` **selalu lama → baru**, di ketiga mode (jendela terbaru, `cursor`, `after`),
supaya klien tidak perlu membalik apa pun saat menggambar.

### Membaca = menandai sudah dibaca

`GET` ikut menandai pesan **lawan bicara** yang ikut terambil sebagai sudah dibaca
(`read_at` diisi) dan menyiarkan `chat.read` ke kanal. Karena itu tidak ada endpoint
"tandai dibaca" yang terpisah — dan tidak ada yang bisa terlupa dipanggil klien.

Konsekuensinya untuk UI: panggil `GET` saat **layar chat dibuka**, bukan saat layar
pelacakan dibuka, kecuali kamu memang ingin pesan itu langsung dianggap terbaca.

### Mode `after` (penambal celah)

Kanal tidak menyimpan riwayat. Kalau socket putus 30 detik, pesan yang lewat di sela-sela
itu tidak akan dikirim ulang — jadi setiap kali kanal tersambung (termasuk setelah putus),
kirim id pesan terakhir yang kamu pegang:

```
GET /api/v1/orders/{order_id}/messages?after=9a1f8b2c-…
```

Kalau lebih banyak dari `limit` yang tertinggal, `meta.has_more` bernilai `true` — ulangi
dengan `after` = `id` pesan **terakhir** dari `data` sampai `has_more` bernilai `false`.
`next_cursor` tidak dipakai di mode ini (isinya `null`).

Kalau id yang kamu kirim sudah tidak ada (database dev di-seed ulang, dsb), server menjawab
dengan jendela terbaru — bukan error. Jadi klien boleh memakai mode ini tanpa membersihkan
state lebih dulu.

---

## 3. `POST /api/v1/orders/{order_id}/messages`

```jsonc
// permintaan
{ "body": "Siap, saya berhenti di depan halte" }
```

```jsonc
// 201 Created — pesan yang baru disimpan (bentuknya sama dengan satu elemen `data` di atas)
{ "data": { "id": "…", "order_id": "…", "sender_role": "driver", "sender_id": "…",
            "sender_name": "Budi Santoso", "body": "Siap, saya berhenti di depan halte",
            "image": null,
            "read_at": null, "created_at": "2026-09-29T10:02:05.000Z" },
  "meta": { "request_id": "req_…" } }
```

Aturan yang dijaga server:

| Aturan | Nilai |
| --- | --- |
| Panjang pesan | 1–**500** karakter setelah `trim` (`CHAT_MESSAGE_MAX_LENGTH`); pesan kosong/spasi saja ditolak |
| Pembatas laju | **30 pesan / 60 detik** per pihak per order → `429 RATE_LIMITED` + header `Retry-After` |
| Kapan boleh kirim | hanya selama perjalanan belum berakhir **dan** order sudah punya driver (lihat §5) |
| Format | JSON (`Content-Type: application/json`); body bukan JSON → `400 INVALID_JSON` |

Pesan **tidak** bisa diubah atau dihapus pada v1 — tidak ada endpoint untuk itu, dan tidak
ada "sedang mengetik". Lampiran hanya berupa gambar, dan punya endpoint sendiri (§3b).

---

## 3b. `POST /api/v1/orders/{order_id}/messages/image`

```http
POST /api/v1/orders/{order_id}/messages/image HTTP/1.1
Authorization: Bearer <access_token>
Content-Type: multipart/form-data; boundary=…
```

Satu field: **`image`** (berkas). Tidak ada field lain — satu pesan berisi satu hal,
jadi tidak ada keterangan teks yang menempel di bawah gambar; klien yang ingin menambahkan
keterangan mengirim pesan teks berikutnya.

```jsonc
// 201 Created
{ "data": { "id": "…", "order_id": "…", "sender_role": "customer", "sender_id": "…",
            "sender_name": "Ayu Lestari", "body": "",
            "image": { "url": "https://pub-….r2.dev/chat/…/….webp",
                       "mime": "image/webp", "width": 1280, "height": 960, "bytes": 184320 },
            "read_at": null, "created_at": "2026-09-30T03:15:00.000Z" },
  "meta": { "request_id": "req_…" } }
```

Aturan yang dijaga server:

| Aturan | Nilai |
| --- | --- |
| Ukuran | maksimal **5 MB** (`CHAT_IMAGE_MAX_BYTES`); melebihi itu → `413 PAYLOAD_TOO_LARGE` |
| Format | **WebP**, JPEG, atau PNG — ditentukan dari **kepala berkasnya**, bukan dari `Content-Type` klien → `422 UNSUPPORTED_IMAGE` |
| Dimensi | maksimal 4096 px per sisi (dibaca dari header berkas) → `422 IMAGE_DIMENSION_TOO_LARGE` |
| Pembatas laju | **sama** dengan pesan teks: 30 kiriman / 60 detik per pihak per order |
| Kapan boleh kirim | sama dengan pesan teks (§5) |
| Bentuk body | wajib `multipart/form-data`; selain itu → `400 VALIDATION_ERROR` |
| Penyimpanan tidak siap | binding R2 tidak ada → `503 IMAGE_STORAGE_UNAVAILABLE` |

Nilai `width`/`height`/`bytes`/`mime` di DTO **dihitung server** dari berkas yang benar-benar
diterima — klien tidak mengirimkannya, jadi tidak ada angka yang bisa dikarang. Klien memakai
dimensi itu untuk menyiapkan ruang sebelum gambarnya selesai diunduh.

### Kenapa kompresinya di klien, bukan di server

Klien mengompres lebih dulu — WebP kualitas **70%**, sisi terpanjang **1600 px**
(`customer_app/lib/core/media/chat_image.dart`) — lalu mengunggah hasilnya. Server **tidak**
mengompres ulang; ia hanya memverifikasi.

Alasannya bukan kemalasan, melainkan batas platform:

1. **CPU Worker.** Plan Free Cloudflare dibatasi **10 ms CPU per request**; men-decode dan
   meng-encode foto 12 MP butuh ratusan milidetik, jadi jalur itu tidak mungkin jalan sama
   sekali di Free. Di Paid (default 30 detik) pun biayanya nyata untuk setiap gambar.
2. **Memori Worker** dibatasi 128 MB. Bitmap RGBA 12 MP saja sudah 48 MB, ditambah buffer
   decode/encode — mendekati batas, dan gagal di tengah berarti unggahan pengguna hilang.
3. **Kuota pengguna.** Mengompres di perangkat membuat unggahannya 100–300 KB, bukan 3–5 MB.
   Itu bedanya memakai aplikasi di jaringan seluler biasa.

Yang menjaga "WebP 70%" tetap bermakna adalah verifikasi di sisi server: klien yang salah,
kuno, atau disusun tangan tetap ditolak di pintu (`UNSUPPORTED_IMAGE`), dan yang lolos sudah
pasti gambar sungguhan berukuran wajar. Perangkat yang encoder WebP-nya bermasalah mengirim
JPEG dengan kualitas sama; server menerima keduanya.

### Tempat penyimpanan & cara penyajiannya

Isi berkas disimpan di **R2** (binding `CHAT_IMAGES`, bucket `connect-images`) dengan kunci
`chat/{order_id}/{uuid}.{ext}` — id acak, bukan id pesan, karena kuncinya dibuat **sebelum**
barisnya ada. Urutannya disengaja: **berkas dulu, baris kemudian**. Kalau dibalik, kegagalan
unggah meninggalkan baris yang menunjuk ke objek yang tidak ada — gelembung rusak yang tidak
bisa diperbaiki siapa pun; dengan urutan ini, kegagalan insert hanya menyisakan satu objek
tanpa rujukan.

`image.url` sudah siap pakai untuk klien, dan bentuknya ditentukan konfigurasi:

| `CHAT_IMAGE_PUBLIC_BASE_URL` | `image.url` | Kapan |
| --- | --- | --- |
| diisi (produksi) | URL absolut ke bucket publik, dilayani CDN | default; Worker tidak ikut bekerja saat gambar dibuka |
| kosong | `/api/v1/orders/{id}/messages/{id}/image` (relatif) | dev — objeknya ada di R2 **lokal**, jadi alamat publik bucket produksi tidak menemukannya |

Endpoint gambar itu menerima **dua** jalur identitas yang tidak mungkin bentrok: aplikasi
penumpang/driver lewat `Authorization: Bearer …`, dan halaman `/simulasi` lewat sesi cookie
staf (diperiksa dengan izin `order:read`). Browser memang tidak pernah memegang bearer token,
jadi tanpa jalur kedua panel simulasi menampilkan gambar rusak **hanya saat dev** — dan itu
cacat yang paling mudah lolos ke produksi.

---

## 4. Realtime: `chat.message` & `chat.read`

Keduanya mengalir di **kanal order yang sudah ada** (bukan kanal baru):

```
POST /api/v1/orders/{id}/channel-ticket   → tiket (60 dtk)
wss://…/api/v1/orders/{id}/channel?ticket=…
```

Tiket kanal untuk chat adalah tiket yang sama dengan yang dipakai pelacakan — satu socket
per order, jadi jangan membuka koneksi kedua hanya untuk chat. Detail protokol kanal
(heartbeat, backoff, aturan snapshot) ada di
[`docs/realtime_channel.md`](./realtime_channel.md).

```jsonc
// pesan baru dari siapa pun di percakapan ini
{ "type": "chat.message", "order_id": "…",
  "message": { "id": "…", "order_id": "…", "sender_role": "driver",
               "sender_id": "…", "sender_name": "Budi Santoso", "body": "Siap, berhenti di depan halte",
               "read_at": null, "created_at": "2026-09-29T10:02:05.000Z" },
  "at": "2026-09-29T10:02:05.000Z" }

// lawan bicara membuka layar chatnya
{ "type": "chat.read", "order_id": "…", "reader": "driver",
  "last_read_message_id": "9a1f8b2c-…", "read_at": "2026-09-29T10:02:11.000Z",
  "at": "2026-09-29T10:02:11.000Z" }
```

Aturan yang harus dipegang klien:

1. **Buang duplikat berdasarkan `message.id`.** Pengirim menerima `chat.message` miliknya
   sendiri (kanal tidak punya konsep "kecuali pengirim"), padahal pesan yang sama sudah
   datang sebagai respons `POST`. Simpan pesan berdasarkan `id`, bukan dengan menambah
   baris setiap kali event datang.
2. **`chat.read` hanya satu per pengambilan.** `last_read_message_id` adalah pesan terbaru
   yang dibaca — tandai **semua** pesanmu sampai id itu sebagai terbaca, jangan menunggu
   satu event per pesan.
3. **Idempoten.** Event bisa datang setelah snapshot (pesan yang sama sudah ada). Terapkan
   berdasarkan `id`/`read_at`, bukan urutan kedatangan.
4. **Tetap ambil snapshot saat menyambung (ulang)** dengan `after=` (lihat §2) untuk
   menutup celah pesan yang lewat saat socket mati. **Jangan** menggantinya dengan timer.
5. **Saat kanal `chat.message` datang untuk order yang layarnya belum dibuka**, cukup
   tandai ada pesan belum dibaca di daftar perjalanan — pesannya diambil saat layar chat
   benar-benar dibuka (karena membaca = menandai terbaca).

---

## 5. Kapan percakapan terbuka

| Keadaan order | Baca riwayat | Kirim pesan |
| --- | --- | --- |
| `pending`, `searching_driver` (belum ada driver) | ✅ | ❌ `409 ORDER_DRIVER_NOT_ASSIGNED` |
| `driver_assigned` … `trip_started` | ✅ | ✅ |
| `completed`, `cancelled` | ✅ | ❌ `409 CHAT_CLOSED` |

Ringkasnya: **menulis hanya selama perjalanan berjalan; membaca selalu boleh.** Riwayat
sengaja tetap terbuka setelah perjalanan selesai — kasus "barang tertinggal" biasanya
diselesaikan dengan membuka percakapan yang sama, bukan memulai yang baru. Kalau nanti
perlu jendela khusus (mis. tulis masih boleh 60 menit setelah selesai), ubahannya cuma
`CHAT_WRITABLE_STATUSES` di `src/types/chat.ts`.

Staf **tidak** ikut dalam percakapan ini pada v1 (tidak punya kotak masuk chat). Kanal
order tetap menyiarkan `chat.message` ke klien berperan `staff` yang sedang menyimak, jadi
halaman `/simulasi` bisa menampilkan percakapan tanpa bisa menulis ke dalamnya.

---

## 6. Kode error

| HTTP | Kode | Arti di klien |
| --- | --- | --- |
| 400 | `VALIDATION_ERROR` | Field `body` kosong/kepanjangan — tampilkan di bawah kotak pesan (`error.details.fields.body`) |
| 400 | `INVALID_JSON` | Body bukan JSON yang valid |
| 400 | `PAYLOAD_TOO_LARGE` | Body melebihi 64 KB |
| 401 | `UNAUTHENTICATED` | Token habis/tidak valid — refresh lalu ulangi |
| 404 | `NOT_FOUND` | Order bukan milik pemanggil (juga untuk order yang tidak ada) |
| 409 | `ORDER_DRIVER_NOT_ASSIGNED` | Belum ada lawan bicara — sembunyikan kotak pesan sampai driver ditugaskan |
| 409 | `CHAT_CLOSED` | Perjalanan sudah selesai/dibatalkan — alihkan kotak pesan jadi keterangan "percakapan ditutup" |
| 429 | `RATE_LIMITED` | Terlalu banyak pesan; pakai `error.details.retry_after_seconds` / header `Retry-After` |

Klien **wajib** bercabang pada `error.code`, tidak pernah pada `message` (pesannya bisa
berubah).

---

## 7. Alur klien yang benar

```
buka layar chat
  ├─ 1. POST /api/v1/orders/{id}/channel-ticket        (tiket 60 dtk, selalu baru)
  ├─ 2. sambung wss://…/orders/{id}/channel?ticket=…   (socket yang sama dengan pelacakan)
  ├─ 3. GET  /api/v1/orders/{id}/messages              (snapshot; sekaligus menandai terbaca)
  └─ 4. dengarkan chat.message / chat.read sampai layar ditutup

kanal putus lalu tersambung ulang
  ├─ tiket baru → sambung
  └─ GET /api/v1/orders/{id}/messages?after=<id terakhir yang dipegang>
       (ulangi selama meta.has_more true — TANPA timer di sela-selanya)

kirim pesan
  └─ POST /api/v1/orders/{id}/messages { "body": "…" }
       → tambahkan ke daftar (kunci = id), tunggu chat.message-nya diabaikan sebagai duplikat
```

Yang **tidak** perlu: timer pembaca berkala, polling "ada pesan baru?", atau kanal
WebSocket kedua. Kanal order sudah membawa status, posisi driver, dan chat sekaligus.

---

## 8. Untuk aplikasi driver (yang akan dibangun)

Aplikasi driver belum ada (`driver_app/` masih kosong). Yang perlu dipasang saat mulai:

1. **Login driver** → `POST /api/v1/driver/auth/login` (token audience `connect-driver`),
   lalu simpan seperti token penumpang (akses 15 menit + refresh).
2. **Tiket kanal order** → `POST /api/v1/orders/{id}/channel-ticket` dengan token driver.
   Hanya berhasil untuk order yang **sudah ditugaskan** ke driver itu; order yang belum
   di-ACC tidak bisa disimak (pratinjau rute sebelum ACC cukup satu panggilan HTTP).
3. **Satu socket untuk tiga hal**: `order.status`, `driver.location`, dan `chat.message` /
   `chat.read`. Jangan buka socket kedua untuk chat.
4. **Kotak pesan aktif kapan?** Ikuti §5 — begitu order berstatus `driver_assigned` sampai
   `trip_started`. Sebelum itu (di daftar tawaran) belum ada lawan bicara.
5. **Pesan pertama sudah dikirim server.** Begitu order di-ACC, server sendiri mengirim satu
   pesan dari driver ke percakapan order — default **"saya akan segera datang, terima kasih"**
   (`DEFAULT_DRIVER_GREETING` di `src/server/driver-greeting.service.ts`). Aplikasi driver
   **tidak perlu** mengirimnya, dan jangan sampai mengirimnya dua kali. Teks khusus per driver
   belum bisa disetel (kolomnya belum ada di tabel `drivers`); sampai itu ada, semua driver
   memakai teks bawaan.
6. **Nama lawan bicara**: jangan menunggu pesan pertama untuk mengisi header. Ambil dari
   order — `GET /api/v1/driver/orders/{id}` (atau `customer_name` pada tawaran feed) untuk
   penumpang, dan `GET /api/v1/orders/{id}/track` untuk sisi penumpang. Nomor telepon
   **tidak** ikut di DTO chat maupun tawaran (privasi §5.4 dokumen driver): kalau nanti
   dibutuhkan tombol telepon, itu endpoint terpisah yang dibuka setelah order di-ACC.
7. **Centang**: `read_at` pada pesanmu diisi saat penumpang membuka layarnya; kalau ingin
   responsif, perbarui juga saat `chat.read` masuk (`reader: "customer"`).
8. **Belum ada di v1**: lampiran foto (bukti antar), pesan suara, "sedang mengetik", push
   notification untuk pesan saat aplikasi tertutup, dan chat dengan staf. Daftar fitur yang
   masih tertunda di dokumen aplikasi driver perlu diperbarui saat salah satunya dikerjakan.

Contoh minimal di sisi driver (Dart, Dio + WebSocket):

```dart
// kirim
await dio.post('/api/v1/orders/$orderId/messages', data: {'body': text});

// snapshot + tandai terbaca
final page = await dio.get('/api/v1/orders/$orderId/messages');
final messages = (page.data['data'] as List).cast<Map<String, dynamic>>();

// celah setelah socket tersambung ulang
await dio.get('/api/v1/orders/$orderId/messages', queryParameters: {'after': lastMessageId});
```

---

## 8b. Halaman `/simulasi`: chat atas nama driver

Halaman simulasi berperan sebagai driver (menggerakkan posisi, konfirmasi penjemputan,
menyelesaikan perjalanan), jadi pesannya pun dikirim **atas nama driver yang di-ACC**, bukan
atas nama staf. Dua alasan:

1. Penumpang harus tetap melihat lawan bicara yang benar — nama drivernya, bukan "staf" —
   supaya yang diuji di layar penumpang memang perilaku produksi;
2. percakapan order hanya punya dua pemilik (penumpang & driver). Menambah staf sebagai pihak
   ketiga berarti menambah peran di enum `order_messages` dan membuka pertanyaan privasi baru
   (nomor telepon, siapa yang boleh ikut) — perubahan yang belum dibutuhkan, dan §11 tetap
   berlaku: jalur komunikasi staf adalah `order_notes`.

Yang penting untuk dipahami pengguna halaman ini:

- Pesan yang dikirim dari sana **tercatat sebagai pesan driver** (`sender_id` = id driver),
  dan setiap pengiriman menulis satu baris `audit_logs` `order.simulate_message` — jadi
  tetap ada jejaknya bahwa yang menulis adalah operator simulasi.
- Aturannya sama dengan endpoint asli karena service-nya sama: butuh driver (409
  `ORDER_DRIVER_NOT_ASSIGNED`), tulis ditutup setelah perjalanan selesai (`CHAT_CLOSED`),
  dan `GET` menandai pesan penumpang sudah dibaca → `chat.read` dengan `reader: "driver"`
  (centang di aplikasi penumpang ikut berubah).
- Realtime-nya memakai kanal order yang sudah dibuka halaman itu (tiket staf); snapshot
  diambil saat driver ada dan setiap kanal tersambung ulang. Tidak ada polling.
- Rute: `src/pages/api/v1/admin/simulation/orders/[id]/messages.ts`; logika peran ada di
  `listSimulationMessages()` / `sendSimulationMessage()` di `src/server/simulation.service.ts`.

---

## 9. Peta kode server

| Berkas | Tanggung jawab |
| --- | --- |
| `src/pages/api/v1/orders/[id]/messages.ts` | Rute `GET`/`POST` untuk kedua peran (memetakan realm token → peran pemanggil) |
| `src/pages/api/v1/orders/[id]/messages/image.ts` | Rute unggah gambar (multipart) |
| `src/pages/api/v1/orders/[id]/messages/[messageId]/image.ts` | Menyajikan isi gambar; menerima bearer **atau** sesi staf |
| `src/server/chat-image.service.ts` | Penyimpanan R2, validasi berkas, penyusunan URL gambar |
| `src/lib/image.ts` | Pengenalan format & dimensi dari byte (WebP/JPEG/PNG) |
| `src/lib/http/upload.ts` | Pembacaan satu berkas `multipart/form-data` + batas ukurannya |
| `src/server/chat-viewer.ts` | Pemetaan bearer token → sudut pandang percakapan |
| `src/server/chat.service.ts` | Aturan bisnis: hak akses, kapan boleh menulis, jendela pesan, penandaan terbaca, siaran event |
| `src/types/chat.ts` | Kontrak yang dipakai bersama (peran pengirim, panjang maksimal, status yang masih terbuka, `ChatMessageDTO`) |
| `src/schemas/chat.ts` | Validasi query & body |
| `src/db/schema/chat.ts` | Tabel `order_messages` (migrasi `drizzle/0004_*.sql`) |
| `src/server/dto.ts` | `toChatMessageDTO()` + tipe baris |
| `src/types/realtime.ts` | Event `chat.message` dan `chat.read` di kanal order |
| `src/server/order.service.ts` | `orderAllowsChannelViewer()` — aturan kepemilikan order yang juga dipakai endpoint tiket kanal |

## 10. Verifikasi

```bash
cd admin_api
BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bun run scripts/check-realtime-channel.ts
```

Bagian **8** skrip itu menguji seluruh jalur di atas pada data nyata: dua arah
(`customer` → `driver` dan sebaliknya) lewat kanal WebSocket, penolakan pesan kosong dan
>500 karakter, penolakan penumpang lain (404) dan tanpa token (401), tanda dibaca sampai
ke pengirim, mode `after` yang hanya memuat pesan lebih baru, serta penutupan tulis
(`CHAT_CLOSED`) setelah perjalanan selesai — sementara riwayatnya tetap bisa dibaca.

## 11. Batasan v1

- Percakapan **per order**; tidak ada daftar percakapan lintas order di klien.
- Lampiran hanya **satu gambar per pesan** (§3b), tanpa keterangan teks di bawahnya, tanpa
  pesan suara, edit/hapus pesan, "sedang mengetik", atau presence.
- Gambar disajikan dari URL publik bucket (produksi), jadi siapa pun yang memegang URL-nya
  bisa membukanya — kuncinya mengandung UUID acak sehingga tidak bisa ditebak, tetapi itu
  bukan pengganti otorisasi. Mengosongkan `CHAT_IMAGE_PUBLIC_BASE_URL` mengembalikan semua
  penyajian ke endpoint ber-otorisasi tanpa mengubah kontrak klien.
- Tanpa push notification: pesan yang datang saat aplikasi tertutup baru terlihat saat
  order dibuka (kanal tidak menyimpan riwayat — snapshot yang menutup celahnya).
- Staf bisa menyimak lewat kanal tapi tidak bisa menulis **sebagai staf**; jalur komunikasi
  staf tetap `order_notes` di dashboard. Halaman `/simulasi` tidak membuka peran ketiga —
  ia menulis atas nama driver order itu (§8b).
- `read_at` disetel saat daftar pesan diambil, bukan saat pesan benar-benar terlihat di
  layar (jendela pesan kecil dan layarnya memang menampilkan riwayat saat dibuka).
