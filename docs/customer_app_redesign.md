# Redesain Connect Customer App — modern, halus, ikon seragam

> Berlaku untuk `customer_app` (Flutter). Rujukan visual untuk **beranda & bottom nav** kini
> **gambar baru** `docs/redesain/customer_app/app_customer_home.png` — struktur, hierarki,
> spacing, kartu, dan gaya nav mengikuti gambar itu (lihat §6.1; isinya fitur Connect);
> layar lain tetap mengikuti `docs/flutter_customer_app_prompt.md` §"Desain". Dokumen ini
> menambah **lapisan kehalusan** (motion) dan **keseragaman** yang selama ini belum ada.
>
> Status: **R1, R2, R4 & §5.3 SUDAH diimplementasi** — 9 Okt 2026:
>
> * **R1**: token `AppDuration`/`AppCurve`/`AppIconSize` + `AppMotion` (reduce-motion),
>   transisi rute kustom (`_fullScreenPage`), `AppIcons`;
> * **R2**: tekan halus `AppButton` (0,98), `OrderStatusBadge` crossfade
>   (`AnimatedContainer`+`AnimatedSwitcher`), `AppSkeleton` + `AppListSkeleton` shimmer
>   (tanpa paket baru) — **sudah terpasang** di loading daftar Aktivitas, Promo, dan
>   Riwayat isi saldo (4 titik, menggantikan spinner).
>   **Indikator pill bottom nav tidak dikerjakan** — butuh penggantian widget dan struktur
>   bottom nav mengikuti gambar referensi; pergantian tab tetap instan-tanpa-geser;
> * **§5.3**: port pergerakan kendaraan adaptif ke `core/maps/ride_map.dart`;
> * **R4**: 110 pemakaian ikon di `lib/features/**` kini lewat `AppIcons` (0 `Icons.*`
>   langsung; dari 83 jenis campur menjadi makna terpusat);
> * **Pin tengah gaya Gojek** (permintaan tambahan di luar rencana, menggantikan marker
>   geser): `CenterPinMarker` dipaku di tengah layar booking — sudah terlihat saat peta
>   dibuka, peta bergerak di bawahnya saat digeser, dan setelah peta berhenti ±2 detik
>   pusat kameralah yang menjadi titik; alamat dibaca sekali saat peta berhenti, bukan
>   selama geser; titik yang tidak sedang diedit tetap penanda statisnya supaya tidak
>   bertumpuk; **ikonnya mengikuti target** — tujuan = pin merah, jemput = orang biru;
> * **Teks attribution peta dihapus** dari `ride_map.dart` (customer & driver) sesuai
>   permintaan — catatan: kebijakan tile OSM meminta atribusi `© OpenStreetMap
>   contributors` tetap terlihat; bila perlu dipasang lagi nanti, cukup kembalikan widget
>   `SimpleAttributionWidget` di akhir `children` peta.
>
> **Diperbarui 9 Okt 2026 — R3 home & bottom nav SUDAH diimplementasi:** rujukan **beranda &
> bottom nav** kini gambar baru `docs/redesain/customer_app/app_customer_home.png`; §6.1 (A–F)
> terpasang — header gradien + sapaan, kartu saldo + 4 aksi cepat, grid lingkaran 4×2, seksi
> promo horizontal, nav 5 tab dengan tab aktif lingkaran (tab Dompet baru) — isi tetap fitur
> Connect (tanpa layanan fiktif). Uji: `home_redesign_test.dart` (6 uji).
>
> **Diperbarui 9 Okt 2026 — R3 SELURUH LAYAR §6 SUDAH diimplementasi** (lanjutan dari home):
> booking → tracking → activity → wallet → profile/settings → auth → chat → rating → promo →
> cancellation — rincian per layar di awal §6, uji di `*_redesign_test.dart`.
>
> Verifikasi: `flutter analyze` 0 isu **kedua app**; `flutter test` customer **162 lulus**,
> driver **190 lulus**. Uji: `ride_map_smooth_follow_test`, `ride_map_vehicle_reset_test`,
> `route_transition_test`, `app_components_test`, `booking_map_idle_test`, `home_redesign_test`,
> `booking_redesign_test`, `tracking_redesign_test`, `activity_redesign_test`, `wallet_redesign_test`. Sisa checklist §8: uji performa
> `--profile` + DevTools (perlu perangkat), 42 ukuran ikon lepas warisan di `lib/features`
> (bukan bagian R3 — sweeping terpisah), uji visual against gambar referensi.

## 1. Mengapa redesain

Hasil audit langsung ke kode (9 Okt 2026), bukan asumsi:

