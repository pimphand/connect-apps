import { AppError, validationError } from './errors';

/**
 * Pembacaan satu berkas dari body `multipart/form-data`.
 *
 * Kenapa multipart, bukan JSON base64: base64 membengkakkan berkas ±33% dan memaksa klien
 * menyusun ulang byte di memori sebelum mengirim. `FormData` sudah jadi jalur bawaan di
 * Flutter (Dio) maupun di browser (halaman /simulasi), jadi tidak ada satu pun klien yang
 * perlu menulis encoder sendiri.
 *
 * Ukuran diperiksa **dua kali** dan itu disengaja: `content-length` dicek lebih dulu supaya
 * body raksasa ditolak sebelum `formData()` menampung seluruhnya di memori (Worker dibatasi
 * 128 MB), lalu ukuran berkas yang sebenarnya dicek setelah parsing — karena
 * `content-length` bisa saja tidak ada atau berbohong.
 */
export interface UploadedFile {
  bytes: Uint8Array;
  /** Nama berkas dari klien; tidak pernah dipercaya untuk menentukan format — lihat lib/image.ts. */
  name: string | null;
  /** `Content-Type` yang diklaim klien; hanya dipakai untuk pesan log, bukan validasi. */
  declaredType: string | null;
}

export async function readMultipartFile(
  request: Request,
  field: string,
  maxBytes: number,
): Promise<UploadedFile> {
  const declaredLength = Number(request.headers.get('content-length') ?? '0');

  // Batas badan request diberi kelonggaran di atas batas berkas: ada nama field, boundary,
  // dan header bagian di dalamnya. Tanpa kelonggaran ini, unggahan tepat di ambang batas
  // akan ditolak oleh pemeriksaan pertama.
  const maxBodyBytes = maxBytes + 64 * 1024;

  if (declaredLength > maxBodyBytes) {
    throw new AppError('PAYLOAD_TOO_LARGE', 413, 'Ukuran gambar melebihi batas yang diizinkan.', {
      max_bytes: maxBytes,
    });
  }

  const contentType = request.headers.get('content-type') ?? '';
  if (!contentType.toLowerCase().startsWith('multipart/form-data')) {
    throw validationError({
      [field]: ['Kirim gambar sebagai multipart/form-data.'],
    });
  }

  let form: FormData;

  try {
    form = await request.formData();
  } catch {
    throw validationError({ [field]: ['Body multipart tidak bisa dibaca.'] });
  }

  const value = form.get(field);

  if (!(value instanceof Blob)) {
    throw validationError({ [field]: ['Berkas gambar wajib disertakan.'] });
  }

  if (value.size === 0) {
    throw validationError({ [field]: ['Berkas gambar kosong.'] });
  }

  if (value.size > maxBytes) {
    throw new AppError('PAYLOAD_TOO_LARGE', 413, 'Ukuran gambar melebihi batas yang diizinkan.', {
      max_bytes: maxBytes,
    });
  }

  // `name` hanya ada di File (Blob biasa tidak punya), jadi dibaca dengan aman.
  const name = typeof (value as File).name === 'string' ? (value as File).name : null;

  return {
    bytes: new Uint8Array(await value.arrayBuffer()),
    name,
    declaredType: value.type || null,
  };
}
