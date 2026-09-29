import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { okList } from '@/lib/http/envelope';
import { listSimulationRequests } from '@/server/request-feed.service';

export const prerender = false;

/**
 * Permintaan perjalanan yang **dikirim penumpang dari aplikasi mobile** dan belum punya
 * driver (`pending`/`searching_driver`).
 *
 * Langkah 1 simulasi mengambil salah satu dari daftar ini — bukan membuat permintaan
 * sendiri — supaya yang diperagakan adalah perjalanan nyata: penumpang di ponselnya ikut
 * melihat driver datang dan perjalanan selesai.
 *
 * Endpoint ini adalah **snapshot**, bukan sumber yang dipanggil berkala: halaman simulasi
 * memanggilnya sekali saat halaman dibuka (dan sekali lagi setiap kanal tersambung ulang),
 * lalu mempercayakan pembaruannya pada kanal feed
 * `POST /admin/simulation/requests/channel-ticket`.
 */
export const GET: APIRoute = async ({ locals, url }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const limit = Number.parseInt(url.searchParams.get('limit') ?? '20', 10);
  const items = await listSimulationRequests(Number.isFinite(limit) ? limit : 20);

  return okList(items, { next_cursor: null, has_more: false });
};
