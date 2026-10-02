import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

import { enqueueDbResults, fakeDbQueries, resetFakeDb } from './support/fake-db';

import {
  listCustomerDeviceTokens,
  registerCustomerDevice,
  removeCustomerDevice,
} from '@/server/device.service';

describe('registerCustomerDevice', () => {
  beforeEach(() => resetFakeDb());

  it('menyimpan token sebagai upsert pada token (satu perangkat satu penumpang)', async () => {
    enqueueDbResults(undefined);

    await registerCustomerDevice({ userId: 'usr_1', token: 'tok_1', platform: 'android' });

    const [query] = fakeDbQueries();
    expect(query?.op).toBe('insert');
  });
});

describe('removeCustomerDevice', () => {
  beforeEach(() => resetFakeDb());

  it('menghapus berdasarkan penumpang + token sekaligus', async () => {
    enqueueDbResults(undefined);

    await removeCustomerDevice({ userId: 'usr_1', token: 'tok_1' });

    const [query] = fakeDbQueries();
    expect(query?.op).toBe('delete');
  });
});

describe('listCustomerDeviceTokens', () => {
  beforeEach(() => resetFakeDb());

  it('tidak menyentuh basis data bila tidak ada penumpang', async () => {
    expect(await listCustomerDeviceTokens([])).toEqual([]);
    expect(fakeDbQueries()).toHaveLength(0);
  });

  it('memetakan baris perangkat ke bentuk yang dipakai pengiriman', async () => {
    enqueueDbResults([
      { userId: 'usr_1', token: 'tok_1', platform: 'android' },
      { userId: 'usr_2', token: 'tok_2', platform: 'ios' },
    ]);

    const rows = await listCustomerDeviceTokens(['usr_1', 'usr_2']);

    expect(fakeDbQueries()[0]?.op).toBe('select');
    expect(rows).toEqual([
      { userId: 'usr_1', token: 'tok_1', platform: 'android' },
      { userId: 'usr_2', token: 'tok_2', platform: 'ios' },
    ]);
  });
});
