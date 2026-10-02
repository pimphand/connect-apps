import { createHash } from 'node:crypto';

import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

const envMock = vi.hoisted(() => ({
  MIDTRANS_SERVER_KEY: 'SB-Mid-server-uji',
  MIDTRANS_IS_PRODUCTION: 'false',
}));
vi.mock('@/env', () => ({ env: envMock }));

import { isAppError } from '@/lib/http/errors';

import { enqueueDbResults, fakeDbQueries, resetFakeDb } from './support/fake-db';

import {
  countPendingCustomerTopUps,
  createCustomerTopUp,
  getActiveCustomerTopUp,
  getCustomerWallet,
  listCustomerTopUpIntents,
  listCustomerTopUps,
  settleCustomerTopUpFromNotification,
  syncCustomerTopUp,
} from '@/server/customer-topup.service';
import { listWalletLedger } from '@/server/payment.service';

const INTENT_ID = '11111111-1111-4111-8111-111111111111';
const USER_ID = '22222222-2222-4222-8222-222222222222';
const WALLET_ID = '33333333-3333-4333-8333-333333333333';
const AMOUNT = 50_000;

function intentRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: INTENT_ID,
    userId: USER_ID,
    amount: AMOUNT,
    status: 'pending',
    provider: 'midtrans',
    providerRef: 'ref-1',
    paymentUrl: 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc',
    expiresAt: new Date(Date.now() + 3_600_000),
    paidAt: null,
    createdAt: new Date('2026-10-02T00:00:00.000Z'),
    updatedAt: new Date('2026-10-02T00:00:00.000Z'),
    ...overrides,
  };
}

function walletRow(balance: number): Record<string, unknown> {
  return { id: WALLET_ID, userId: USER_ID, balance };
}

/** Tanda tangan yang sah menurut kunci di atas — dibentuk dari rumus Midtrans yang sama. */
function signatureFor(input: { statusCode: string; grossAmount: string }): string {
  return createHash('sha512')
    .update(`${INTENT_ID}${input.statusCode}${input.grossAmount}${envMock.MIDTRANS_SERVER_KEY}`)
    .digest('hex');
}

function notification(overrides: Partial<Parameters<typeof settleCustomerTopUpFromNotification>[0]> = {}) {
  const statusCode = '200';
  const grossAmount = `${AMOUNT}.00`;

  return {
    orderId: INTENT_ID,
    statusCode,
    grossAmount,
    signatureKey: signatureFor({ statusCode, grossAmount }),
    transactionStatus: 'settlement',
    ...overrides,
  };
}

/**
 * Isi saldo penumpang bertumpu pada satu klaim: `pending` → `paid`. Kalau klaim itu tidak
 * benar-benar menggerakkan uang, notifikasi sungguhan akan lolos tanpa menambah saldo; kalau
 * klaimnya bocor, dua notifikasi untuk niat yang sama bisa menambah saldo dua kali. Keduanya
 * diperiksa di sini, bukan hanya bentuk balasannya.
 */
