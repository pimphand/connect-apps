import { hash, verify } from '@node-rs/argon2';

/** Parameter minimum sesuai CTX-6; jangan diturunkan. */
const ARGON2_OPTIONS = {
  memoryCost: 19456, // 19 MiB
  timeCost: 2,
  parallelism: 1,
} as const;

export async function hashPassword(plain: string): Promise<string> {
  return hash(plain, ARGON2_OPTIONS);
}

export async function verifyPassword(hashValue: string, plain: string): Promise<boolean> {
  try {
    return await verify(hashValue, plain);
  } catch {
    // Hash korup/format lama tidak boleh membuat request gagal 500.
    return false;
  }
}
