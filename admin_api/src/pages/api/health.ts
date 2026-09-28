import type { APIRoute } from 'astro';
import { sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { users } from '@/db/schema';
import { logger } from '@/lib/logging';

export const prerender = false;

const BUILD_VERSION = process.env.BUILD_VERSION ?? 'dev';

export const GET: APIRoute = async () => {
  const startedAt = Date.now();

  try {
    await db.select({ ok: sql<number>`1` }).from(users).limit(1);

    return Response.json({
      status: 'ok',
      database: 'up',
      version: BUILD_VERSION,
      checked_at: new Date().toISOString(),
      latency_ms: Date.now() - startedAt,
    });
  } catch (error) {
    logger.error('health_check_failed', {
      route: '/api/health',
      error: error instanceof Error ? error.message : String(error),
    });

    return Response.json(
      {
        status: 'degraded',
        database: 'down',
        version: BUILD_VERSION,
        checked_at: new Date().toISOString(),
      },
      { status: 503 },
    );
  }
};
