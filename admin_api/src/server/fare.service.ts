import { and, desc, eq, lte } from 'drizzle-orm';
import { randomUUID } from 'node:crypto';

import { db } from '@/db/client';
import { fareConfigs } from '@/db/schema';
import { businessError, notFound } from '@/lib/http/errors';
import { assertRupiah } from '@/lib/money';
import type { ServiceType } from '@/types/orders';

export interface FareComputationInput {
  distanceMeters: number;
  discount: number;
}

export interface FareComputation {
  base_fare: number;
  distance_fare: number;
  subtotal: number;
  platform_fee: number;
  discount: number;
  total: number;
}

export interface FareRules {
  baseFare: number;
  perKm: number;
  minFare: number;
  platformFee: number;
}

/**
 * Tarif = max(tarif_dasar + jarak, tarif_minimum) + biaya_platform - diskon.
 * Tarif minimum berlaku untuk komponen perjalanan; biaya platform selalu ditambahkan.
 * Diskon tidak pernah membuat total negatif.
 */
export function computeFare(rules: FareRules, input: FareComputationInput): FareComputation {
  validateDistance(input.distanceMeters);

  const distanceFare = assertRupiah(Math.round((rules.perKm * input.distanceMeters) / 1000));
  const subtotal = Math.max(rules.baseFare + distanceFare, rules.minFare);
  const discount = Math.min(Math.max(input.discount, 0), subtotal + rules.platformFee);
  const total = Math.max(subtotal + rules.platformFee - discount, 0);

  return {
    base_fare: assertRupiah(rules.baseFare),
    distance_fare: distanceFare,
    subtotal: assertRupiah(subtotal),
    platform_fee: assertRupiah(rules.platformFee),
    discount: assertRupiah(discount),
    total: assertRupiah(total),
  };
}

function validateDistance(distanceMeters: number): void {
  if (!Number.isInteger(distanceMeters) || distanceMeters < 0) {
    throw businessError('INVALID_DISTANCE', 'Jarak perjalanan tidak valid.');
  }
  if (distanceMeters > 200_000) {
    throw businessError('DISTANCE_TOO_FAR', 'Jarak perjalanan melebihi batas layanan (200 km).');
  }
}

export interface FareConfigDTO {
  id: string;
  service_type: string;
  base_fare: number;
  per_km: number;
  min_fare: number;
  platform_fee: number;
  effective_from: string;
}

export async function listFareConfigs(): Promise<FareConfigDTO[]> {
  const rows = await db.select().from(fareConfigs).orderBy(fareConfigs.serviceType, desc(fareConfigs.effectiveFrom));

  return rows.map((row) => ({
    id: row.id,
    service_type: row.serviceType,
    base_fare: row.baseFare,
    per_km: row.perKm,
    min_fare: row.minFare,
    platform_fee: row.platformFee,
    effective_from: row.effectiveFrom.toISOString(),
  }));
}

export async function getActiveFareConfig(
  serviceType: ServiceType,
  at: Date = new Date(),
): Promise<{ id: string; rules: FareRules }> {
  const [row] = await db
    .select()
    .from(fareConfigs)
    .where(and(eq(fareConfigs.serviceType, serviceType), lte(fareConfigs.effectiveFrom, at)))
    .orderBy(desc(fareConfigs.effectiveFrom))
    .limit(1);

  if (!row) {
    throw notFound(`Tarif untuk layanan ${serviceType} belum dikonfigurasi.`);
  }

  return {
    id: row.id,
    rules: {
      baseFare: row.baseFare,
      perKm: row.perKm,
      minFare: row.minFare,
      platformFee: row.platformFee,
    },
  };
}

export interface FareEstimate extends FareComputation {
  service_type: ServiceType;
  distance_meters: number;
  currency: 'IDR';
}

export async function estimateFare(input: {
  serviceType: ServiceType;
  distanceMeters: number;
  discount: number;
}): Promise<FareEstimate> {
  const config = await getActiveFareConfig(input.serviceType);
  const computation = computeFare(config.rules, {
    distanceMeters: input.distanceMeters,
    discount: input.discount,
  });

  return {
    ...computation,
    service_type: input.serviceType,
    distance_meters: input.distanceMeters,
    currency: 'IDR',
  };
}

export interface UpsertFareConfigInput {
  serviceType: ServiceType;
  baseFare: number;
  perKm: number;
  minFare: number;
  platformFee: number;
  effectiveFrom: Date;
}

export async function insertFareConfig(input: UpsertFareConfigInput): Promise<{ id: string; before: null; after: FareConfigDTO }> {
  const values = {
    id: randomUUID(),
    serviceType: input.serviceType,
    baseFare: assertRupiah(input.baseFare),
    perKm: assertRupiah(input.perKm),
    minFare: assertRupiah(input.minFare),
    platformFee: assertRupiah(input.platformFee),
    effectiveFrom: input.effectiveFrom,
  };

  await db.insert(fareConfigs).values(values);

  return {
    id: values.id,
    before: null,
    after: {
      id: values.id,
      service_type: values.serviceType,
      base_fare: values.baseFare,
      per_km: values.perKm,
      min_fare: values.minFare,
      platform_fee: values.platformFee,
      effective_from: values.effectiveFrom.toISOString(),
    },
  };
}
