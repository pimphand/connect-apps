import { describe, expect, it } from 'vitest';

import { customerLoginSchema, driverLoginSchema } from '@/schemas/auth';

/**
 * Metadata perangkat pada login harus opsional (klien lama tetap bisa masuk) tetapi
 * tervalidasi saat dikirim — input pengguna tidak boleh langsung masuk ke kolom database.
 */
describe('metadata perangkat pada login', () => {
  it('login tetap valid tanpa metadata perangkat', () => {
    expect(
      customerLoginSchema.safeParse({ email: 'a@b.com', password: 'rahasia' }).success,
    ).toBe(true);
    expect(
      driverLoginSchema.safeParse({ phone: '081298765401', password: 'rahasia' }).success,
    ).toBe(true);
  });

  it('menerima metadata perangkat yang dikirim aplikasi', () => {
    const parsed = driverLoginSchema.parse({
      phone: '081298765401',
      password: 'rahasia',
      device: {
        platform: 'android',
        brand: 'samsung',
        model: 'SM-G991B',
        os_name: 'Android',
        os_version: '14',
        app_version: '1.0.0',
        cpu_cores: 8,
      },
    });

    expect(parsed.device?.model).toBe('SM-G991B');
    expect(parsed.device?.cpu_cores).toBe(8);
  });

  it('mengubah cpu_cores string menjadi angka dan menolak nilai di luar batas', () => {
    const parsed = driverLoginSchema.parse({
      phone: '081298765401',
      password: 'rahasia',
      device: { cpu_cores: '8' },
    });
    expect(parsed.device?.cpu_cores).toBe(8);

    const tooMany = customerLoginSchema.safeParse({
      email: 'a@b.com',
      password: 'rahasia',
      device: { cpu_cores: 999 },
    });
    expect(tooMany.success).toBe(false);
  });

  it('membuang field perangkat yang tidak dikenal, bukan meneruskannya', () => {
    const parsed = customerLoginSchema.parse({
      email: 'a@b.com',
      password: 'rahasia',
      device: { platform: 'android', secret: 'x' },
    });

    expect(parsed.device).not.toHaveProperty('secret');
  });
});
