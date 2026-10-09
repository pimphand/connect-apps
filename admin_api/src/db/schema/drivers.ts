import {
  boolean,
  doublePrecision,
  index,
  integer,
  pgEnum,
  pgTable,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';

import { staffUsers, users } from './users';

export const driverStatus = pgEnum('driver_status', ['pending', 'active', 'suspended']);
export const driverDocumentKind = pgEnum('driver_document_kind', ['ktp', 'sim', 'stnk']);

export const drivers = pgTable(
  'drivers',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    userId: uuid('user_id').references(() => users.id, { onDelete: 'set null' }),
    name: text('name').notNull(),
    phone: text('phone').notNull(),
    /**
     * Hash PBKDF2 (format `pbkdf2-sha256$...`, lihat src/lib/auth/password.ts) untuk
     * login aplikasi driver. Nullable karena baris lama dibuat sebelum ada auth driver.
     */
    passwordHash: text('password_hash'),
    /**
     * `sub` akun Google yang menautkan dirinya ke baris ini — kunci masuk lewat
     * `POST /api/v1/driver/auth/google`. Nullable karena hanya terisi untuk driver yang
     * pernah masuk lewat Google; nomor telepon tetap identitas utama.
     */
    googleSub: text('google_sub'),
    /**
     * Alamat email dari akun Google (hanya terisi saat masuk lewat Google). Disimpan untuk
     * identitas & tampilan admin — driver yang mendaftar lewat telepon tidak memilikinya.
     */
    email: text('email'),
    vehicleType: text('vehicle_type').notNull(),
    plateNumber: text('plate_number').notNull(),
    /**
     * Foto profil driver di R2. Disimpan sebagai **kunci objek**, bukan URL penuh: alamat
     * publiknya tergantung konfigurasi bucket (`CHAT_IMAGE_PUBLIC_BASE_URL`), dan kunci yang
     * tersimpan membuat bucket boleh dipindah atau alamatnya berubah tanpa memigrasi baris.
     */
    photoKey: text('photo_key'),
    status: driverStatus('status').notNull().default('pending'),
    isOnline: boolean('is_online').notNull().default(false),
    lastLat: doublePrecision('last_lat'),
    lastLng: doublePrecision('last_lng'),
    lastSeenAt: timestamp('last_seen_at', { withTimezone: true }),
    /**
     * Skor perilaku 0–100 dalam **persepuluh** (1000 = 100,0; lihat docs/phase3_rating.md
     * §15.2). Bilangan bulat ×10 supaya penalti 0,5 tetap bulat dan peringkat deterministik.
     */
    scoreX10: integer('score_x10').notNull().default(1_000),
    /** Kapan driver terakhir ditawari order — dipakai untuk rotasi yang adil. */
    lastOfferedAt: timestamp('last_offered_at', { withTimezone: true }),
    offersReceived: integer('offers_received').notNull().default(0),
    offersAccepted: integer('offers_accepted').notNull().default(0),
    deletedAt: timestamp('deleted_at', { withTimezone: true }),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    uniqueIndex('drivers_phone_idx').on(t.phone),
    uniqueIndex('drivers_google_sub_idx').on(t.googleSub),
    uniqueIndex('drivers_email_idx').on(t.email),
    index('drivers_status_idx').on(t.status, t.isOnline),
  ],
);

export const driverDocuments = pgTable(
  'driver_documents',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    driverId: uuid('driver_id')
      .notNull()
      .references(() => drivers.id, { onDelete: 'cascade' }),
    kind: driverDocumentKind('kind').notNull(),
    /**
     * Kunci objek di R2 (atau URL bebas untuk baris lama yang diisi staf).
     *
     * **Sengaja kunci, bukan URL publik.** Isinya KTP/SIM/STNK — kalau ditaruh di alamat publik
     * bucket, siapa pun yang pernah melihat tautannya bisa membuka identitas driver, dan
     * tautan seperti itu tidak pernah kedaluwarsa. Karena itu berkasnya disajikan lewat Worker
     * setelah hak akses diperiksa (`/api/v1/driver/me/documents/{kind}/file` untuk pemiliknya,
     * `/api/v1/admin/drivers/{id}/documents/{kind}/file` untuk staf).
     */
    fileUrl: text('file_url').notNull(),
    verifiedAt: timestamp('verified_at', { withTimezone: true }),
    verifiedBy: uuid('verified_by').references(() => staffUsers.id, { onDelete: 'set null' }),
    rejectionReason: text('rejection_reason'),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    uniqueIndex('driver_documents_driver_kind_idx').on(t.driverId, t.kind),
    index('driver_documents_verified_idx').on(t.verifiedAt),
  ],
);
