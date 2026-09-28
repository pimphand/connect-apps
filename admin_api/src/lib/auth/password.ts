/**
 * Hash password berbasis Web Crypto PBKDF2-HMAC-SHA256.
 *
 * Pengganti @node-rs/argon2: addon native itu tidak bisa jalan di Cloudflare
 * Workers, sedangkan crypto.subtle tersedia di Node maupun Workers (edge).
 * Format: `pbkdf2-sha256$<iterasi>$<salt-b64>$<hash-b64>` — hash argon2 lama
 * yang terlanjur tersimpan tidak cocok dan harus di-reset lewat `db:seed`.
 */

/**
 * Batas workerd (runtime Cloudflare): iterasi PBKDF2 di atas 100.000 melempar
 * NotSupportedError ("iteration counts above 100000 are not supported").
 * Angka 600.000 milik OWASP 2023 tidak bisa dipakai di Workers; 100.000 adalah
 * maksimum yang didukung lintas platform (Node maupun edge) dan tetap dengan
 * salt acak 16 byte per pengguna.
 */
const ITERATIONS = 100_000;
const SALT_BYTES = 16;
const KEY_BYTES = 32;
const ALGO = 'pbkdf2-sha256';

const encoder = new TextEncoder();

function toBase64(bytes: Uint8Array): string {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary);
}

function fromBase64(value: string): Uint8Array {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

async function derive(password: string, salt: Uint8Array, iterations: number): Promise<Uint8Array> {
  const key = await crypto.subtle.importKey('raw', encoder.encode(password), 'PBKDF2', false, [
    'deriveBits',
  ]);
  const bits = await crypto.subtle.deriveBits(
    { name: 'PBKDF2', hash: 'SHA-256', salt: salt as BufferSource, iterations },
    key,
    KEY_BYTES * 8,
  );
  return new Uint8Array(bits);
}

export async function hashPassword(plain: string): Promise<string> {
  const salt = crypto.getRandomValues(new Uint8Array(SALT_BYTES));
  const derived = await derive(plain, salt, ITERATIONS);
  return `${ALGO}$${ITERATIONS}$${toBase64(salt)}$${toBase64(derived)}`;
}

export async function verifyPassword(hashValue: string, plain: string): Promise<boolean> {
  try {
    const [algo, iterationsRaw, saltRaw, expectedRaw] = hashValue.split('$');
    if (algo !== ALGO || !iterationsRaw || !saltRaw || !expectedRaw) return false;

    const iterations = Number(iterationsRaw);
    if (!Number.isSafeInteger(iterations) || iterations < 1) return false;

    const actual = await derive(plain, fromBase64(saltRaw), iterations);
    const expected = fromBase64(expectedRaw);
    if (actual.length !== expected.length) return false;

    // Perbandingan waktu-konstan agar tidak membocorkan panjang kecocokan.
    let diff = 0;
    for (let i = 0; i < actual.length; i += 1) {
      diff |= (actual[i] ?? 0) ^ (expected[i] ?? 0);
    }
    return diff === 0;
  } catch {
    // Hash korup/format lama (argon2/600k) tidak boleh membuat request gagal 500.
    return false;
  }
}
