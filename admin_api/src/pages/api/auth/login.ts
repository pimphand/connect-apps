import type { APIRoute } from 'astro';

import { sessionCookie } from '@/lib/auth/session';
import { isAppError } from '@/lib/http/errors';
import { getClientIp, getUserAgent } from '@/lib/http/request';
import { flashCookie } from '@/lib/flash';
import { logger } from '@/lib/logging';
import { loginStaff } from '@/server/auth.service';

export const prerender = false;

/** Redirect kembali ke /login sambil menitipkan pesan error lewat cookie sekali-tampil. */
function loginErrorRedirect(request: Request, code: string): Response {
  const secure = new URL(request.url).protocol === 'https:';

  return new Response(null, {
    status: 303,
    headers: {
      Location: new URL('/login', request.url).toString(),
      'Set-Cookie': flashCookie('error', code, secure),
    },
  });
}

export const POST: APIRoute = async ({ request, cookies }) => {
  const form = await request.formData();
  const email = String(form.get('email') ?? '').trim();
  const password = String(form.get('password') ?? '');
  const nextParam = String(form.get('next') ?? '/dashboard');
  const next = nextParam.startsWith('/') && !nextParam.startsWith('//') ? nextParam : '/dashboard';

  if (!email || !password) {
    return loginErrorRedirect(request, 'VALIDATION_ERROR');
  }

  try {
    const result = await loginStaff({
      email,
      password,
      ip: getClientIp(request),
      userAgent: getUserAgent(request),
    });

    const cookie = sessionCookie(result.token, result.expiresAt);
    cookies.set(cookie.name, cookie.value, {
      httpOnly: cookie.httpOnly,
      secure: cookie.secure,
      sameSite: cookie.sameSite,
      path: cookie.path,
      expires: cookie.expires,
      maxAge: cookie.maxAge,
      ...(cookie.domain ? { domain: cookie.domain } : {}),
    });

    return Response.redirect(new URL(next, request.url), 303);
  } catch (error) {
    if (!isAppError(error)) throw error;

    logger.warn('staff_login_rejected', {
      route: '/api/auth/login',
      status: error.status,
      code: error.code,
    });

    return loginErrorRedirect(request, error.code);
  }
};
