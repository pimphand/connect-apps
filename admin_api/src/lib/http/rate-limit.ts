import { and, eq, gte, lt, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { rateLimitHits } from '@/db/schema';

import { rateLimited } from './errors';

export interface RateLimitRule {
  /** Contoh: auth:login:ip:1.2.3.4 atau orders:create:user:<uuid> */
  bucket: string;
  limit: number;
  windowSeconds: number;
}

const RETENTION_MS = 24 * 60 * 60 * 1000;

export async function enforceRateLimit(rule: RateLimitRule): Promise<void> {
  const since = new Date(Date.now() - rule.windowSeconds * 1000);

  await db.insert(rateLimitHits).values({ bucket: rule.bucket });

  const [row] = await db
    .select({ hits: sql<number>`count(*)::int` })
    .from(rateLimitHits)
    .where(and(eq(rateLimitHits.bucket, rule.bucket), gte(rateLimitHits.createdAt, since)));

  await cleanupExpiredHits();

  if ((row?.hits ?? 0) > rule.limit) {
    throw rateLimited(rule.windowSeconds);
  }
}

export async function recentHitCount(bucket: string, windowSeconds: number): Promise<number> {
  const since = new Date(Date.now() - windowSeconds * 1000);
  const [row] = await db
    .select({ hits: sql<number>`count(*)::int` })
    .from(rateLimitHits)
    .where(and(eq(rateLimitHits.bucket, bucket), gte(rateLimitHits.createdAt, since)));

  return row?.hits ?? 0;
}

export async function clearBucket(bucket: string): Promise<void> {
  await db.delete(rateLimitHits).where(eq(rateLimitHits.bucket, bucket));
}

async function cleanupExpiredHits(): Promise<void> {
  await db.delete(rateLimitHits).where(lt(rateLimitHits.createdAt, new Date(Date.now() - RETENTION_MS)));
}
