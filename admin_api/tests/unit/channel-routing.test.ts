import { describe, expect, it } from 'vitest';

import { issueChannelTicket } from '@/realtime/channel-ticket';
import {
  channelAllowsRole,
  channelPathFor,
  channelSocketUrl,
  expectedChannelKey,
  matchChannelPath,
  mintChannelTicket,
  resolveChannelRequest,
} from '@/realtime/channels';
import { STAFF_REQUESTS_CHANNEL_KEY, driverOffersChannelKey } from '@/types/realtime';

const ORDER_ID = '4f7d0f9e-1c2b-4a3d-9e5f-6a7b8c9d0e1f';
const DRIVER_A = '11111111-2222-3333-4444-555555555555';
const DRIVER_B = '66666666-7777-8888-9999-000000000000';
const STAFF_ID = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

/** Membuat request upgrade palsu untuk jalur kanal tertentu. */
function channelRequest(path: string, ticket: string): Request {
  return new Request(`https://admin.test${path}?ticket=${encodeURIComponent(ticket)}`, {
    headers: { upgrade: 'websocket' },
  });
}

async function ticketFor(
  channelKey: string,
  role: 'customer' | 'driver' | 'staff',
  subjectId: string,
) {
  return (await issueChannelTicket({ channelKey, role, subjectId })).ticket;
}

describe('pengenalan jalur kanal', () => {
  it('mengenali kanal order, feed staf, dan feed driver', () => {
    expect(matchChannelPath(`/api/v1/orders/${ORDER_ID}/channel`)).toEqual({
      kind: 'order',
      orderId: ORDER_ID,
    });
    expect(matchChannelPath('/api/v1/admin/simulation/requests/channel')).toEqual({
      kind: 'staff-requests',
      orderId: null,
    });
    expect(matchChannelPath('/api/v1/driver/orders/channel')).toEqual({
      kind: 'driver-offers',
      orderId: null,
    });
  });

  it('tidak menganggap jalur lain sebagai kanal', () => {
    expect(matchChannelPath('/api/v1/driver/orders/available')).toBeNull();
    expect(matchChannelPath('/api/v1/driver/orders/channel-ticket')).toBeNull();
    expect(matchChannelPath('/api/v1/orders/channel')).toBeNull();
    expect(matchChannelPath('/simulasi')).toBeNull();
  });

  it('memetakan kunci kanal kembali ke jalurnya', () => {
    expect(channelPathFor('order', ORDER_ID)).toBe(`/api/v1/orders/${ORDER_ID}/channel`);
    expect(channelPathFor('staff-requests', STAFF_REQUESTS_CHANNEL_KEY)).toBe(
      '/api/v1/admin/simulation/requests/channel',
    );
    expect(channelPathFor('driver-offers', driverOffersChannelKey(DRIVER_A))).toBe(
      '/api/v1/driver/orders/channel',
    );
  });
});

describe('peran dan kunci kanal', () => {
  it('membatasi peran per jenis kanal', () => {
    expect(channelAllowsRole('staff-requests', 'staff')).toBe(true);
    expect(channelAllowsRole('staff-requests', 'driver')).toBe(false);
    expect(channelAllowsRole('staff-requests', 'customer')).toBe(false);

    expect(channelAllowsRole('driver-offers', 'driver')).toBe(true);
    expect(channelAllowsRole('driver-offers', 'customer')).toBe(false);

    // Kanal order melayani semua peran; kepemilikan order diperiksa ke database.
    expect(channelAllowsRole('order', 'customer')).toBe(true);
    expect(channelAllowsRole('order', 'driver')).toBe(true);
    expect(channelAllowsRole('order', 'staff')).toBe(true);
  });

  it('menurunkan kunci feed driver dari subjek di tiket, bukan dari URL', () => {
    const match = matchChannelPath('/api/v1/driver/orders/channel');

    expect(
      expectedChannelKey(match!, {
        channelKey: driverOffersChannelKey(DRIVER_A),
        role: 'driver',
        subjectId: DRIVER_A,
        expiresAt: 0,
      }),
    ).toBe(driverOffersChannelKey(DRIVER_A));
  });
});

