import { describe, expect, it } from 'vitest';

import {
  APP_TIME_ZONE,
  formatDateTimeInZone,
  formatRelativeInZone,
  timeZoneForCoordinates,
  timeZoneLabel,
} from '@/lib/timezone';

describe('zona waktu dari koordinat', () => {
  it('memetakan koordinat Indonesia ke zona IANA-nya', () => {
    // Jakarta (Jawa) → WIB.
    expect(timeZoneForCoordinates(-6.2, 106.8166)).toBe('Asia/Jakarta');
    // Mataram, Lombok (NTB) → WITA.
    expect(timeZoneForCoordinates(-8.5833, 116.1167)).toBe('Asia/Makassar');
    // Sorong (Papua Barat) → WIT.
    expect(timeZoneForCoordinates(-0.8762, 131.2558)).toBe('Asia/Jayapura');
  });

  it('jatuh ke zona bawaan untuk koordinat yang tidak valid', () => {
    // tz-lookup melempar untuk koordinat di luar rentang; tampilan waktu tidak boleh ikut gagal.
    expect(timeZoneForCoordinates(91, 200)).toBe(APP_TIME_ZONE);
  });
});

describe('label zona', () => {
  it('memakai singkatan Indonesia untuk tiga zona', () => {
    expect(timeZoneLabel('Asia/Jakarta')).toBe('WIB');
    expect(timeZoneLabel('Asia/Makassar')).toBe('WITA');
    expect(timeZoneLabel('Asia/Jayapura')).toBe('WIT');
  });

  it('memakai offset GMT untuk zona di luar Indonesia', () => {
    expect(timeZoneLabel('Asia/Singapore')).toBe('GMT+8');
    expect(timeZoneLabel('Asia/Kolkata')).toBe('GMT+5:30');
  });
});

describe('format waktu per zona', () => {
  it('merender instan UTC di zona yang diminta, lengkap dengan labelnya', () => {
    const instant = new Date('2026-09-28T05:05:00.000Z');

    expect(formatDateTimeInZone(instant, 'Asia/Jakarta')).toBe('28 Sep 2026, 12:05 WIB');
    expect(formatDateTimeInZone(instant, 'Asia/Makassar')).toBe('28 Sep 2026, 13:05 WITA');
    expect(formatDateTimeInZone(instant, 'Asia/Jayapura')).toBe('28 Sep 2026, 14:05 WIT');
  });

  it('tanggal lama memakai format absolut, yang baru memakai format relatif', () => {
    const now = new Date('2026-09-28T05:05:00.000Z');
    const recent = new Date('2026-09-28T03:05:00.000Z');

    expect(formatRelativeInZone(recent, 'Asia/Jakarta', now)).toContain('lalu');
    expect(formatRelativeInZone(new Date('2026-08-01T00:00:00.000Z'), 'Asia/Jakarta', now)).toContain(
      'WIB',
    );
  });
});
