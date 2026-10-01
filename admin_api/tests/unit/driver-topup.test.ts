import { createHash } from 'node:crypto';

import { describe, expect, it } from 'vitest';

import { parseWithSchema } from '@/lib/http/validate';
import {
  driverTopupAdminQuerySchema,
  driverTopupSchema,
  midtransNotificationSchema,
} from '@/schemas/driver-money';
import {
  buildGatewayStatus,
  extractGatewayMessages,
  isGatewayAuthRejection,
  midtransSignature,
  parseGrossAmount,
  paymentGatewayConfigured,
  planTopUpNotification,
  serverKeyDiagnostic,
  verifyMidtransSignature,
} from '@/server/payment-gateway.service';
import {
  DRIVER_TOPUP_MAX_AMOUNT,
  DRIVER_TOPUP_MIN_AMOUNT,
  isDriverTopupStatus,
} from '@/types/driver-money';

/**
 * Bagian paling mahal dari top up adalah bagian yang tidak terlihat: tanda tangan notifikasi
 * (penjaga satu-satunya antara "orang luar mengklaim sudah bayar" dan saldo bertambah) dan
 * pemetaan status gateway ke aksi kita. Keduanya diuji tanpa database dan tanpa jaringan,
 * karena keduanya memang fungsi murni.
 */
describe('tanda tangan notifikasi Midtrans', () => {
  const input = {
    orderId: '2f1c9a54-0000-4000-8000-000000000001',
    statusCode: '200',
    grossAmount: '50000.00',
  };
  const serverKey = 'SB-Mid-server-unitTestKey';

  it('dihitung dari SHA-512 gabungan order_id + status_code + gross_amount + server key', () => {
    // Urutan penggabungan inilah kontraknya: kalau berubah, setiap notifikasi asli akan
    // tertolak — dan itu lebih baik ketahuan di sini daripada di produksi.
    const expected = createHash('sha512')
      .update(`${input.orderId}${input.statusCode}${input.grossAmount}${serverKey}`)
      .digest('hex');

    expect(midtransSignature({ ...input, serverKey })).toBe(expected);
    expect(expected).toHaveLength(128);
  });

  it('menerima tanda tangan yang benar', () => {
    const signatureKey = midtransSignature({ ...input, serverKey });

    expect(verifyMidtransSignature({ ...input, signatureKey })).toBe(true);
  });

  it('menolak tanda tangan yang salah', () => {
    const signatureKey = midtransSignature({ ...input, serverKey });
    const tampered = `${signatureKey.slice(0, -1)}${signatureKey.endsWith('a') ? 'b' : 'a'}`;

    expect(verifyMidtransSignature({ ...input, signatureKey: tampered })).toBe(false);
  });

  it('menolak notifikasi yang nominalnya diubah', () => {
    const signatureKey = midtransSignature({ ...input, serverKey });

    // Skenario yang justru paling penting: penyerang memakai tanda tangan sah dari tagihan
    // kecil, lalu mengirim nominal besar.
    expect(
      verifyMidtransSignature({ ...input, grossAmount: '999999.00', signatureKey }),
    ).toBe(false);
  });

  it('menolak tanda tangan dengan panjang berbeda tanpa melempar', () => {
    expect(verifyMidtransSignature({ ...input, signatureKey: 'pendek' })).toBe(false);
  });
});

describe('pemetaan status gateway ke aksi', () => {
  it('settlement berarti uang sudah masuk', () => {
    expect(planTopUpNotification({ transactionStatus: 'settlement' })).toEqual({ kind: 'credit' });
  });

  it('capture baru jadi uang setelah fraud_status accept', () => {
    expect(
      planTopUpNotification({ transactionStatus: 'capture', fraudStatus: 'accept' }),
    ).toEqual({ kind: 'credit' });

    // `challenge` masih menunggu keputusan — bukan gagal, dan bukan lunas.
    expect(planTopUpNotification({ transactionStatus: 'capture', fraudStatus: 'challenge' })).toEqual(
      { kind: 'ignore', reason: 'capture_challenge' },
    );
  });

  it('pending bukan kegagalan: halaman pembayaran mungkin masih terbuka', () => {
    expect(planTopUpNotification({ transactionStatus: 'pending' })).toEqual({
      kind: 'ignore',
      reason: 'pending',
    });
  });

  it('expire menutup niatnya tanpa menyentuh saldo', () => {
    expect(planTopUpNotification({ transactionStatus: 'expire' })).toEqual({ kind: 'expire' });
  });

  it('deny/cancel/failure berarti gagal', () => {
    for (const status of ['deny', 'cancel', 'failure']) {
      expect(planTopUpNotification({ transactionStatus: status })).toEqual({
        kind: 'fail',
        reason: status,
      });
    }
  });

  it('refund tidak membalik saldo sendiri — butuh keputusan manual', () => {
    expect(planTopUpNotification({ transactionStatus: 'refund' })).toEqual({
      kind: 'ignore',
      reason: 'refund_manual_review',
    });
  });

  it('status yang belum dikenal tidak dianggap lunas', () => {
    expect(planTopUpNotification({ transactionStatus: 'entah' })).toEqual({
      kind: 'ignore',
      reason: 'unmapped_entah',
    });
  });
});

