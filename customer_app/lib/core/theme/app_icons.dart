import 'package:flutter/material.dart';

/// Satu sumber kebenaran ikon — seluruh `lib/features/**` memakai konstanta di sini,
/// bukan `Icons.*` langsung.
///
/// Aturan varian (`docs/customer_app_redesign.md` §4.1):
///
/// * ikon **terpilih** di bottom nav → bentuk isi (`*_rounded`);
/// * ikon **tidak terpilih** di bottom nav → bentuk outline;
/// * semua ikon lain → outline bila tersedia, nama polos bila Material tidak punya
///   bentuk outline (`two_wheeler`, `close`, `refresh`, …);
/// * isi penuh hanya untuk makna "terisi": bintang nilai dan pin peta.
///
/// Nama konstan ini **identik dengan `driver_app`** untuk makna yang sama, supaya kedua
/// aplikasi satu produk terlihat seragam (§4.3).
abstract final class AppIcons {
  // Navigasi & kembali
  static const back = Icons.arrow_back;
  static const close = Icons.close;
  static const chevron = Icons.chevron_right;

  // Bottom nav: pasangan tidak-terpilih / terpilih
  static const home = Icons.home_outlined;
  static const homeActive = Icons.home_rounded;
  static const promo = Icons.local_offer_outlined;
  static const promoActive = Icons.local_offer_rounded;
  static const activity = Icons.receipt_long_outlined;
  static const activityActive = Icons.receipt_long_rounded;
  static const settings = Icons.settings_outlined;
  static const settingsActive = Icons.settings_rounded;
  static const profile = Icons.person_outline;
  static const profileActive = Icons.person_rounded;
  static const personFilled = Icons.person; // pin tengah booking (titik jemput)

  // Lokasi & peta
  static const locationPin = Icons.place; // penanda di peta (isi penuh = titik)
  static const locationLabel = Icons.place_outlined; // baris alamat/label
  static const myLocation = Icons.my_location;
  static const navigation = Icons.navigation;

  // Uang
  static const wallet = Icons.account_balance_wallet_outlined;
  static const walletActive = Icons.account_balance_wallet_rounded;
  static const payment = Icons.payments_outlined;

  // Penilaian
  static const starFilled = Icons.star_rounded;
  static const starEmpty = Icons.star_outline_rounded;

  // Kenderaan
  static const bike = Icons.two_wheeler;
  static const car = Icons.directions_car;

  // Formulir & keamanan
  static const lock = Icons.lock_outline;
  static const visibility = Icons.visibility_outlined;
  static const visibilityOff = Icons.visibility_off_outlined;
  static const help = Icons.help_outline;

  // Umum
  static const refresh = Icons.refresh;
  static const error = Icons.error_outline;
  static const success = Icons.check_circle;
  static const successOutlined = Icons.check_circle_outline;
  static const search = Icons.search;
  static const send = Icons.send;
  static const add = Icons.add;
  static const openInNew = Icons.open_in_new;

  // Formulir & akun
  static const email = Icons.alternate_email;
  static const mail = Icons.mail_outline;
  static const phone = Icons.phone_outlined;
  static const resetPassword = Icons.lock_reset;
  static const verified = Icons.verified_user_outlined;
  static const event = Icons.event_outlined;
  static const logout = Icons.logout;
  static const notifications = Icons.notifications_outlined;
  static const security = Icons.security_outlined;
  static const info = Icons.info_outline;

  // Daftar & baris menu
  static const expandMore = Icons.keyboard_arrow_down;
  static const business = Icons.business_outlined;
  static const bookmark = Icons.bookmark_border;
  static const bookmarkAdd = Icons.bookmark_add_outlined;
  static const edit = Icons.edit_outlined;
  static const delete = Icons.delete_outline;
  static const document = Icons.description;
  static const food = Icons.restaurant;
  static const walk = Icons.directions_run;
  static const route = Icons.route;
  static const timer = Icons.timer_outlined;
  static const history = Icons.history;
  static const swapVert = Icons.swap_vert_outlined;
  static const arrowDownward = Icons.arrow_downward;
  static const arrowUpward = Icons.arrow_upward;
  static const copy = Icons.copy_outlined;
  static const tag = Icons.tag_outlined;
  static const label = Icons.label_outline;
  static const schedule = Icons.schedule_outlined;
  static const hourglass = Icons.hourglass_empty;
  static const cardOff = Icons.credit_card_off_outlined;

  // Radio/pilihan
  static const radioOn = Icons.radio_button_checked;
  static const radioOff = Icons.radio_button_off;

  // Chat
  static const chatBubble = Icons.chat_bubble_outline;
  static const photoLibrary = Icons.photo_library_outlined;
  static const photoCamera = Icons.photo_camera_outlined;
  static const addPhoto = Icons.add_photo_alternate_outlined;
  static const brokenImage = Icons.broken_image_outlined;
  static const done = Icons.done;
  static const doneAll = Icons.done_all;
}
