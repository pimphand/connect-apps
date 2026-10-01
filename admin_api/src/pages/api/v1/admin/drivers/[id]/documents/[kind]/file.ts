import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { notFound } from '@/lib/http/errors';
import { readDriverAsset } from '@/server/driver-asset.service';
import { getDriverDocumentAsset } from '@/server/driver.service';
import { isDriverDocumentKind } from '@/types/drivers';

export const prerender = false;

/**
 * Menyajikan berkas dokumen driver kepada **staf** yang berhak (`driver:read`).
 *
 * Ada sebagai jalur terpisah, bukan memakai jalur pemilik, karena arti jalur pemilik selalu
 * "dokumen saya": staf tidak memegang token driver dan tidak punya dokumen apa pun untuk
 * diminta. Yang menjaga berkas ini tetap tertutup adalah pemeriksaan izin di sini — bukan
 * kerahasiaan jalurnya.
 */
export const GET: APIRoute = async ({ locals, params }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'driver:read');

  const driverId = params.id ?? '';
  const kind = params.kind ?? '';
  if (!isDriverDocumentKind(kind)) throw notFound('Dokumen tidak ditemukan.');

  const asset = await getDriverDocumentAsset({ driverId, kind });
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
