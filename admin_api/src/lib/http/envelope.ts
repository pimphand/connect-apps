import { currentRequestId } from './context';
import { AppError, isAppError } from './errors';

export interface ListMeta {
  next_cursor: string | null;
  has_more: boolean;
}

const JSON_HEADERS: Record<string, string> = {
  'Content-Type': 'application/json; charset=utf-8',
  'Cache-Control': 'no-store',
};

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), { status, headers: JSON_HEADERS });
}

export function ok<T>(data: T, status = 200): Response {
  return json({ data, meta: { request_id: currentRequestId() } }, status);
}

export function okList<T>(items: T[], meta: ListMeta, status = 200): Response {
  return json(
    {
      data: items,
      meta: {
        request_id: currentRequestId(),
        next_cursor: meta.next_cursor,
        has_more: meta.has_more,
      },
    },
    status,
  );
}

export function fail(error: unknown): Response {
  const appError = isAppError(error)
    ? error
    : new AppError('INTERNAL_ERROR', 500, 'Terjadi kesalahan pada server. Coba lagi sebentar lagi.');

  const headers: Record<string, string> = { ...JSON_HEADERS };
  if (appError.status === 429) {
    const retryAfter = appError.details?.retry_after_seconds;
    headers['Retry-After'] = String(typeof retryAfter === 'number' ? retryAfter : 60);
  }

  return new Response(
    JSON.stringify({
      error: {
        code: appError.code,
        message: appError.message,
        details: appError.details ?? {},
      },
      meta: { request_id: currentRequestId() },
    }),
    { status: appError.status, headers },
  );
}

export function noContent(): Response {
  return new Response(null, { status: 204, headers: { 'Cache-Control': 'no-store' } });
}

/** Endpoint yang belum diimplementasikan tetap jujur, bukan 200 kosong. */
export function notImplemented(feature: string): Response {
  return fail(new AppError('NOT_IMPLEMENTED', 501, `${feature} belum tersedia.`));
}
