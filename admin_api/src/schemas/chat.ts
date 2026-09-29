import { z } from 'zod';

import { CHAT_MESSAGE_MAX_LENGTH } from '@/types/chat';

import { cursorQuerySchema, optionalQuery } from './orders';

/**
 * Query daftar pesan.
 *
 * `cursor` = halaman **lebih lama** (klien menelusuri ke atas), `after` = pesan yang
 * **lebih baru** dari yang sudah dipegang klien. Dua mode itu menjawab dua kebutuhan
 * berbeda: menggulir riwayat dan menutup celah setelah kanal WebSocket tersambung ulang
 * (lihat docs/chat_api.md). Keduanya opsional — tanpa keduanya, responsnya adalah
 * jendela terbaru.
 */
export const chatListQuerySchema = cursorQuerySchema.extend({
  after: optionalQuery(z.string().uuid('ID pesan tidak valid.')),
});

export const chatSendSchema = z.object({
  body: z
    .string()
    .trim()
    .min(1, 'Pesan tidak boleh kosong.')
    .max(CHAT_MESSAGE_MAX_LENGTH, `Pesan maksimal ${CHAT_MESSAGE_MAX_LENGTH} karakter.`),
});

export type ChatListQuery = z.infer<typeof chatListQuerySchema>;
export type ChatSendBody = z.infer<typeof chatSendSchema>;
