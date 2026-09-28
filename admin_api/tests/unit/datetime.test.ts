import { describe, expect, it } from 'vitest';

import {
  formatAppDateTime,
  formatAppRelative,
  parseAppZoneDateRange,
  parseFromBoundary,
  parseToBoundary,
  startOfDayInAppZone,
} from '@/lib/datetime';

describe('waktu aplikasi (Asia/Jakarta)', () => {
  it('merender waktu dalam zona Asia/Jakarta', () => {
    // 05:05 UTC sama dengan 12:05 WIB
    expect(formatAppDateTime(new Date('2026-09-28T05:05:00.000Z'))).toBe('28 Sep 2026, 12:05 WIB');
  });

  it('mengambil awal hari di zona aplikasi', () => {
    const start = startOfDayInAppZone(new Date('2026-09-28T05:05:00.000Z'));

    // 00:00 WIB = 17:00 UTC hari sebelumnya
    expect(start.toISOString()).toBe('2026-09-27T17:00:00.000Z');
  });

  it('rentang tanggal polos mencakup satu hari penuh WIB', () => {
    const range = parseAppZoneDateRange('2026-09-28', '2026-09-28');

    expect(range.start.toISOString()).toBe('2026-09-27T17:00:00.000Z');
    expect(range.end.toISOString()).toBe('2026-09-28T17:00:00.000Z');
  });

  it('batas filter memakai zona aplikasi untuk tanggal polos dan ISO apa adanya', () => {
    expect(parseFromBoundary('2026-09-28').toISOString()).toBe('2026-09-27T17:00:00.000Z');
    expect(parseToBoundary('2026-09-28').toISOString()).toBe('2026-09-28T17:00:00.000Z');
    expect(parseFromBoundary('2026-09-28T10:00:00.000Z').toISOString()).toBe('2026-09-28T10:00:00.000Z');
  });

  it('memakai tanggal absolut untuk kejadian lebih dari 7 hari', () => {
    const now = new Date('2026-09-28T05:00:00.000Z');
    const old = new Date('2026-09-01T05:00:00.000Z');

    expect(formatAppRelative(old, now)).toBe(formatAppDateTime(old));
  });

  it('memakai frasa relatif untuk kejadian beberapa jam lalu', () => {
    const now = new Date('2026-09-28T05:00:00.000Z');
    const recent = new Date('2026-09-28T02:00:00.000Z');

    expect(formatAppRelative(recent, now)).toContain('lalu');
  });
});
