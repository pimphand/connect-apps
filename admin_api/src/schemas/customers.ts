import { z } from 'zod';

import { cursorQuerySchema } from './orders';

export const customerListQuerySchema = cursorQuerySchema.extend({
  status: z.enum(['active', 'blocked']).optional(),
  search: z.string().trim().min(2).max(60).optional(),
});

export const customerBlockSchema = z.object({
  action: z.enum(['block', 'unblock']),
  reason: z.string().trim().min(5, 'Alasan minimal 5 karakter.').max(280).optional(),
});

export type CustomerListQuery = z.infer<typeof customerListQuerySchema>;
