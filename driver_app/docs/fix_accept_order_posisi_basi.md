# Perbaikan: "Posisi kamu sudah lama tidak diperbarui" saat menerima order lagi

> Tanggal: 15 Okt 2026 · Cakupan: **aplikasi driver** (`driver_app`)
> Uji: `flutter analyze` 0 isu · `flutter test` **200 lulus** (10 uji baru)

## Gejala

Setelah driver menekan **Selesaikan** pada satu order lalu menerima order berikutnya, tombol
**Terima** berhenti dengan pesan:

> Posisi kamu sudah lama tidak diperbarui. Tunggu sebentar lalu coba lagi.

Yang membuatnya terasa rusak: **menunggu tidak menolong**. Kartunya masih bisa ditekan, tapi
hasilnya sama sampai driver mematikan–menyalakan Online (atau menutup aplikasi). Order itu pun
akhirnya diambil driver lain.

## Sebab — dua lapis yang bertemu di satu titik

### 1. Server menilai jarak dari posisi **tersimpan**, dan posisi itu punya masa kedaluwarsa

`admin_api/src/lib/offer-radius.ts` adalah satu-satunya tempat keputusan "boleh menerima order
ini?" dihitung, dan dipakai jalur ACC (`driverAcceptOrder`):

- `DRIVER_POSITION_MAX_AGE_MS = 5 * 60 * 1000` — posisi dianggap basi setelah **5 menit** tanpa
  pembaruan;
- basi diperiksa **sebelum** jarak, dan hasilnya diterjemahkan `admin_api/src/server/order.service.ts`
  menjadi `422 DRIVER_POSITION_STALE` (untuk `position_unknown` → `DRIVER_POSITION_UNKNOWN`).

Aturan itu benar: titik terakhir yang berumur setengah jam bisa saja sudah puluhan kilometer
dari posisi sebenarnya, jadi jaraknya tidak boleh dipercaya.

### 2. Klien berhenti melapor justru saat posisinya paling sering dipakai

Laporan posisi hanya dipicu oleh stream GPS:

```dart
// lib/core/location/location_service.dart
Stream<Position> positionStream() => Geolocator.getPositionStream(
  locationSettings: const LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 10,          // ← perangkat hanya memberi bacaan kalau BERGERAK ≥ 10 m
  ),
);
```

`distanceFilter` berarti perangkat **tidak** mengirim pembacaan selama driver diam — dan "diam"
adalah keadaan normal tepat setelah satu perjalanan selesai: driver berhenti di pinggir jalan,
menunggu order berikutnya. Tanpa pembacaan, `DriverLocationReporter` tidak punya apa pun untuk
dilaporkan, dan `drivers.last_seen_at` di server menua sampai melewati 5 menit.

Ada satu hal lagi yang mempercepatnya: `ActiveOrderController` memegang stream posisinya
**sendiri** (untuk deteksi keluar jalur, `_positions` di
`lib/features/active_order/data/active_order_data.dart`) dan stream itu dibuang saat layar order
ditutup. Setelah order berakhir, satu-satunya pelapor yang tersisa adalah
`driverLocationReporterProvider` — yang bergantung pada stream GPS yang sama, dengan masalah
yang sama.

### 3. Klien tidak melakukan apa pun terhadap penolakan itu

`offerAcceptOutcome('DRIVER_POSITION_STALE')` hanya mengembalikan pesan, dan
`OffersController.accept` berhenti di situ:

```dart
case 'DRIVER_POSITION_STALE':
  return const OfferAcceptOutcome(
    gone: false,
    notice: 'Posisi kamu sudah lama tidak diperbarui. Tunggu sebentar lalu coba lagi.',
  );
```

Padahal "posisi saya belum layak" adalah satu-satunya penolakan di daftar itu yang **bisa
diselesaikan aplikasi sendiri**: baca GPS sekali, kirim, coba lagi. Menyuruh pengguna menunggu
untuk sesuatu yang tidak akan berubah sendiri adalah pesan yang salah.

## Perbaikan

### a. Pelapor lokasi bisa dimintai laporan tepat waktu

`DriverLocationReporter` (`lib/features/driver/data/driver_data.dart`) kini menyimpan kapan
laporan terakhir **berhasil** sampai (`_lastReportedAt`, bukan sekadar kapan ia dicoba) dan
menambah satu pintu:

```dart
Future<void> ensureFresh({bool force = false});
```

- Kalau laporan terakhir masih lebih baru dari `AppConfig.locationFreshForAction`, tidak ada yang
  dikerjakan — pada driver yang bergerak, stream GPS sudah melapor tiap ±5 detik sehingga
  pemanggilnya tidak membayar apa-apa.
- Kalau sudah lewat (driver diam, aplikasi baru dibuka dari latar belakang), satu posisi dibaca
  lewat `getCurrentLocation()` lalu dikirim.
- `force: true` selalu mengirim baru — dipakai setelah server **tetap** menolak, karena laporan
  sebelumnya bisa saja tidak pernah sampai (jaringan putus di tengah).
- Single-flight: satu pengiriman berjalan pada satu waktu, dan pemanggil `ensureFresh` menunggu
  pengiriman itu alih-alih menumpuk laporan kedua untuk posisi yang sama.

Yang dikirim adalah posisi **saat ini**. Mengirim ulang titik lama dengan cap waktu baru akan
membuat server yakin posisi basi itu benar — dan jarak yang dinilainya menjadi salah.

### b. ACC memakai posisi segar

`OffersController.accept` (`lib/features/offers/data/offers_data.dart`) sekarang:

1. memastikan posisi segar **sebelum** `POST /orders/{id}/accept` (gratis kalau driver bergerak);
2. kalau server menolak dengan `DRIVER_POSITION_STALE`/`UNKNOWN`, mengirim satu laporan **paksa**
   lalu mencoba **sekali** lagi;