describe('nominal pada notifikasi', () => {
  it('dibaca dari string desimal yang dikirim gateway', () => {
    expect(parseGrossAmount('20000.00')).toBe(20_000);
    expect(parseGrossAmount('50000')).toBe(50_000);
  });

  it('dibulatkan, bukan dipotong', () => {
    expect(parseGrossAmount('20000.50')).toBe(20_001);
  });

  it('bukan angka berarti null, bukan nol', () => {
    // Nol berarti "tidak ada uang"; null berarti "tidak bisa dibaca" — keduanya tidak boleh
    // bertukar, karena salah satunya akan menyelesaikan notifikasi sebagai lunas.
    expect(parseGrossAmount('bukan angka')).toBeNull();
    expect(parseGrossAmount('')).toBeNull();
  });
});

describe('validasi permintaan top up', () => {
  it('menerima nominal di dalam batas', () => {
    expect(parseWithSchema(driverTopupSchema, { amount: 20_000 })).toEqual({ amount: 20_000 });
    expect(parseWithSchema(driverTopupSchema, { amount: DRIVER_TOPUP_MIN_AMOUNT })).toBeTruthy();
    expect(parseWithSchema(driverTopupSchema, { amount: DRIVER_TOPUP_MAX_AMOUNT })).toBeTruthy();
  });

  it('menolak nominal di luar batas (salah ketik satu nol)', () => {
    expect(() =>
      parseWithSchema(driverTopupSchema, { amount: DRIVER_TOPUP_MIN_AMOUNT - 1 }),
    ).toThrow();
    expect(() =>
      parseWithSchema(driverTopupSchema, { amount: DRIVER_TOPUP_MAX_AMOUNT + 1 }),
    ).toThrow();
  });

  it('menolak rupiah pecahan dan nominal berbentuk string', () => {
    expect(() => parseWithSchema(driverTopupSchema, { amount: 20_000.5 })).toThrow();
    expect(() => parseWithSchema(driverTopupSchema, { amount: '20000' })).toThrow();
  });
});

describe('validasi notifikasi pembayaran', () => {
  const valid = {
    order_id: '2f1c9a54-0000-4000-8000-000000000001',
    status_code: '200',
    gross_amount: '50000.00',
    signature_key: 'x'.repeat(128),
    transaction_status: 'settlement',
  };

  it('menerima bentuk yang dikirim gateway', () => {
    expect(parseWithSchema(midtransNotificationSchema, valid).gross_amount).toBe('50000.00');
  });

  it('gross_amount wajib string — nilainya ikut dihitung di tanda tangan', () => {
    expect(() =>
      parseWithSchema(midtransNotificationSchema, { ...valid, gross_amount: 50_000 }),
    ).toThrow();
  });

  it('menolak notifikasi tanpa tanda tangan', () => {
    expect(() =>
      parseWithSchema(midtransNotificationSchema, {
        order_id: valid.order_id,
        status_code: valid.status_code,
        gross_amount: valid.gross_amount,
        transaction_status: valid.transaction_status,
      }),
    ).toThrow();
  });
});

describe('status niat top up', () => {
  it('hanya mengenal empat status', () => {
    expect(isDriverTopupStatus('pending')).toBe(true);
    expect(isDriverTopupStatus('paid')).toBe(true);
    expect(isDriverTopupStatus('expired')).toBe(true);
    expect(isDriverTopupStatus('failed')).toBe(true);
    expect(isDriverTopupStatus('lunas')).toBe(false);
    expect(isDriverTopupStatus(null)).toBe(false);
  });
});

describe('konfigurasi gateway', () => {
  it('dianggap siap selama server key terisi (inilah yang menggerakkan tombol top up)', () => {
    expect(paymentGatewayConfigured()).toBe(true);
  });

  it('menunjuk kunci client sebagai penyebabnya', () => {
    // Client key tidak akan pernah diterima Snap; ini salah tempel yang paling mudah terjadi.
    expect(serverKeyDiagnostic('SB-Mid-client-abc', false)).toContain('CLIENT key');
    expect(serverKeyDiagnostic('Mid-client-abc', true)).toContain('CLIENT key');
  });

  it('menunjuk kunci yang tertukar antar-lingkungan', () => {
    expect(serverKeyDiagnostic('Mid-server-abc', false)).toContain('bukan kunci sandbox');
    expect(serverKeyDiagnostic('SB-Mid-server-abc', true)).toContain('kunci sandbox');
  });

  it('diam kalau kuncinya cocok dengan lingkungannya', () => {
    expect(serverKeyDiagnostic('SB-Mid-server-abc', false)).toBeNull();
    expect(serverKeyDiagnostic('Mid-server-abc', true)).toBeNull();
  });
});

