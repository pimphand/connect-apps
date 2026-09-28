import { signAccessToken } from '../src/lib/auth/jwt';
import { getDriverById } from '../src/server/driver.service';

/**
 * Aplikasi driver belum ada di repo ini, jadi belum ada endpoint login driver.
 * Skrip ini menerbitkan access token ber-audience connect-driver untuk menguji
 * endpoint driver (accept/arrive/start/complete, availability, location).
 * Hapus skrip ini begitu alur auth driver didefinisikan.
 */
async function main(): Promise<void> {
  const driverId = process.argv[2];

  if (!driverId) {
    console.error('Pemakaian: bun run driver:token -- <driver_id>');
    process.exit(1);
  }

  const driver = await getDriverById(driverId);
  const token = await signAccessToken({ subjectId: driver.id, role: 'driver' });

  console.log(`Driver: ${driver.name} (${driver.status})`);
  console.log(`Token: ${token}`);
}

main()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error('Gagal menerbitkan token driver:', error);
    process.exit(1);
  });
