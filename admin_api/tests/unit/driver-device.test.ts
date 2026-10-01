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
  listDriverDeviceTokens,
  registerDriverDevice,
  removeDriverDevice,
} from '@/server/device.service';

describe('registerDriverDevice', () => {
  beforeEach(() => resetFakeDb());

  it('menyimpan token sebagai upsert pada token (satu perangkat satu driver)', async () => {
    enqueueDbResults(undefined);

    await registerDriverDevice({ driverId: 'drv_1', token: 'tok_1', platform: 'android' });

    const [query] = fakeDbQueries();
    expect(query?.op).toBe('insert');
  });
});

describe('removeDriverDevice', () => {
  beforeEach(() => resetFakeDb());

  it('menghapus berdasarkan driver + token sekaligus', async () => {
    enqueueDbResults(undefined);

    await removeDriverDevice({ driverId: 'drv_1', token: 'tok_1' });

    const [query] = fakeDbQueries();
    expect(query?.op).toBe('delete');
  });
});

describe('listDriverDeviceTokens', () => {
  beforeEach(() => resetFakeDb());

  it('tidak menyentuh basis data bila tidak ada driver', async () => {
    expect(await listDriverDeviceTokens([])).toEqual([]);
    expect(fakeDbQueries()).toHaveLength(0);
  });

  it('memetakan baris perangkat ke bentuk yang dipakai pengiriman', async () => {
    enqueueDbResults([
      { driverId: 'drv_1', token: 'tok_1', platform: 'android' },
      { driverId: 'drv_2', token: 'tok_2', platform: 'ios' },
    ]);

    const rows = await listDriverDeviceTokens(['drv_1', 'drv_2']);

    expect(fakeDbQueries()[0]?.op).toBe('select');
    expect(rows).toEqual([
      { driverId: 'drv_1', token: 'tok_1', platform: 'android' },
      { driverId: 'drv_2', token: 'tok_2', platform: 'ios' },
    ]);
  });
});