| Temuan | Bukti |
| --- | --- |
| **Gerak nyaris tidak ada.** Hanya 2 dari 32 file fitur yang memakai animasi apa pun, dan keduanya peta (`core/maps/ride_map.dart`, `map_markers.dart`) — seluruh UI non-peta statis: layar muncul/hilang tanpa transisi | grep `Animated\|Hero\|\.animate` di `lib/**` |
| **Rute tanpa transisi kustom.** 23 `GoRoute` memakai `MaterialPage` bawaan — geser kanan-ke-kiri baku tanpa fading, tanpa durasi/kurva yang dikontrol | `app/router/app_router.dart` |
| **83 jenis ikon Material berbeda** (driver_app hanya 62) — jauh melebihi kebutuhan; rinciannya di baris berikut | hitung unik `Icons.*` di `lib/**` |
| **Varian campur lintas layar untuk satu makna**: `person`/`person_outline`, `place`/`place_outlined`, `account_balance_wallet`/`…_outlined`, `receipt_long`/`receipt_long_outlined`/`receipt_long_rounded` (tiga bentuk!), `phone`/`phone_outlined`, `lock_outline`/`lock_reset` | hitung unik per nama dasar di `lib/**` |
| Bottom nav sendiri sudah benar (pasangan `*_outline`/`*_rounded` per tab) — **pola itulah yang dijadikan aturan** §4.1 — tetapi shell menggaya sendiri di luar `bottomNavigationBarTheme` (`Colors.white` hardcode, `iconSize` 25, label 11/12 vs tema 12/12) sehingga tema punya dua sumber | `app/router/main_navigation_shell.dart` vs `app/theme/app_theme.dart` |
| Tidak ada token durasi/easing — setiap animasi (yang nanti ditambahkan) akan memakai angka lepas | `core/theme/app_theme.dart` |
| **Ikon motor/mobil belum sehalus driver.** `ride_map` customer masih memakai pola yang sudah ditinggalkan driver (D14): durasi interpolasi tetap 1.200 ms (baris 38), animasi berikutnya dihitung ulang dari titik awal/tujuan lama sehingga bisa lompat (baris 152), dan kamera follow dipindah **sekali saat laporan tiba** sehingga melompat tiap ±5 detik (baris 180) — rincian di §5.3 | `lib/core/maps/ride_map.dart` |

Kabar baiknya: **fondasi sudah rapi** dan tidak perlu dibongkar — token warna/spacing/radius/typografi
sudah ada (`AppColors`, `AppSpacing`, `AppRadius`, `AppTypography`, `AppShadows`), `ThemeData` M3
sudah terpasang (`app/theme/app_theme.dart`), brand hijau identik dengan `driver_app`
(`0xFF00AA13`, latar `0xFFF7F8F7`), dan komponen bersama sudah tersusun
(`AppButton`, `AppCard`, `AppBottomSheet`, `AppTextField`, `EmptyState`, `ErrorState`,
`LoadingOverlay`, `OrderStatusBadge`, …). Redesain di sini = **menyempurnakan, bukan mengganti**.

## 2. Tiga prinsip

1. **Modern** — hierarki tegas, ruang napas lega, kartu dan sheet konsisten, tanpa warna baru
   di luar token (aturan lama dipertahankan: "hindari terlalu banyak warna").
2. **Halus (smooth)** — setiap perubahan layar/isi punya transisi pendek (150–250 ms) dengan
   kurva tunggal; tidak ada lompatan tiba-tiba, tidak ada animasi yang terasa lambat.
   Tetap mengikuti aturan lama: **subtle dan cepat**.
3. **Seragam** — satu sistem ikon dengan varian terkunci, dipakai customer **dan** selaras dengan
   `driver_app` pada makna yang sama; satu pasang durasi/kurva untuk seluruh aplikasi.

## 3. Token baru (penambahan, bukan penggantian)

Tambahkan di `core/theme/app_theme.dart` — tidak ada satu pun token lama yang berubah:

```dart
/// Durasi baku animasi. Satu tempat untuk semua angka waktu.
abstract final class AppDuration {
  static const Duration instant = Duration(milliseconds: 100); // perubahan kecil dalam layar
  static const Duration fast     = Duration(milliseconds: 150); // fade, indikator, chip
  static const Duration base     = Duration(milliseconds: 250); // transisi rute, konten masuk
  static const Duration slow     = Duration(milliseconds: 350); // sheet/dialog bila perlu
}

/// Kurva baku. `standard` = kurva emphasized Material 3.
abstract final class AppCurve {
  static const Curve standard = Cubic(0.2, 0.0, 0.0, 1.0);  // masuk & perpindahan
  static const Curve exit     = Cubic(0.3, 0.0, 1.0, 1.0);  // keluar (lebih cepat di awal)
  static const Curve decelerate = Cubic(0.05, 0.7, 0.1, 1.0); // elemen muncul dari bawah
}

/// Skala ukuran ikon — tidak ada ukuran lepas di luar daftar ini.
abstract final class AppIconSize {
  static const double sm = 16; // di dalam baris teks/chip
  static const double md = 20; // daftar, kartu
  static const double lg = 24; // tombol, bottom nav
  static const double xl = 32; // aksi utama mengambang
}
```

