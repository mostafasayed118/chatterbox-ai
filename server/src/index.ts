import {
  corsHeaders,
  isAllowedRoute,
  isAuthorized,
  parseOrigins,
  rateLimitFromEnv,
} from './guard.ts';

export interface Env {
  /// Provider key. Secret; never leaves the Worker.
  RIVER_API_KEY?: string;
  /// Token the app sends as its "API key". Secret.
  PROXY_TOKEN?: string;
  /// Upstream origin, e.g. https://api.river.ai
  RIVER_ORIGIN?: string;
  /// Requests per IP per minute.
  RATE_LIMIT_PER_MINUTE?: string;
  /// Comma-separated browser origins allowed to call the proxy.
  ALLOWED_ORIGINS?: string;
  LIMITER: DurableObjectNamespace;
}

function json(
  status: number,
  body: unknown,
  extra: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
      ...extra,
    },
  });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const cors = corsHeaders(
      request.headers.get('Origin'),
      parseOrigins(env.ALLOWED_ORIGINS ?? ''),
    );

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: cors });
    }
    if (url.pathname === '/health') {
      return json(200, { ok: true }, cors);
    }

    // Fail closed: a half-configured deployment must not forward anything.
    if (!env.RIVER_API_KEY || !env.PROXY_TOKEN) {
      return json(503, { error: 'proxy_not_configured' }, cors);
    }
    if (!isAllowedRoute(request.method, url.pathname)) {
      return json(404, { error: 'not_found' }, cors);
    }
    if (!isAuthorized(request.headers.get('Authorization'), env.PROXY_TOKEN)) {
      return json(401, { error: 'unauthorized' }, {
        ...cors,
        'www-authenticate': 'Bearer',
      });
    }

    const limit = rateLimitFromEnv(env.RATE_LIMIT_PER_MINUTE);
    const clientIp = request.headers.get('CF-Connecting-IP') ?? 'unknown';
    const gate = await env.LIMITER.get(env.LIMITER.idFromName(clientIp)).fetch(
      'https://limiter/check',
      { method: 'POST', headers: { 'x-limit': String(limit) } },
    );
    if (gate.status === 429) {
      return json(429, { error: 'rate_limited' }, {
        ...cors,
        'retry-after': gate.headers.get('retry-after') ?? '60',
      });
    }

    // Only method, path and body are forwarded. Client headers are not relayed,
    // so the app's token can never reach the provider.
    const target = new URL(
      url.pathname + url.search,
      env.RIVER_ORIGIN ?? 'https://api.river.ai',
    );
    const headers = new Headers();
    headers.set('authorization', `Bearer ${env.RIVER_API_KEY}`);
    const accept = request.headers.get('Accept');
    if (accept) headers.set('accept', accept);
    const contentType = request.headers.get('Content-Type');
    if (contentType) headers.set('content-type', contentType);

    let upstream: Response;
    try {
      upstream = await fetch(target, {
        method: request.method,
        headers,
        body:
          request.method === 'GET' || request.method === 'HEAD'
            ? undefined
            : request.body,
      });
    } catch {
      return json(502, { error: 'upstream_unreachable' }, cors);
    }

    // Status and body are passed through untouched: SSE deltas must arrive as
    // they are produced, not buffered.
    const out = new Headers();
    const upstreamType = upstream.headers.get('content-type');
    if (upstreamType) out.set('content-type', upstreamType);
    out.set('cache-control', 'no-store');
    for (const [name, value] of Object.entries(cors)) out.set(name, value);
    return new Response(upstream.body, {
      status: upstream.status,
      headers: out,
    });
  },
} satisfies ExportedHandler<Env>;

/// One counter per client IP. In-memory state is enough: a minute window does
/// not need to survive eviction, and persisting it would grow storage without
/// bound.
export class RateLimiter {
  private windowStart = 0;
  private count = 0;

  constructor(_state: DurableObjectState) {}

  fetch(request: Request): Response {
    const limit = Number(request.headers.get('x-limit')) || 30;
    const windowMs = 60_000;
    const now = Date.now();
    if (now - this.windowStart >= windowMs) {
      this.windowStart = now;
      this.count = 0;
    }
    this.count += 1;
    if (this.count > limit) {
      const retryAfter = Math.max(
        1,
        Math.ceil((this.windowStart + windowMs - now) / 1000),
      );
      return new Response(null, {
        status: 429,
        headers: { 'retry-after': String(retryAfter) },
      });
    }
    return new Response(null, { status: 204 });
  }
}
