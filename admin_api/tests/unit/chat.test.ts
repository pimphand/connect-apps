import { describe, expect, it } from 'vitest';

import { chatListQuerySchema, chatSendSchema } from '@/schemas/chat';
import { toChatMessageDTO, type OrderMessageRow } from '@/server/dto';
import {
  CHAT_MESSAGE_MAX_LENGTH,
  CHAT_SENDER_ROLES,
  CHAT_WRITABLE_STATUSES,
  chatIsWritable,
  isChatSenderRole,
} from '@/types/chat';
import { ORDER_STATUSES } from '@/types/orders';

const ORDER_ID = '4f7d0f9e-1c2b-4a3d-9e5f-6a7b8c9d0e1f';
const SENDER_ID = '11111111-2222-3333-4444-555555555555';
const MESSAGE_ID = '99999999-0000-1111-2222-333333333333';

describe('validasi pesan chat', () => {
  it('menerima pesan biasa dan memangkas spasi di tepinya', () => {
    const parsed = chatSendSchema.safeParse({ body: '  Saya di depan gedung  ' });

    expect(parsed.success).toBe(true);
    expect(parsed.success && parsed.data.body).toBe('Saya di depan gedung');
  });

  it('menolak pesan kosong atau hanya spasi', () => {
    expect(chatSendSchema.safeParse({ body: '' }).success).toBe(false);
    expect(chatSendSchema.safeParse({ body: '    ' }).success).toBe(false);
    expect(chatSendSchema.safeParse({}).success).toBe(false);
  });

  it(`menerima tepat ${CHAT_MESSAGE_MAX_LENGTH} karakter dan menolak lebih`, () => {
    expect(chatSendSchema.safeParse({ body: 'a'.repeat(CHAT_MESSAGE_MAX_LENGTH) }).success).toBe(true);
    expect(chatSendSchema.safeParse({ body: 'a'.repeat(CHAT_MESSAGE_MAX_LENGTH + 1) }).success).toBe(false);
  });

  it('query daftar pesan menerima parameter kosong dan menolak id yang bukan uuid', () => {
    // Aturan yang dipegang semua endpoint daftar: parameter kosong = tidak dikirim.
    const kosong = chatListQuerySchema.safeParse({ cursor: '', limit: '', after: '' });
    expect(kosong.success).toBe(true);
    expect(kosong.success && kosong.data).toEqual({
      cursor: undefined,
      limit: undefined,
      after: undefined,
    });

    expect(chatListQuerySchema.safeParse({ after: 'bukan-uuid' }).success).toBe(false);
    expect(chatListQuerySchema.parse({ after: MESSAGE_ID, limit: '25' })).toEqual({
      cursor: undefined,
      limit: 25,
      after: MESSAGE_ID,
    });
  });
});

describe('kapan percakapan masih terbuka', () => {
  it('menutup perjalanan yang sudah selesai atau dibatalkan', () => {
    for (const status of ORDER_STATUSES) {
      const seharusnyaTerbuka = status !== 'completed' && status !== 'cancelled';
      expect(chatIsWritable(status), `status ${status}`).toBe(seharusnyaTerbuka);
    }
  });

  it('mencakup semua status order yang ada', () => {
    // Jaring pengaman: status baru yang lupa didaftarkan akan terbaca sebagai "chat
    // tertutup" oleh klien tanpa ada yang menyadarinya.
    expect([...CHAT_WRITABLE_STATUSES].sort()).toEqual(
      ORDER_STATUSES.filter((status) => status !== 'completed' && status !== 'cancelled').sort(),
    );
    expect(CHAT_WRITABLE_STATUSES).not.toContain('completed');
    expect(CHAT_WRITABLE_STATUSES).not.toContain('cancelled');
  });

  it('hanya mengenali dua peran pengirim', () => {
    expect(CHAT_SENDER_ROLES).toEqual(['customer', 'driver']);
    expect(isChatSenderRole('customer')).toBe(true);
    expect(isChatSenderRole('driver')).toBe(true);
    // Staf tidak punya kotak masuk chat pada v1.
    expect(isChatSenderRole('staff')).toBe(false);
    expect(isChatSenderRole(undefined)).toBe(false);
  });
});

describe('DTO pesan chat', () => {
  function row(overrides: Partial<OrderMessageRow> = {}): OrderMessageRow {
    return {
      id: MESSAGE_ID,
      orderId: ORDER_ID,
      senderRole: 'customer',
      senderId: SENDER_ID,
      body: 'Tolong tunggu 2 menit ya',
      // Pesan teks: kolom gambar kosong. Pesan bergambar diuji di chat-image.test.ts.
      imageKey: null,
      imageMime: null,
      imageWidth: null,
      imageHeight: null,
      imageBytes: null,
      readAt: null,
      createdAt: new Date('2026-09-29T02:00:00.000Z'),
      ...overrides,
    };
  }

  it('memetakan baris database ke bentuk yang dipakai klien', () => {
    const dto = toChatMessageDTO(row(), 'Ayu Lestari');

    expect(dto).toEqual({
      id: MESSAGE_ID,
      order_id: ORDER_ID,
      sender_role: 'customer',
      sender_id: SENDER_ID,
      sender_name: 'Ayu Lestari',
      body: 'Tolong tunggu 2 menit ya',
      image: null,
      read_at: null,
      created_at: '2026-09-29T02:00:00.000Z',
    });
  });

  it('mengirim waktu baca sebagai ISO saat sudah dibaca', () => {
    const dto = toChatMessageDTO(row({ readAt: new Date('2026-09-29T02:01:30.000Z') }), 'Budi');

    expect(dto.read_at).toBe('2026-09-29T02:01:30.000Z');
  });
});
