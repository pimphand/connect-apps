import { describe, expect, it } from 'vitest';

import { registerDriverSchema } from '@/schemas/auth';
import {
  driverDocumentFileUrl,
  driverPhotoUrl,
  imageMimeForKey,
  isStoredObjectKey,
  staffDriverDocumentFileUrl,
} from '@/server/driver-asset.service';
import { toDriverDocumentDTO, type DriverDocumentRow } from '@/server/dto';

/**
 * Pendaftaran driver dari aplikasi dan penyajian asetnya.
 *
 * Yang diuji adalah keputusan yang tidak terlihat dari UI: normalisasi plat, penolakan
 * kendaraan yang tidak dilayani, dan — yang paling penting — **siapa** yang menerima alamat
 * berkas dokumen. Dokumen KTP/SIM/STNK tidak boleh diarahkan ke jalur pemilik saat yang
 * membacanya staf, karena jalur itu selalu diartikan "dokumen saya".
 */

function documentRow(overrides: Partial<DriverDocumentRow> = {}): DriverDocumentRow {
  return {
    id: 'doc_1',
    driverId: 'drv_1',
    kind: 'ktp',
    fileUrl: 'driver/drv_1/documents/ktp/abc.jpg',
    verifiedAt: null,
    verifiedBy: null,
    rejectionReason: null,
    createdAt: new Date('2026-09-30T06:00:00.000Z'),
    updatedAt: new Date('2026-09-30T06:00:00.000Z'),
    ...overrides,
  } as DriverDocumentRow;
}

describe('registerDriverSchema', () => {
  const base = {
    name: 'Budi Santoso',
    phone: '081298765401',
    password: 'rahasia123',
    vehicle_type: 'motor',
    plate_number: 'D 1234 ABC',
  };

  it('menerima data yang lengkap', () => {
    const parsed = registerDriverSchema.parse(base);
    expect(parsed.plate_number).toBe('D1234ABC');
  });

  it('menormalkan plat: huruf besar tanpa spasi', () => {
    expect(registerDriverSchema.parse({ ...base, plate_number: '  d 1234 abc ' }).plate_number).toBe(
      'D1234ABC',
    );
    expect(registerDriverSchema.parse({ ...base, plate_number: 'b1234xyz' }).plate_number).toBe(
      'B1234XYZ',
    );
  });

  it('menolak plat yang bentuknya tidak masuk akal', () => {
    expect(registerDriverSchema.safeParse({ ...base, plate_number: '12345' }).success).toBe(false);
    expect(registerDriverSchema.safeParse({ ...base, plate_number: 'ABCDEF' }).success).toBe(false);
    expect(registerDriverSchema.safeParse({ ...base, plate_number: '' }).success).toBe(false);
  });

  it('menerima kendaraan yang dilayani aplikasi dan menolak yang lain', () => {
    expect(registerDriverSchema.safeParse({ ...base, vehicle_type: 'motor' }).success).toBe(true);
    expect(registerDriverSchema.safeParse({ ...base, vehicle_type: 'car' }).success).toBe(true);
    expect(registerDriverSchema.safeParse({ ...base, vehicle_type: 'sepeda' }).success).toBe(false);
  });

  it('menolak nomor telepon non-Indonesia dan kata sandi pendek', () => {
    expect(registerDriverSchema.safeParse({ ...base, phone: '12345' }).success).toBe(false);
    expect(registerDriverSchema.safeParse({ ...base, password: 'pendek' }).success).toBe(false);
    expect(registerDriverSchema.safeParse({ ...base, name: 'Ab' }).success).toBe(false);
  });
});

describe('alamat aset driver', () => {
  it('driverPhotoUrl null untuk foto yang belum ada', () => {
    expect(driverPhotoUrl(null)).toBeNull();
  });

  it('driverPhotoUrl menunjuk objek yang benar, apa pun mode penyajiannya', () => {
    const url = driverPhotoUrl('driver/drv_1/photo/abc.webp');
    expect(url).not.toBeNull();
    // Mode publik: URL memuat seluruh kunci. Mode Worker: kunci versinya ada di query.
    expect(url).toContain('abc.webp');
  });

  it('dokumen punya jalur terpisah untuk pemilik dan staf', () => {
    expect(driverDocumentFileUrl('ktp')).toBe('/api/v1/driver/me/documents/ktp/file');
    expect(staffDriverDocumentFileUrl('drv_1', 'sim')).toBe(
      '/api/v1/admin/drivers/drv_1/documents/sim/file',
    );
  });

  it('isStoredObjectKey hanya mengenali kunci milik bucket', () => {
    expect(isStoredObjectKey('driver/drv_1/photo/x.webp')).toBe(true);
    expect(isStoredObjectKey('https://storage.example.com/drivers/drv_1/ktp.jpg')).toBe(false);
  });

  it('imageMimeForKey membaca tipe dari ekstensi kunci', () => {
    expect(imageMimeForKey('driver/x/photo/a.png')).toBe('image/png');
    expect(imageMimeForKey('driver/x/photo/a.webp')).toBe('image/webp');
    expect(imageMimeForKey('driver/x/photo/a.jpg')).toBe('image/jpeg');
    expect(imageMimeForKey('driver/x/photo/a')).toBe('image/jpeg');
  });
});

describe('toDriverDocumentDTO', () => {
  it('kunci objek jadi jalur pemilik untuk driver', () => {
    const dto = toDriverDocumentDTO(documentRow());
    expect(dto.file_url).toBe('/api/v1/driver/me/documents/ktp/file');
  });

  it('kunci objek jadi jalur staf kalau yang membaca staf', () => {
    const dto = toDriverDocumentDTO(documentRow(), { asStaff: true });
    expect(dto.file_url).toBe('/api/v1/admin/drivers/drv_1/documents/ktp/file');
  });

  it('baris lama berisi URL penuh diteruskan apa adanya', () => {
    const legacy = documentRow({ fileUrl: 'https://storage.example.com/drivers/drv_1/ktp.jpg' });
    expect(toDriverDocumentDTO(legacy).file_url).toBe(legacy.fileUrl);
    expect(toDriverDocumentDTO(legacy, { asStaff: true }).file_url).toBe(legacy.fileUrl);
  });
});
