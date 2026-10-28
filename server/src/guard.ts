/// Request-policy helpers with no Worker globals, so they can be unit-tested
/// with `node --test`.

/// Routes the app actually calls. Anything else is refused before the key is
/// touched, so the proxy cannot be used as a general-purpose relay.
const ALLOWED: Readonly<Record<string, ReadonlySet<string>>> = {
  '/v1/models': new Set(['GET']),
  '/v1/chat/completions': new Set(['POST']),
};

export function isAllowedRoute(method: string, pathname: string): boolean {
  const methods = ALLOWED[pathname];
  return methods !== undefined && methods.has(method.toUpperCase());
}

/// Constant-time token comparison, so a wrong token cannot be recovered byte by
/// byte from response timing. A missing or empty configured token never matches.
export function isAuthorized(header: string | null, token: string): boolean {
  if (!token || !header) return false;
  const prefix = 'Bearer ';
  if (!header.startsWith(prefix)) return false;
  const provided = header.slice(prefix.length);
  if (provided.length !== token.length) return false;
  let diff = 0;
  for (let i = 0; i < token.length; i += 1) {
    diff |= provided.charCodeAt(i) ^ token.charCodeAt(i);
  }
  return diff === 0;
}

/// Splits the configured origin list. A `*` is dropped on purpose: a typo must
/// not turn the proxy into a CORS-open endpoint.
export function parseOrigins(csv: string): string[] {
  return csv
    .split(',')
    .map((origin) => origin.trim())
    .filter((origin) => origin.length > 0 && origin !== '*');
}

export function corsHeaders(
  origin: string | null,
  allowed: string[],
): Record<string, string> {
  if (!origin || !allowed.includes(origin)) return {};
  return {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

/// Requests per IP per minute, clamped to a sane range. A malformed value falls
/// back to the default instead of disabling the limit.
export function rateLimitFromEnv(raw: string | undefined): number {
  const value = Number(raw);
  if (!Number.isFinite(value) || value < 1) return 30;
  return Math.min(1000, Math.floor(value));
}
