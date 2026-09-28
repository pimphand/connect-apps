import { describe, expect, it } from 'vitest';

import {
  CUSTOMER_AUDIENCE,
  DRIVER_AUDIENCE,
  signAccessToken,
  verifyAccessToken,
} from '@/lib/auth/jwt';
import { hashPassword, verifyPassword } from '@/lib/auth/password';

const SUBJECT_ID = '6f8e4a22-9d5d-4a3a-9c1f-1a2b3c4d5e6f';

describe('isolasi realm token', () => {
  it('menerima token penumpang hanya di audience penumpang', async () => {
    const token = await signAccessToken({ subjectId: SUBJECT_ID, role: 'customer' });

    expect(await verifyAccessToken(token, CUSTOMER_AUDIENCE)).not.toBeNull();
    expect(await verifyAccessToken(token, DRIVER_AUDIENCE)).toBeNull();
  });

  it('menerima token driver hanya di audience driver', async () => {
    const token = await signAccessToken({ subjectId: SUBJECT_ID, role: 'driver' });

    expect(await verifyAccessToken(token, DRIVER_AUDIENCE)).not.toBeNull();
    expect(await verifyAccessToken(token, CUSTOMER_AUDIENCE)).toBeNull();
  });

  it('menolak token dengan tanda tangan berbeda', async () => {
    const token = await signAccessToken({ subjectId: SUBJECT_ID, role: 'customer' });
    const tampered = `${token.slice(0, -2)}xx`;

    expect(await verifyAccessToken(tampered, CUSTOMER_AUDIENCE)).toBeNull();
  });
});

describe('password argon2id', () => {
  it('hash cocok dengan kata sandi asli', async () => {
    const hash = await hashPassword('Rahasia#2026');

    expect(hash.startsWith('pbkdf2-sha256$')).toBe(true);
    expect(await verifyPassword(hash, 'Rahasia#2026')).toBe(true);
    expect(await verifyPassword(hash, 'salah')).toBe(false);
  });

  it('tidak gagal keras saat hash rusak', async () => {
    expect(await verifyPassword('bukan-hash-argon2', 'apa saja')).toBe(false);
  });
});
