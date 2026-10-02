import { describe, expect, it } from 'vitest';

import { planOfferAdvance } from '@/lib/offer-advance';
import { offerExpiryAt } from '@/server/offer.service';

describe('offerExpiryAt', () => {
  it('menambahkan jendela detik ke waktu tawaran', () => {
    const offeredAt = new Date('2026-10-02T00:00:00.000Z');

    expect(offerExpiryAt(offeredAt, 15).toISOString()).toBe('2026-10-02T00:00:15.000Z');
  });

  it('jendela negatif dijepit ke nol, bukan memundurkan waktu', () => {
    const offeredAt = new Date('2026-10-02T00:00:00.000Z');

    expect(offerExpiryAt(offeredAt, -5).toISOString()).toBe(offeredAt.toISOString());
  });
});

describe('planOfferAdvance', () => {
  const base = { offerable: true, hasActiveOffer: false, nextWave: 1, maxWaves: 4 };

  it('berhenti saat order sudah tidak layak ditawarkan', () => {
    expect(planOfferAdvance({ ...base, offerable: false })).toEqual({ action: 'stop' });
  });

  it('berhenti saat masih ada gelombang aktif', () => {
    // Dua gelombang berjalan untuk satu order dilarang; gelombang lain menunggu alarmnya.
    expect(planOfferAdvance({ ...base, hasActiveOffer: true })).toEqual({ action: 'stop' });
  });

  it('memulai gelombang berikutnya selama jatah belum habis', () => {
    expect(planOfferAdvance({ ...base, nextWave: 2 })).toEqual({ action: 'wave', wave: 2 });
    expect(planOfferAdvance({ ...base, nextWave: 4, maxWaves: 4 })).toEqual({
      action: 'wave',
      wave: 4,
    });
  });

  it('jatuh ke siaran radius setelah gelombang terakhir', () => {
    expect(planOfferAdvance({ ...base, nextWave: 5, maxWaves: 4 })).toEqual({
      action: 'broadcast',
    });
  });
});
