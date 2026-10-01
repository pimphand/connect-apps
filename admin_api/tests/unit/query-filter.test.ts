import { describe, expect, it } from 'vitest';

import { auditLogQuerySchema } from '@/schemas/admin';
import { chatListQuerySchema } from '@/schemas/chat';
import { customerListQuerySchema } from '@/schemas/customers';
import {
  driverAvailableOrdersQuerySchema,
  driverListQuerySchema,
  driverOrderListQuerySchema,
} from '@/schemas/drivers';
import {
  cursorQuerySchema,
  orderListQuerySchema,
  orderRouteQuerySchema,
  orderTrackQuerySchema,
} from '@/schemas/orders';
import { paymentListQuerySchema } from '@/schemas/payments';
import { availableVouchersQuerySchema, voucherListQuerySchema } from '@/schemas/vouchers';

/**
 * **Semua** schema yang di-parse dari query string. Tambahkan di sini setiap kali
 * ada endpoint daftar/filter baru supaya jaring pengaman di bawah ikut menjaganya.
 */
const QUERY_SCHEMAS: [string, { safeParse: (input: unknown) => { success: boolean } }][] = [
  ['cursor', cursorQuerySchema],
  ['order', orderListQuerySchema],
  ['rute order', orderRouteQuerySchema],
  ['tracking order', orderTrackQuerySchema],
  ['pesan chat', chatListQuerySchema],
  ['voucher tersedia', availableVouchersQuerySchema],
  ['voucher (dashboard)', voucherListQuerySchema],
  ['penumpang', customerListQuerySchema],
  ['driver', driverListQuerySchema],
  ['order driver', driverOrderListQuerySchema],
  ['order masuk driver', driverAvailableOrdersQuerySchema],
  ['pembayaran', paymentListQuerySchema],
  ['audit log', auditLogQuerySchema],
];

