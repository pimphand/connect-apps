import { z } from 'zod';

import { cursorQuerySchema, optionalQuery } from './orders';

export const customerListQuerySchema = cursorQuerySchema.extend({
  status: optionalQuery(z.enum(['active', 'blocked'])),
  search: optionalQuery(z.string().trim().min(2).max(60)),
});

export const customerBlockSchema = z.object({
  action: z.enum(['block', 'unblock']),
  reason: z.string().trim().min(5, 'Alasan minimal 5 karakter.').max(280).optional(),
});

export type CustomerListQuery = z.infer<typeof customerListQuerySchema>;
