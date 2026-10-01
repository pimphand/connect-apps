import { generateKeyPairSync } from 'node:crypto';

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const envMock = vi.hoisted(() => ({
  NODE_ENV: 'test' as const,
  FCM_SERVICE_ACCOUNT: undefined as string | undefined,
  FCM_PROJECT_ID: undefined as string | undefined,
}));

const { listDriverDeviceTokens, removeDriverDevice } = vi.hoisted(() => ({
  listDriverDeviceTokens: vi.fn(async () => [] as unknown[]),
  removeDriverDevice: vi.fn(async () => undefined),
}));

vi.mock('@/env', () => ({ env: envMock }));
vi.mock('@/server/device.service', () => ({ listDriverDeviceTokens, removeDriverDevice }));

import { getPushConfig, notifyDriversOfferAvailable } from '@/server/push.service';

const { privateKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  publicKeyEncoding: { type: 'spki', format: 'pem' },
});

function serviceAccountJson(): string {
  return JSON.stringify({
    client_email: 'push@connect.iam.gserviceaccount.com',
    private_key: privateKey,
    project_id: 'connect-test',
  });
}

const offerInput = {
  driverIds: ['drv_1'],
  orderId: 'ord_1',
  code: 'ORD-1',
  pickupAddress: 'Jl. Dago',
  total: 15_000,
};

/**
 * Balasan `fetch` per URL: token OAuth selalu sukses, balasan FCM mengikuti skenario uji.
 *
 * Access token di-cache di tingkat modul, jadi uji berikutnya bisa saja tidak memanggil
 * endpoint OAuth sama sekali — memetakan berdasarkan URL membuat urutan uji tidak lagi
 * menentukan hasil.
 */
function respondByUrl(fcm: { ok: boolean; status: number; text: string }) {
  return async (url: unknown) => {
    if (String(url).startsWith('https://oauth2.googleapis.com/')) {
      return {
        ok: true,
        status: 200,
        json: async () => ({ access_token: 'access-test', expires_in: 3_600 }),
        text: async () => '',
      };
    }

    return {
      ok: fcm.ok,
      status: fcm.status,
      json: async () => ({}),
      text: async () => fcm.text,
    };
  };
}

describe('getPushConfig', () => {
  beforeEach(() => {
    envMock.FCM_SERVICE_ACCOUNT = undefined;
    envMock.FCM_PROJECT_ID = undefined;
  });

  it('null saat kredensial belum diisi', () => {
    expect(getPushConfig()).toBeNull();
  });

  it('membaca project id dari service account saat FCM_PROJECT_ID kosong', () => {
    envMock.FCM_SERVICE_ACCOUNT = serviceAccountJson();

    expect(getPushConfig()?.projectId).toBe('connect-test');
  });

  it('null (bukan error) saat JSON tidak valid', () => {
    envMock.FCM_SERVICE_ACCOUNT = '{bukan json';

    expect(getPushConfig()).toBeNull();
  });
});

describe('notifyDriversOfferAvailable', () => {
  const fetchMock = vi.fn();

  beforeEach(() => {
    vi.stubGlobal('fetch', fetchMock);
    fetchMock.mockReset();
    listDriverDeviceTokens.mockReset();
    removeDriverDevice.mockReset();
    envMock.FCM_SERVICE_ACCOUNT = undefined;
    envMock.FCM_PROJECT_ID = undefined;
  });

  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it('gagal-diam tanpa kredensial: tidak ada yang dikirim dan tidak ada fetch', async () => {
    listDriverDeviceTokens.mockResolvedValue([
      { driverId: 'drv_1', token: 'tok_1', platform: 'android' },
    ]);

    const result = await notifyDriversOfferAvailable(offerInput);

    expect(result).toMatchObject({ configured: false, deviceCount: 1, delivered: 0 });
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('terkonfigurasi tetapi tidak ada perangkat: selesai tanpa fetch', async () => {
    envMock.FCM_SERVICE_ACCOUNT = serviceAccountJson();
    listDriverDeviceTokens.mockResolvedValue([]);

    const result = await notifyDriversOfferAvailable(offerInput);

    expect(result).toMatchObject({ configured: true, deviceCount: 0, delivered: 0 });
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('mengirim ke FCM saat kredensial lengkap', async () => {
    envMock.FCM_SERVICE_ACCOUNT = serviceAccountJson();
    listDriverDeviceTokens.mockResolvedValue([
      { driverId: 'drv_1', token: 'tok_1', platform: 'android' },
    ]);

    fetchMock.mockImplementation(respondByUrl({ ok: true, status: 200, text: '' }));

    const result = await notifyDriversOfferAvailable(offerInput);

    expect(result).toMatchObject({ configured: true, deviceCount: 1, delivered: 1 });
    expect(removeDriverDevice).not.toHaveBeenCalled();

    const sendCall = fetchMock.mock.calls.find((call) =>
      String(call[0]).startsWith('https://fcm.googleapis.com/'),
    );
    expect(sendCall).toBeDefined();
    // Order dirujuk di `data` supaya ketukan notifikasi bisa menyorot kartu yang benar.
    expect(String(sendCall?.[1]?.body)).toContain('"order_id":"ord_1"');
  });

  it('menghapus token yang ditolak FCM (UNREGISTERED)', async () => {
    envMock.FCM_SERVICE_ACCOUNT = serviceAccountJson();
    listDriverDeviceTokens.mockResolvedValue([
      { driverId: 'drv_1', token: 'tok_mati', platform: 'ios' },
    ]);

    fetchMock.mockImplementation(respondByUrl({ ok: false, status: 404, text: 'UNREGISTERED' }));

    const result = await notifyDriversOfferAvailable(offerInput);

    expect(result).toMatchObject({ configured: true, delivered: 0 });
    expect(removeDriverDevice).toHaveBeenCalledWith({ driverId: 'drv_1', token: 'tok_mati' });
  });
});
