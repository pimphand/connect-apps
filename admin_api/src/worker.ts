import { handle } from '@astrojs/cloudflare/handler';

import { handleChannelRequest, isChannelRequest } from './realtime/channel-route';
import { OrderChannel } from './realtime/order-channel';

/**
 * Entry Worker kustom (dirujuk `main` di wrangler.jsonc).
 *
 * Dua hal yang hanya bisa dikerjakan di sini, bukan di rute Astro:
 * 1. Menangani kanal WebSocket order (`GET /api/v1/orders/{id}/channel`) — respons
 *    upgrade `101` harus diteruskan mentah-mentah.
 * 2. Mengekspor class Durable Object `OrderChannel` supaya bisa di-bind wrangler.
 *
 * Sisanya (halaman dashboard, seluruh REST API, aset statis) diteruskan ke handler
 * bawaan adapter Cloudflare.
 */
export { OrderChannel };

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    if (isChannelRequest(request)) return handleChannelRequest(request, env);

    return handle(request, env, ctx);
  },
} satisfies ExportedHandler<Env>;
