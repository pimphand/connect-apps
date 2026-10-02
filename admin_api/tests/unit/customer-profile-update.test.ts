import { beforeEach, describe, expect, it, vi } from 'vitest';

import { isAppError } from '@/lib/http/errors';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

import { enqueueDbResults, resetFakeDb } from './support/fake-db';

import { updateCustomerProfile } from '@/server/auth.service';

function userRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'usr_1',
    name: 'Ayu Lestari',
    email: 'ayu@example.com',
    phone: '081234567801',
    status: 'active',
    createdAt: new Date('2026-09-01T00:00:00.000Z'),
    ...overrides,
  };
}

/**
 * Perubahan profil penumpang dari layar Profil.
 *
 * Yang penting bukan SQL-nya, melainkan dua keputusan: nomor yang **tidak berubah** tidak boleh
 * ditolak sebagai "sudah dipakai", dan nomor yang benar-benar dipakai akun lain harus ditolak
 * sebelum apa pun tersimpan.
 */
describe('updateCustomerProfile', () => {
  beforeEach(() => resetFakeDb());

  it('menyimpan nama & telepon baru lalu mengembalikan profil terbaru', async () => {
    // Urutan query: cek telepon (kosong) -> update returning -> baca saldo dompet.
    enqueueDbResults(
      [],
      [userRow({ name: 'Ayu Pertiwi', phone: '081234567899' })],
      [{ balance: 90_000 }],
    );

    const result = await updateCustomerProfile({
      userId: 'usr_1',
      name: 'Ayu Pertiwi',
      phone: '081234567899',
    });

    expect(result).toMatchObject({
      name: 'Ayu Pertiwi',
      phone: '081234567899',
      balance: 90_000,
    });
  });

  it('menolak nomor telepon yang sudah dipakai akun lain', async () => {
    // Hanya satu query yang berjalan sebelum penolakan: baris akun lain.
    enqueueDbResults([{ id: 'usr_2' }]);

    const error = await updateCustomerProfile({
      userId: 'usr_1',
      name: 'Ayu',
      phone: '081200000000',
    }).catch((thrown: unknown) => thrown);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('PHONE_TAKEN');
    expect(error.status).toBe(409);
  });
});
