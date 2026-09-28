import { describe, expect, it } from 'vitest';

import { buildPage, clampLimit, decodeCursor, encodeCursor } from '@/lib/pagination';

describe('pagination cursor', () => {
  const cursor = {
    created_at: '2026-09-28T05:00:00.000Z',
    id: '6f8e4a22-9d5d-4a3a-9c1f-1a2b3c4d5e6f',
  };

  it('encode lalu decode menghasilkan nilai yang sama', () => {
    expect(decodeCursor(encodeCursor(cursor))).toEqual(cursor);
  });

  it('menolak cursor yang rusak', () => {
    expect(() => decodeCursor('bukan-cursor')).toThrow();
    expect(() => decodeCursor(Buffer.from(JSON.stringify({ id: 'bukan-uuid' })).toString('base64url'))).toThrow();
  });

  it('membatasi limit antara 1 dan 100 dengan default 20', () => {
    expect(clampLimit(undefined)).toBe(20);
    expect(clampLimit('0')).toBe(1);
    expect(clampLimit('500')).toBe(100);
    expect(clampLimit('35')).toBe(35);
  });

  it('mengambil limit + 1 baris untuk mengetahui has_more', () => {
    const rows = Array.from({ length: 4 }, (_, index) => ({
      id: `6f8e4a22-9d5d-4a3a-9c1f-1a2b3c4d5e${String(index).padStart(2, '0')}`,
      createdAt: new Date(`2026-09-28T05:0${index}:00.000Z`),
    }));

    const page = buildPage(rows, 3);

    expect(page.items).toHaveLength(3);
    expect(page.hasMore).toBe(true);
    expect(page.nextCursor).not.toBeNull();
    expect(decodeCursor(page.nextCursor ?? '').id).toBe(rows[2]?.id);
  });

  it('tidak memberi next_cursor kalau sudah habis', () => {
    const rows = [{ id: '6f8e4a22-9d5d-4a3a-9c1f-1a2b3c4d5e6f', createdAt: new Date() }];
    const page = buildPage(rows, 3);

    expect(page.hasMore).toBe(false);
    expect(page.nextCursor).toBeNull();
  });
});
