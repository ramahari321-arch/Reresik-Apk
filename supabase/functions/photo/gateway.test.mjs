import test from 'node:test';
import assert from 'node:assert/strict';
import { FirestoreDenied } from './firestore.mjs';
import { createGateway } from './gateway.mjs';

const id = 'member_01234567890123456789';
const route = `https://example.test/functions/v1/photo/v1/reports/member/${id}/before`;
const forwardedRoute = `https://example.test/v1/reports/member/${id}/before`;
const functionRoute = `https://example.test/photo/v1/reports/member/${id}/before`;
const photo = new Uint8Array([0xff, 0xd8, 0xff, 0xd9]);

test('GET requires identity and document permission, PUT is immutable', async () => {
  const objects = new Map();
  let report;
  const handle = createGateway({
    verify: async (token) => token === 'owner' ? { uid: 'member' } : { uid: 'stranger' },
    report: async () => report,
    storage: {
      read: async (path) => objects.get(path) ?? null,
      create: async (path, bytes) => { if (objects.has(path)) return false; objects.set(path, bytes); return true; },
    },
    validPhoto: () => true,
  });
  const request = (method, token, body) => new Request(route, {
    method, headers: { Authorization: `Bearer ${token}`, ...(body ? { 'Content-Type': 'image/jpeg' } : {}) }, body,
  });
  assert.equal((await handle(request('GET', 'owner'))).status, 404);
  assert.equal((await handle(request('PUT', 'stranger', photo))).status, 403);
  assert.equal((await handle(request('PUT', 'owner', photo))).status, 204);
  report = { uid: 'member', photoPath: `reports/member/${id}/before.jpg`, status: 'Dilaporkan' };
  assert.equal((await handle(request('GET', 'stranger'))).status, 403);
  const fetched = await handle(request('GET', 'owner'));
  assert.equal(fetched.status, 200);
  assert.deepEqual(new Uint8Array(await fetched.arrayBuffer()), photo);
  assert.equal((await handle(request('PUT', 'owner', photo))).status, 204);
  assert.equal((await handle(request('PUT', 'owner', new Uint8Array([1, 2])))).status, 409);
});

test('cloud-like verifier failure and malformed path deny access', async () => {
  const handle = createGateway({ verify: async () => { throw Error('bad token'); }, report: async () => null,
    storage: { read: async () => null, create: async () => false } });
  assert.equal((await handle(new Request(route, { headers: { Authorization: 'Bearer bad' } }))).status, 401);
  assert.equal((await handle(new Request('https://example.test/functions/v1/photo/unknown'))).status, 401);
});

test('Edge forwarded URL without Function prefix matches report path', async () => {
  const handle = createGateway({ verify: async () => ({ uid: 'member' }), report: async () => null,
    storage: { read: async () => null, create: async () => true }, validPhoto: () => true });
  const response = await handle(new Request(forwardedRoute, { method: 'PUT',
    headers: { Authorization: 'Bearer test', 'Content-Type': 'image/jpeg' }, body: photo }));
  assert.equal(response.status, 204);
});

test('Edge forwarded URL with Function prefix matches report path', async () => {
  const handle = createGateway({ verify: async () => ({ uid: 'member' }), report: async () => null,
    storage: { read: async () => null, create: async () => true }, validPhoto: () => true });
  const response = await handle(new Request(route, { method: 'PUT',
    headers: { Authorization: 'Bearer test', 'Content-Type': 'image/jpeg' }, body: photo }));
  assert.equal(response.status, 204);
});

test('Edge forwarded URL with function name matches report path', async () => {
  const handle = createGateway({ verify: async () => ({ uid: 'member' }), report: async () => null,
    storage: { read: async () => null, create: async () => true }, validPhoto: () => true });
  const response = await handle(new Request(functionRoute, { method: 'PUT',
    headers: { Authorization: 'Bearer test', 'Content-Type': 'image/jpeg' }, body: photo }));
  assert.equal(response.status, 204);
});