Skala tipografi yang ada (24/16/14/12/18) dipertahankan; bila ada layar yang butuh judul lebih
besar, tambahkan `AppTypography.display` (32/w700) — jangan menulis `fontSize` lepas.

**Aksesibilitas gerak:** semua animasi wajib mematikan diri saat sistem meminta reduce-motion:
`final t = MediaQuery.disableAnimationsOf(context) ? Duration.zero : AppDuration.base;`
Bungkus dalam helper kecil (`AppMotion.durationOf(context, …)`) supaya aturannya tidak
tersebar.

## 4. Sistem ikon

### 4.1 Keputusan varian (yang selama ini bolak-balik)

Aturan tunggal, deterministik:

| Konteks | Varian | Alasan |
| --- | --- | --- |
| Ikon **terpilih** di bottom nav (state aktif) | `Icons.<nama>_rounded` (isi) — dipasang **putih di dalam lingkaran** `AppColors.primary` | gaya tab aktif pada gambar referensi beranda (§6.1.E) |
| Ikon **tidak terpilih** di bottom nav | `Icons.<nama>_outline`/`_outlined` | ringan, tidak berebut perhatian |
| Semua ikon lain (kartu, tombol, chip, baris profil, judul) | bentuk **outline** bila tersedia (`*_outlined`/`*_outline`), atau nama polos bila Material tidak punya bentuk outline (`two_wheeler`, `close`, `refresh`, `search`, `send`) | gaya minimal yang dominan di kode sekarang |
| Isi penuh hanya untuk makna "terisi/favorit": bintang nilai (`star_rounded`) dan pin peta (`place`) | penuh | mengikuti makna, bukan selera |

Dilarang: campur `rounded`/`outlined` di luar dua baris pertama tabel, ikon dari paket lain
(tidak menambah dependensi ikon baru — Material Icons sudah cukup dan ikut tree-shake), maupun
ikon custom SVG tanpa keputusan baru di dokumen ini.

### 4.2 `AppIcons` — satu sumber kebenaran

Buat `lib/core/theme/app_icons.dart` berisi konstanta semantik; **seluruh `lib/features/**`
wajib lewat `AppIcons`, tidak boleh menyentuh `Icons.*` langsung** (yang `lib/app` dan
`lib/core` boleh untuk keperluan sekali pakai yang tidak bermakna):

```dart
abstract final class AppIcons {
  static const back = Icons.arrow_back;
  static const close = Icons.close;
  static const chevron = Icons.chevron_right;
  static const home = Icons.home_outlined;
  static const homeActive = Icons.home_rounded;
  static const activity = Icons.receipt_long_outlined;
  static const activityActive = Icons.receipt_long_rounded;
  static const promo = Icons.local_offer_outlined;
  static const promoActive = Icons.local_offer_rounded;
  static const profile = Icons.person_outline;
  static const profileActive = Icons.person_rounded;
  static const settings = Icons.settings_outlined;
  static const settingsActive = Icons.settings_rounded;
  static const locationPin = Icons.place;          // penanda di peta
  static const locationLabel = Icons.place_outlined; // baris alamat/label
  static const myLocation = Icons.my_location;
  static const wallet = Icons.account_balance_wallet_outlined;
  static const payment = Icons.payments_outlined;
  static const starFilled = Icons.star_rounded;
  static const starEmpty = Icons.star_outline_rounded;
  static const bike = Icons.two_wheeler;
  static const car = Icons.directions_car;
  static const lock = Icons.lock_outline;
  static const visibility = Icons.visibility_outlined;
  static const visibilityOff = Icons.visibility_off_outlined;
  static const help = Icons.help_outline;
  static const refresh = Icons.refresh;
  static const error = Icons.error_outline;
  static const success = Icons.check_circle;
  // …lengkapi mengikuti kebutuhan layar, tetap dengan §4.1
}
```

### 4.3 Keseragaman dengan `driver_app`

Kedua aplikasi satu produk; ikon dengan makna sama harus identik. Pemetaan yang berlaku untuk
**kedua app** (driver_app menerapkan nama konstan yang sama di berkasnya sendiri):

| Makna | Ikon final | Catatan perbaikan |
| --- | --- | --- |
| Beranda (nav) | `home_outlined` / `home_rounded` | sudah sama di kedua app |
| Aktivitas/pesanan (nav) | `receipt_long_outlined` / `receipt_long_rounded` | pasangan nav sudah benar; yang bermasalah `receipt_long` **polos** di luar nav (tiga bentuk untuk satu makna) — tunduk pada `AppIcons` |
| Profil (nav) | `person_outline` / `person_rounded` | customer `home_screen` memakai `person` polos — ganti |
| Pengaturan (nav) | `settings_outlined` / `settings_rounded` | sudah benar; jangan dipakai di luar nav |
| Promo (nav) | `local_offer_outlined` / `local_offer_rounded` | |
| Lokasi | `place_outlined` untuk label, `place` untuk pin peta, `my_location` untuk "di sini" | customer masih mencampur `place`/`place_outlined` di baris alamat |
| Dompet | `account_balance_wallet_outlined` | `home_screen` customer memakai `account_balance_wallet` tanpa varian — ganti |
| Pembayaran | `payments_outlined` | |
| Kenderaan | `two_wheeler` / `directions_car` | identik dengan driver (`home_screen` driver baris 137) |
| Kembali / tutup | `arrow_back` / `close` | |
| Status | `check_circle` (sukses), `error_outline` (galat) | |
| Penilaian | `star_rounded` isi / `star_outline_rounded` kosong | sudah konsisten — dipertahankan |