describe('resolveChannelRequest', () => {
  it('menerima tiket feed staf pada kanal feed staf', async () => {
    const ticket = await ticketFor(STAFF_REQUESTS_CHANNEL_KEY, 'staff', STAFF_ID);
    const resolved = await resolveChannelRequest(
      channelRequest('/api/v1/admin/simulation/requests/channel', ticket),
    );

    expect(resolved.ok).toBe(true);
    if (resolved.ok) {
      expect(resolved.kind).toBe('staff-requests');
      expect(resolved.key).toBe(STAFF_REQUESTS_CHANNEL_KEY);
    }
  });

  it('menerima tiket driver pada kanal feed tawaran', async () => {
    const ticket = await ticketFor(driverOffersChannelKey(DRIVER_A), 'driver', DRIVER_A);
    const resolved = await resolveChannelRequest(
      channelRequest('/api/v1/driver/orders/channel', ticket),
    );

    expect(resolved.ok).toBe(true);
    if (resolved.ok) expect(resolved.key).toBe(driverOffersChannelKey(DRIVER_A));
  });

  it('menolak peran yang tidak berhak walau tiketnya sah', async () => {
    const asDriver = await ticketFor(driverOffersChannelKey(DRIVER_A), 'driver', DRIVER_A);
    const asStaff = await ticketFor(STAFF_REQUESTS_CHANNEL_KEY, 'staff', STAFF_ID);

    const staffFeedByDriver = await resolveChannelRequest(
      channelRequest('/api/v1/admin/simulation/requests/channel', asDriver),
    );
    const driverFeedByStaff = await resolveChannelRequest(
      channelRequest('/api/v1/driver/orders/channel', asStaff),
    );

    expect(staffFeedByDriver).toMatchObject({ ok: false, status: 403 });
    expect(driverFeedByStaff).toMatchObject({ ok: false, status: 403 });
  });

  it('menolak tiket yang diterbitkan untuk kanal lain', async () => {
    // Tiket sah milik driver B tidak boleh dipakai menyimak feed driver A: kunci kanalnya
    // diturunkan dari subjek tiket, jadi harus cocok dengan kunci di dalam tiket itu sendiri.
    const ticketB = await ticketFor(driverOffersChannelKey(DRIVER_B), 'driver', DRIVER_B);
    const forged = await issueChannelTicket({
      channelKey: driverOffersChannelKey(DRIVER_B),
      role: 'driver',
      subjectId: DRIVER_A,
    });

    const differentChannel = await resolveChannelRequest(
      channelRequest('/api/v1/driver/orders/channel', ticketB),
    );
    const mismatchedSubject = await resolveChannelRequest(
      channelRequest('/api/v1/driver/orders/channel', forged.ticket),
    );

    expect(differentChannel.ok).toBe(true);
    if (differentChannel.ok) expect(differentChannel.key).toBe(driverOffersChannelKey(DRIVER_B));
    expect(mismatchedSubject).toMatchObject({ ok: false, status: 401 });
  });

  it('menolak kanal order tanpa tiket yang cocok', async () => {
    const otherOrder = await ticketFor(
      '99999999-0000-1111-2222-333333333333',
      'customer',
      '32132132-0000-1111-2222-333333333333',
    );

    const resolved = await resolveChannelRequest(
      channelRequest(`/api/v1/orders/${ORDER_ID}/channel`, otherOrder),
    );

    expect(resolved).toMatchObject({ ok: false, status: 401 });
  });

  it('menolak jalur yang bukan kanal', async () => {
    const resolved = await resolveChannelRequest(
      channelRequest('/api/v1/driver/orders/available', ''),
    );

    expect(resolved).toMatchObject({ ok: false, status: 404 });
  });
});

describe('channelSocketUrl', () => {
  const requestUrl = new URL('https://admin.test/api/v1/orders/x/channel-ticket');

  it('memakai alamat gateway saat dikonfigurasi dan menormalkan skemanya', () => {
    expect(
      channelSocketUrl({
        baseUrl: 'https://ws.admin.test',
        requestUrl,
        kind: 'staff-requests',
        key: STAFF_REQUESTS_CHANNEL_KEY,
      }),
    ).toBe('wss://ws.admin.test/api/v1/admin/simulation/requests/channel');

    expect(
      channelSocketUrl({
        baseUrl: 'http://localhost:8090/',
        requestUrl,
        kind: 'driver-offers',
        key: driverOffersChannelKey(DRIVER_A),
      }),
    ).toBe('ws://localhost:8090/api/v1/driver/orders/channel');
  });

  it('jatuh ke host request saat alamat gateway kosong', () => {
    expect(channelSocketUrl({ baseUrl: null, requestUrl, kind: 'order', key: ORDER_ID })).toBe(
      `wss://admin.test/api/v1/orders/${ORDER_ID}/channel`,
    );
  });
});

describe('mintChannelTicket', () => {
  it('mengembalikan URL socket + tiket yang langsung diterima kanalnya', async () => {
    const requestUrl = new URL(
      'https://admin.test/api/v1/admin/simulation/requests/channel-ticket',
    );

    const ticket = await mintChannelTicket({
      kind: 'staff-requests',
      key: STAFF_REQUESTS_CHANNEL_KEY,
      role: 'staff',
      subjectId: STAFF_ID,
      requestUrl,
    });

    expect(ticket.url).toBe('wss://admin.test/api/v1/admin/simulation/requests/channel');
    expect(ticket.ticket_query_param).toBe('ticket');
    expect(ticket.expires_in_seconds).toBe(60);

    // Tanda tangannya benar-benar berlaku untuk kanal yang dituju.
    const resolved = await resolveChannelRequest(
      channelRequest('/api/v1/admin/simulation/requests/channel', ticket.ticket),
    );
    expect(resolved.ok).toBe(true);
  });
});
