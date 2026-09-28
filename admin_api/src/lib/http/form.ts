import { withFlash, type FlashKind } from '@/lib/flash';

export type FormValues = Record<string, string>;

/** Form dashboard dikirim sebagai application/x-www-form-urlencoded. */
export async function readForm(request: Request): Promise<FormValues> {
  const form = await request.formData();
  const values: FormValues = {};

  for (const [key, value] of form.entries()) {
    if (typeof value === 'string') values[key] = value;
  }

  return values;
}

export function formRedirect(
  request: Request,
  path: string,
  kind: FlashKind,
  code: string,
): Response {
  return Response.redirect(new URL(withFlash(path, kind, code), request.url), 303);
}
