import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import 'chat_image.dart';

/// Pemilih berkas untuk aset driver: foto profil dan dokumen (KTP/SIM/STNK).
///
/// Dua-duanya butuh aturan yang **berbeda**, dan perbedaan itulah alasan berkas ini ada:
///
/// * **Foto profil** dikompres habis seperti gambar chat (WebP ±70%, sisi terpanjang 1600 px).
///   Ia hanya dilihat sebagai avatar bulat kecil, jadi menahan resolusi penuh tidak ada gunanya.
/// * **Dokumen tidak boleh dikompresi habis.** KTP/SIM/STNK berisi teks kecil yang harus tetap
///   terbaca petugas verifikasi; menurunkannya seperti foto chat akan membuat angka NIK dan
///   masa berlaku tidak terbaca. Karena itu dokumen dikirim dengan mutu tinggi dan hanya
///   dibatasi dimensinya, bukan kualitasnya.
class PickedDriverDocument {
  const PickedDriverDocument({
    required this.bytes,
    required this.filename,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String filename;
  final String mimeType;
}

/// Memilih foto profil; `null` kalau pengguna membatalkan pemilih.
///
/// Memakai ulang pengompresan gambar chat alih-alih menyalinnya: hasilnya sama (WebP ±70%),
/// dan menyalin kode itu berarti kelak ada dua ambang kualitas yang bisa berbeda.
Future<PickedChatImage?> pickProfilePhoto(ImageSource source) => pickChatImage(source);

/// Memilih foto dokumen dari kamera/galeri.
///
/// `maxWidth`/`maxHeight` 4000 px dipilih di bawah batas server (6000 px) dengan margin: kamera
/// ponsel bisa menghasilkan gambar lebih besar dari yang bisa diterima server, dan memotongnya
/// di sini lebih baik daripada mengirim 12 MB lalu ditolak. `imageQuality: 92` hanya
/// menghilangkan artefak JPEG yang tidak terlihat mata, bukan teksnya.
Future<PickedDriverDocument?> pickDriverDocument(ImageSource source) async {
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 4000,
    maxHeight: 4000,
    imageQuality: 92,
  );
  if (file == null) return null;

  return PickedDriverDocument(
    bytes: await file.readAsBytes(),
    filename: file.name,
    // `image_picker` biasanya tahu tipenya; JPEG adalah tebakan aman kalau tidak — server
    // tetap menentukan format sebenarnya dari kepala berkasnya.
    mimeType: file.mimeType ?? 'image/jpeg',
  );
}
