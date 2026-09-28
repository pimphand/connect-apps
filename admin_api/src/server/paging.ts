import { and, eq, lt, or, type SQL } from 'drizzle-orm';
import type { PgColumn } from 'drizzle-orm/pg-core';

import type { Cursor } from '@/lib/pagination';

/**
 * Cursor dibuat dari pasangan (created_at, id) supaya urutan stabil walau
 * ada baris dengan created_at identik. Tidak memakai OFFSET.
 */
export function cursorCondition(
  createdAt: PgColumn,
  id: PgColumn,
  cursor: Cursor | null,
): SQL | undefined {
  if (!cursor) return undefined;

  const at = new Date(cursor.created_at);
  return or(lt(createdAt, at), and(eq(createdAt, at), lt(id, cursor.id)));
}