Audit kepatuhan: `grep -rn "Icons\." customer_app/lib/features` harus nol setelah fase R4
(seluruhnya lewat `AppIcons`).

## 5. Spesifikasi gerak (smooth)

### 5.1 Transisi rute (dampak terbesar)

Daftarkan transisi kustom sekali di `app_router.dart` lewat `CustomTransitionPage`:

- **Push/pop standar** (layar penuh): geser horizontal 25% + fade, `AppDuration.base` (250 ms),
  masuk `AppCurve.standard`, keluar `AppCurve.exit`. Berlaku untuk seluruh rute kecuali di bawah.
- **Rute dalam tab shell** (Beranda ↔ Aktivitas ↔ Dompet ↔ Promo ↔ Pengaturan): **tanpa geser** — cukup
  crossfade `AppDuration.fast` (150 ms); tab adalah tempat, bukan tumpukan.
- **Sheet/dialog**: serahkan ke default M3 (fade + scale) — sudah halus, jangan diganti.
- **Rute order/tracking**: pertahankan Hero opsional untuk kartu order → layar tracking
  (`Hero(tag: 'order-<id>')`) bila dua layar membangun widget serupa; bila berisiko konflik
  tag, cukup crossfade.

### 5.2 Dalam layar

| Perubahan | Alat bawaan Flutter | Durasi |
| --- | --- | --- |
| Elemen masuk saat layar dibuka (kartu, baris) | `TweenAnimationBuilder` fade + naik 8 px; **maksimal 6 elemen**, jeda antar elemen 30 ms | `fast` |
| Ganti isi/status (badge status order, chip "gratis ongkir") | `AnimatedContainer` + `AnimatedSwitcher` | `fast` |
| Muat data (skeleton) | Ganti `LoadingOverlay` spinner-saja dengan **shimmer skeleton** (`ShaderMask` + `AnimationController`, lebar-bentuk sesuai kartu aslinya) | loop 1200 ms |
| Tekan tombol/kartu | `InkWell` + `AnimatedScale` 0.98 saat ditekan (di `AppButton`/`AppCard` sekali, otomatis menular) | `instant` |
| Bottom nav pindah tab | lingkaran tab aktif (§6.1.E) berpindah tanpa lintasan — warna/lingkaran crossfade; isi konten crossfade | `fast` |
| Muncul/hilang panel (error, info kosong) | `AnimatedSwitcher` + `AnimatedOpacity` — jangan `if (...)` langsung hilang | `fast` |
| Peta (tracking driver, booking) | Pertahankan interpolasi yang sudah ada; posisi ikon motor **mengikuti jarak antar laporan**, kamera bergerak per-frame — pola yang sudah terbukti di `driver_app` `ride_map.dart` (lihat D14 di sana) | adaptif |

Aturan keras:

1. **Tidak ada dependensi animasi baru** — seluruh kebutuhan di atas terpenuhi oleh
   `Animated*`, `TweenAnimationBuilder`, `Hero`, `ShaderMask` bawaan. (Bila suatu saat
   dibutuhkan `flutter_animate`, ajukan sebagai keputusan terpisah — bukan tambah diam-diam.)
2. **Tidak ada animasi > 350 ms** dan tidak ada yang menunda interaksi (tombol bisa ditekan
   sejak frame pertama).
3. Semua durasi lewat token `AppDuration` — angka lepas dalam `lib/features` = tinjauan ulang.
4. Hormati reduce-motion (§3).
5. Performa: bungkus widget yang beranimasi dengan `RepaintBoundary` bila berada di layar
   berat (peta/list panjang); jangan membangun ulang seluruh layar untuk satu perubahan kecil
   (pakai `ref.watch` selektif/select).

### 5.3 Pergerakan ikon motor/mobil — samakan dengan driver

Empat layar memakai `RideMap`: `driver_tracking_screen` (yang ini `followVehicle: leg == trip`
+ `vehicleBearing` — paling terasa), `searching_driver_screen`, `booking_screen`, dan
`order_detail_screen`. Semuanya saat ini bergerak dengan pola lama; kehalusan yang sudah
dimiliki `driver_app` (D14) harus **dipindahkan, bukan ditulis ulang** — acuan implementasi:
`driver_app/lib/core/maps/ride_map.dart`.