3. baru setelah itu menampilkan pesan — dan hanya kalau masih gagal.

Percobaan ulangnya dibatasi satu, supaya jaringan yang benar-benar bermasalah berakhir dengan
pesan, bukan tombol yang berputar terus.

### c. Kode posisi ditandai di pemetaan galat

`OfferAcceptOutcome` punya `retryWithFreshPosition` sebagai penanda eksplisit; hanya
`DRIVER_POSITION_STALE` dan `DRIVER_POSITION_UNKNOWN` yang menyetelnya, dan hanya di kedua kode
itu `gone: false` dipertahankan (ordernya masih dalam jangkauan). Uji menegaskan kode lain —
`ORDER_TAKEN`, `ORDER_OUT_OF_RANGE`, `NOT_FOUND`, `ORDER_INVALID_STATUS`, `DRIVER_NOT_ACTIVE` —
tidak pernah memicu percobaan ulang.

### d. Pesannya tidak lagi menyuruh menunggu

```
'Posisi kamu belum bisa dipakai. Pastikan GPS menyala, lalu coba lagi.'
```

Setelah laporan baru dikirim dan ACC diulang, satu-satunya sebab yang tersisa adalah GPS/izin
lokasi yang memang tidak memberi bacaan — jadi itu yang disebut, bukan "tunggu sebentar".

Sekalian: ketika `notice` sudah menjelaskan alasannya, `errorMessage` tidak diisi lagi. Sebelumnya
kode posisi memunculkan **dua** pesan untuk satu kegagalan (snackbar + galat merah di daftar), dan
galat merah itu akan tampil sendiri begitu daftar tawaran kebetulan kosong.

### e. Ambang segar ada di satu tempat

```dart
// lib/app/config/app_config.dart
static const int locationMinDistanceMeters = 10;          // juga distanceFilter stream GPS
static const Duration locationFreshForAction = Duration(seconds: 15);
```

`locationMinDistanceMeters` kini bertipe `int` dan benar-benar dipakai sebagai `distanceFilter`
(sebelumnya angka 10 ditulis ulang di dalam `LocationService`, jadi komentar dan kode bisa
berbeda). `locationFreshForAction` sengaja beberapa kali lipat `locationReportInterval` (5 detik)
dan **jauh** di bawah batas server (5 menit): yang dipakai ACC harus posisi saat ini, karena
jaraknya dipakai untuk memutuskan boleh tidaknya order diambil.

## Yang sengaja **tidak** diubah

| Hal | Alasan |
| --- | --- |
| Tidak ada `Timer.periodic`/polling baru | Aturan §5.3: laporan posisi adalah data baru, bukan pertanyaan berkala. Pengiriman hanya terjadi saat ada aksi yang membutuhkannya. |
| Batas 5 menit di server | Pertahanan itu benar. Yang salah adalah klien yang berhenti melapor, bukan server yang berhenti percaya. |
| `getCurrentLocation()` | Sudah punya izin + penanganan GPS mati (`LocationServiceException`). Membuat jalur kedua hanya akan melahirkan dua perilaku berbeda. |
| Tidak ada titik lama berstempel baru | Itu akan membuat server mempercayai posisi yang salah — persis yang dicegah oleh pemeriksaan basi. |
| `checkOfferRadius` server | Klien dan server tetap memakai satu aturan jarak yang sama; tidak ada pengecualian di sisi klien. |

## Verifikasi

| Perintah | Hasil |
| --- | --- |
| `flutter analyze` | ✅ **No issues found** |
| `flutter test` | ✅ **200 lulus**, 1 dilewati (uji live opt-in) — 10 uji baru di `test/offer_accept_position_test.dart` |

Uji barunya mengunci:

- `ensureFresh` mengirim saat belum ada laporan, **tidak** mengirim selama laporan terakhir masih
  segar, selalu mengirim saat `force`, dan tidak menganggap laporan yang **gagal** sebagai segar;
- `accept` mengirim laporan posisi sebelum order diminta;
- penolakan `DRIVER_POSITION_STALE` **dan** `DRIVER_POSITION_UNKNOWN` diulang sekali dengan laporan
  paksa lalu berhasil;
- penolakan posisi yang menetap berhenti di **dua** percobaan, kartunya tetap ada, dan pesannya
  tidak menyuruh menunggu;
- kode galat lain (`ORDER_TAKEN`) tidak diulang dan tetap menghilangkan kartunya;
- hanya kode posisi yang menandai `retryWithFreshPosition`.

Repository tiruan di uji itu hanya mengimplementasikan `acceptOrder` dan `reportLocation`; sisanya
melempar lewat `noSuchMethod`, jadi ujinya gagal keras kalau ada endpoint lain yang tanpa sengaja
dipanggil.

## Sisa / batas

1. **GPS atau izin lokasi benar-benar mati** → ACC tetap gagal, dan pesannya sekarang mengarahkan
   ke GPS. Itu memang tidak bisa diselesaikan aplikasi.
2. **Lokasi latar belakang belum ada** (celah 2 di `PROGRESS.md`): selama aplikasi di latar
   belakang, tidak ada laporan posisi sama sekali. Perbaikan ini menutup kasus "driver diam di
   depan aplikasi", bukan kasus "aplikasi ditutup".
3. **Belum diuji di perangkat** untuk skenario aslinya (selesaikan order → tunggu > 5 menit tanpa
   bergerak → terima order berikutnya). Langkah manualnya: nyalakan Online, selesaikan satu order,
   diamkan ponsel lebih dari 5 menit, lalu tekan Terima pada tawaran berikutnya — yang diharapkan
   adalah order langsung diterima tanpa pesan posisi.
