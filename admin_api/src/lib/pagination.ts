import { z } from 'zod';

export const DEFAULT_PAGE_SIZE = 20;
export const MAX_PAGE_SIZE = 100;

const cursorPayloadSchema = z.object({
  created_at: z.string().min(1),
  id: z.string().uuid(),
});

export type Cursor = z.infer<typeof cursorPayloadSchema>;

export class InvalidCursorError extends Error {
  constructor() {
    super('Cursor tidak valid.');
    this.name = 'InvalidCursorError';
  }
}

export function encodeCursor(cursor: Cursor): string {
  return Buffer.from(JSON.stringify(cursor), 'utf8').toString('base64url');
}

export function decodeCursor(raw: string): Cursor {
  try {
    const parsed = cursorPayloadSchema.safeParse(
      JSON.parse(Buffer.from(raw, 'base64url').toString('utf8')),
    );
    if (!parsed.success) throw new InvalidCursorError();
    return parsed.data;
  } catch {
    throw new InvalidCursorError();
  }
}

export function clampLimit(raw: unknown): number {
  const value = typeof raw === 'string' ? Number.parseInt(raw, 10) : Number(raw);
  if (!Number.isFinite(value)) return DEFAULT_PAGE_SIZE;

  return Math.min(Math.max(Math.trunc(value), 1), MAX_PAGE_SIZE);
}

/** Ambil limit + 1 baris untuk tahu apakah masih ada halaman berikutnya. */
export function buildPage<T extends { id: string; createdAt: Date }>(
  rows: T[],
  limit: number,
): { items: T[]; hasMore: boolean; nextCursor: string | null } {
  const hasMore = rows.length > limit;
  const items = hasMore ? rows.slice(0, limit) : rows;
  const last = items.at(-1);

  return {
    items,
    hasMore,
    nextCursor: hasMore && last ? encodeCursor({ created_at: last.createdAt.toISOString(), id: last.id }) : null,
  };
}