describe('kegagalan dari gateway', () => {
  it('401/403 adalah kredensial ditolak, bukan kegagalan sesaat', () => {
    expect(isGatewayAuthRejection(401)).toBe(true);
    expect(isGatewayAuthRejection(403)).toBe(true);

    // Yang benar-benar layak dicoba ulang tidak boleh ikut ditandai sebagai penolakan.
    expect(isGatewayAuthRejection(500)).toBe(false);
    expect(isGatewayAuthRejection(400)).toBe(false);
  });

  it('membaca error_messages seperti yang dikirim Midtrans saat kunci ditolak', () => {
    expect(
      extractGatewayMessages({
        error_messages: [
          'Access denied due to unauthorized transaction, please check client or server key',
        ],
      }),
    ).toEqual([
      'Access denied due to unauthorized transaction, please check client or server key',
    ]);
  });

  it('jatuh ke status_message kalau error_messages tidak ada', () => {
    expect(extractGatewayMessages({ status_message: 'Bad request' })).toEqual(['Bad request']);
  });

  it('badan balasan yang aneh tidak menjatuhkan penanganan error', () => {
    // Kalau pembacaan ini melempar, kegagalan gateway berubah jadi 500 dan penyebab aslinya
    // hilang — persis yang membuat bug ini lama terlihat seperti "top up rusak".
    expect(extractGatewayMessages(null)).toEqual([]);
    expect(extractGatewayMessages('bukan json')).toEqual([]);
    expect(extractGatewayMessages({ error_messages: [1, 'satu pesan', null] })).toEqual([
      'satu pesan',
    ]);
  });
});

describe('status transaksi dari gateway', () => {
  const body = {
    order_id: '2f1c9a54-0000-4000-8000-000000000001',
    status_code: '200',
    gross_amount: '20000.00',
    signature_key: 'x'.repeat(128),
    transaction_status: 'settlement',
  };

  it('dipetakan ke bentuk notifikasi', () => {
    const status = buildGatewayStatus(body);

    expect(status).not.toBeNull();
    expect(status?.transactionStatus).toBe('settlement');
    expect(status?.orderId).toBe(body.order_id);
  });

  it('nominal dipertahankan sebagai string apa adanya', () => {
    // `"20000.00"` dan `"20000"` menghasilkan tanda tangan yang berbeda: menormalkannya di
    // sini akan membuat setiap pemeriksaan status ditolak sebagai tanda tangan palsu.
    expect(buildGatewayStatus(body)?.grossAmount).toBe('20000.00');
  });

  it('nominal berbentuk angka ditolak, bukan ditebak bentuknya', () => {
    expect(buildGatewayStatus({ ...body, gross_amount: 20_000 })).toBeNull();
  });

  it('satu field yang hilang membuat hasilnya null, bukan setengah terbaca', () => {
    // Balasan "transaction doesn't exist" tidak punya field yang bisa dipakai menyelesaikan
    // apa pun — dan justru itu yang paling penting untuk tidak dianggap lunas.
    expect(
      buildGatewayStatus({ status_code: '404', status_message: "Transaction doesn't exist." }),
    ).toBeNull();
    expect(buildGatewayStatus(null)).toBeNull();
    expect(buildGatewayStatus('bukan json')).toBeNull();
  });

  it('fraud_status ikut kalau ada', () => {
    const status = buildGatewayStatus({
      ...body,
      transaction_status: 'capture',
      fraud_status: 'accept',
    });

    expect(status?.fraudStatus).toBe('accept');
  });

  it('hasilnya lolos verifikasi tanda tangan yang sama dengan notifikasi', () => {
    // Inilah yang membuat "Sinkronkan" aman: jalur pemeriksaan status tidak melewati penjagaan
    // notifikasi, ia memakai penjagaan yang sama.
    const orderId = body.order_id;
    const statusCode = '200';
    const grossAmount = '20000.00';
    const signatureKey = midtransSignature({
      orderId,
      statusCode,
      grossAmount,
      serverKey: 'SB-Mid-server-unitTestKey',
    });

    const status = buildGatewayStatus({ ...body, signature_key: signatureKey });
    expect(status).not.toBeNull();
    if (!status) return;

    expect(
      verifyMidtransSignature({
        orderId: status.orderId,
        statusCode: status.statusCode,
        grossAmount: status.grossAmount,
        signatureKey: status.signatureKey,
      }),
    ).toBe(true);
  });
});

describe('filter daftar top up di dashboard', () => {
  it('menerima halaman tanpa filter', () => {
    expect(parseWithSchema(driverTopupAdminQuerySchema, {}).status).toBeUndefined();
  });

  it('menerima status dan driver', () => {
    const parsed = parseWithSchema(driverTopupAdminQuerySchema, {
      status: 'pending',
      driver_id: '10750101-12e7-4301-ad04-d1b245490eef',
    });

    expect(parsed.status).toBe('pending');
    expect(parsed.driver_id).toBe('10750101-12e7-4301-ad04-d1b245490eef');
  });

  it('menolak status yang tidak dikenal dan driver id yang bukan uuid', () => {
    expect(() => parseWithSchema(driverTopupAdminQuerySchema, { status: 'lunas' })).toThrow();
    expect(() => parseWithSchema(driverTopupAdminQuerySchema, { driver_id: 'drv_1' })).toThrow();
  });
});
