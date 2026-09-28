/** Semua nilai uang di sistem ini adalah rupiah utuh (integer). */
export type Rupiah = number;

export function assertRupiah(value: number): Rupiah {
  if (!Number.isInteger(value)) {
    throw new Error(`Nilai uang harus integer rupiah, bukan pecahan (${value}).`);
  }
  return value;
}

const rupiahFormatter = new Intl.NumberFormat('id-ID', {
  maximumFractionDigits: 0,
  minimumFractionDigits: 0,
});

/** 90000 -> "Rp90.000" (tanpa spasi, pemisah ribuan titik). */
export function formatRupiah(value: Rupiah): string {
  const sign = value < 0 ? '-' : '';
  return `${sign}Rp${rupiahFormatter.format(Math.abs(value))}`;
}

/** Input pengguna "90.000" / "Rp90.000" -> 90000. Mengembalikan null kalau bukan angka utuh. */
export function parseRupiah(input: string): Rupiah | null {
  const digits = input.replace(/[^\d-]/g, '');
  if (!digits || digits === '-') return null;

  const value = Number.parseInt(digits, 10);
  return Number.isSafeInteger(value) ? value : null;
}
