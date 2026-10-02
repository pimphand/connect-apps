import { describe, expect, it } from 'vitest';

import { clampScore, scoreAfterPenalty, scoreAfterRecovery, MAX_SCORE_X10, MIN_SCORE_X10 } from '@/server/offer.service';
import { DEFAULT_OFFER_ALLOCATION } from '@/server/settings.service';

describe('skor driver', () => {
  it('dijepit ke rentang 500–1000', () => {
    expect(clampScore(1_200)).toBe(MAX_SCORE_X10);
    expect(clampScore(100)).toBe(MIN_SCORE_X10);
    expect(clampScore(995)).toBe(995);
  });

  it('penalti diam (0,5) dan menolak (1,0) menurunkan skor', () => {
    // Diam: 100,0 − 0,5 = 99,5; menolak: 100,0 − 1,0 = 99,0.
    expect(scoreAfterPenalty(1_000, 5)).toBe(995);
    expect(scoreAfterPenalty(1_000, 10)).toBe(990);
  });

  it('tidak pernah turun di bawah lantai', () => {
    expect(scoreAfterPenalty(505, 50)).toBe(MIN_SCORE_X10);
  });

  it('pemulihan menaikkan skor dan berhenti di plafon', () => {
    expect(scoreAfterRecovery(990, 5)).toBe(995);
    expect(scoreAfterRecovery(998, 5)).toBe(MAX_SCORE_X10);
  });
});

describe('bawaan parameter alokasi', () => {
  it('sesuai keputusan desain (jendela 15 dtk, K=3, penalti 0,5/1)', () => {
    expect(DEFAULT_OFFER_ALLOCATION.window_seconds).toBe(15);
    expect(DEFAULT_OFFER_ALLOCATION.wave_size).toBe(3);
    expect(DEFAULT_OFFER_ALLOCATION.max_waves).toBe(4);
    expect(DEFAULT_OFFER_ALLOCATION.penalty_silent_x10).toBe(5);
    expect(DEFAULT_OFFER_ALLOCATION.penalty_decline_x10).toBe(10);
    expect(DEFAULT_OFFER_ALLOCATION.distance_tier_meters).toBe(500);
  });
});
