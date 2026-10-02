import { eq } from 'drizzle-orm';

import { db } from '@/db/client';
import { offerSettings } from '@/db/schema';
import { businessError } from '@/lib/http/errors';
import {
  DRIVER_OFFER_RADIUS_MAX_METERS,
  DRIVER_OFFER_RADIUS_METERS,
  DRIVER_OFFER_RADIUS_MIN_METERS,
  DRIVER_OFFER_WINDOW_MAX_SECONDS,
  DRIVER_OFFER_WINDOW_MIN_SECONDS,
} from '@/types/orders';

import { recordAudit } from './audit.service';

/** Baris tunggal pengaturan tawaran (lihat `db/schema/settings.ts`). */
export const OFFER_SETTINGS_ID = 'default';

export interface OfferRadiusSetting {
  radius_meters: number;
  updated_by: string | null;
  updated_at: string | null;
}

export interface OfferWindowSetting {
  window_seconds: number;
  updated_by: string | null;
  updated_at: string | null;
}

/**
 * Batas radius tawaran yang **sedang berlaku**. Satu-satunya jalur pembacaan nilai ini, supaya
 * penegakan saat menerima order dan penyaringan saat menawarkan tidak pernah memakai angka
 * berbeda.
 *
 * Tanpa cache dengan sengaja: satu query ber-indeks per panggilan itu murah, dan menambahkan
 * cache berarti perubahan dashboard butuh waktu untuk terlihat — sesuatu yang membingungkan
 * operator ("sudah saya ubah, kok belum berlaku"). Kegagalan baca jatuh ke konstanta bawaan
 * supaya order tetap berjalan walau tabel pengaturan belum ada.
 */
export async function getOfferRadiusMeters(): Promise<number> {
  try {
    const [row] = await db
      .select({ radiusMeters: offerSettings.radiusMeters })
      .from(offerSettings)
      .where(eq(offerSettings.id, OFFER_SETTINGS_ID))
      .limit(1);

    return row?.radiusMeters ?? DRIVER_OFFER_RADIUS_METERS;
  } catch {
    return DRIVER_OFFER_RADIUS_METERS;
  }
}

/**
 * Parameter alokasi order (gelombang, jendela, penalti, tier jarak). Semua dapat diubah dari
 * dashboard; nilai di sini hanya **bawaan/fallback** yang dipakai bila baris belum ada atau
 * gagal dibaca — supaya order tetap berjalan tanpa migrasi. Lihat docs/phase3_rating.md §15.
 */
export interface OfferAllocationSettings {
  window_seconds: number;
  wave_size: number;
  max_waves: number;
  total_deadline_seconds: number;
  distance_tier_meters: number;
  penalty_silent_x10: number;
  penalty_decline_x10: number;
  penalty_cancel_x10: number;
  score_recovery_per_minute_x10: number;
  score_recovery_per_order_x10: number;
}

export const DEFAULT_OFFER_ALLOCATION: OfferAllocationSettings = {
  window_seconds: 15,
  wave_size: 3,
  max_waves: 4,
  total_deadline_seconds: 60,
  distance_tier_meters: 500,
  penalty_silent_x10: 5,
  penalty_decline_x10: 10,
  penalty_cancel_x10: 50,
  score_recovery_per_minute_x10: 1,
  score_recovery_per_order_x10: 5,
};

/** Membaca parameter alokasi; setiap medan jatuh sendiri ke bawaan bila kosong/ gagal baca. */
export async function getOfferAllocationSettings(): Promise<OfferAllocationSettings> {
  try {
    const [row] = await db
      .select({
        windowSeconds: offerSettings.offerWindowSeconds,
        waveSize: offerSettings.offerWaveSize,
        maxWaves: offerSettings.maxWaves,
        totalDeadlineSeconds: offerSettings.offerTotalDeadlineSeconds,
        distanceTierMeters: offerSettings.distanceTierMeters,
        penaltySilentX10: offerSettings.penaltySilentX10,
        penaltyDeclineX10: offerSettings.penaltyDeclineX10,
        penaltyCancelX10: offerSettings.penaltyCancelX10,
        scoreRecoveryPerMinuteX10: offerSettings.scoreRecoveryPerMinuteX10,
        scoreRecoveryPerOrderX10: offerSettings.scoreRecoveryPerOrderX10,
      })
      .from(offerSettings)
      .where(eq(offerSettings.id, OFFER_SETTINGS_ID))
      .limit(1);

    if (!row) return DEFAULT_OFFER_ALLOCATION;

    return {
      window_seconds: row.windowSeconds,
      wave_size: row.waveSize,
      max_waves: row.maxWaves,
      total_deadline_seconds: row.totalDeadlineSeconds,
      distance_tier_meters: row.distanceTierMeters,
      penalty_silent_x10: row.penaltySilentX10,
      penalty_decline_x10: row.penaltyDeclineX10,
      penalty_cancel_x10: row.penaltyCancelX10,
      score_recovery_per_minute_x10: row.scoreRecoveryPerMinuteX10,
      score_recovery_per_order_x10: row.scoreRecoveryPerOrderX10,
    };
  } catch {
    return DEFAULT_OFFER_ALLOCATION;
  }
}

