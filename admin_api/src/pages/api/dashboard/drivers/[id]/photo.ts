import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { readMultipartFile } from '@/lib/http/upload';
import { logger } from '@/lib/logging';
import { recordAudit } from '@/server/audit.service';
import { removeDriverPhotoByStaff, setDriverPhotoByStaff } from '@/server/driver.service';
import { DRIVER_PHOTO_MAX_BYTES } from '@/types/drivers';

export const prerender = false;

/**
 * Foto profil driver, ditentukan staf.
 *
 * Kenapa terpisah dari `POST /api/dashboard/drivers/[id]`: aksi di sana dikirim sebagai
 * `application/x-www-form-urlencoded` dan dibaca dengan `readForm()`, sedangkan unggahan
 * berkas datang sebagai `multipart/form-data`. Keduanya memanggil `request.formData()`, dan
 * body hanya boleh dibaca sekali — satu rute yang menangani dua bentuk body berarti salah
 * satunya tidak pernah terbaca. Rute sendiri juga membuat izinnya bisa berbeda.
 *
 * Dua bentuk permintaan, dipilih dari `content-type`-nya:
 * - **multipart** dengan field `photo` → mengganti foto;
 * - **urlencoded** dengan `action=remove` → menghapusnya, aplikasi kembali ke avatar bawaan.
 *
 * Balasannya selalu pengalihan kembali ke halaman driver dengan pesan flash, sama seperti aksi
 * dashboard lain — jadi tidak ada JS yang dibutuhkan dan tetap bekerja lewat form biasa.
 */
export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireStaff(locals);
  const driverId = params.id;
  const redirectTo = `/dashboard/drivers/${driverId}`;

  if (!driverId) return formRedirect(request, '/dashboard/drivers', 'error', 'NOT_FOUND');

  const ip = getClientIp(request);
  const action = 'photo';

  try {
    assertPermission(staff.role, 'driver:update_photo');

    const contentType = (request.headers.get('content-type') ?? '').toLowerCase();

    if (contentType.startsWith('multipart/form-data')) {
      const file = await readMultipartFile(request, 'photo', DRIVER_PHOTO_MAX_BYTES);

      await setDriverPhotoByStaff({ staff, driverId, bytes: file.bytes, ip });

      // Ukuran dan format berkasnya diperiksa di `readMultipartFile` dan `storeDriverPhoto`,
      // jadi sampai di sini berkasnya sudah layak disimpan.
      return formRedirect(request, redirectTo, 'success', 'driver.photo_updated');
    }

    const values = await readForm(request);

    if (values.action === 'remove') {
      await removeDriverPhotoByStaff({ staff, driverId, ip });

      return formRedirect(request, redirectTo, 'success', 'driver.photo_removed');
    }

    return formRedirect(request, redirectTo, 'error', 'VALIDATION_ERROR');
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'driver',
        entityId: driverId,
        after: { action, reason: 'izin ditolak pada aksi foto driver' },
        ip,
      });
    }

    logger.warn('dashboard_action_rejected', {
      route: redirectTo,
      action,
      status: error.status,
      code: error.code,
      actor_type: 'staff',
      actor_id: staff.id,
    });

    return formRedirect(request, redirectTo, 'error', error.code);
  }
};
