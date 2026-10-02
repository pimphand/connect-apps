import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { isAppError } from '@/lib/http/errors';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { logger } from '@/lib/logging';
import { midtransNotificationSchema } from '@/schemas/driver-money';
import { settleCustomerTopUpFromNotification } from '@/server/customer-topup.service';
import { settleDriverTopUpFromNotification } from '@/server/driver-topup.service';
import { settleOrderFromGatewayNotification } from '@/server/payment.service';

export const prerender = false;

interface NotificationInput {
  orderId: string;
  statusCode: string;
  grossAmount: string;
  signatureKey: string;
  transactionStatus: string;
  fraudStatus?: string | undefined;
}

interface Settlement {
  outcome: string;
  reason?: string | undefined;
  balance?: number | undefined;
}

/**
 * Notifikasi pembayaran dari Midtrans — satu-satunya jalur yang menambah saldo dari uang nyata.
 *
 * Satu endpoint melayani **tiga** jenis tagihan: top up driver, top up penumpang, dan pembayaran
 * sebuah order lewat link Midtrans. Ketiganya memakai rumus tanda tangan yang sama, jadi yang
 * membedakan hanya baris tempat `order_id` ditemukan. Pencocokannya berurutan: niat driver,
 * niat penumpang, lalu order. Karena idnya uuid yang **kita** buat, satu id tidak mungkin ada
 * di dua tabel — percobaan berikutnya hanya jalan ketika yang sebelumnya menjawab "bukan milik
 * saya" (`NOT_FOUND`).
 *
 * Order yang notifikasinya cocok akan ditandai **lunas** dan saldo drivernya dikredit (lihat
 * `settleOrderFromGatewayNotification`). Order yang belum pernah dibuatkan link pembayaran
 * sengaja tidak ikut dicocokkan, supaya notifikasi sah untuk transaksi lain tidak bisa dipakai
 * menandai order apa pun lunas.
 *
 * Alamat yang dipasang di dashboard Midtrans:
 * `https://<host-worker>/api/v1/webhooks/midtrans`
 *
 * Beberapa hal yang disengaja:
 *
 * - **Tanpa bearer token.** Yang mengautentikasi bukan sesi, melainkan `signature_key` di dalam
 *   badan notifikasi (SHA-512 dengan server key). Endpoint ini memang harus bisa dipanggil siapa
 *   saja — yang tidak boleh adalah mempercayai isinya sebelum tanda tangannya diperiksa.
 * - **Selalu 200 kalau sudah diproses** — termasuk `already_settled` dan `ignored`. Midtrans
 *   mengulang kirim sampai menerima 2xx, dan mengulang notifikasi yang sudah benar hanya
 *   membuang kuota. Kegagalan yang **belum** diproses (tanda tangan salah, nominal tidak cocok)
 *   sengaja dibalas non-2xx supaya terlihat di observability dan dicoba lagi.
 * - **`order_id` yang tidak dikenal dibalas 200**, bukan 404: baris niat selalu dibuat sebelum
 *   tagihannya, jadi id asing berarti notifikasi itu bukan milik kita (mis. akun merchant lain).
 *   Membalas 404 hanya akan membuat gateway mengirim ulang selamanya.
 */
/**
 * `order_id` kita selalu uuid (id niat atau id order). Dites lebih dulu karena Midtrans juga
 * punya notifikasi **percobaan** dari dashboard dengan id buatan seperti
 * `payment_notif_test_G421715606_…`: meng-query kolom `uuid` dengan teks seperti itu membuat
 * Postgres melempar galat tipe, dan hasilnya `500` — gateway lalu mengulang tanpa henti untuk
 * id yang memang tidak pernah milik kita.
 */
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function settleNotification(
  input: NotificationInput,
): Promise<{ result: Settlement; source: 'driver' | 'customer' | 'order' | 'unknown' }> {
  if (!UUID_PATTERN.test(input.orderId)) {
    return { result: { outcome: 'ignored', reason: 'unknown_intent' }, source: 'unknown' };
  }

  try {
    return { result: await settleDriverTopUpFromNotification(input), source: 'driver' };
  } catch (error) {
    if (!(isAppError(error) && error.code === 'NOT_FOUND')) throw error;
  }

  try {
    return { result: await settleCustomerTopUpFromNotification(input), source: 'customer' };
  } catch (error) {
    if (!(isAppError(error) && error.code === 'NOT_FOUND')) throw error;
  }

  try {
    return { result: await settleOrderFromGatewayNotification(input), source: 'order' };
  } catch (error) {
    if (!(isAppError(error) && error.code === 'NOT_FOUND')) throw error;

    return { result: { outcome: 'ignored', reason: 'unknown_intent' }, source: 'unknown' };
  }
}

export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(midtransNotificationSchema, body);

  const { result, source } = await settleNotification({
    orderId: input.order_id,
    statusCode: input.status_code,
    grossAmount: input.gross_amount,
    signatureKey: input.signature_key,
    transactionStatus: input.transaction_status,
    fraudStatus: input.fraud_status,
  });

  logger.info('topup_notification', {
    route: '/api/v1/webhooks/midtrans',
    source,
    intent_id: input.order_id,
    transaction_status: input.transaction_status,
    outcome: result.outcome,
    reason: result.reason,
  });

  if (source === 'unknown') {
    logger.warn('topup_notification_unknown_intent', {
      route: '/api/v1/webhooks/midtrans',
      intent_id: input.order_id,
      transaction_status: input.transaction_status,
    });
  }

  return ok(result);
};
