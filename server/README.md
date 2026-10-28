# ChatterBox AI backend proxy

A Cloudflare Worker that holds the River AI key server-side, so a store build
never ships a provider key and users do not paste their own.

**Deployed instance:** <https://chatterbox-proxy.al3tar66.workers.dev>

It is a transparent pass-through for the two calls the app makes:

| App call | Proxy behaviour |
|---|---|
| `GET /v1/models` | Forwarded with the server-side key |
| `POST /v1/chat/completions` | Forwarded with the server-side key; the response body is streamed back untouched, so SSE deltas keep arriving live |

The app needs **no code change**: set its base URL to `https://chatterbox-proxy.al3tar66.workers.dev/v1` and
the proxy token as the key.

## Deploy

```bash
cd server
npm install

npx wrangler secret put RIVER_API_KEY   # the real River key
npx wrangler secret put PROXY_TOKEN     # any long random string; the app sends this

# Optional: browser origins allowed to call the proxy (comma separated).
# Native builds send no Origin header and are unaffected.
npx wrangler deploy --var ALLOWED_ORIGINS:"https://your.web.app"
```

Then point the app at it:

```bash
flutter build apk --release \
  --dart-define=RIVER_BASE_URL=https://chatterbox-proxy.al3tar66.workers.dev/v1 \
  --dart-define=RIVER_API_KEY=<PROXY_TOKEN>
```

`wrangler deploy` prints the exact URL. Verify the deployment:

```bash
curl -s https://chatterbox-proxy.al3tar66.workers.dev/health                              # {"ok":true}
curl -s -o /dev/null -w '%{http_code}\n' https://chatterbox-proxy.al3tar66.workers.dev/v1/models              # 401
curl -s -H "Authorization: Bearer $PROXY_TOKEN" https://chatterbox-proxy.al3tar66.workers.dev/v1/models       # 200 + model list
```

## What it refuses

- **Any route other than the two above** → 404, before the key is touched. The
  proxy cannot be used as a general relay.
- **A missing or wrong token** → 401. An unset `PROXY_TOKEN` authorizes nothing.
- **An unconfigured deployment** → 503 when either secret is missing.
- **More than `RATE_LIMIT_PER_MINUTE` requests per IP per minute** (default 30)
  → 429 with `Retry-After`.

It never forwards client headers upstream, so the app's token cannot reach the
provider, and nothing is logged: no token, no message body, no URL.

## Limits you should know

- `PROXY_TOKEN` is compiled into the app, so it is extractable. It is a speed
  bump against casual misuse, not authentication. The real controls are the
  per-IP rate limit and the provider-side quota on `RIVER_API_KEY`.
- The rate limiter keeps a counter per IP in a Durable Object. It is per-window
  and in-memory: eviction resets it, which is acceptable for abuse damping but
  is not a billing guard. Put a spending cap on the provider key.
- `ALLOWED_ORIGINS` is deliberately not `*`: a wildcard is dropped at parse time.
- Web is the weakest target: any XSS on the web build can use the proxy while the
  page is open. Native builds are unaffected.

## Develop and test

```bash
cd server
npm install
npm run typecheck
npm test          # node:test over the pure request-policy helpers
npm run dev       # local Worker on http://127.0.0.1:8787
```