describe('filter daftar dari query string', () => {
  /**
   * Regresi: form filter dashboard mengirim semua field, termasuk yang kosong
   * (`?status=searching_driver&service=&payment_method=&from=&to=`). Sebelumnya
   * zod menolak string kosong sehingga halaman membalas "Filter yang dikirim
   * tidak valid" setiap kali filter diterapkan dengan sebagian field kosong.
   */
  it('menerima field kosong sebagai "tidak memfilter" pada query dashboard', () => {
    const parsed = orderListQuerySchema.safeParse({
      status: 'searching_driver',
      service: '',
      payment_method: '',
      from: '',
      to: '',
    });

    expect(parsed.success).toBe(true);
    expect(parsed.success && parsed.data).toEqual({
      status: 'searching_driver',
      service: undefined,
      payment_method: undefined,
      from: undefined,
      to: undefined,
    });
  });

  it('menganggap spasi saja sebagai kosong', () => {
    const parsed = orderListQuerySchema.safeParse({ status: '   ', cursor: '  ' });

    expect(parsed.success && parsed.data.status).toBeUndefined();
    expect(parsed.success && parsed.data.cursor).toBeUndefined();
  });

  it.each([
    ['order', orderListQuerySchema, { status: '', service: '', payment_method: '', from: '', to: '', cursor: '', limit: '' }],
    ['voucher', voucherListQuerySchema, { active: '', search: '', cursor: '', limit: '' }],
    ['customer', customerListQuerySchema, { status: '', search: '', cursor: '', limit: '' }],
    ['driver', driverListQuerySchema, { status: '', online: '', search: '', cursor: '', limit: '' }],
    ['order driver', driverOrderListQuerySchema, { status: '', cursor: '', limit: '' }],
    ['pembayaran', paymentListQuerySchema, { status: '', method: '', cursor: '', limit: '' }],
    ['audit log', auditLogQuerySchema, { action: '', entity_type: '', cursor: '', limit: '' }],
    ['voucher tersedia', availableVouchersQuerySchema, { fare: '' }],
    ['pesan chat', chatListQuerySchema, { cursor: '', limit: '', after: '' }],
  ])('daftar %s lolos walau semua filter dikirim kosong', (_label, schema, query) => {
    const parsed = schema.safeParse(query);

    expect(parsed.success).toBe(true);
    for (const value of Object.values(parsed.success ? parsed.data : {})) {
      expect(value).toBeUndefined();
    }
  });

  /**
   * Regresi: layar Promo memanggil `/vouchers/available` **tanpa** `fare` karena
   * pengguna belum memilih rute (`query: {'fare': ?fare}` menghilangkan key-nya).
   * Schema yang mewajibkan `fare` membuat seluruh halaman Promo balas
   * "Data yang dikirim tidak lengkap atau tidak valid."
   */
  it('voucher tersedia boleh ditanya tanpa tarif', () => {
    const tanpaTarif = availableVouchersQuerySchema.safeParse({});
    expect(tanpaTarif.success).toBe(true);
    expect(tanpaTarif.success && tanpaTarif.data.fare).toBeUndefined();

    const denganTarif = availableVouchersQuerySchema.safeParse({ fare: '25000' });
    expect(denganTarif.success && denganTarif.data.fare).toBe(25_000);

    // Tarif yang benar-benar salah tetap ditolak.
    expect(availableVouchersQuerySchema.safeParse({ fare: 'gratis' }).success).toBe(false);
    expect(availableVouchersQuerySchema.safeParse({ fare: '-1' }).success).toBe(false);
  });

  /**
   * Jaring pengaman lintas endpoint.
   *
   * Dua bug nyata terjadi karena schema query menuntut parameter yang oleh klien
   * dianggap opsional: menu Promo selalu `400` (`fare` wajib) dan filter dashboard
   * gagal saat sebagian filter kosong. Aturan yang berlaku sekarang: **tidak ada**
   * schema query yang boleh menolak query kosong — parameter yang tidak dikirim harus
   * punya default atau berarti "tanpa filter".
   */
  it.each(QUERY_SCHEMAS)('schema %s menerima query kosong', (_label, schema) => {
    expect(schema.safeParse({}).success).toBe(true);
  });

  it('nilai kosong pada parameter bernilai default kembali ke default, bukan 0', () => {
    // `z.coerce.number()` mengubah `''` menjadi `0`; tanpa normalisasi ini
    // `?radius_meters=` ditolak `400` dan `?lat=&lng=` dibaca sebagai posisi 0,0.
    const kosong = driverAvailableOrdersQuerySchema.parse({
      lat: '',
      lng: '',
      radius_meters: '',
      limit: '',
    });

    expect(kosong.lat).toBeUndefined();
    expect(kosong.lng).toBeUndefined();
    // Radius kosong = ikut pengaturan dashboard, jadi tetap `undefined` (bukan nilai bawaan).
    expect(kosong.radius_meters).toBeUndefined();
    expect(kosong.limit).toBe(20);

    const terisi = driverAvailableOrdersQuerySchema.parse({
      lat: '-7.79',
      lng: '110.36',
      radius_meters: '3000',
      limit: '10',
    });

    expect(terisi).toEqual({ lat: -7.79, lng: 110.36, radius_meters: 3_000, limit: 10 });
  });

  it('parameter rute yang dikirim kosong diperlakukan sebagai tidak dikirim', () => {
    const rute = orderRouteQuerySchema.parse({ leg: '', include_route: '' });

    // Tanpa `leg`, leg ditentukan dari status order di handler.
    expect(rute.leg).toBeUndefined();
    // `include_route` tetap `true` (bawaan) — bukan `undefined` yang membuat
    // handler mengirim geometri secara tidak sengaja maupun menolak permintaan.
    expect(rute.include_route).toBe(true);

    expect(orderRouteQuerySchema.parse({ leg: 'trip', include_route: 'false' })).toEqual({
      leg: 'trip',
      include_route: false,
    });
    expect(orderTrackQuerySchema.parse({}).include_route).toBe(true);
    expect(orderTrackQuerySchema.parse({ include_route: '' }).include_route).toBe(true);
  });

  it('tetap memvalidasi nilai yang diisi', () => {
    expect(orderListQuerySchema.safeParse({ status: 'tidak-ada' }).success).toBe(false);
    expect(orderListQuerySchema.safeParse({ limit: '0' }).success).toBe(false);
    expect(voucherListQuerySchema.safeParse({ search: 'a' }).success).toBe(false);

    const parsed = orderListQuerySchema.safeParse({
      status: 'trip_started',
      service: 'ojek',
      payment_method: 'cash',
      limit: '25',
    });

    expect(parsed.success && parsed.data).toEqual({
      status: 'trip_started',
      service: 'ojek',
      payment_method: 'cash',
      limit: 25,
    });
  });

  it('menerjemahkan filter boolean hanya saat nilainya dikirim', () => {
    expect(driverListQuerySchema.safeParse({ online: '' }).success && driverListQuerySchema.parse({ online: '' }).online).toBeUndefined();
    expect(driverListQuerySchema.parse({ online: 'true' }).online).toBe(true);
    expect(driverListQuerySchema.parse({ online: 'false' }).online).toBe(false);
    expect(voucherListQuerySchema.parse({ active: 'true' }).active).toBe(true);
  });
});
