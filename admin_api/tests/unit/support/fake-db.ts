/**
 * Basis data tiruan untuk unit test service yang menyentuh `db`.
 *
 * Drizzle membangun query secara berantai (`db.select(...).from(...).where(...).limit(...)`),
 * jadi seluruh rantai itu diganti objek yang bisa di-`await`: setiap query mengambil **satu**
 * hasil dari antrean, berurutan sesuai urutan query di kode yang diuji. Urutannya deterministik
 * dan mudah dibaca di test (`enqueueDbResults(...)`).
 *
 * Batas yang disadari: harness ini memeriksa **alur** kode, bukan SQL-nya. Urutan query yang
 * berubah akan menggeser hasil, jadi setiap penambahan query di fungsi yang diuji harus
 * disertai penyesuaian antrean.
 */

type Resolve = (value: unknown) => void;
type Reject = (reason: unknown) => void;

interface FakeQuery {
  op: 'select' | 'update' | 'insert' | 'delete';
  args: unknown[];
}

/** Nilai yang ditulis lewat `.set(...)` / `.values(...)`, untuk memastikan kolom yang benar diubah. */
interface FakeMutation {
  method: 'set' | 'values';
  args: unknown[];
}

const METHODS = [
  'from',
  'where',
  'orderBy',
  'limit',
  'offset',
  'innerJoin',
  'leftJoin',
  'set',
  'values',
  'returning',
  'groupBy',
  'having',
  'onConflictDoNothing',
  'onConflictDoUpdate',
] as const;

let queue: unknown[] = [];
const queries: FakeQuery[] = [];
const mutations: FakeMutation[] = [];
const whereClauses: unknown[] = [];

function makeThenable(): Record<string, unknown> {
  const chain: Record<string, unknown> = {};

  for (const method of METHODS) {
    chain[method] = (...args: unknown[]) => {
      if (method === 'set' || method === 'values') mutations.push({ method, args });
      // Klausa `where` tidak dieksekusi tiruan ini, tetapi bisa dirender ke SQL untuk
      // memastikan keputusannya (mis. operator `notExists` yang tertukar tidak terlihat
      // dari perilaku, hanya dari SQL-nya).
      if (method === 'where') whereClauses.push(args[0]);
      return chain;
    };
  }

  chain.then = (resolve: Resolve, reject?: Reject) =>
    Promise.resolve(queue.shift()).then(resolve, reject);

  return chain;
}

function record(op: FakeQuery['op'], args: unknown[]): Record<string, unknown> {
  queries.push({ op, args });
  return makeThenable();
}

export const fakeDb = {
  select: (...args: unknown[]) => record('select', args),
  update: (...args: unknown[]) => record('update', args),
  insert: (...args: unknown[]) => record('insert', args),
  delete: (...args: unknown[]) => record('delete', args),
  /**
   * Transaksi di sini hanya **meneruskan**: seluruh klausa di dalamnya memakai antrean yang
   * sama, berurutan. Yang diuji adalah urutan keputusannya, dan untuk itu rollback tidak perlu
   * disimulasikan — kalau kode di dalamnya melempar, errornya tetap naik ke pemanggil.
   */
  transaction: async (fn: (tx: unknown) => Promise<unknown>) => fn(fakeDb),
};

/** Hasil untuk query berikutnya, sesuai urutan eksekusi di kode yang diuji. */
export function enqueueDbResults(...results: unknown[]): void {
  queue.push(...results);
}

/** Query yang sudah dijalankan (op + argumen), untuk memastikan langkah terjadwal terjadi. */
export function fakeDbQueries(): readonly FakeQuery[] {
  return queries;
}

/** Nilai `.set(...)` / `.values(...)` yang sudah dijalankan, untuk memeriksa kolom yang diubah. */
export function fakeDbMutations(): readonly FakeMutation[] {
  return mutations;
}

/** Klausa `where(...)` sesuai urutan pemanggilan — bisa dirender ke SQL (lihat catatan di atas). */
export function fakeDbWhereClauses(): readonly unknown[] {
  return whereClauses;
}

export function resetFakeDb(): void {
  queue = [];
  queries.length = 0;
  mutations.length = 0;
  whereClauses.length = 0;
}
