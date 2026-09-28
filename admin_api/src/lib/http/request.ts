export function getClientIp(request: Request): string {
  const headers = request.headers;
  const forwarded = headers.get('x-forwarded-for');
  if (forwarded) {
    const first = forwarded.split(',')[0]?.trim();
    if (first) return first;
  }

  return (
    headers.get('cf-connecting-ip') ?? headers.get('x-real-ip') ?? headers.get('fly-client-ip') ?? 'unknown'
  );
}

export function getUserAgent(request: Request): string {
  return request.headers.get('user-agent')?.slice(0, 250) ?? 'unknown';
}

export function readCookie(request: Request, name: string): string | null {
  const header = request.headers.get('cookie');
  if (!header) return null;

  for (const part of header.split(';')) {
    const [key, ...rest] = part.trim().split('=');
    if (key === name) return decodeURIComponent(rest.join('='));
  }

  return null;
}
