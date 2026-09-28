import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getWalletBalance } from '@/server/payment.service';

export const prerender = false;

export const GET: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const balance = await getWalletBalance(user.id);

  return ok([
    {
      id: 'cash',
      name: 'Tunai',
      description: 'Bayar langsung ke driver dengan uang tunai.',
      available: true,
    },
    {
      id: 'connectpay',
      name: 'ConnectPay',
      description: 'Saldo ConnectPay dipotong saat perjalanan selesai.',
      balance,
      available: balance >= 10_000,
    },
  ]);
};