1. **Durasi mengikuti jarak antar laporan.** Laporan posisi datang tiap ±5 detik
   (`locationReportInterval` — backend yang sama). Durasi interpolasi = jarak waktu dua
   laporan terakhir, dijepit **400 ms–8 detik**; laporan pertama (jarak belum diketahui)
   memakai `vehicleAnimation` bawaan. Tanpa ini ikon meluncur 1,2 detik lalu diam ±3,8 detik
   — persis keluhan "patah-patah" (pola lama, baris 38).
2. **Animasi berangkat dari posisi yang sedang tampil.** Bila laporan baru tiba sebelum
   animasi lama selesai, `didUpdateWidget` mengunci `_from` dari `_interpolatedPoint()` /
   `_interpolatedBearing()` (titik di layar), bukan dari `_snapshot`/`_to` lama (baris 152)
   — ikon tidak pernah melompat maju apalagi mundur.
3. **Kamera bergerak tiap frame, bukan melompat sekali.** Listener pada `AnimationController`
   (`_onVehicleTick`) menggeser kamera ke titik interpolasi selama `followVehicle` aktif;
   `centerOnVehicle()` instan (baris 180) dipertahankan **hanya** untuk penyetelan awal saat
   mode follow baru dinyalakan. Wajib ada guard: perubahan bearing saja (putaran di tempat)
   tidak menggeser kamera.
4. **Bearing tetap interpolasi sudut terpendek** (sudah ada di customer — pertahankan):
   arah 350°→10° tidak boleh memutar balik ikon.
5. **Ikon hilang saat order selesai** — `vehicle` jadi `null` → ikon ikut terhapus dan kamera
   kembali ke posisi pengguna; jangan sampai "nyangkut" di titik akhir order (di driver dijaga
   `test/ride_map_vehicle_reset_test.dart`).
6. **Reduce-motion**: saat sistem meminta animasi mati, langsung *snap* ke posisi laporan
   terakhir (durasi nol) — tanpa interpolasi, tetapi tidak boleh menahan tampilan.

**Pengujian:** salin pola `driver_app/test/ride_map_smooth_follow_test.dart` menjadi
`customer_app/test/ride_map_smooth_follow_test.dart` — tiga uji: kamera berada di antara
titik lama–baru di tengah animasi (bukan 0% lalu 100%), laporan baru di tengah animasi
lanjut dari posisi tampil (tanpa lompat ke tujuan lama), dan perubahan bearing saja tidak
menggeser kamera. Tambahkan satu uji reset ikon setelah order selesai.

## 6. Rencana per layar

> **Status: seluruh baris tabel §6 SUDAH diimplementasi (R3, 9 Okt 2026).** Ringkasan per
> layar — detail aturan tetap di baris masing-masing:
>
> * **home** — §6.1 (A–F), uji `home_redesign_test`;
> * **booking** — stepper alamat seragam `place_outlined` (jemput & tujuan satu varian),
>   baris alamat terpilih + opsi pembayaran ditandai `AnimatedContainer` (garis & latar),
>   tarif/total lewat `CrossfadeText`; tombol utama `AppButton` sudah bercabang `AnimatedScale`
>   (R2) — uji `booking_redesign_test`;
> * **tracking/order** — chip progres `AnimatedContainer` + label `CrossfadeText`, baris ETA
>   (sisa jarak & waktu) `CrossfadeText`; badge status pindah dengan `AnimatedSwitcher` (R2);
>   gerak motor/kamera §5.3 (uji `ride_map_smooth_follow_test`); tombol chat/batal lewat
>   `AppIcons` — uji `tracking_redesign_test`;
> * **activity** — kartu masuk berjenjang `EnterIn` (maks 6, jeda 30 ms), ikon status badge
>   `check_circle`/`error_outline`, filter tetap 4 tab (indikator TabBar beranimasi bawaan) —
>   uji `activity_redesign_test`;
> * **wallet + topup** — nominal saldo `CrossfadeText` (beranda & tab Dompet), baris memakai
>   ikon `wallet`/`receipt_long_outlined` satu varian dengan pintasan beranda, sheet detail
>   memakai `AppBottomSheet` (M3) — uji `wallet_redesign_test`;
> * **profile + settings** — audit: seluruh baris menu sudah ikon outline `AppIcons` +
>   `chevron_right` (settings `ListTile`), tanpa toggle kustom (tidak ada `Switch` sendiri) —
>   tidak ada perubahan yang diperlukan;
> * **auth** — hero `two_wheeler` + `AppButton` sudah ada; pesan galat login & daftar kini
>   muncul/hilang lewat `AnimatedSwitcher` (fade) — dikunci di `register_screen_test`;
> * **chat** — gelembung masuk berjenjang `EnterIn` (maks 6 terakhir, dari terbaru ke atas),
>   indikator kirim fade (spinner/id ikon bersilang lewat `AnimatedSwitcher`-fade — pola
>   setara `AnimatedOpacity`, spinner hanya hidup saat mengirim);
> * **rating** — pop bintang saat dipilih (skala 1,15 → 1, `AppDuration.fast`, keyed `filled`);
> * **promo** — kartu voucher `EnterIn` maks 6; ikon `local_offer_outlined`;
> * **cancellation** — alasan terpilih `AnimatedContainer` (garis & latar), pesan galat fade;
> * **bottom nav** — §6.1.E.

