import { describe, expect, it } from 'vitest';

import { CHAT_IMAGE_MAX_DIMENSION } from '@/lib/image';
import {
  chatImageUrl,
  chatImageUrlFor,
  discardChatImage,
  readChatImage,
  storeChatImage,
  toChatImageDTO,
} from '@/server/chat-image.service';
import type { OrderMessageRow } from '@/server/dto';
import { CHAT_IMAGE_MAX_BYTES } from '@/types/chat';

import { png, webpExtended, webpLossy } from './fixtures/images';

const ORDER_ID = '3f9a5d0e-6c2b-4a1f-9c3d-52a0b7e41c88';
const MESSAGE_ID = '9d1c7f42-0b58-4d6e-8f31-7c2a90de5511';
const SENDER_ID = 'c41b8e70-2f6d-4c39-8a15-6b0e93d7f204';

/**
 * Batas-batas unggahan gambar chat yang diputuskan **server**, bukan klien.
 *
 * Yang diuji lebih dulu adalah penolakannya: berkas yang bukan gambar, dan gambar yang
 * dimensinya tidak masuk akal — keduanya harus ditolak **sebelum** apa pun ditulis ke disk.
 * Karena penyimpanannya kini disk lokal (bukan R2 milik platform), jalur simpan yang sah
 * ikut diuji: berkas ditulis, dibaca kembali, lalu dihapus.
 */
describe('storeChatImage', () => {
  it('menolak byte yang bukan gambar yang didukung', async () => {
    await expect(
      storeChatImage({ orderId: ORDER_ID, bytes: new TextEncoder().encode('bukan gambar') }),
    ).rejects.toMatchObject({ code: 'UNSUPPORTED_IMAGE', status: 422 });
  });

  it('menolak gambar yang dimensinya di luar batas wajar', async () => {
    await expect(
      storeChatImage({
        orderId: ORDER_ID,
        bytes: webpExtended(CHAT_IMAGE_MAX_DIMENSION + 1, 100),
      }),
    ).rejects.toMatchObject({ code: 'IMAGE_DIMENSION_TOO_LARGE' });
  });

  it('menerima gambar tepat di batas dimensi', async () => {
    const stored = await storeChatImage({
      orderId: ORDER_ID,
      bytes: webpLossy(CHAT_IMAGE_MAX_DIMENSION, CHAT_IMAGE_MAX_DIMENSION),
    });

    expect(stored.width).toBe(CHAT_IMAGE_MAX_DIMENSION);
    await discardChatImage(stored.key);
  });

  it('menulis berkas ke penyimpanan lalu membacanya kembali', async () => {
    const stored = await storeChatImage({ orderId: ORDER_ID, bytes: png(320, 240) });

    expect(stored.key.startsWith(`chat/${ORDER_ID}/`)).toBe(true);
    expect(stored.bytes).toBeGreaterThan(0);

    const object = await readChatImage(stored.key);
    expect(object?.size).toBe(stored.bytes);

    await discardChatImage(stored.key);
    expect(await readChatImage(stored.key)).toBeNull();
  });
});

describe('objek yang hilang', () => {
  it('membaca gambar mengembalikan null, bukan melempar', async () => {
    expect(await readChatImage(`chat/${ORDER_ID}/apa-saja.webp`)).toBeNull();
  });

  it('menghapus gambar tidak pernah melempar', async () => {
    await expect(discardChatImage(`chat/${ORDER_ID}/apa-saja.webp`)).resolves.toBeUndefined();
  });
});

describe('URL gambar', () => {
  const target = { orderId: ORDER_ID, messageId: MESSAGE_ID, key: 'chat/a/b.webp' };

  it('memakai bucket publik saat alamatnya dikonfigurasi', () => {
    expect(chatImageUrlFor('https://pub-contoh.r2.dev', target)).toBe(
      'https://pub-contoh.r2.dev/chat/a/b.webp',
    );
  });

  it('memakai endpoint Worker saat alamat publik kosong', () => {
    expect(chatImageUrlFor(null, target)).toBe(
      `/api/v1/orders/${ORDER_ID}/messages/${MESSAGE_ID}/image`,
    );
  });

  it('lingkungan uji memang tidak punya alamat publik', () => {
    // Menjaga asumsi di atas: kalau variabelnya suatu saat ikut keisi di test env,
    // uji-uji lain di berkas ini akan berbohong tanpa ketahuan.
    expect(chatImageUrl(target)).toBe(`/api/v1/orders/${ORDER_ID}/messages/${MESSAGE_ID}/image`);
  });
});

describe('toChatImageDTO', () => {
  function row(overrides: Partial<OrderMessageRow> = {}): OrderMessageRow {
    return {
      id: MESSAGE_ID,
      orderId: ORDER_ID,
      senderRole: 'customer',
      senderId: SENDER_ID,
      body: '',
      imageKey: null,
      imageMime: null,
      imageWidth: null,
      imageHeight: null,
      imageBytes: null,
      readAt: null,
      createdAt: new Date('2026-09-30T03:00:00.000Z'),
      ...overrides,
    };
  }

  it('null untuk pesan teks biasa', () => {
    expect(toChatImageDTO(row({ body: 'sudah di depan' }))).toBeNull();
  });

  it('lengkap untuk pesan bergambar', () => {
    expect(
      toChatImageDTO(
        row({
          imageKey: 'chat/a/1.webp',
          imageMime: 'image/webp',
          imageWidth: 1280,
          imageHeight: 720,
          imageBytes: 120_000,
        }),
      ),
    ).toEqual({
      url: `/api/v1/orders/${ORDER_ID}/messages/${MESSAGE_ID}/image`,
      mime: 'image/webp',
      width: 1280,
      height: 720,
      bytes: 120_000,
    });
  });

  it('dimensi yang belum tercatat tidak dilaporkan sebagai angka karangan', () => {
    // Baris lama (dibuat sebelum kolom gambar ada) tidak mungkin punya lampiran, tetapi
    // baris yang kunci objeknya ada tanpa dimensi tetap harus terbaca wajar oleh klien.
    const dto = toChatImageDTO(row({ imageKey: 'chat/a/1.webp' }));

    expect(dto).toMatchObject({ width: 0, height: 0, bytes: 0, mime: '' });
  });
});

describe('batas ukuran', () => {
  it('longgar dibanding hasil kompresi klien, tetapi tetap terbatas', () => {
    // Foto 12 MP setelah kompresi WebP ±70% biasanya 100–300 KB; 5 MB hanya menangkap
    // klien yang salah, jadi angkanya sengaja jauh di atas kebutuhan normal.
    expect(CHAT_IMAGE_MAX_BYTES).toBe(5 * 1024 * 1024);
  });
});
