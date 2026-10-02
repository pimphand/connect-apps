import { describe, expect, it } from 'vitest';

import {
  DEFAULT_OFFER_RANKING,
  distanceTier,
  effectiveRating,
  rankOfferCandidates,
  type OfferCandidate,
} from '@/lib/offer-ranking';

function candidate(overrides: Partial<OfferCandidate> & { driverId: string }): OfferCandidate {
  return {
    distanceMeters: 1_000,
    rating: null,
    ratingCount: 0,
    scoreX10: 1_000,
    lastOfferedAt: null,
    ...overrides,
  };
}

describe('distanceTier', () => {
  it('mengelompokkan jarak per lebar tier', () => {
    expect(distanceTier(0, 500)).toBe(0);
    expect(distanceTier(499, 500)).toBe(0);
    expect(distanceTier(500, 500)).toBe(1);
    expect(distanceTier(1_240, 500)).toBe(2);
  });

  it('lebar ≤ 0 diperlakukan sebagai satu tier', () => {
    expect(distanceTier(999, 0)).toBe(0);
    expect(distanceTier(999, -1)).toBe(0);
  });
});

describe('effectiveRating', () => {
  it('memakai prior saat belum ada penilaian', () => {
    expect(effectiveRating(null, 0, 4, 5)).toBe(4);
  });

  it('menahan rating dari jumlah penilaian yang kecil', () => {
    // Satu penilaian bintang 5 dengan prior 4 (bobot 5) → (1·5 + 5·4) / 6.
    expect(effectiveRating(5, 1, 4, 5)).toBeCloseTo(25 / 6, 6);
    // Banyak penilaian bintang 4,9 hampir tidak terpengaruh prior.
    expect(effectiveRating(4.9, 200, 4, 5)).toBeCloseTo(4.878, 3);
  });
});

describe('rankOfferCandidates', () => {
  it('mendahulukan tier jarak terdekat walau ratingnya lebih rendah', () => {
    const ranked = rankOfferCandidates([
      candidate({ driverId: 'jauh', distanceMeters: 900, rating: 5, ratingCount: 100 }),
      candidate({ driverId: 'dekat', distanceMeters: 100, rating: 4, ratingCount: 100 }),
    ]);

    expect(ranked.map((c) => c.driverId)).toEqual(['dekat', 'jauh']);
  });

  it('di dalam tier yang sama, rating efektif tertinggi lebih dulu', () => {
    const ranked = rankOfferCandidates([
      candidate({ driverId: 'biasa', distanceMeters: 120, rating: 4.2, ratingCount: 50 }),
      candidate({ driverId: 'bagus', distanceMeters: 130, rating: 4.9, ratingCount: 50 }),
    ]);

    expect(ranked.map((c) => c.driverId)).toEqual(['bagus', 'biasa']);
  });

  it('saat rating sama, skor tertinggi lebih dulu', () => {
    const ranked = rankOfferCandidates([
      candidate({ driverId: 'skor_rendah', distanceMeters: 100, scoreX10: 900 }),
      candidate({ driverId: 'skor_tinggi', distanceMeters: 100, scoreX10: 1_000 }),
    ]);

    expect(ranked.map((c) => c.driverId)).toEqual(['skor_tinggi', 'skor_rendah']);
  });

  it('saat semua seri, yang paling lama tidak ditawari lebih dulu', () => {
    const ranked = rankOfferCandidates([
      candidate({ driverId: 'baru', lastOfferedAt: new Date('2026-10-01T09:00:00.000Z') }),
      candidate({ driverId: 'lama', lastOfferedAt: new Date('2026-10-01T07:00:00.000Z') }),
      candidate({ driverId: 'belum_pernah', lastOfferedAt: null }),
    ]);

    expect(ranked.map((c) => c.driverId)).toEqual(['belum_pernah', 'lama', 'baru']);
  });

  it('deterministik saat seluruh kunci seri', () => {
    const ranked = rankOfferCandidates([
      candidate({ driverId: 'b' }),
      candidate({ driverId: 'a' }),
      candidate({ driverId: 'c' }),
    ]);

    expect(ranked.map((c) => c.driverId)).toEqual(['a', 'b', 'c']);
  });

  it('memotong hasil ke ukuran gelombang', () => {
    const candidates = ['a', 'b', 'c', 'd'].map((driverId, index) =>
      candidate({ driverId, distanceMeters: index * 100 }),
    );

    const wave = rankOfferCandidates(candidates, DEFAULT_OFFER_RANKING, 3);
    expect(wave.map((c) => c.driverId)).toEqual(['a', 'b', 'c']);
  });
});
