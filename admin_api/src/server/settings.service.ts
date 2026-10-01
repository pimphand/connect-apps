import { eq } from 'drizzle-orm';

import { db } from '@/db/client';
import { offerSettings } from '@/db/schema';
import { businessError } from '@/lib/http/errors';
import {
  DRIVER_OFFER_RADIUS_MAX_METERS,
  DRIVER_OFFER_RADIUS_METERS,
  DRIVER_OFFER_RADIUS_MIN_METERS,
} from '@/types/orders';

import { recordAudit } from './audit.service';

/** Baris tunggal pengaturan tawaran (lihat `db/schema/settings.ts`). */
export const OFFER_SETTINGS_ID = 'default';

export interface OfferRadiusSetting {
  radius_meters: number;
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
