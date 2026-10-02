import { generateKeyPairSync } from 'node:crypto';

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const envMock = vi.hoisted(() => ({
  NODE_ENV: 'test' as const,
  FCM_SERVICE_ACCOUNT: undefined as string | undefined,
  FCM_PROJECT_ID: undefined as string | undefined,
}));

const { listDriverDeviceTokens, removeDriverDevice, listCustomerDeviceTokens, removeCustomerDevice } =
  vi.hoisted(() => ({
    listDriverDeviceTokens: vi.fn(async () => [] as unknown[]),
    removeDriverDevice: vi.fn(async () => undefined),
    listCustomerDeviceTokens: vi.fn(async () => [] as unknown[]),
    removeCustomerDevice: vi.fn(async () => undefined),
  }));

vi.mock('@/env', () => ({ env: envMock }));
vi.mock('@/server/device.service', () => ({
  listDriverDeviceTokens,
  removeDriverDevice,
  listCustomerDeviceTokens,
  removeCustomerDevice,
}));

import {
  getPushConfig,
  notifyCustomerTopUpCredited,
  notifyDriverTestPush,
  notifyDriverTopUpCredited,
  notifyDriversOfferAvailable,
} from '@/server/push.service';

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

    // Tanpa kredensial, daftar perangkatnya pun tidak perlu dibaca: tidak ada gunanya
    // menyentuh basis data untuk pengiriman yang pasti tidak terjadi.
    expect(result).toMatchObject({ configured: false, deviceCount: 0, delivered: 0 });
    expect(listDriverDeviceTokens).not.toHaveBeenCalled();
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

/**
 * Kabar "saldo bertambah". Saldo bisa naik tanpa driver menyentuh aplikasinya — notifikasi
 * gateway yang datang terlambat, atau staf menekan Sinkronkan di dashboard — jadi aplikasinya
 * perlu cara tahu: saldonya ikut dikirim supaya dompet bisa disegarkan dengan angka yang benar.
 */
describe('notifyDriverTopUpCredited', () => {
  const fetchMock = vi.fn();

  beforeEach(() => {
    vi.stubGlobal('fetch', fetchMock);
    fetchMock.mockReset();
    listDriverDeviceTokens.mockReset();
    envMock.FCM_SERVICE_ACCOUNT = serviceAccountJson();
  });

  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it('mengirim nominal dan saldo baru di data, memakai kanal dompet', async () => {
    listDriverDeviceTokens.mockResolvedValue([
      { driverId: 'drv_1', token: 'tok_1', platform: 'android' },
    ]);
    fetchMock.mockImplementation(respondByUrl({ ok: true, status: 200, text: '' }));

    const result = await notifyDriverTopUpCredited({
      driverId: 'drv_1',
      amount: 20_000,
      balance: 45_000,
    });

    expect(result).toMatchObject({ configured: true, driverCount: 1, delivered: 1 });

    const sendCall = fetchMock.mock.calls.find((call) =>
      String(call[0]).startsWith('https://fcm.googleapis.com/'),
    );
    const body = String(sendCall?.[1]?.body);

    expect(body).toContain('"type":"wallet.topup_credited"');
    expect(body).toContain('"balance":"45000"');
    // Kanal terpisah dari tawaran: mematikan notifikasi order tidak boleh mematikan kabar uang.
    expect(body).toContain('"channel_id":"connect_wallet"');
  });
});

/**
 * Kabar "saldo bertambah" untuk penumpang — jalur yang sama dengan driver, tetapi tokennya
 * dari tabel `customer_devices`. Yang diuji: token yang ditolak FCM dibuang dari tabel
 * **penumpang**, bukan tabel driver.
 */
