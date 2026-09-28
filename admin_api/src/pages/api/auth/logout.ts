import type { APIRoute } from 'astro';

import { clearedSessionCookie, sessionCookieName } from '@/lib/auth/session';
import { readCookie } from '@/lib/http/request';
import { logoutStaff } from '@/server/auth.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, cookies }) => {
  const token = readCookie(request, sessionCookieName());

  if (token) {
    await logoutStaff(token);
  }

  const cleared = clearedSessionCookie();
  cookies.set(cleared.name, '', {
    httpOnly: cleared.httpOnly,
    secure: cleared.secure,
    sameSite: cleared.sameSite,
    path: cleared.path,
    maxAge: 0,
    expires: cleared.expires,
    ...(cleared.domain ? { domain: cleared.domain } : {}),
  });

  return Response.redirect(new URL('/login', request.url), 303);
};
