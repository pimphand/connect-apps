import { z } from 'zod';

import { cursorQuerySchema } from './orders';

export const paymentListQuerySchema = cursorQuerySchema.extend({
  status: z.enum(['pending', 'paid', 'failed', 'refunded']).optional(),
  method: z.enum(['cash', 'connectpay']).optional(),
});

export const refundSchema = z.object({
  payment_id: z.string().uuid(),
  amount: z.coerce.number().int('Nominal refund harus bilangan bulat rupiah.').positive().nullable().optional(),
  reason: z
    .string()
    .trim()
    .min(5, 'Alasan refund minimal 5 karakter.')
    .max(280, 'Alasan refund maksimal 280 karakter.'),
});

export type PaymentListQuery = z.infer<typeof paymentListQuerySchema>;