describe('settleCustomerTopUpFromNotification', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('menambah saldo dompet penumpang saat pembayaran settlement', async () => {
    // Urutan query: baca niat → klaim pending→paid → baca dompet (ensureWallet) →
    // update saldo → sisip ledger → baca ulang saldo.
    enqueueDbResults(
      [intentRow()],
      [{ id: INTENT_ID }],
      [walletRow(0)],
      [{ balance: AMOUNT }],
      undefined,
      [walletRow(AMOUNT)],
    );

    const result = await settleCustomerTopUpFromNotification(notification());

    expect(result).toMatchObject({ outcome: 'credited', balance: AMOUNT });

    // Bukti intinya: saldo diperbarui dan mutasinya tercatat.
    expect(fakeDbQueries().some((query) => query.op === 'update')).toBe(true);
    expect(fakeDbQueries().some((query) => query.op === 'insert')).toBe(true);
  });

  it('tidak menyentuh saldo saat gateway masih bilang pending', async () => {
    enqueueDbResults([intentRow()]);

    const result = await settleCustomerTopUpFromNotification(
      notification({ transactionStatus: 'pending' }),
    );

    expect(result).toMatchObject({ outcome: 'ignored', reason: 'pending' });
    expect(fakeDbQueries().filter((query) => query.op === 'update')).toHaveLength(0);
  });

  it('tidak menambah saldo dua kali saat niat sudah diklaim', async () => {
    // Klaim mengembalikan array kosong: barisnya sudah bukan `pending` lagi.
    enqueueDbResults([intentRow({ status: 'paid' })], []);

    const result = await settleCustomerTopUpFromNotification(notification());

    expect(result).toEqual({ outcome: 'already_settled' });
    expect(fakeDbQueries().some((query) => query.op === 'insert')).toBe(false);
  });

  it('menolak nominal yang tidak sama dengan yang ditagih', async () => {
    enqueueDbResults([intentRow({ amount: 10_000 })]);

    const error = await settleCustomerTopUpFromNotification(notification()).catch(
      (thrown: unknown) => thrown,
    );

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('TOPUP_AMOUNT_MISMATCH');
  });

  it('menolak tanda tangan yang tidak sah sebelum menyentuh basis data', async () => {
    const error = await settleCustomerTopUpFromNotification(
      notification({ signatureKey: 'tanda-tangan-palsu' }),
    ).catch((thrown: unknown) => thrown);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('INVALID_SIGNATURE');
    expect(fakeDbQueries()).toHaveLength(0);
  });
});

/**
 * Sisi staf: daftar dan sinkronisasi yang dipakai tab penumpang di `/dashboard/topups`.
 * Yang penting di sini bukan bentuk barisnya, melainkan bahwa identitas penumpangnya ikut
 * dan bahwa sinkronisasi menolak niat yang sudah final — supaya staf tidak mengira bisa
 * menggerakkan uang yang sudah selesai.
 */
describe('daftar & sinkronisasi top up penumpang untuk staf', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('menggabungkan niat dengan identitas dan saldo penumpang', async () => {
    enqueueDbResults([
      {
        intent: intentRow(),
        customerName: 'Ayu Lestari',
        customerPhone: '081234567801',
        customerBalance: 75000,
      },
    ]);

    const page = await listCustomerTopUpIntents({});

    expect(page.items).toHaveLength(1);
    expect(page.items[0]).toMatchObject({
      id: INTENT_ID,
      user_id: USER_ID,
      customer_name: 'Ayu Lestari',
      customer_phone: '081234567801',
      customer_balance: 75000,
      amount: AMOUNT,
    });
    expect(page.hasMore).toBe(false);
  });

  it('penumpang tanpa baris dompet tampil dengan saldo nol, bukan galat', async () => {
    enqueueDbResults([
      {
        intent: intentRow(),
        customerName: 'Ayu Lestari',
        customerPhone: '081234567801',
        customerBalance: null,
      },
    ]);

    const page = await listCustomerTopUpIntents({});

    expect(page.items[0]?.customer_balance).toBe(0);
  });

  it('menghitung antrean penumpang yang menunggu pembayaran', async () => {
    enqueueDbResults([{ total: 3 }]);

    expect(await countPendingCustomerTopUps()).toBe(3);
  });

  it('menolak sinkronisasi niat yang sudah final', async () => {
    enqueueDbResults([intentRow({ status: 'paid' })]);

    const error = await syncCustomerTopUp({ id: INTENT_ID }).catch((thrown: unknown) => thrown);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('TOPUP_NOT_PENDING');
  });

  it('riwayat isi saldo memetakan niat milik penumpang ke DTO aplikasi', async () => {
    enqueueDbResults([intentRow()]);

    const page = await listCustomerTopUps({ userId: USER_ID });

    expect(page.items[0]).toMatchObject({
      id: INTENT_ID,
      amount: AMOUNT,
      status: 'pending',
      payment_url: 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc',
    });
    expect(page.hasMore).toBe(false);
  });

  it('mutasi saldo memetakan ledger dompet ke DTO dengan alasan dan saldo setelahnya', async () => {
    enqueueDbResults(
      [walletRow(90000)],
      [
        {
          id: '44444444-4444-4444-8444-444444444444',
          walletId: WALLET_ID,
          delta: 50000,
          reason: 'topup',
          refOrderId: null,
          balanceAfter: 90000,
          createdAt: new Date('2026-10-02T00:00:00.000Z'),
        },
      ],
    );

    const page = await listWalletLedger({ userId: USER_ID });

    // `balance_after` dan `reason` ikut: angka di layar tidak pernah dihitung ulang di klien.
    expect(page.items[0]).toMatchObject({
      delta: 50000,
      reason: 'topup',
      balance_after: 90000,
      ref_order_id: null,
    });
    expect(page.hasMore).toBe(false);
  });

  it('dompet penumpang membawa aturan top up dari server', async () => {
    // Baca saldo, lalu aturan `available` dari konfigurasi gateway (env uji mengisinya).
    enqueueDbResults([walletRow(90000)]);

    const wallet = await getCustomerWallet(USER_ID);

    expect(wallet.balance).toBe(90000);
    expect(wallet.topup.available).toBe(true);
    expect(wallet.topup.min_amount).toBe(10_000);
    expect(wallet.topup.max_amount).toBe(1_000_000);
  });
});

