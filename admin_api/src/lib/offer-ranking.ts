/**
 * Peringkat kandidat tawaran order (docs/phase3_rating.md §15.1).
 *
 * Urutannya **jarak → rating → skor**, tetapi jarak dipecah menjadi **tier** supaya rating
 * benar-benar berpengaruh. Urutan jarak mentah membuat rating nyaris tidak pernah menentukan
 * (jarang ada dua driver berjarak persis sama); sebaliknya, menjumlahkan bobot membuat jarak
 * bisa kalah oleh rating sehingga penjemputan jadi lama. Tier adalah jalan tengahnya.
 *
 * Modul ini **murni** — tidak menyentuh database maupun waktu sistem — supaya urutannya bisa
 * diuji tanpa basis data dan tidak ada dua perhitungan yang bisa berbeda.
 */

export interface OfferCandidate {
  driverId: string;
  /** Jarak garis lurus ke titik jemput (meter). */
  distanceMeters: number;
  /** Rata-rata penilaian; `null` = belum ada penilaian. */
  rating: number | null;
  ratingCount: number;
  /** Skor perilaku driver, 0–100 dalam persepuluh (1000 = 100,0). */
  scoreX10: number;
  /** Kapan driver terakhir ditawari order apa pun; `null` = belum pernah (paling adil). */
  lastOfferedAt: Date | null;
}

export interface OfferRankingOptions {
  /** Lebar satu tingkat jarak (meter). */
  distanceTierMeters: number;
  /** Nilai rating untuk driver tanpa penilaian (mis. 4,0). */
  ratingPrior: number;
  /** Seberapa kuat prior menahan rating dari sedikit penilaian (mis. 5). */
  ratingPriorWeight: number;
}

export const DEFAULT_OFFER_RANKING: OfferRankingOptions = {
  distanceTierMeters: 500,
  ratingPrior: 4,
  ratingPriorWeight: 5,
};

/** Tingkat jarak: `floor(jarak / lebar)`. Lebar ≤ 0 diperlakukan sebagai satu tier. */
export function distanceTier(distanceMeters: number, tierMeters: number): number {
  if (tierMeters <= 0) return 0;
  return Math.floor(distanceMeters / tierMeters);
}

/**
 * Rating efektif dengan prior Bayesian: `(n·rata + m·prior) / (n + m)`.
 *
 * Tanpa ini, driver dengan satu penilaian bintang 5 akan mengalahkan driver 4,9 dari 200
 * penilaian; dengan ini, jumlah penilaian kecil belum cukup untuk melampaui prior.
 */
export function effectiveRating(
  rating: number | null,
  ratingCount: number,
  prior: number,
  priorWeight: number,
): number {
  const count = Math.max(0, ratingCount);
  const positiveCount = rating === null ? 0 : count;
  const total = positiveCount + Math.max(0, priorWeight);

  if (positiveCount === 0 || rating === null) return prior;

  return (positiveCount * rating + Math.max(0, priorWeight) * prior) / total;
}

/** Pembanding peringkat tawaran. Mengembalikan <0 bila `a` lebih diprioritaskan. */
export function compareOfferCandidates(
  a: OfferCandidate,
  b: OfferCandidate,
  options: OfferRankingOptions,
): number {
  const tierA = distanceTier(a.distanceMeters, options.distanceTierMeters);
  const tierB = distanceTier(b.distanceMeters, options.distanceTierMeters);
  if (tierA !== tierB) return tierA - tierB;

  // Rating efektif dibulatkan ke 4 desimal supaya perbandingan deterministik (float).
  const ratingA = Math.round(
    effectiveRating(a.rating, a.ratingCount, options.ratingPrior, options.ratingPriorWeight) * 10_000,
  );
  const ratingB = Math.round(
    effectiveRating(b.rating, b.ratingCount, options.ratingPrior, options.ratingPriorWeight) * 10_000,
  );
  if (ratingA !== ratingB) return ratingB - ratingA;

  if (a.scoreX10 !== b.scoreX10) return b.scoreX10 - a.scoreX10;

  // Keadilan: yang paling lama tidak ditawari (termasuk yang belum pernah) lebih dulu.
  const offeredA = a.lastOfferedAt?.getTime() ?? 0;
  const offeredB = b.lastOfferedAt?.getTime() ?? 0;
  if (offeredA !== offeredB) return offeredA - offeredB;

  return a.driverId.localeCompare(b.driverId);
}

/** Kandidat terurut dari yang paling diprioritaskan; `limit` memotong gelombang. */
export function rankOfferCandidates(
  candidates: readonly OfferCandidate[],
  options: OfferRankingOptions = DEFAULT_OFFER_RANKING,
  limit?: number,
): OfferCandidate[] {
  const ranked = [...candidates].sort((a, b) => compareOfferCandidates(a, b, options));
  return limit === undefined ? ranked : ranked.slice(0, Math.max(0, limit));
}
