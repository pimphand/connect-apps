import { createHash, randomUUID } from 'node:crypto';

import { and, eq, gt } from 'drizzle-orm';

import { db } from '@/db/client';
import { idempotencyKeys } from '@/db/schema';
import { conflict } from '@/lib/http/errors';

const RETENTION_MS = 24 * 60 * 60 * 1000;

export function hashRequest(payload: unknown): string {
  return createHash('sha256').update(JSON.stringify(payload ?? {})).digest('hex');
}

export interface IdempotencyInput<T> {
  key: string;
  endpoint: string;
  actorId: string | null;
  requestHash: string;
  run: () => Promise<{ data: T; status: number }>;
}

export interface IdempotencyResult<T> {
  data: T;
  status: number;
  replayed: boolean;
}

/**
 * Key sama + payload sama dalam 24 jam -> response yang tersimpan dikembalikan ulang.
 * Key sama + payload berbeda -> 409, supaya klien tidak salah menganggap request baru.
 */
export async function withIdempotency<T>(input: IdempotencyInput<T>): Promise<IdempotencyResult<T>> {
  const existing = await findStored(input.key, input.endpoint);

  if (existing) {
    if (existing.requestHash !== input.requestHash) {
      throw conflict(
        'IDEMPOTENCY_KEY_REUSED',
        'Idempotency-Key ini sudah dipakai untuk permintaan yang berbeda.',
      );
    }

    return {
      data: existing.responseBody as T,
      status: existing.responseStatus,
      replayed: true,
    };
  }

  const result = await input.run();

  const inserted = await db
    .insert(idempotencyKeys)
    .values({
      id: randomUUID(),
      key: input.key,
      endpoint: input.endpoint,
      requestHash: input.requestHash,
      responseStatus: result.status,
      responseBody: result.data as unknown as Record<string, unknown>,
      actorId: input.actorId,
      expiresAt: new Date(Date.now() + RETENTION_MS),
    })
    .onConflictDoNothing({ target: [idempotencyKeys.key, idempotencyKeys.endpoint] })
    .returning({ id: idempotencyKeys.id });

  // Balapan dua request identik: yang kalah mengembalikan hasil tersimpan.
  if (inserted.length === 0) {
    const stored = await findStored(input.key, input.endpoint);
    if (stored && stored.requestHash === input.requestHash) {
      return { data: stored.responseBody as T, status: stored.responseStatus, replayed: true };
    }
  }

  return { data: result.data, status: result.status, replayed: false };
}

async function findStored(key: string, endpoint: string) {
  const [row] = await db
    .select({
      requestHash: idempotencyKeys.requestHash,
      responseStatus: idempotencyKeys.responseStatus,
      responseBody: idempotencyKeys.responseBody,
    })
    .from(idempotencyKeys)
    .where(
      and(
        eq(idempotencyKeys.key, key),
        eq(idempotencyKeys.endpoint, endpoint),
        gt(idempotencyKeys.expiresAt, new Date()),
      ),
    )
    .limit(1);

  return row ?? null;
}
