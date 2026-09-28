import { AsyncLocalStorage } from 'node:async_hooks';
import { randomUUID } from 'node:crypto';

interface RequestStore {
  requestId: string;
}

const storage = new AsyncLocalStorage<RequestStore>();

export function createRequestId(): string {
  return `req_${randomUUID().replace(/-/g, '')}`;
}

/** Dipanggil middleware sekali per request; semua layer di bawahnya membaca id yang sama. */
export function runWithRequestId<T>(requestId: string, callback: () => T): T {
  return storage.run({ requestId }, callback);
}

export function currentRequestId(): string {
  return storage.getStore()?.requestId ?? 'req_unknown';
}
