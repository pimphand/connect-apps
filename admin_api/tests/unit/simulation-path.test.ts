import { describe, expect, it } from 'vitest';

import {
  SIMULATION_ARRIVAL_METERS,
  SIMULATION_REPORT_MS,
  SIMULATION_SPEED_MPS,
  advanceAlongPath,
  pathCumulativeMeters,
  pointAtDistance,
  simulationReportDue,
  simulationStageForStatus,
  simulationStepNumber,
  stageAllowsMovement,
  stageAllowsSettlement,
} from '@/lib/simulation';
import type { OrderStatus } from '@/types/orders';

/** Garis lurus ke arah timur pada satu lintang; jaraknya mudah diperiksa. */
const LINE = [
  { lat: -6.9, lng: 107.6 },
  { lat: -6.9, lng: 107.61 },
];

describe('pergerakan simulasi di sepanjang rute', () => {
  it('menghitung panjang kumulatif polyline', () => {
    const cumulative = pathCumulativeMeters(LINE);

    expect(cumulative[0]).toBe(0);
    // 0,01° bujur pada lintang -6,9° ≈ 1.105 meter.
    expect(cumulative[1]).toBeCloseTo(1_105, 0);
  });

  it('memakai satu titik pertama saat jaraknya nol', () => {
    expect(pointAtDistance(LINE, pathCumulativeMeters(LINE), 0)).toEqual({ lat: -6.9, lng: 107.6 });
  });

  it('tidak pernah melewati ujung rute walau langkahnya berlebih', () => {
    const total = pathCumulativeMeters(LINE)[1] ?? 0;

    // Timer bisa telat satu detik lalu mengirim langkah besar; posisi tetap di ujung rute
    // dan tidak pernah melompat ke luar polyline.
    const overshoot = advanceAlongPath({ points: LINE, traveledMeters: total - 1, meters: 10_000 });

    expect(overshoot.traveled_meters).toBeCloseTo(total, 0);
    expect(overshoot.remaining_meters).toBe(0);
    expect(overshoot.point).toEqual({ lat: -6.9, lng: 107.61 });
    expect(overshoot.arrived).toBe(true);
  });

  it('maju 5 meter per langkah dan menyisakan jarak yang benar', () => {
    const advance = advanceAlongPath({
      points: LINE,
      traveledMeters: 0,
      meters: SIMULATION_SPEED_MPS,
    });

    expect(SIMULATION_SPEED_MPS).toBe(5);
    expect(advance.traveled_meters).toBe(5);
    expect(advance.point.lng).toBeGreaterThan(107.6);
    expect(advance.point.lng).toBeLessThan(107.61);
    expect(advance.arrived).toBe(false);
  });

  it('menandai tiba saat sisa jaraknya tinggal beberapa meter', () => {
    const total = pathCumulativeMeters(LINE)[1] ?? 0;
    const advance = advanceAlongPath({
      points: LINE,
      traveledMeters: total - SIMULATION_ARRIVAL_METERS,
      meters: SIMULATION_SPEED_MPS,
    });

    expect(advance.remaining_meters).toBeLessThanOrEqual(SIMULATION_ARRIVAL_METERS);
    expect(advance.arrived).toBe(true);
  });

  it('jarak tidak berkurang saat langkah nol (dipakai UI untuk membaca sisa)', () => {
    const advance = advanceAlongPath({ points: LINE, traveledMeters: 300, meters: 0 });

    expect(advance.traveled_meters).toBe(300);
    expect(Math.round(advance.remaining_meters)).toBe(
      Math.round((pathCumulativeMeters(LINE)[1] ?? 0) - 300),
    );
  });

  it('aman untuk rute yang belum punya geometri', () => {
    const advance = advanceAlongPath({ points: [], traveledMeters: 0, meters: 5 });

    expect(advance.total_meters).toBe(0);
    expect(advance.arrived).toBe(true);
  });
});

describe('irama laporan posisi simulasi ke server', () => {
  it('belum jatuh tempo sebelum jarak antar laporan terlewati', () => {
    expect(SIMULATION_REPORT_MS).toBe(5_000);

    // 1 detik setelah laporan terakhir: peta penumpang masih segar, tidak perlu kirim lagi.
    expect(simulationReportDue({ nowMs: 1_000, lastReportMs: 0, arrived: false })).toBe(false);
    expect(
      simulationReportDue({ nowMs: SIMULATION_REPORT_MS - 1, lastReportMs: 0, arrived: false }),
    ).toBe(false);
  });

  it('jatuh tempo tepat saat jarak antar laporan tercapai', () => {
    expect(
      simulationReportDue({ nowMs: SIMULATION_REPORT_MS, lastReportMs: 0, arrived: false }),
    ).toBe(true);
    expect(
      simulationReportDue({ nowMs: SIMULATION_REPORT_MS * 3, lastReportMs: SIMULATION_REPORT_MS, arrived: false }),
    ).toBe(true);
  });

  it('selalu melaporkan saat driver tiba walau belum jatuh tempo', () => {
    // Momen tiba yang mengubah status order; kalau ditahan sampai jatuh tempo, penumpang
    // melihat ikon berhenti beberapa meter sebelum titik jemput.
    expect(simulationReportDue({ nowMs: 0, lastReportMs: 0, arrived: true })).toBe(true);
    expect(simulationReportDue({ nowMs: 1_000, lastReportMs: 0, arrived: true })).toBe(true);
  });
});

describe('tahap & langkah simulasi mengikuti status order', () => {
  const EXPECTED: [OrderStatus, string, number | null][] = [
    ['pending', 'assign', 2],
    ['searching_driver', 'assign', 2],
    ['driver_assigned', 'to_pickup', 3],
    ['driver_arriving', 'to_pickup', 3],
    ['driver_arrived', 'pickup', 4],
    ['trip_started', 'to_drop', 5],
    ['completed', 'settled', 7],
    ['cancelled', 'cancelled', null],
  ];

  it.each(EXPECTED)('status %s → tahap %s (langkah %s)', (status, stage, step) => {
    const resolved = simulationStageForStatus(status);

    expect(resolved).toBe(stage);
    expect(simulationStepNumber(resolved)).toBe(step);
  });

  it('driver hanya bisa digerakkan saat menuju jemput atau tujuan', () => {
    expect(stageAllowsMovement('to_pickup')).toBe(true);
    expect(stageAllowsMovement('to_drop')).toBe(true);
    expect(stageAllowsMovement('assign')).toBe(false);
    expect(stageAllowsMovement('pickup')).toBe(false);
    expect(stageAllowsMovement('settled')).toBe(false);
    expect(stageAllowsMovement('cancelled')).toBe(false);
  });

  it('uang hanya bisa dibukukan saat pengantaran sedang berjalan', () => {
    expect(stageAllowsSettlement('to_drop')).toBe(true);
    expect(stageAllowsSettlement('pickup')).toBe(false);
    expect(stageAllowsSettlement('settled')).toBe(false);
  });
});
