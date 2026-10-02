import { differenceInDays, formatDistanceToNowStrict } from 'date-fns';
import { id as localeId } from 'date-fns/locale';
import tzLookup from 'tz-lookup';

import { env } from '@/env';

/**
 * Zona waktu bawaan aplikasi (mis. `Asia/Jakarta`) — dipakai untuk data yang tidak
 * punya lokasi (voucher, audit, pengaturan) dan sebagai cadangan bila peta zona tidak
 * mengenali koordinat.
 */
export const APP_TIME_ZONE = env.PUBLIC_TZ;

/** Nama zona Indonesia yang tampil sebagai singkatan, bukan offset mentah. */
const INDONESIAN_ZONE_LABELS: Record<string, string> = {
  'Asia/Jakarta': 'WIB',
  'Asia/Pontianak': 'WIB',
  'Asia/Makassar': 'WITA',
  'Asia/Ujung_Pandang': 'WITA',
  'Asia/Jayapura': 'WIT',
};

/**
 * Zona IANA dari koordinat (mis. titik jemput order).
 *
 * Koordinat di luar jangkauan peta (lautan) atau data yang tidak dikenal jatuh ke
 * [APP_TIME_ZONE] supaya tampilan waktu tidak pernah kosong atau melempar.
 */
export function timeZoneForCoordinates(lat: number, lng: number): string {
  try {
    return tzLookup(lat, lng) || APP_TIME_ZONE;
  } catch {
    return APP_TIME_ZONE;
  }
}

/** Label singkat zona: `WIB`/`WITA`/`WIT`, atau `GMT+7` untuk zona lain. */
export function timeZoneLabel(timeZone: string, at: Date = new Date()): string {
  const known = INDONESIAN_ZONE_LABELS[timeZone];
  if (known) return known;

  return `GMT${offsetLabel(timeZone, at)}`;
}

function offsetLabel(timeZone: string, at: Date): string {
  let name: string;
  try {
    const parts = new Intl.DateTimeFormat('en-US', {
      timeZone,
      timeZoneName: 'longOffset',
    }).formatToParts(at);
    name = parts.find((part) => part.type === 'timeZoneName')?.value ?? 'GMT';
  } catch {
    // Zona yang tidak dikenal `Intl` (mis. data rusak) ditampilkan sebagai GMT+0.
    return '+0';
  }

  // "GMT+07:00" → "+7"; "GMT+08:30" → "+8:30"; "GMT" (UTC) → "+0".
  const match = /GMT([+-])(\d{1,2})(?::(\d{2}))?/.exec(name);
  if (!match) return '+0';

  const sign = match[1] ?? '+';
  const hours = Number(match[2] ?? '0');
  const minutes = match[3];
  return minutes && minutes !== '00' ? `${sign}${hours}:${minutes}` : `${sign}${hours}`;
}

/** "28 Sep 2026, 14:05 WITA" — waktu UTC dari DB dirender di [timeZone]. */
export function formatDateTimeInZone(value: Date, timeZone: string): string {
  const parts = new Intl.DateTimeFormat('id-ID', {
    timeZone,
    day: '2-digit',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).formatToParts(value);

  const pick = (type: Intl.DateTimeFormatPartTypes): string =>
    parts.find((part) => part.type === type)?.value ?? '';

  return `${pick('day')} ${pick('month')} ${pick('year')}, ${pick('hour')}:${pick('minute')} ${timeZoneLabel(timeZone, value)}`;
}

/** Tanggal relatif hanya untuk < 7 hari, selain itu memakai [formatDateTimeInZone]. */
export function formatRelativeInZone(
  value: Date,
  timeZone: string,
  now: Date = new Date(),
): string {
  const diffDays = Math.abs(differenceInDays(value, now));
  if (diffDays >= 7) return formatDateTimeInZone(value, timeZone);

  return formatDistanceToNowStrict(value, { locale: localeId, addSuffix: true });
}