test('browser preflight permits configured origin only and never reflects others', async () => {
  const handle = createGateway({ verify: async () => { throw Error('must not verify preflight'); },
    report: async () => null, storage: { read: async () => null, create: async () => false },
    allowedOrigins: ['https://reresik.example'] });
  const preflight = (origin) => handle(new Request(route, { method: 'OPTIONS', headers: {
    Origin: origin, 'Access-Control-Request-Method': 'PUT',
    'Access-Control-Request-Headers': 'authorization,content-type',
  } }));
  const allowed = await preflight('https://reresik.example');
  assert.equal(allowed.status, 204);
  assert.equal(allowed.headers.get('Access-Control-Allow-Origin'), 'https://reresik.example');
  assert.match(allowed.headers.get('Access-Control-Allow-Headers'), /Authorization/);
  const denied = await handle(new Request(route, { headers: {
    Origin: 'https://reresik.example', Authorization: 'Bearer invalid',
  } }));
  assert.equal(denied.status, 401);
  assert.equal(denied.headers.get('Access-Control-Allow-Origin'), 'https://reresik.example');
  assert.equal((await preflight('https://evil.example')).status, 403);
  assert.equal((await handle(new Request(route, { headers: { Origin: 'https://evil.example' } }))).status, 403);
});

test('campaign publication and work party schedule gate evidence; rejected proof needs receipt and new attempt', async () => {
  let now = Date.parse('2026-12-23T12:00:00Z');
  const objects = new Map();
  const attempt = 'ABCDEFGHIJKLMNOPQRST';
  const next = 'QRSTUVWXYZABCDEFGHIJ';
  const evidence = (value) => `reports/member/${id}/evidence/${value}/after.jpg`;
  const url = (value) => route.replace('/before', `/after/${value}`);
  let doc = { uid: 'member', action: { kind: 'galang_dana' }, fundraisingListingId: attempt,
    fundraisingPublishedAt: new Date(now + 1000), status: 'Aksi Berjalan' };
  let receipt = null;
  const handle = createGateway({ verify: async () => ({ uid: 'member' }),
    report: async () => doc, review: async () => receipt, now: () => now,
    storage: { read: async (path) => objects.get(path) ?? null,
      create: async (path, bytes) => { if (objects.has(path)) return false; objects.set(path, bytes); return true; } },
    validPhoto: () => true });
  const put = (value) => handle(new Request(url(value), { method: 'PUT',
    headers: { Authorization: 'Bearer owner', 'Content-Type': 'image/jpeg' }, body: photo }));
  assert.equal((await put(attempt)).status, 403);
  now += 2000;
  assert.equal((await put(attempt)).status, 204);
  doc = { ...doc, status: 'Bukti Ditolak', cleanupEvidence: { photoPath: evidence(attempt) } };
  assert.equal((await put(next)).status, 403);
  receipt = { decision: 'rejected', evidence: { photoPath: evidence(attempt) }, decidedAt: new Date(now) };
  assert.equal((await put(attempt)).status, 204);
  assert.equal((await put(next)).status, 204);
  doc = { uid: 'member', action: { kind: 'kerja_bakti', scheduledAt: new Date(now + 1000) }, status: 'Aksi Berjalan' };
  assert.equal((await put('12345678901234567890')).status, 403);
  now += 2000;
  assert.equal((await put('12345678901234567890')).status, 204);
});

test('report denied by Firestore rules is 403, not a service failure', async () => {
  const handle = createGateway({ verify: async () => ({ uid: 'admin', admin: true }),
    report: async (_, token) => { assert.equal(token, 'signed'); throw new FirestoreDenied(); },
    storage: { read: async () => null, create: async () => false } });
  const response = await handle(new Request(route, { headers: { Authorization: 'Bearer signed' } }));
  assert.equal(response.status, 403);
});

test('refused upload is drained before responding, up to a bounded size', async () => {
  const handle = createGateway({ verify: async () => { throw Error('bad token'); }, report: async () => null,
    storage: { read: async () => null, create: async () => false } });
  const chunk = new Uint8Array(256 * 1024);
  const send = async (chunks) => {
    const seen = { pulled: 0, closed: false, cancelled: false };
    const body = new ReadableStream({
      pull(controller) {
        if (seen.pulled === chunks) { seen.closed = true; controller.close(); return; }
        seen.pulled++;
        controller.enqueue(chunk);
      },
      cancel() { seen.cancelled = true; },
    });
    const response = await handle(new Request(route, { method: 'PUT', body, duplex: 'half',
      headers: { Authorization: 'Bearer forged', 'Content-Type': 'image/jpeg' } }));
    assert.equal(response.status, 401);
    return seen;
  };
  assert.equal((await send(4)).closed, true);
  const huge = await send(1000);
  assert.equal(huge.cancelled, true);
  assert.ok(huge.pulled < 12);
});