| Fitur / layar | Perubahan redesain |
| --- | --- |
| `home` | **Struktur & gaya baru sesuai gambar referensi — rincian di §6.1**: header gradien + sapaan nama, kartu saldo menimpa header dengan 4 aksi cepat, grid layanan lingkaran 4×2, seksi promo horizontal; skeleton saat muat, masuk crossfade dari tab |
| `booking` | Stepper alamat dengan `place_outlined` seragam; opsi layanan terpilih pakai `AnimatedContainer` (garis & latar); `bottom_action_bar` tombol utama `AnimatedScale` saat tekan; harga berubah dengan crossfade angka |
| `driver_tracking` / `order` | Badge status pindah dengan `AnimatedSwitcher`; ETA & chip perubahan status tidak "loncat"; ikon motor & kamera peta mengikuti §5.2 baris peta; tombol chat/batal konsisten `AppIcons` |
| `activity` | Filter chip pakai animasi pilih/lepas; kartu masuk berjenjang (maks 6); ikon status `check_circle`/`error_outline` |
| `wallet` + `topup` | Baris mutasi memakai `AppIcons.wallet`/`payment`/`receipt_long_outlined` satu varian; nominal berubah dengan crossfade; sheet top up naik dari bawah (default M3) |
| `profile` + `settings` | Baris menu ikon outline seragam (`person_outline`, `settings_outlined`, `help_outline`, `lock_outline`, …) + `chevron_right` kanan; toggle memakai `Switch` M3 bawaan tema |
| `auth` (login/register) | `two_wheeler` hero kecil di judul, tombol `AppButton` dengan tekan halus, pesan galat muncul `AnimatedSwitcher` (bukan tempes muncul) |
| `chat` | Gelembung masuk berjenjang `fast`, indikator kirim `AnimatedOpacity` |
| `rating` | Bintang `AnimatedScale` per bintang saat dipilih + sedikit "pop" (`AppDuration.fast`) |
| `promo` | Kartu promo masuk berjenjang; ikon `local_offer_outlined` |
| `cancellation` | Alasan dipilih pakai `AnimatedContainer`; konfirmasi muncul fade |
| Bottom nav (`main_navigation_shell`) | **5 tab + gaya aktif lingkaran sesuai gambar — §6.1.E** (tambah cabang Dompet di `app_router.dart`); pasangan ikon selected/unselected wajib lewat `AppIcons` (§4.1); **hapus gaya hardcode shell** (`Colors.white`, `iconSize`, label) dan seragamkan ke `bottomNavigationBarTheme` supaya tema punya satu sumber |

### 6.1 Beranda — mengikuti gambar `docs/redesain/customer_app/app_customer_home.png`

> **Status: SUDAH diimplementasi (9 Okt 2026)** — uji `test/home_redesign_test.dart`
> (6 uji) plus penyesuaian `widget_test` dan `home_current_location_test`.

Gambar dikirim 9 Okt 2026 sebagai rujukan baru beranda (dan gaya bottom nav). Kesepakatan:
**struktur, hierarki, dan gaya persis gambar; isi memakai fitur Connect yang sudah ada** —
layanan pada gambar (Food, Delivery, Hotel, Video, Tickets, Subscription) **tidak ditambahkan**;
"Michelle / SGD" hanya contoh, diganti nama & rupiah pengguna. Warna tetap token brand
(`AppColors.primary` `0xFF00AA13`), radius/spacing tetap `AppRadius`/`AppSpacing`, ikon tetap
`AppIcons` (§4), gerak mengikuti §5.2 (maks 6 elemen masuk, jeda 30 ms, reduce-motion §3).

**A. Header gradien + sapaan** — perluasan `_HomeHeader`

- Gradien vertikal `AppColors.primary` → `AppColors.primaryLight` → putih ke bawah (tinggi
  ±150 px) dengan glow radial putih lembut di batas bawah — kesan sunrise pada gambar;
  sistem menampilkan status bar terang (`SystemUiOverlayStyle.light`).
- Sapaan rata tengah **"Selamat pagi, {Nama}!"**: jenis waktu (04–11 pagi, 11–15 siang,
  15–18 sore, ≥18 malam) + nama dari profil (kini sudah tampil), nama `w700`, warna
  `AppColors.primaryDark`.
- **Baris lokasi dihilangkan dari header** (gambar tidak punya baris lokasi); akses alamat
  pindah ke pintasan **Alamat** (C.4). `home_current_location_test` ikut disesuaikan
  **bersama** implementasinya — uji diperbarui bersama perubahan (§8).

