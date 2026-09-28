import { randomBytes } from 'node:crypto';

import { createStaff } from '../src/server/staff.service';

const ROLES = ['admin', 'ops', 'finance', 'support'] as const;
type Role = (typeof ROLES)[number];

function parseArgs(argv: string[]): Record<string, string> {
  const args: Record<string, string> = {};

  for (let index = 0; index < argv.length; index += 1) {
    const token = argv[index];
    if (!token?.startsWith('--')) continue;

    const key = token.slice(2);
    const value = argv[index + 1];
    if (value && !value.startsWith('--')) {
      args[key] = value;
      index += 1;
    }
  }

  return args;
}

async function main(): Promise<void> {
  const args = parseArgs(process.argv.slice(2));
  const name = args.name;
  const email = args.email;
  const role = args.role as Role | undefined;
  const password = args.password ?? process.env.STAFF_PASSWORD ?? randomBytes(12).toString('base64url');

  if (!name || !email || !role) {
    console.error(
      'Pemakaian: bun run staff:create -- --name "Nama" --email nama@connect.id --role admin [--password "rahasia"]',
    );
    process.exit(1);
  }

  if (!ROLES.includes(role)) {
    console.error(`Role harus salah satu dari: ${ROLES.join(', ')}`);
    process.exit(1);
  }

  if (password.length < 8) {
    console.error('Kata sandi minimal 8 karakter.');
    process.exit(1);
  }

  const staff = await createStaff({ name, email, role, password });

  console.log(`Akun staff dibuat: ${staff.email} (${staff.role})`);
  if (!args.password && !process.env.STAFF_PASSWORD) {
    console.log(`Kata sandi sementara: ${password}`);
    console.log('Bagikan lewat kanal aman, lalu minta staff menggantinya.');
  }
}

main()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error('Gagal membuat akun staff:', error);
    process.exit(1);
  });
