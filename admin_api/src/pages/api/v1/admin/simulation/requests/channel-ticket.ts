import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { mintChannelTicket } from '@/realtime/channels';
import { STAFF_REQUESTS_CHANNEL_KEY } from '@/types/realtime';

export const prerender = false;

/**
 * Tiket kanal **feed permintaan** untuk halaman `/simulasi` (sesi cookie staf, bukan token).
 *
 * Kanal ini yang menggantikan penyegaran berkala: begitu penumpang menekan "pesan" di
 * ponselnya, `request.available` sampai ke semua staf yang membuka halaman — dan begitu
 * permintaan diambil atau batal, `request.removed` menghapus kartunya.
 *
 * Tiketnya tetap berumur 60 detik dan hanya berlaku untuk satu kanal (`staff:requests`);
 * URL WebSocket karena itu tidak pernah memuat kredensial berumur panjang.
 */
export const POST: APIRoute = async ({ locals, url }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const ticket = await mintChannelTicket({
    kind: 'staff-requests',
    key: STAFF_REQUESTS_CHANNEL_KEY,
    role: 'staff',
    subjectId: staff.id,
    requestUrl: url,
  });

  return ok(ticket);
};
