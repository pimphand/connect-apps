import { describe, expect, it } from 'vitest';

import { chatSendSchema } from '@/schemas/chat';
import { DEFAULT_DRIVER_GREETING, driverGreetingText } from '@/server/driver-greeting.service';
import { CHAT_MESSAGE_MAX_LENGTH } from '@/types/chat';

/**
 * Pesan otomatis saat driver menerima order. Yang diuji di sini adalah aturan teksnya
 * (bawaan vs setelan driver) — bukan penyimpanannya, karena alur tulis pesan sudah diuji
 * lewat kontrak chat dan yang paling mudah salah justru pemilihan teksnya.
 */
describe('pesan sambutan driver', () => {
  it('memakai teks bawaan saat driver belum menyetel pesan', () => {
    expect(DEFAULT_DRIVER_GREETING).toBe('saya akan segera datang, terima kasih');

    // Kosong dalam segala bentuknya = belum disetel, bukan pesan kosong.
    expect(driverGreetingText(null)).toBe(DEFAULT_DRIVER_GREETING);
    expect(driverGreetingText(undefined)).toBe(DEFAULT_DRIVER_GREETING);
    expect(driverGreetingText('')).toBe(DEFAULT_DRIVER_GREETING);
    expect(driverGreetingText('   \n ')).toBe(DEFAULT_DRIVER_GREETING);
  });

  it('memakai setelan driver apa adanya, hanya spasi tepinya yang dipangkas', () => {
    expect(driverGreetingText('  Motor hitam ya, sabar sebentar  ')).toBe(
      'Motor hitam ya, sabar sebentar',
    );
  });

  it('teks bawaan memenuhi kontrak pesan chat', () => {
    // Pesan ini masuk ke kolom dan layar yang sama dengan pesan biasa, jadi ia harus lolos
    // aturan yang sama (1–500 karakter, tidak boleh kosong).
    expect(chatSendSchema.safeParse({ body: DEFAULT_DRIVER_GREETING }).success).toBe(true);
    expect(DEFAULT_DRIVER_GREETING.length).toBeLessThanOrEqual(CHAT_MESSAGE_MAX_LENGTH);
  });
});
