import { logger } from '@/lib/logging';
import { planOfferAdvance, type OfferAdvancePlan } from '@/lib/offer-advance';
import { scheduleOrderOfferDeadline } from '@/realtime/publish';

import {
  hasActiveOffer,
  isOrderOfferable,
  nextWaveNumber,
  recoverDriverScores,
  sweepExpiredOfferWaves,
  sweepExpiredOffersForOrder,
} from './offer.service';
import {
  broadcastOrderOfferAvailable,
  notifyExpiredOffers,
  startOrderOfferWave,
} from './request-feed.service';
import { getOfferAllocationSettings } from './settings.service';

/**
 * Penjadwal alokasi order.
 *
 * Dipanggil dari **dua** jalur yang memakai keputusan yang sama:
 * 1. **Timer per order** (`advanceOrderOfferFromAlarm`) — dijadwalkan `realtime/publish.ts`
 *    dan berjalan tepat saat jendela tawaran habis (mis. 15 detik), sehingga order cepat
 *    dialihkan ke driver lain.
 * 2. **Penjadwal berkala** (`runOfferScheduler`, tiap menit dari `src/server/main.ts`) —
 *    jaring pengaman kalau timer tidak terpasang (mis. tabel `order_offers` baru dimigrasi)
 *    atau proses sempat restart, sekaligus mengevaluasi order yang tawarannya kedaluwarsa
 *    karena sebab lain.
 *
 * Aturan keputusannya dipisah murni di `@/lib/offer-advance` supaya bisa diuji tanpa database:
 * order yang sudah tidak layak atau yang masih punya tawaran aktif tidak diapa-apakan; setelah
 * gelombang habis, jatuh ke siaran radius (fallback).
 */

export interface OfferAdvance {
  plan: OfferAdvancePlan;
  /** Kapan alarm berikutnya harus berbunyi (epoch ms); `null` = tidak ada tawaran aktif lagi. */
  nextAlarmAt: number | null;
}

/**
 * Menjalankan **satu langkah** tawaran untuk satu order, tanpa mengurus alarm (pemanggil yang
 * menetapkan alarm berikutnya — cron lewat helper publish, alarm DO langsung di storage-nya).
 */
async function advanceOfferWave(orderId: string): Promise<OfferAdvance> {
  const settings = await getOfferAllocationSettings();
  const [offerable, active, nextWave] = await Promise.all([
    isOrderOfferable(orderId),
    hasActiveOffer(orderId),
    nextWaveNumber(orderId),
  ]);

  const plan = planOfferAdvance({
    offerable,
    hasActiveOffer: active,
    nextWave,
    maxWaves: settings.max_waves,
  });

  if (plan.action === 'stop') return { plan, nextAlarmAt: null };

  if (plan.action === 'broadcast') {
    await broadcastOrderOfferAvailable(orderId);
    return { plan, nextAlarmAt: null };
  }

  const result = await startOrderOfferWave(orderId, plan.wave);
  if (result.offered === 0) {
    // Tidak ada kandidat tersisa untuk gelombang terarah: pakai siaran radius, lalu berhenti
    // memakai alarm (siaran tidak punya baris tawaran ber-jendela).
    await broadcastOrderOfferAvailable(orderId);
    return { plan: { action: 'broadcast' }, nextAlarmAt: null };
  }

  return { plan, nextAlarmAt: result.expiresAt?.getTime() ?? null };
}

/**
 * Titik masuk timer per order: tandai tawaran yang habis, beri tahu driver yang tidak
 * merespons supaya kartunya hilang, lalu tawarkan gelombang berikutnya. Mengembalikan waktu
 * alarm berikutnya (`null` = berhenti) supaya pemanggil bisa menjadwalkannya ulang.
 */
export async function advanceOrderOfferFromAlarm(
  orderId: string,
  now = new Date(),
): Promise<number | null> {
  const transitioned = await sweepExpiredOffersForOrder(orderId, now);
  await notifyExpiredOffers(transitioned);

  const { nextAlarmAt } = await advanceOfferWave(orderId);
  return nextAlarmAt;
}

/**
 * Penjadwal berkala (dipanggil tiap menit). Mengembalikan hitungan ringkas untuk log/observabilitas:
 * `expired` (tawaran yang lewat jendela), `advanced` (gelombang berikutnya dimulai),
 * `broadcast` (jatuh ke siaran radius).
 */
export async function runOfferScheduler(now = new Date()): Promise<{
  expired: number;
  advanced: number;
  broadcast: number;
}> {
  const sweep = await sweepExpiredOfferWaves(now);
  await notifyExpiredOffers(sweep.transitioned);

  let advanced = 0;
  let broadcast = 0;

  for (const orderId of sweep.orderIds) {
    try {
      const { plan, nextAlarmAt } = await advanceOfferWave(orderId);
      if (plan.action === 'wave') advanced += 1;
      if (plan.action === 'broadcast') broadcast += 1;
      if (nextAlarmAt !== null) await scheduleOrderOfferDeadline(orderId, nextAlarmAt);
    } catch (error) {
      logger.warn('offer_scheduler_advance_failed', {
        order_id: orderId,
        error: error instanceof Error ? error.message : String(error),
      });
    }
  }

  await recoverDriverScores();

  return { expired: sweep.expired, advanced, broadcast };
}
