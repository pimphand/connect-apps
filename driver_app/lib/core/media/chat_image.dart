import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

/// Kualitas WebP untuk gambar chat — angka yang sama dengan yang diminta di kontrak
/// (`docs/chat_api.md`).
const chatImageQuality = 70;

/// Sisi terpanjang gambar setelah dikompres.
///
/// 1600 px dipilih karena dua hal sekaligus: masih cukup tajam untuk hal-hal praktis di
/// percakapan (nomor rumah, gerbang, wajah di titik jemput), dan memangkas foto 12 MP jadi
/// ±150–300 KB — cukup kecil untuk dikirim lewat jaringan seluler.
const chatImageMaxDimension = 1600;

/// Gambar yang sudah siap dikirim ke server.
class PickedChatImage {
  const PickedChatImage({
    required this.bytes,
    required this.mimeType,
    required this.filename,
  });

  final Uint8List bytes;
  final String mimeType;
  final String filename;
}

/// Kegagalan yang bisa dijelaskan ke pengguna (bukan kesalahan jaringan).
class ChatImageException implements Exception {
  const ChatImageException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Memilih gambar dari galeri atau kamera, lalu mengompresnya.
///
/// Mengembalikan `null` kalau pengguna membatalkan pemilih berkas — itu bukan kegagalan,
/// jadi tidak dilempar sebagai pengecualian: layar tidak perlu menampilkan apa pun.
Future<PickedChatImage?> pickChatImage(ImageSource source) async {
  final XFile? file = await ImagePicker().pickImage(source: source);
  if (file == null) return null;

  return compressChatImage(await file.readAsBytes());
}

/// Mengompres byte gambar jadi WebP kualitas [chatImageQuality].
///
/// Ada satu rencana cadangan yang disengaja: kalau perangkat menolak menulis WebP (encoder
/// sistemnya tidak ada/bermasalah), gambarnya dikirim sebagai JPEG dengan kualitas yang sama.
/// Percakapan titik jemput tidak boleh gagal hanya karena format keluaran tidak tersedia —
/// dan server menerima keduanya, jadi tidak ada satu pun sisi yang perlu tahu ini terjadi.
Future<PickedChatImage> compressChatImage(Uint8List source) async {
  if (source.isEmpty) throw const ChatImageException('Berkas gambar kosong.');

  final webp = await _encode(source, CompressFormat.webp);
  if (webp != null) {
    return PickedChatImage(bytes: webp, mimeType: 'image/webp', filename: 'chat.webp');
  }

  final jpeg = await _encode(source, CompressFormat.jpeg);
  if (jpeg != null) {
    return PickedChatImage(bytes: jpeg, mimeType: 'image/jpeg', filename: 'chat.jpg');
  }

  throw const ChatImageException('Gambar tidak bisa dikompres di perangkat ini.');
}

/// Encoder native mengembalikan daftar kosong saat gagal, dan melempar `UnsupportedError`
/// saat formatnya tidak dikenal perangkat. Keduanya berarti "coba format lain" di sini,
/// bukan kegagalan yang perlu sampai ke pengguna.
Future<Uint8List?> _encode(Uint8List source, CompressFormat format) async {
  try {
    final result = await FlutterImageCompress.compressWithList(
      source,
      quality: chatImageQuality,
      minWidth: chatImageMaxDimension,
      minHeight: chatImageMaxDimension,
      format: format,
      // Metadata lokasi (EXIF/GPS) sengaja dibuang: foto kamera membawa titik koordinat
      // aslinya, dan itu tidak ada gunanya di percakapan — lebih baik tidak ikut terkirim.
      keepExif: false,
    );

    return result.isEmpty ? null : result;
  } catch (_) {
    return null;
  }
}
