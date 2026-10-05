import { describe, expect, it } from 'vitest';

import {
  SERVICE_TYPES,
  canVehicleServeService,
  isOfferableServiceType,
  serviceTypesForVehicle,
  vehicleTypeForService,
} from '@/types/orders';

describe('pencocokan layanan ↔ kendaraan', () => {
  it('memetakan tiap layanan ke satu kendaraan', () => {
    expect(vehicleTypeForService('ojek')).toBe('motor');
    expect(vehicleTypeForService('motor')).toBe('motor');
    expect(vehicleTypeForService('car')).toBe('car');
  });

  it('layanan tak dikenal tidak punya kendaraan dan tidak bisa ditawarkan', () => {
    expect(vehicleTypeForService('pesawat')).toBeNull();
    expect(isOfferableServiceType('pesawat')).toBe(false);
    expect(isOfferableServiceType('car')).toBe(true);
  });

  it('mengembalikan kebalikannya dengan urutan SERVICE_TYPES', () => {
    expect(serviceTypesForVehicle('motor')).toEqual(['ojek', 'motor']);
    expect(serviceTypesForVehicle('car')).toEqual(['car']);
    expect(serviceTypesForVehicle('sepeda')).toEqual([]);
  });

  it('hanya mengizinkan kendaraan yang cocok', () => {
    expect(canVehicleServeService('motor', 'ojek')).toBe(true);
    expect(canVehicleServeService('motor', 'motor')).toBe(true);
    expect(canVehicleServeService('car', 'car')).toBe(true);
    expect(canVehicleServeService('motor', 'car')).toBe(false);
    expect(canVehicleServeService('car', 'motor')).toBe(false);
    expect(canVehicleServeService('motor', 'pesawat')).toBe(false);
  });

  it('setiap SERVICE_TYPES punya kendaraan yang dikenal', () => {
    for (const service of SERVICE_TYPES) {
      expect(vehicleTypeForService(service)).not.toBeNull();
    }
  });
});
