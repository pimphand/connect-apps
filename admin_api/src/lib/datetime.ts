import { TZDate } from '@date-fns/tz';
import { differenceInDays, formatDistanceToNowStrict } from 'date-fns';
import { id as localeId } from 'date-fns/locale';

import { env } from '@/env';

export const APP_TIME_ZONE = env.PUBLIC_TZ;

/** Awal hari (00:00) di zona aplikasi, dikembalikan sebagai instan UTC. */
export function startOfDayInAppZone(date: Date): Date {
  const zoned = new TZDate(date, APP_TIME_ZONE);
  zoned.setHours(0, 0, 0, 0);
  return new Date(zoned.getTime());
}

/**
 * Rentang tanggal polos ("2026-09-28") dianggap waktu lokal Asia/Jakarta,
 * bukan UTC — dipakai filter from/to supaya batas hari sesuai ekspektasi ops.
 */
export function parseAppZoneDateRange(from: string, to: string): { start: Date; end: Date } {
  const start = new TZDate(Number(from.slice(0, 4)), Number(from.slice(5, 7)) - 1, Number(from.slice(8, 10)), APP_TIME_ZONE);
  const endLocal = new TZDate(Number(to.slice(0, 4)), Number(to.slice(5, 7)) - 1, Number(to.slice(8, 10)), APP_TIME_ZONE);
  endLocal.setDate(endLocal.getDate() + 1);

  return { start: new Date(start.getTime()), end: new Date(endLocal.getTime()) };
}

/** "28 Sep 2026, 14:05 WIB" */
export function formatAppDateTime(value: Date): string {
  const zoned = new TZDate(value, APP_TIME_ZONE);
  const parts = new Intl.DateTimeFormat('id-ID', {
    day: '2-digit',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).formatToParts(zoned);

  const pick = (type: Intl.DateTimeFormatPartTypes): string =>
    parts.find((part) => part.type === type)?.value ?? '';

  return `${pick('day')} ${pick('month')} ${pick('year')}, ${pick('hour')}:${pick('minute')} WIB`;
}

/** Tanggal relatif hanya untuk < 7 hari, selain itu pakai formatAppDateTime. */
export function formatAppRelative(value: Date, now: Date = new Date()): string {
  const diffDays = Math.abs(differenceInDays(value, now));
  if (diffDays >= 7) return formatAppDateTime(value);

  return `${formatDistanceToNowStrict(value, { locale: localeId, addSuffix: true })}`;
}

export function toIsoSeconds(value: Date | null): string | null {
  return value ? value.toISOString() : null;
}

const PLAIN_DATE = /^\d{4}-\d{2}-\d{2}$/;

/** Batas bawah filter: tanggal polos = 00:00 Asia/Jakarta, ISO 8601 dipakai apa adanya. */
export function parseFromBoundary(value: string): Date {
  if (PLAIN_DATE.test(value)) return parseAppZoneDateRange(value, value).start;
  return new Date(value);
}

/** Batas atas filter inklusif-eksklusif: tanggal polos = 00:00 hari berikutnya Asia/Jakarta. */
export function parseToBoundary(value: string): Date {
  if (PLAIN_DATE.test(value)) return parseAppZoneDateRange(value, value).end;
  return new Date(value);
}