/**
 * Lama jendela tawaran (detik) yang **sedang berlaku**: berapa lama driver punya waktu menerima
 * order sebelum tawaran kedaluwarsa. Satu-satunya jalur pembacaan nilai ini supaya penjadwalan
 * kedaluwarsa (`offerExpiryAt`) dan tampilan dashboard tidak pernah memakai angka berbeda.
 *
 * Sama seperti radius: tanpa cache, kegagalan baca jatuh ke bawaan supaya order tetap berjalan.
 */
export async function getOfferWindowSeconds(): Promise<number> {
  try {
    const [row] = await db
      .select({ windowSeconds: offerSettings.offerWindowSeconds })
      .from(offerSettings)
      .where(eq(offerSettings.id, OFFER_SETTINGS_ID))
      .limit(1);

    return row?.windowSeconds ?? DEFAULT_OFFER_ALLOCATION.window_seconds;
  } catch {
    return DEFAULT_OFFER_ALLOCATION.window_seconds;
  }
}

/** Nilai pengaturan + siapa/kapan terakhir mengubahnya, untuk ditampilkan di dashboard. */
export async function getOfferRadiusSetting(): Promise<OfferRadiusSetting> {
  const [row] = await db
    .select({
      radiusMeters: offerSettings.radiusMeters,
      updatedBy: offerSettings.updatedBy,
      updatedAt: offerSettings.updatedAt,
    })
    .from(offerSettings)
    .where(eq(offerSettings.id, OFFER_SETTINGS_ID))
    .limit(1);

  return {
    radius_meters: row?.radiusMeters ?? DRIVER_OFFER_RADIUS_METERS,
    updated_by: row?.updatedBy ?? null,
    updated_at: row?.updatedAt ? row.updatedAt.toISOString() : null,
  };
}

/** Nilai jendela tawaran + siapa/kapan terakhir mengubahnya, untuk ditampilkan di dashboard. */
export async function getOfferWindowSetting(): Promise<OfferWindowSetting> {
  const [row] = await db
    .select({
      windowSeconds: offerSettings.offerWindowSeconds,
      updatedBy: offerSettings.updatedBy,
      updatedAt: offerSettings.updatedAt,
    })
    .from(offerSettings)
    .where(eq(offerSettings.id, OFFER_SETTINGS_ID))
    .limit(1);

  return {
    window_seconds: row?.windowSeconds ?? DEFAULT_OFFER_ALLOCATION.window_seconds,
    updated_by: row?.updatedBy ?? null,
    updated_at: row?.updatedAt ? row.updatedAt.toISOString() : null,
  };
}

/**
 * Mengubah radius dan mencatatnya di audit. Upsert (`ON CONFLICT DO UPDATE`) supaya tetap
 * berhasil walau baris bawaan dari migrasi belum ada — dengan asumsi `updated_by` yang jelas.
 */