describe('notifyCustomerTopUpCredited', () => {
  const fetchMock = vi.fn();

  beforeEach(() => {
    vi.stubGlobal('fetch', fetchMock);
    fetchMock.mockReset();
    listCustomerDeviceTokens.mockReset();
    removeCustomerDevice.mockReset();
    envMock.FCM_SERVICE_ACCOUNT = serviceAccountJson();
  });

  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it('tidak mengirim apa pun saat kredensial belum diisi', async () => {
    envMock.FCM_SERVICE_ACCOUNT = undefined;

    await notifyCustomerTopUpCredited({ userId: 'usr_1', amount: 50_000, balance: 90_000 });

    expect(listCustomerDeviceTokens).not.toHaveBeenCalled();
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('mengirim saldo baru dengan kanal dompet penumpang', async () => {
    listCustomerDeviceTokens.mockResolvedValue([
      { userId: 'usr_1', token: 'tok_1', platform: 'android' },
    ]);
    fetchMock.mockImplementation(respondByUrl({ ok: true, status: 200, text: '' }));

    await notifyCustomerTopUpCredited({ userId: 'usr_1', amount: 50_000, balance: 90_000 });

    const sendCall = fetchMock.mock.calls.find((call) =>
      String(call[0]).startsWith('https://fcm.googleapis.com/'),
    );
    const body = String(sendCall?.[1]?.body);

    expect(body).toContain('"type":"wallet.topup_credited"');
    expect(body).toContain('"balance":"90000"');
    expect(body).toContain('"channel_id":"connect_wallet"');
    expect(removeCustomerDevice).not.toHaveBeenCalled();
  });

  it('membuang token penumpang yang ditolak FCM (UNREGISTERED)', async () => {
    listCustomerDeviceTokens.mockResolvedValue([
      { userId: 'usr_1', token: 'tok_mati', platform: 'android' },
    ]);
    fetchMock.mockImplementation(respondByUrl({ ok: false, status: 404, text: 'UNREGISTERED' }));

    await notifyCustomerTopUpCredited({ userId: 'usr_1', amount: 50_000, balance: 90_000 });

    expect(removeCustomerDevice).toHaveBeenCalledWith({ userId: 'usr_1', token: 'tok_mati' });
  });
});

/**
 * Notifikasi percobaan dari halaman `/simulasi`.
 *
 * Yang diuji bukan hanya "terkirim", tetapi juga **bentuk laporan**-nya: staf memakai angka
 * yang dikembalikan untuk membedakan kredensial yang belum diisi dari perangkat yang belum
 * terdaftar dari pengiriman yang ditolak. Kalau ketiganya kembali sebagai `delivered: 0`,
 * halaman itu tidak bisa memberi petunjuk apa pun.
 */
describe('notifyDriverTestPush', () => {
  const fetchMock = vi.fn();

  beforeEach(() => {
    vi.stubGlobal('fetch', fetchMock);
    fetchMock.mockReset();
    listDriverDeviceTokens.mockReset();
    envMock.FCM_SERVICE_ACCOUNT = serviceAccountJson();
  });

  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it('melaporkan belum dikonfigurasi tanpa mengirim apa pun', async () => {
    envMock.FCM_SERVICE_ACCOUNT = undefined;
    listDriverDeviceTokens.mockResolvedValue([
      { driverId: 'drv_1', token: 'tok_1', platform: 'android' },
    ]);

    const result = await notifyDriverTestPush({ driverId: 'drv_1' });

    expect(result).toEqual({ configured: false, driverCount: 1, deviceCount: 0, delivered: 0 });
    expect(listDriverDeviceTokens).not.toHaveBeenCalled();
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('melaporkan nol perangkat saat driver belum terdaftar', async () => {
    listDriverDeviceTokens.mockResolvedValue([]);

    const result = await notifyDriverTestPush({ driverId: 'drv_1' });

    expect(result).toEqual({ configured: true, driverCount: 1, deviceCount: 0, delivered: 0 });
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('mengirim ke kanal tawaran dengan tipe yang dikenal aplikasi', async () => {
    listDriverDeviceTokens.mockResolvedValue([
      { driverId: 'drv_1', token: 'tok_1', platform: 'android' },
    ]);
    fetchMock.mockImplementation(respondByUrl({ ok: true, status: 200, text: '' }));

    const result = await notifyDriverTestPush({ driverId: 'drv_1' });

    expect(result).toEqual({ configured: true, driverCount: 1, deviceCount: 1, delivered: 1 });

    const sendCall = fetchMock.mock.calls.find((call) =>
      String(call[0]).startsWith('https://fcm.googleapis.com/'),
    );
    const body = String(sendCall?.[1]?.body);

    // Kanal tawaran: inilah kanal yang paling perlu dibuktikan hidup.
    expect(body).toContain('"channel_id":"connect_orders"');
    expect(body).toContain('"type":"diagnostic.push_test"');
  });

  it('membedakan gagal terkirim dari tidak ada perangkat', async () => {
    listDriverDeviceTokens.mockResolvedValue([
      { driverId: 'drv_1', token: 'tok_1', platform: 'android' },
    ]);
    fetchMock.mockImplementation(respondByUrl({ ok: false, status: 500, text: 'server error' }));

    const result = await notifyDriverTestPush({ driverId: 'drv_1' });

    expect(result).toEqual({ configured: true, driverCount: 1, deviceCount: 1, delivered: 0 });
  });
});
