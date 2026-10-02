import { flashCookie, type FlashKind } from '@/lib/flash';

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

/**
 * Redirect 303 sambil menitipkan pesan sekali-tampil lewat cookie.
 *
 * Pesan tidak boleh ikut di URL: kalau ditempel di query string, muat ulang halaman
 * akan menampilkannya lagi seolah aksinya baru saja gagal/berhasil.
 */
export function formRedirect(
  request: Request,
  path: string,
  kind: FlashKind,
  code: string,
): Response {
  const secure = new URL(request.url).protocol === 'https:';

  return new Response(null, {
    status: 303,
    headers: {
      Location: new URL(path, request.url).toString(),
      'Set-Cookie': flashCookie(kind, code, secure),
    },
  });
}