export async function setOfferRadiusMeters(input: {
  meters: number;
  actorId: string | null;
  ip?: string | null;
}): Promise<{ before: number; after: number }> {
  if (
    !Number.isInteger(input.meters) ||
    input.meters < DRIVER_OFFER_RADIUS_MIN_METERS ||
    input.meters > DRIVER_OFFER_RADIUS_MAX_METERS
  ) {
    throw businessError(
      'OFFER_RADIUS_INVALID',
      `Radius harus antara ${DRIVER_OFFER_RADIUS_MIN_METERS / 1000} dan ${DRIVER_OFFER_RADIUS_MAX_METERS / 1000} km.`,
      {
        min_distance_meters: DRIVER_OFFER_RADIUS_MIN_METERS,
        max_distance_meters: DRIVER_OFFER_RADIUS_MAX_METERS,
      },
    );
  }

  const [before] = await db
    .select({ radiusMeters: offerSettings.radiusMeters })
    .from(offerSettings)
    .where(eq(offerSettings.id, OFFER_SETTINGS_ID))
    .limit(1);

  const now = new Date();
  const [row] = await db
    .insert(offerSettings)
    .values({
      id: OFFER_SETTINGS_ID,
      radiusMeters: input.meters,
      updatedBy: input.actorId,
      updatedAt: now,
    })
    .onConflictDoUpdate({
      target: offerSettings.id,
      set: { radiusMeters: input.meters, updatedBy: input.actorId, updatedAt: now },
    })
    .returning({ radiusMeters: offerSettings.radiusMeters });

  await recordAudit({
    staffUserId: input.actorId,
    action: 'settings.update',
    entityType: 'offer_settings',
    entityId: OFFER_SETTINGS_ID,
    before: { radius_meters: before?.radiusMeters ?? null },
    after: { radius_meters: row?.radiusMeters ?? input.meters },
    ip: input.ip ?? null,
  });

  return { before: before?.radiusMeters ?? DRIVER_OFFER_RADIUS_METERS, after: row?.radiusMeters ?? input.meters };
}

/**
 * Mengubah lama jendela tawaran dan mencatatnya di audit. Upsert seperti radius supaya tetap
 * berhasil walau baris bawaan dari migrasi belum ada.
 *
 * Perubahan langsung berlaku untuk tawaran **berikutnya**; tawaran yang sudah dikirim tetap
 * memakai `expires_at` yang sudah tersimpan di barisnya.
 */
export async function setOfferWindowSeconds(input: {
  seconds: number;
  actorId: string | null;
  ip?: string | null;
}): Promise<{ before: number; after: number }> {
  if (
    !Number.isInteger(input.seconds) ||
    input.seconds < DRIVER_OFFER_WINDOW_MIN_SECONDS ||
    input.seconds > DRIVER_OFFER_WINDOW_MAX_SECONDS
  ) {
    throw businessError(
      'OFFER_WINDOW_INVALID',
      `Lama waktu menerima order harus antara ${DRIVER_OFFER_WINDOW_MIN_SECONDS} dan ${DRIVER_OFFER_WINDOW_MAX_SECONDS} detik.`,
      {
        min_window_seconds: DRIVER_OFFER_WINDOW_MIN_SECONDS,
        max_window_seconds: DRIVER_OFFER_WINDOW_MAX_SECONDS,
      },
    );
  }

  // `radius_meters` NOT NULL tanpa default, jadi baris baru tetap butuh nilainya; dibaca di sini
  // supaya upsert saat baris bawaan belum ada tidak meninggalkan kolom kosong.
  const [before] = await db
    .select({
      radiusMeters: offerSettings.radiusMeters,
      windowSeconds: offerSettings.offerWindowSeconds,
    })
    .from(offerSettings)
    .where(eq(offerSettings.id, OFFER_SETTINGS_ID))
    .limit(1);

  const now = new Date();
  const [row] = await db
    .insert(offerSettings)
    .values({
      id: OFFER_SETTINGS_ID,
      radiusMeters: before?.radiusMeters ?? DRIVER_OFFER_RADIUS_METERS,
      offerWindowSeconds: input.seconds,
      updatedBy: input.actorId,
      updatedAt: now,
    })
    .onConflictDoUpdate({
      target: offerSettings.id,
      set: { offerWindowSeconds: input.seconds, updatedBy: input.actorId, updatedAt: now },
    })
    .returning({ windowSeconds: offerSettings.offerWindowSeconds });

  await recordAudit({
    staffUserId: input.actorId,
    action: 'settings.update',
    entityType: 'offer_settings',
    entityId: OFFER_SETTINGS_ID,
    before: { window_seconds: before?.windowSeconds ?? null },
    after: { window_seconds: row?.windowSeconds ?? input.seconds },
    ip: input.ip ?? null,
  });

  return {
    before: before?.windowSeconds ?? DEFAULT_OFFER_ALLOCATION.window_seconds,
    after: row?.windowSeconds ?? input.seconds,
  };
}
