export type ErrorDetails = Record<string, unknown>;

/**
 * Semua error bisnis adalah AppError dengan `code` SCREAMING_SNAKE yang stabil
 * (klien boleh bercabang pada code, tidak pernah pada message).
 */
export class AppError extends Error {
  constructor(
    readonly code: string,
    readonly status: number,
    message: string,
    readonly details?: ErrorDetails,
  ) {
    super(message);
    this.name = 'AppError';
  }
}

export function isAppError(error: unknown): error is AppError {
  return error instanceof AppError;
}

export const validationError = (details?: ErrorDetails): AppError =>
  new AppError('VALIDATION_ERROR', 400, 'Data yang dikirim tidak lengkap atau tidak valid.', details);

export const unauthorized = (message = 'Sesi tidak valid. Silakan masuk kembali.'): AppError =>
  new AppError('UNAUTHENTICATED', 401, message);

export const forbidden = (message = 'Anda tidak punya izin untuk aksi ini.'): AppError =>
  new AppError('FORBIDDEN', 403, message);

export const notFound = (message = 'Data tidak ditemukan.'): AppError =>
  new AppError('NOT_FOUND', 404, message);

export const conflict = (code: string, message: string, details?: ErrorDetails): AppError =>
  new AppError(code, 409, message, details);

export const businessError = (code: string, message: string, details?: ErrorDetails): AppError =>
  new AppError(code, 422, message, details);

export const rateLimited = (retryAfterSeconds: number): AppError =>
  new AppError('RATE_LIMITED', 429, 'Terlalu banyak permintaan. Coba lagi sebentar lagi.', {
    retry_after_seconds: retryAfterSeconds,
  });
