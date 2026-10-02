/**
 * Keputusan murni satu langkah lanjutan tawaran order (docs/phase3_rating.md §15.3).
 *
 * Dipisah dari `offer-scheduler.service.ts` supaya bisa diuji tanpa database, kanal, maupun
 * waktu nyata — dan supaya cron serta alarm Durable Object benar-benar memakai aturan yang sama.
 */
export type OfferAdvancePlan =
  | { action: 'stop' }
  | { action: 'broadcast' }
  | { action: 'wave'; wave: number };

/**
 * Langkah berikutnya untuk satu order setelah gelombang berjalan habis.
 *
 * - `stop` — order sudah punya driver / dibatalkan, atau masih ada gelombang aktif (satu order
 *   tidak boleh punya dua gelombang berjalan).
 * - `broadcast` — jatah gelombang terarah sudah habis; kembali ke siaran radius.
 * - `wave` — mulai gelombang terarah berikutnya ke driver yang belum pernah ditawari.
 */
export function planOfferAdvance(input: {
  offerable: boolean;
  hasActiveOffer: boolean;
  nextWave: number;
  maxWaves: number;
}): OfferAdvancePlan {
  if (!input.offerable || input.hasActiveOffer) return { action: 'stop' };
  if (input.nextWave > input.maxWaves) return { action: 'broadcast' };
  return { action: 'wave', wave: input.nextWave };
}
