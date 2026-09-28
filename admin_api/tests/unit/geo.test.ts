import { describe, expect, it } from 'vitest';

import { distanceMeters } from '@/lib/geo';

describe('jarak perjalanan', () => {
  it('menghasilkan 0 untuk titik yang sama', () => {
    expect(distanceMeters({ lat: -6.9, lng: 107.6 }, { lat: -6.9, lng: 107.6 })).toBe(0);
  });

  it('mendekati jarak nyata antar dua titik di Bandung', () => {
    const gedungSate = { lat: -6.902481, lng: 107.618813 };
    const dago = { lat: -6.885028, lng: 107.613608 };

    const meters = distanceMeters(gedungSate, dago);

    expect(meters).toBeGreaterThan(1900);
    expect(meters).toBeLessThan(2200);
    expect(Number.isInteger(meters)).toBe(true);
  });

  it('menolak koordinat di luar rentang', () => {
    expect(() => distanceMeters({ lat: 95, lng: 107 }, { lat: -6.9, lng: 107.6 })).toThrow();
    expect(() => distanceMeters({ lat: -6.9, lng: 200 }, { lat: -6.9, lng: 107.6 })).toThrow();
  });
});
