import type { AstroCookies } from 'astro';

import { describe, expect, it } from 'vitest';

import { consumeFlash, flashCookie } from '@/lib/flash';

/**
 * Pesan sekali-tampil tidak lagi dibawa lewat query string, jadi yang diuji di sini adalah
 * janjinya: cookie bisa dibaca sekali, lalu **selalu** dihapus — termasuk saat isinya tidak
 * dikenal — supaya muat ulang halaman tidak menghidupkan lagi pesan lama.
 */
function fakeCookies(value?: string) {
  const calls: { get: string[]; deleted: string[] } = { get: [], deleted: [] };
  let current = value;

  return {
    calls,
    cookies: {
      get(name: string) {
        calls.get.push(name);
        return current === undefined ? undefined : { value: current };
      },
      delete(name: string) {
        calls.deleted.push(name);
        current = undefined;
      },
    } as unknown as AstroCookies,
  };
}

describe('flashCookie', () => {
  it('menulis kode aksi sebagai success:<kode> dan tidak menandai Secure di http', () => {
    const header = flashCookie('success', 'order.assigned', false);

    expect(header).toContain('connect_admin_flash=success%3Aorder.assigned');
    expect(header).toContain('Max-Age=60');
    expect(header).toContain('HttpOnly');
    expect(header).toContain('SameSite=Lax');
    expect(header).not.toContain('Secure');
  });

  it('menambahkan Secure saat protokolnya https', () => {
    expect(flashCookie('error', 'NOT_FOUND', true)).toContain('Secure');
  });
});

describe('consumeFlash', () => {
  it('membaca pesan sukses lalu menghapus cookie-nya', () => {
    const { cookies, calls } = fakeCookies('success:order.note');

    const flash = consumeFlash(cookies);

    expect(flash?.kind).toBe('success');
    expect(flash?.message).toContain('Catatan internal');
    expect(calls.deleted).toHaveLength(1);
  });

  it('menerjemahkan kode error menjadi pesan manusiawi', () => {
    const { cookies } = fakeCookies('error:PAYMENT_GATEWAY_ERROR');

    expect(consumeFlash(cookies)?.message).toBe('Penyedia pembayaran tidak bisa dihubungi. Coba lagi.');
  });

  it('mengembalikan null tanpa pesan untuk cookie kosong', () => {
    const { cookies, calls } = fakeCookies();

    expect(consumeFlash(cookies)).toBeNull();
    expect(calls.deleted).toHaveLength(0);
  });

  it('menghapus cookie yang isinya tidak dikenal supaya tidak tertinggal', () => {
    const { cookies, calls } = fakeCookies('aneh');

    expect(consumeFlash(cookies)).toBeNull();
    expect(calls.deleted).toHaveLength(1);
  });

  it('mengembalikan null untuk kode sukses yang tidak terdaftar', () => {
    const { cookies, calls } = fakeCookies('success:tidak.ada');

    expect(consumeFlash(cookies)).toBeNull();
    expect(calls.deleted).toHaveLength(1);
  });
});