**B. Kartu Saldo menimpa header** — perluasan `_WalletCard`

- `AppCard` radius `lg`, bayangan `AppShadows.card`, margin horizontal `AppSpacing.lg`,
  ditarik ke atas ±32 px sehingga gradien masih terlihat di belakangnya seperti gambar.
- Baris 1: **"Saldo"** (`sectionTitle`) di kiri; di kanan "Rp" kecil (`textSecondary`) +
  saldo besar tebal (formatter rupiah yang ada) + `AppIcons.chevron`. Tap seluruh baris →
  layar Dompet; angka berubah dengan crossfade (§5.2).
- Garis pemisah tipis, lalu **4 aksi cepat** sejajar (padanan Pay · Request · Top-Up · Rewards):

  | Aksi | Ikon (`AppIcons`) | Tujuan |
  | --- | --- | --- |
  | **Isi Saldo** | `wallet` | sheet top up dompet |
  | **Riwayat** | `activity` | tab Aktivitas |
  | **Promo** | `promo` | tab Promo |
  | **Bantuan** | `help` | layar Pengaturan (baris Bantuan) |

  Tiap aksi: ikon `AppIconSize.lg` + aksen titik `primary` kecil di pojok (badge pada gambar),
  label 12 di bawah, `InkWell` + tekan halus 0,98 (§5.2).

**C. Grid layanan — 4 kolom × 2 baris, lingkaran tint hijau** — perluasan `_ServiceGrid`

Menggantikan kartu 2 kolom yang ada sekarang: `crossAxisCount: 4`, 8 item; tiap item =
lingkaran `AppColors.primaryLight` diameter ±56 px berisi ikon `AppIconSize.xl` warna
`AppColors.primaryDark`, label 12 rata tengah di bawah.

| # | Item (padanan gambar) | Tujuan |
| --- | --- | --- |
| 1 | **Motor** (Transport) | pilih layanan → booking (perilaku sekarang) |
| 2 | **Mobil** (Transport) | pilih layanan → booking |
| 3 | **Riwayat** (History) | tab Aktivitas |
| 4 | **Alamat** (Trip Planner) | layar alamat tersimpan |
| 5 | **Promo** (Subscription) | tab Promo |
| 6 | **Dompet** (Payment) | layar Dompet |
| 7 | **Pengaturan** (Account) | tab Pengaturan |
| 8 | **Profil** (Account) | layar profil |

- Layanan tidak tersedia (server `available: false`) tetap tampil tapi meredup: lingkaran
  `surface`, ikon `textSecondary`, tanpa navigasi.
- Beberapa pintasan sengaja berulang antara aksi cepat/grid/tab — gambar pun demikian
  (Pay · Top-Up · Payment).
- Masuk berjenjang `fast` (maks 6 elemen, jeda 30 ms — §5.2).

**D. Seksi horizontal "Promo Untukmu"** — perluasan `_PromoBanner`

- Pemisah abu tipis (±8 px) seperti gambar, lalu judul seksi **"Promo Untukmu"**
  (`sectionTitle`, tebal, kiri) — padanan "Best Restaurants Nearby".
- Deretan kartu promo **scroll horizontal dengan peek kartu berikutnya**: lebar kartu ±82%
  layar, jarak `AppSpacing.md`, radius `lg`, isi banner promo dari data yang sudah ada;
  tap → tab Promo. Data kosong → `EmptyState`, bukan spinner.
- `_SavedLocations` dipertahankan di bawah seksi ini (di luar bingkai gambar) — tidak dihapus.

**E. Bottom nav — 5 tab, tab aktif lingkaran** — `main_navigation_shell` + `app_router.dart`

Urut mengikuti semantik gambar (Home · History · Payment · Inbox · Account); Connect tidak
punya padanan Inbox, slotnya dipakai Promo:

| # | Tab | Pasangan `AppIcons` | Padanan gambar |
| --- | --- | --- | --- |
| 1 | **Beranda** | `home` / `homeActive` | Home |
| 2 | **Aktivitas** | `activity` / `activityActive` | History |
| 3 | **Dompet** (cabang shell **baru**) | `wallet` / `walletActive` | Payment |
| 4 | **Promo** | `promo` / `promoActive` | Inbox (slot) |
| 5 | **Pengaturan** | `settings` / `settingsActive` | Account |

- **Tab aktif**: ikon isi **putih** di dalam **lingkaran penuh** `AppColors.primary` (±34 px),
  label `primary` 12 `w600`. **Non-aktif**: ikon outline `textSecondary`, label
  `textSecondary` 11 `w500`. Tinggi bar 68 px, latar `AppColors.surface`, bayangan tipis ke
  atas (sudah ada), tanpa garis pemisah, **tanpa pill lintasan** (lihat §5.2).
- Tambah varian `AppIcons.walletActive = account_balance_wallet_rounded`; seluruh gaya
  hardcode shell (`Colors.white`, `iconSize`, label lepas) pindah ke `bottomNavigationBarTheme`
  (tetap baris §6).
