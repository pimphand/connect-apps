import { env } from '@/env';

export type LogLevel = 'debug' | 'info' | 'warn' | 'error';

export interface LogFields {
  request_id?: string;
  route?: string;
  status?: number;
  duration_ms?: number;
  actor_type?: string;
  actor_id?: string;
  method?: string;
  error?: string;
  stack?: string;
  [key: string]: string | number | boolean | undefined;
}

const SENSITIVE_KEYS = new Set([
  'password',
  'password_hash',
  'passwordhash',
  'token',
  'access_token',
  'refresh_token',
  'authorization',
  'cookie',
  'secret',
  'email',
  'phone',
  'address',
  'pickup_address',
  'drop_address',
]);

function redact(fields: LogFields): LogFields {
  const output: LogFields = {};

  for (const [key, value] of Object.entries(fields)) {
    if (value === undefined) continue;
    output[key] = SENSITIVE_KEYS.has(key.toLowerCase()) ? '[redacted]' : value;
  }

  return output;
}

function write(level: LogLevel, message: string, fields: LogFields = {}): void {
  const line = JSON.stringify({
    timestamp: new Date().toISOString(),
    level,
    message,
    env: env.NODE_ENV,
    ...redact(fields),
  });

  // Satu-satunya tempat console dipakai: logger terstruktur.
  if (level === 'error') {
    console.error(line);
    return;
  }
  if (level === 'warn') {
    console.warn(line);
    return;
  }
  console.log(line);
}

export const logger = {
  debug: (message: string, fields?: LogFields) => write('debug', message, fields),
  info: (message: string, fields?: LogFields) => write('info', message, fields),
  warn: (message: string, fields?: LogFields) => write('warn', message, fields),
  error: (message: string, fields?: LogFields) => write('error', message, fields),
};
