import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { notFound } from '@/lib/http/errors';
import { ok } from '@/lib/http/envelope';
import { readMultipartFile } from '@/lib/http/upload';
import { storeDriverDocumentUpload } from '@/server/driver.service';
import { isDriverDocumentKind, DRIVER_DOCUMENT_MAX_BYTES } from '@/types/drivers';

export const prerender = false;

/**
 * Unggah satu dokumen driver (`multipart/form-data`, field `document`).
 *
 * Jenis dokumennya ada di **jalur**, bukan di dalam badan multipart: membaca `FormData` dua
 * kali tidak mungkin, dan menaruh `kind` di query/badan akan membuat handler ini harus
 * menyimpan hasil parsing lalu memeriksanya terpisah. Jalur `documents/{kind}` membuat satu
 * permintaan selalu jelas tujuannya.
 *
 * Berkasnya divalidasi dari kepalanya sendiri, dan yang lama dibuang server — klien cukup
 * mengirim yang baru. Unggahan ulang mereset status verifikasi (lihat `storeDriverDocumentUpload`).
 */
export const POST: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const kind = params.kind ?? '';
  if (!isDriverDocumentKind(kind)) throw notFound('Jenis dokumen tidak dikenal.');

  const file = await readMultipartFile(request, 'document', DRIVER_DOCUMENT_MAX_BYTES);

  return ok(
    await storeDriverDocumentUpload({
      driverId: driver.driverId,
      kind,
      bytes: file.bytes,
    }),
  );
};
