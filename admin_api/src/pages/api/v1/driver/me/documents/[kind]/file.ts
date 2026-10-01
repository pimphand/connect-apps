import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { notFound } from '@/lib/http/errors';
import { readDriverAsset } from '@/server/driver-asset.service';
import { getDriverDocumentAsset } from '@/server/driver.service';
import { isDriverDocumentKind } from '@/types/drivers';

export const prerender = false;

/**
 * Menyajikan berkas dokumen kepada **pemiliknya** — cermin dari jalur staf
 * (`/api/v1/admin/drivers/{id}/documents/{kind}/file`).
 *
 * Dokumen (KTP/SIM/STNK) tidak pernah lewat alamat publik bucket: kalau ditaruh di sana,
 * siapa pun yang pernah melihat tautannya bisa membuka identitas driver, selamanya. Jadi
 * isinya hanya keluar dari sini setelah token driver-nya diperiksa — dan driver hanya bisa
 * meminta dokumennya sendiri, karena tidak ada id di jalurnya.
 *
 * `no-store` karena isinya bisa **berubah**: unggahan baru menggantikan berkas lama di jenis
 * yang sama, dan versi lama tidak boleh bertahan di cache peramban.
 */
export const GET: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const kind = params.kind ?? '';
  if (!isDriverDocumentKind(kind)) throw notFound('Dokumen tidak ditemukan.');

  const asset = await getDriverDocumentAsset({ driverId: driver.driverId, kind });
  if (!asset) throw notFound('Dokumen tidak ditemukan.');

  const object = await readDriverAsset(asset.key);
  if (!object) throw notFound('Dokumen tidak ditemukan.');

  return new Response(object.body, {
    status: 200,
    headers: {
      'content-type': asset.mime,
      'content-length': String(object.size),
      'cache-control': 'private, no-store',
    },
  });
};