/**
 * Satu tagihan berjalan per penumpang.
 *
 * Dua hal yang diperiksa: tagihan kedua memang ditolak (bukan sekadar disembunyikan di layar,
 * karena aplikasi yang lebih lama pun harus ikut terlindungi), dan niat yang sudah ada bisa
 * dibaca ulang supaya layar yang baru dibuka menampilkan tagihan itu alih-alih formulir nominal.
 */
describe('satu tagihan isi saldo berjalan per penumpang', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('menolak tagihan baru selama masih ada yang menunggu', async () => {
    // Hanya satu query yang terjadi: pencarian niat yang menunggu. Nominalnya lolos aturan,
    // jadi yang menghentikan pembuatan adalah antrean yang belum selesai.
    enqueueDbResults([intentRow()]);

    const error = await createCustomerTopUp({ userId: USER_ID, amount: AMOUNT }).catch(
      (thrown: unknown) => thrown,
    );

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('TOPUP_ALREADY_PENDING');
    // Niat yang sudah ada ikut dibawa, supaya aplikasi bisa langsung menampilkannya.
    expect(error.details?.intent).toMatchObject({
      id: INTENT_ID,
      amount: AMOUNT,
      status: 'pending',
    });
    // Tidak ada baris baru: penolakannya terjadi sebelum tagihan dibuat.
    expect(fakeDbQueries().some((query) => query.op === 'insert')).toBe(false);
  });

  it('mengembalikan niat yang menunggu untuk layar yang baru dibuka', async () => {
    enqueueDbResults([intentRow()]);

    const active = await getActiveCustomerTopUp(USER_ID);

    expect(active).toMatchObject({ id: INTENT_ID, status: 'pending' });
  });

  it('tidak ada yang menunggu berarti formulir nominal boleh tampil', async () => {
    enqueueDbResults([]);

    expect(await getActiveCustomerTopUp(USER_ID)).toBeNull();
  });

  it('niat yang sudah lewat masa berlakunya tidak lagi dianggap menunggu', async () => {
    // Barisnya masih `pending` di database, tetapi jamnya sudah lewat — DTO-nya yang menandai
    // kedaluwarsa, jadi layar memakai definisi yang sama dengan server.
    enqueueDbResults([intentRow({ expiresAt: new Date(Date.now() - 60_000) })]);

    const active = await getActiveCustomerTopUp(USER_ID);

    expect(active?.status).toBe('expired');
    expect(active?.payment_url).toBeNull();
  });
});
