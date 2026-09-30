import { eq } from 'drizzle-orm';

import { db } from '@/db/client';
import { drivers, orderMessages } from '@/db/schema';
import { logger } from '@/lib/logging';
import { publishOrderEvent } from '@/realtime/publish';
import { toChatMessageDTO, type OrderMessageRow } from './dto';

/**
 * Pesan yang dikirim driver **otomatis** begitu ia menerima order.
 *
 * Ini pesan pertama yang dilihat penumpang setelah dapat driver, dan gunanya menutup celah
 * paling menegangkan di alur order: penumpang sudah lihat driver, tapi tidak tahu apakah
 * drivernya benar-benar berangkat. Satu kalimat dari driver jauh lebih menenangkan daripada
 * status "Driver ditugaskan" di layar.
 *
 * Aturan alur chat tetap berlaku untuk pesan ini: ia hanya boleh dikirim setelah order
 * punya driver (`documented di docs/chat_api.md` §8), dan itulah tepatnya saat ia dipanggil —
 * jadi tidak ada jalan pesan ini muncul di order tanpa driver.
 */

/** Teks bawaan saat driver belum menyetel pesannya sendiri. */
export const DEFAULT_DRIVER_GREETING = 'saya akan segera datang, terima kasih';

/**
 * Pesan sambutan yang dipakai: setelan driver kalau ada isinya, kalau tidak teks bawaan.
 *
 * Setelan per-driver belum punya kolomnya di skema `drivers` (dan aplikasi driver tempat
 * mengisinya belum ada), jadi fungsi ini untuk sekarang selalu menerima `null` dari
 * `sendDriverGreetingMessage`. Begitu kolomnya ditambahkan — mis. `greeting_message` di
 * `src/db/schema/drivers.ts` + migrasi drizzle — cukup teruskan nilainya dari sana; aturan
 * "kosong berarti pakai bawaan" sudah di sini.
 */
export function driverGreetingText(setting: string | null | undefined): string {
  const custom = setting?.trim();

  return custom ? custom : DEFAULT_DRIVER_GREETING;
}

/**
 * Mengirim pesan sambutan driver ke percakapan order.
 *
 * Sengaja **tidak** memakai `sendOrderMessage` (chat.service): fungsi itu adalah jalur
 * permintaan pengguna — ia memeriksa kepemilikan order, memakan kuota rate limit per
 * pengirim, dan menolak kalau order belum punya driver. Pesan ini lahir dari sistem, tepat
 * setelah kepemilikan order ditetapkan di `orders` dan event `order.status` disiarkan, jadi
 * pemeriksaan itu tidak ada gunanya di sini; yang perlu adalah pesannya tidak pernah
 * menggagalkan aksi ACC-nya sendiri — lihat `try/catch` di bawah.
 */
export async function sendDriverGreetingMessage(input: {
  orderId: string;
  driverId: string;
}): Promise<void> {
  try {
    const [driver] = await db
      .select({ id: drivers.id, name: drivers.name })
      .from(drivers)
      .where(eq(drivers.id, input.driverId))
      .limit(1);

    if (!driver) return;

    const now = new Date();
    const rows = await db
      .insert(orderMessages)
      .values({
        orderId: input.orderId,
        senderRole: 'driver',
        senderId: driver.id,
        body: driverGreetingText(null),
        createdAt: now,
      })
      .returning();

    const row = rows[0] as OrderMessageRow | undefined;
    if (!row) return;

    await publishOrderEvent({
      type: 'chat.message',
      order_id: input.orderId,
      message: toChatMessageDTO(row, driver.name),
      at: now.toISOString(),
    });
  } catch (error) {
    // Order sudah tersimpan dan penumpang sudah menerima `order.status`; gagal mengirim
    // sapaan hanya kehilangan satu kalimat, bukan ordernya. Kegagalan tetap terlihat di log.
    logger.warn('driver_greeting_failed', {
      order_id: input.orderId,
      driver_id: input.driverId,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}
