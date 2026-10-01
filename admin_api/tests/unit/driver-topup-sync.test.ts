import { createHash } from 'node:crypto';

import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

const envMock = vi.hoisted(() => ({ MIDTRANS_SERVER_KEY: 'SB-Mid-server-uji', MIDTRANS_IS_PRODUCTION: 'false' }));
vi.mock('@/env', () => ({ env: envMock }));

// Hanya panggilan ke gateway yang dipalsukan; verifikasi tanda tangan, pemetaan status, dan
// penyelesaiannya tetap kode asli — justru itu yang ingin diuji.
const fetchTransactionStatus = vi.hoisted(() => vi.fn());

vi.mock('@/server/payment-gateway.service', async (importOriginal) => {
  const actual = await importOriginal<typeof import('@/server/payment-gateway.service')>();
  return { ...actual, fetchTransactionStatus };
});

vi.mock('@/server/payment.service', () => ({
  createPaymentForOrder: vi.fn(),
  failOrderPayment: vi.fn(),
  settleOrderPayment: vi.fn(),
  assertSufficientBalance: vi.fn(),
}));

// Push dipalsukan: yang diuji di sini adalah **kapan** ia dipanggil, bukan pengirimannya
// (itu urusan `push.service.test.ts`).
const notifyDriverTopUpCredited = vi.hoisted(() => vi.fn(async () => undefined));
vi.mock('@/server/push.service', () => ({ notifyDriverTopUpCredited }));

import { enqueueDbResults, fakeDbQueries, resetFakeDb } from './support/fake-db';

import { syncDriverTopUp } from '@/server/driver-topup.service';

const INTENT_ID = '11111111-1111-4111-8111-111111111111';
const WALLET_ID = '22222222-2222-4222-8222-222222222222';
const DRIVER_ID = '33333333-3333-4333-8333-333333333333';
const AMOUNT = 20_000;

function intentRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: INTENT_ID,
    driverId: DRIVER_ID,
    amount: AMOUNT,
    status: 'pending',
    provider: 'midtrans',
    providerRef: 'ref-1',
    paymentUrl: 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc',
    expiresAt: new Date(Date.now() + 3_600_000),
    paidAt: null,
    createdAt: new Date('2026-10-01T00:00:00.000Z'),
    updatedAt: new Date('2026-10-01T00:00:00.000Z'),
    ...overrides,
  };
}

/** Tanda tangan yang sah menurut kunci di atas — dibentuk dari rumus Midtrans yang sama. */
function signatureFor(input: {
  statusCode: string;
  grossAmount: string;
  transactionStatus: string;
}): string {
  return createHash('sha512')
    .update(`${INTENT_ID}${input.statusCode}${input.grossAmount}${envMock.MIDTRANS_SERVER_KEY}`)
    .digest('hex');
}

/**
 * Tombol "Sinkronkan" di `/dashboard/topups` harus benar-benar menambah saldo.
 *
 * Yang dilaporkan dari lapangan: pesannya bilang pembayaran diterima, tetapi saldo dompet driver
 * tetap nol. Kalau itu benar, kesalahannya ada di jalur kredit — karena itu yang diperiksa di
 * sini bukan pesannya, melainkan **pernyataan update dompet** yang benar-benar dijalankan.
 *
 * Urutan query pada jalur sukses: baca niat (di `syncDriverTopUp`) → baca niat (di penyelesaian)
 * → klaim `pending → paid` → baca dompet → sisip ledger → update saldo → isi `balance_after` →
 * baca ulang niat untuk balasan.
 */
function enqueueSuccessfulSync(): void {
  const statusCode = '200';
  const grossAmount = `${AMOUNT}.00`;

  fetchTransactionStatus.mockResolvedValue({
    orderId: INTENT_ID,
    statusCode,
    grossAmount,
    signatureKey: signatureFor({ statusCode, grossAmount, transactionStatus: 'settlement' }),
    transactionStatus: 'settlement',
    fraudStatus: 'accept',
  });

  enqueueDbResults(
    [intentRow()], // baca niat
    [intentRow()], // baca niat lagi di penyelesaian
    [{ id: INTENT_ID }], // klaim pending → paid
    [{ id: WALLET_ID, driverId: DRIVER_ID, balance: 0 }], // dompet driver
    [{ id: 'ledger-1' }], // klaim baris ledger
    [{ balance: AMOUNT }], // update saldo
    undefined, // isi balance_after
    [{ intent: intentRow({ status: 'paid' }), driverName: 'Eko', driverPhone: '0812' }],
  );
}

describe('Sinkronkan top up driver', () => {
  beforeEach(() => {
    resetFakeDb();
    fetchTransactionStatus.mockReset();
    notifyDriverTopUpCredited.mockClear();
  });

  it('menambah saldo dompet dan melaporkan saldo barunya', async () => {
    enqueueSuccessfulSync();

    const result = await syncDriverTopUp({ id: INTENT_ID });

    expect(result.outcome).toBe('credited');
    expect(result.balance).toBe(AMOUNT);

    // Pembuktian intinya: ada pernyataan update ke tabel dompet. Pesan flash bisa saja berbunyi
    // "diterima" tanpa ini, dan itulah yang dilaporkan dari lapangan.
    const updates = fakeDbQueries().filter((query) => query.op === 'update');
    expect(updates.length).toBeGreaterThanOrEqual(2);

    // Baris ledger ikut tercatat supaya mutasinya bisa ditelusuri driver.
    expect(fakeDbQueries().some((query) => query.op === 'insert')).toBe(true);

    // Driver dikabari dengan saldo barunya, supaya dompet di aplikasinya ikut berubah tanpa
    // harus dibuka ulang.
    expect(notifyDriverTopUpCredited).toHaveBeenCalledWith({
      driverId: DRIVER_ID,
      amount: AMOUNT,
      balance: AMOUNT,
    });
  });

  it('tidak menyentuh saldo saat gateway masih bilang pending', async () => {
    const statusCode = '201';
    const grossAmount = `${AMOUNT}.00`;

    fetchTransactionStatus.mockResolvedValue({
      orderId: INTENT_ID,
      statusCode,
      grossAmount,
      signatureKey: signatureFor({ statusCode, grossAmount, transactionStatus: 'pending' }),
      transactionStatus: 'pending',
    });

    enqueueDbResults([intentRow()], [intentRow()], [
      { intent: intentRow(), driverName: 'Eko', driverPhone: '0812' },
    ]);

    const result = await syncDriverTopUp({ id: INTENT_ID });

    expect(result.outcome).toBe('ignored');
    expect(result.balance).toBeUndefined();
    // Satu-satunya update adalah klaim status → tidak ada perubahan saldo.
    expect(fakeDbQueries().filter((query) => query.op === 'update')).toHaveLength(0);
    expect(notifyDriverTopUpCredited).not.toHaveBeenCalled();
  });

  it('menolak niat yang bukan milik gateway (nominal berbeda)', async () => {
    const statusCode = '200';
    const grossAmount = '50000.00';

    fetchTransactionStatus.mockResolvedValue({
      orderId: INTENT_ID,
      statusCode,
      grossAmount,
      signatureKey: signatureFor({ statusCode, grossAmount, transactionStatus: 'settlement' }),
      transactionStatus: 'settlement',
    });

    enqueueDbResults([intentRow()], [intentRow()]);

    await expect(syncDriverTopUp({ id: INTENT_ID })).rejects.toMatchObject({
      code: 'TOPUP_AMOUNT_MISMATCH',
    });
  });
});
