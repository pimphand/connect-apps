import { describe, expect, it } from 'vitest';

import {
  CHANNEL_TICKET_TTL_SECONDS,
  decodeChannelTicket,
  issueChannelTicket,
  verifyChannelTicket,
} from '@/realtime/channel-ticket';

const ORDER_ID = '4f7d0f9e-1c2b-4a3d-9e5f-6a7b8c9d0e1f';
const SUBJECT_ID = '9c1d2e3f-4a5b-6c7d-8e9f-0a1b2c3d4e5f';

function issue(
  overrides: Partial<{ channelKey: string; role: 'customer' | 'driver' | 'staff'; subjectId: string }> = {},
) {
  return issueChannelTicket({
    channelKey: ORDER_ID,
    role: 'customer',
    subjectId: SUBJECT_ID,
    ...overrides,
  });
}

describe('tiket kanal realtime', () => {
  it('mengembalikan klaim yang sama saat tiket valid', async () => {
    const { ticket, expiresInSeconds } = await issue();

    expect(expiresInSeconds).toBe(CHANNEL_TICKET_TTL_SECONDS);

    const claims = await verifyChannelTicket(ticket, ORDER_ID);

    expect(claims).not.toBeNull();
    expect(claims?.channelKey).toBe(ORDER_ID);
    expect(claims?.role).toBe('customer');
    expect(claims?.subjectId).toBe(SUBJECT_ID);
  });

  it('menyimpan peran driver dengan benar', async () => {
    const { ticket } = await issue({ role: 'driver' });

    expect((await verifyChannelTicket(ticket, ORDER_ID))?.role).toBe('driver');
  });

  it('menolak tiket yang dipakai untuk order lain', async () => {
    const { ticket } = await issue();

    expect(await verifyChannelTicket(ticket, 'a1b2c3d4-0000-1111-2222-333344445555')).toBeNull();
  });

  it('menolak tanda tangan yang diubah', async () => {
    const { ticket } = await issue();
    const [payload, signature] = ticket.split('.');
    const tampered = `${payload}.${(signature ?? '').slice(0, -2)}xy`;

    expect(await verifyChannelTicket(tampered, ORDER_ID)).toBeNull();
  });

  it('menolak payload yang diubah walau tanda tangannya ada', async () => {
    const { ticket } = await issue();
    const forgedPayload = btoa(JSON.stringify({ o: ORDER_ID, r: 'driver', s: SUBJECT_ID, e: 9_999_999_999 }))
      .replace(/\+/g, '-')
      .replace(/\//g, '_')
      .replace(/=+$/, '');

    expect(await verifyChannelTicket(`${forgedPayload}.${ticket.split('.')[1]}`, ORDER_ID)).toBeNull();
  });

  it('menolak tiket yang sudah kedaluwarsa', async () => {
    const issuedAt = Date.now();
    const { ticket } = await issue();

    const stillValid = await verifyChannelTicket(ticket, ORDER_ID, issuedAt + 30_000);
    const expired = await verifyChannelTicket(ticket, ORDER_ID, issuedAt + (CHANNEL_TICKET_TTL_SECONDS + 1) * 1000);

    expect(stillValid).not.toBeNull();
    expect(expired).toBeNull();
  });

  it('menolak nilai yang tidak berbentuk tiket', async () => {
    expect(await verifyChannelTicket('', ORDER_ID)).toBeNull();
    expect(await verifyChannelTicket('bukan-tiket', ORDER_ID)).toBeNull();
    expect(await verifyChannelTicket('a.b', ORDER_ID)).toBeNull();
  });

  it('membaca klaim tanpa membandingkan kunci kanal (dipakai kanal feed)', async () => {
    const { ticket } = await issue({ channelKey: 'staff:requests', role: 'staff' });

    const claims = await decodeChannelTicket(ticket);

    expect(claims?.channelKey).toBe('staff:requests');
    expect(claims?.role).toBe('staff');
    // Kunci kanal tetap tidak dianggap sah untuk kanal order lain.
    expect(await verifyChannelTicket(ticket, ORDER_ID)).toBeNull();
  });

  it('tetap menolak tanda tangan palsu walau kunci tidak dibandingkan', async () => {
    const [payload] = (await issue()).ticket.split('.');

    expect(await decodeChannelTicket(`${payload}.c2lnbmF0dXJl`)).toBeNull();
  });
});
