import assert from 'node:assert/strict';
import test from 'node:test';

import {
  corsHeaders,
  isAllowedRoute,
  isAuthorized,
  parseOrigins,
  rateLimitFromEnv,
} from '../src/guard.ts';

test('routes: only the two calls the app makes are allowed', () => {
  assert.equal(isAllowedRoute('GET', '/v1/models'), true);
  assert.equal(isAllowedRoute('POST', '/v1/chat/completions'), true);
  assert.equal(isAllowedRoute('POST', '/v1/models'), false);
  assert.equal(isAllowedRoute('GET', '/v1/chat/completions'), false);
  assert.equal(isAllowedRoute('GET', '/v1/models/'), false);
  assert.equal(isAllowedRoute('POST', '/v1/embeddings'), false);
  assert.equal(isAllowedRoute('GET', '/admin'), false);
});

test('auth: only the exact bearer token passes', () => {
  const token = 'proxy-token-value';
  assert.equal(isAuthorized(`Bearer ${token}`, token), true);
  assert.equal(isAuthorized(`Bearer ${token}x`, token), false);
  assert.equal(isAuthorized('Bearer wrong', token), false);
  assert.equal(isAuthorized(token, token), false);
  assert.equal(isAuthorized('Basic proxy-token-value', token), false);
  assert.equal(isAuthorized(null, token), false);
});

test('auth: an unset token never authorizes anything', () => {
  assert.equal(isAuthorized('Bearer ', ''), false);
  assert.equal(isAuthorized('Bearer anything', ''), false);
});

test('origins: wildcards are dropped, whitespace trimmed', () => {
  assert.deepEqual(parseOrigins(''), []);
  assert.deepEqual(parseOrigins('*'), []);
  assert.deepEqual(parseOrigins(' https://a.example , ,https://b.example '), [
    'https://a.example',
    'https://b.example',
  ]);
});

test('cors: only a listed origin is echoed back', () => {
  const allowed = ['https://a.example'];
  assert.deepEqual(corsHeaders('https://a.example', allowed), {
    'Access-Control-Allow-Origin': 'https://a.example',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  });
  assert.deepEqual(corsHeaders('https://evil.example', allowed), {});
  assert.deepEqual(corsHeaders(null, allowed), {});
  // A native build sends no Origin; it must not receive a permissive header.
  assert.deepEqual(corsHeaders('https://a.example', []), {});
});

test('rate limit: malformed values fall back, huge values clamp', () => {
  assert.equal(rateLimitFromEnv(undefined), 30);
  assert.equal(rateLimitFromEnv(''), 30);
  assert.equal(rateLimitFromEnv('abc'), 30);
  assert.equal(rateLimitFromEnv('0'), 30);
  assert.equal(rateLimitFromEnv('-5'), 30);
  assert.equal(rateLimitFromEnv('10'), 10);
  assert.equal(rateLimitFromEnv('12.9'), 12);
  assert.equal(rateLimitFromEnv('99999'), 1000);
});