- `app_router.dart`: satu `StatefulShellBranch` tambahan untuk Dompet; rute dalam tab tetap
  crossfade tanpa geser (§5.1).

**F. Pengujian (menyusul bersama implementasi, R3)** — `home_redesign_test.dart`:
sapaan = jenis waktu + nama profil; saldo terformat & tap → Dompet; 4 aksi cepat membuka
tujuan yang benar; grid 8 pintasan (Motor → booking, Alamat → layar alamat); nav 5 tab dan
tab aktif memakai lingkaran; promo kosong → `EmptyState`; baris lokasi yang dihapus dari
header tidak merusak pengujian lain (`home_current_location_test` disesuaikan bersamaan).

## 7. Tahapan implementasi

| Fase | Isi | Kriteria selesai |
| --- | --- | --- |
| **R1 — Fondasi** | Tambah `AppDuration`/`AppCurve`/`AppIconSize` + helper reduce-motion; transisi rute kustom di `app_router.dart`; `AppIcons` berisi ikon yang sudah terpakai | `flutter analyze` 0; uji widget: push rute menghasilkan transisi kustom & tab tidak bergeser; seluruh test lulus |
| **R2 — Komponen** | `AppButton`/`AppCard` tekan halus; skeleton shimmer di `LoadingOverlay`; `AnimatedSwitcher` untuk badge status; indikator bottom nav; **port pergerakan ikon kendaraan adaptif dari driver** ke `core/maps/ride_map.dart` (§5.3) | uji widget komponen (tekan, ganti status, skeleton tampil saat loading) + uji gerak halus §5.3 lulus |
| **R3 — Per layar** | tabel §6 diurutkan: home → booking → tracking → activity → wallet → profile/settings → auth → sisanya | tiap layar lolos checklist §8 |
| **R4 — Seragamkan ikon & rapikan** | Seluruh `Icons.*` di `lib/features` → `AppIcons`; audit varian §4.1; samakan nama konstan dengan `driver_app` §4.3; audit performa | `grep -rn "Icons\." customer_app/lib/features` = 0; hitung jenis ikon turun drastis dari 83 (target: ≤ 45 makna unik); seluruh test lulus |

Setiap fase di-commit terpisah supaya mudah ditinjau dan dibalik bila ada layar yang ternyata
kurang pas dengan gambar referensi.

## 8. Checklist verifikasi (per layar & akhir)

- [ ] `flutter analyze` → 0 isu.
- [ ] `flutter test` → seluruh uji lulus (uji lama tidak boleh dihapus untuk melewati redesain;
      uji yang menabrak perubahan perilaku diperbarui **bersama** perubahannya).
- [ ] Tidak ada angka durasi/ukuran ikon lepas di `lib/features` (hanya token `AppDuration`,
      `AppIconSize`).
- [ ] `grep -rn "Icons\." customer_app/lib/features` = 0.
- [ ] Pasangan nav selected/unselected memakai `_rounded`/`_outline` sesuai §4.1 untuk **semua** tab.
- [ ] Push dan pop rute terasa halus (250 ms, fade + geser); ganti tab hanya crossfade.
- [ ] Reduce-motion aktif di perangkat → tanpa animasi, tidak ada konten yang tertahan.
- [ ] Pergerakan ikon motor/mobil di 4 layar peta sama halusnya dengan driver: durasi
      mengikuti jarak antar laporan, tanpa lompat saat laporan baru tiba, kamera bergerak
      per frame (§5.3) — dibuktikan uji salinan `ride_map_smooth_follow_test.dart`.
- [ ] Uji performa: `flutter run --profile` + DevTools → tidak ada frame drop berulang di
      beranda, booking, dan tracking (layar paling berat).
- [ ] Uji visual memakai **gambar referensi**: beranda dicek terhadap
      `docs/redesain/customer_app/app_customer_home.png` (§6.1 — struktur baru
      header/kartu/grid/nav persis gambar) dan layar lain terhadap
      `docs/flutter_customer_app_prompt.md` §"Desain" — struktur/hierarki/spacing tidak
      bergeser dari rujukannya masing-masing.

## 9. Di luar cakupan (sengaja)

- **Tidak mengganti warna brand maupun struktur layout** di luar gambar referensi — struktur
  beranda sendiri justru mengikuti gambar baru `docs/redesain/customer_app/app_customer_home.png` (§6.1).
- **Dark mode** — token & `ThemeData` baru hanya `light`; tambahkan terpisah bila diminta.
- **Paket ikon/icon-font pihak ketiga** — dilarang tanpa keputusan baru (§4.1).
- Kontrak server dan perilaku bisnis tidak berubah — redesain murni lapisan tampilan
  (pengecualian struktural tunggal: penambahan cabang tab Dompet di §6.1.E — layar dompetnya
  sendiri sudah ada, tidak ada endpoint baru).
