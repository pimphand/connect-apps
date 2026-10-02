import { TZDate } from '@date-fns/tz';

import { APP_TIME_ZONE, formatDateTimeInZone, formatRelativeInZone } from './timezone';

// Zona aplikasi tinggal satu tempat (`timezone.ts`) supaya pemetaan koordinat dan label
// zona memakai konstanta yang sama.
export { APP_TIME_ZONE };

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

/** "28 Sep 2026, 14:05 WIB" — data tanpa lokasi memakai zona bawaan aplikasi. */
export function formatAppDateTime(value: Date): string {
  return formatDateTimeInZone(value, APP_TIME_ZONE);
}

/** Tanggal relatif hanya untuk < 7 hari, selain itu pakai formatAppDateTime. */
export function formatAppRelative(value: Date, now: Date = new Date()): string {
  return formatRelativeInZone(value, APP_TIME_ZONE, now);
}

export function toIsoSeconds(value: Date | null): string | null {
  return value ? value.toISOString() : null;
}

/**
 * Durasi ringkas untuk dibaca manusia: "38 detik", "12 menit", "4 jam 35 menit",
 * "2 hari 15 jam". Dipakai di ringkasan operasional supaya menit/detik mentah tidak
 * tampil apa adanya (mis. "3810 menit"). Satuan terkecil selalu detik, dan komponen
 * di bawah satuan terbesar hanya ikut tampil kalau bukan nol.
 */
export function formatDuration(totalSeconds: number): string {
  const seconds = Math.max(0, Math.round(totalSeconds));
  if (seconds < 60) return `${seconds} detik`;

  const totalMinutes = Math.floor(seconds / 60);
  if (totalMinutes < 60) return `${totalMinutes} menit`;

  const totalHours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;
  if (totalHours < 24) {
    return minutes === 0 ? `${totalHours} jam` : `${totalHours} jam ${minutes} menit`;
  }

  const days = Math.floor(totalHours / 24);
  const hours = totalHours % 24;
  return hours === 0 ? `${days} hari` : `${days} hari ${hours} jam`;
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
