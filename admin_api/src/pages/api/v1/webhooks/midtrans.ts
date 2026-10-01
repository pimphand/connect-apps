import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { isAppError } from '@/lib/http/errors';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { logger } from '@/lib/logging';
import { midtransNotificationSchema } from '@/schemas/driver-money';
import { settleDriverTopUpFromNotification } from '@/server/driver-topup.service';

export const prerender = false;

/**
 * Notifikasi pembayaran dari Midtrans — satu-satunya jalur yang menambah saldo driver dari
 * uang nyata.
 *
 * Alamat yang dipasang di dashboard Midtrans:
 * `https://<host-worker>/api/v1/webhooks/midtrans`
 *
 * Beberapa hal yang disengaja:
 *
 * - **Tanpa bearer token.** Yang mengautentikasi bukan sesi, melainkan `signature_key` di dalam
 *   badan notifikasi (SHA-512 dengan server key). Endpoint ini memang harus bisa dipanggil
 *   siapa saja — yang tidak boleh adalah mempercayai isinya sebelum tanda tangannya diperiksa.
 * - **Selalu 200 kalau sudah diproses** — termasuk `already_settled` dan `ignored`. Midtrans
 *   mengulang kirim sampai menerima 2xx, dan mengulang notifikasi yang sudah benar hanya
 *   membuang kuota. Kegagalan yang **belum** diproses (tanda tangan salah, nominal tidak
 *   cocok) sengaja dibalas non-2xx supaya terlihat di observability dan dicoba lagi.
 * - **`order_id` yang tidak dikenal dibalas 200**, bukan 404: baris niat top up selalu dibuat
 *   sebelum tagihannya, jadi id asing berarti notifikasi itu bukan milik kita (mis. akun
 *   merchant lain). Membalas 404 hanya akan membuat gateway mengirim ulang selamanya.
 */
export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(midtransNotificationSchema, body);

  try {
    const result = await settleDriverTopUpFromNotification({
      orderId: input.order_id,
      statusCode: input.status_code,
      grossAmount: input.gross_amount,
      signatureKey: input.signature_key,
      transactionStatus: input.transaction_status,
      fraudStatus: input.fraud_status,
    });

    logger.info('driver_topup_notification', {
      route: '/api/v1/webhooks/midtrans',
      intent_id: input.order_id,
      transaction_status: input.transaction_status,
      outcome: result.outcome,
      reason: result.reason,
    });

    return ok(result);
  } catch (error) {
    if (isAppError(error) && error.code === 'NOT_FOUND') {
      logger.warn('driver_topup_notification_unknown_intent', {
        route: '/api/v1/webhooks/midtrans',
        intent_id: input.order_id,
        transaction_status: input.transaction_status,
      });

      return ok({ outcome: 'ignored', reason: 'unknown_intent' });
    }

    throw error;
  }
};
