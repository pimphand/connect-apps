import type { z } from 'zod';

import { AppError, validationError } from './errors';

export type FieldErrors = Record<string, string[]>;

/** Zod 3: .flatten() sudah deprecated di v4, jadi petakan issue secara eksplisit. */
export function fieldErrors(error: z.ZodError): FieldErrors {
  const errors: FieldErrors = {};

  for (const issue of error.issues) {
    const field = issue.path.join('.') || '_';
    const bucket = errors[field] ?? [];
    bucket.push(issue.message);
    errors[field] = bucket;
  }

  return errors;
}

export function parseWithSchema<T extends z.ZodTypeAny>(schema: T, input: unknown): z.infer<T> {
  const result = schema.safeParse(input);

  if (!result.success) {
    throw validationError({ fields: fieldErrors(result.error) });
  }

  return result.data;
}

export async function readJsonBody(request: Request, maxBytes = 64 * 1024): Promise<unknown> {
  const declaredLength = Number(request.headers.get('content-length') ?? '0');
  if (declaredLength > maxBytes) {
    throw new AppError('PAYLOAD_TOO_LARGE', 413, 'Ukuran data melebihi batas yang diizinkan.');
  }

  const raw = await request.text();
  if (raw.length > maxBytes) {
    throw new AppError('PAYLOAD_TOO_LARGE', 413, 'Ukuran data melebihi batas yang diizinkan.');
  }

  if (!raw.trim()) return {};

  try {
    return JSON.parse(raw);
  } catch {
    throw new AppError('INVALID_JSON', 400, 'Body request bukan JSON yang valid.');
  }
}

export function readSearchParams(url: URL): Record<string, string | string[]> {
  const output: Record<string, string | string[]> = {};

  for (const key of new Set(url.searchParams.keys())) {
    const values = url.searchParams.getAll(key);
    output[key] = values.length > 1 ? values : (values[0] as string);
  }

  return output;
}
