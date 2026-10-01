import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Pemilih berkas untuk dokumen driver (KTP/SIM/STNK).
///
/// Hanya dokumen: foto profil tidak lagi dipilih dari aplikasi — admin yang memasangnya lewat
/// dashboard, jadi tidak ada pengompresan gambar yang perlu diatur di sisi klien. Yang pantas
/// dijelaskan di sini tinggal aturan dokumennya.
///
/// **Dokumen tidak boleh dikompresi habis.** KTP/SIM/STNK berisi teks kecil yang harus tetap
/// terbaca petugas verifikasi; menurunkannya seperti foto chat akan membuat angka NIK dan masa
/// berlaku tidak terbaca. Karena itu dokumen dikirim dengan mutu tinggi dan hanya dibatasi
/// dimensinya, bukan kualitasnya.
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
