import test from 'node:test';
import assert from 'node:assert/strict';
import { FirestoreDenied } from './firestore.mjs';
import { createGateway } from './gateway.mjs';
import { createNotify } from './notify.mjs';
import { cacheAccessToken, createPush } from './push.mjs';

const now = Date.parse('2026-12-23T10:00:00Z');
const attempt = 'ABCDEFGHIJKLMNOPQRST';
const reportId = `member_${attempt}`;
const guest = 'g'.repeat(28);
const review = { type: 'review', reportId, attemptId: attempt };
const invite = { type: 'invitation', uid: guest, listingId: attempt };
const admin = { uid: 'boss', admin: true };

function setup(overrides = {}) {
  const sent = [];
  const notify = createNotify({ now: () => now,
    review: async () => ({ decision: 'rejected', adminUid: 'boss', decidedAt: '2026-12-23T09:59:00Z' }),
    invitation: async () => ({ invitedAt: '2026-12-23T09:59:00Z' }),
    send: async (uid, message) => { sent.push([uid, message]); }, ...overrides });
  return { sent, notify };
}

test('confirmed review and invitation reach only their recipient', async () => {
  const { sent, notify } = setup();
  assert.equal(await notify(admin, 't', review), 204);
  assert.equal(await notify({ uid: 'member' }, 't', invite), 204);
  assert.deepEqual(sent.map(([uid, message]) => [uid, message.target]),
    [['member', `report:${reportId}`], [guest, 'invitations']]);
  assert.match(sent[0][1].title, /ditolak/);
});

test('unconfirmed, stale, foreign or malformed events send nothing', async () => {
  const stale = { decision: 'approved', adminUid: 'boss', decidedAt: '2026-12-23T09:00:00Z' };
  for (const [user, event, want, overrides] of [
    [{ uid: 'member' }, review, 403],
    [{ uid: 'other', admin: true }, review, 403],
    [admin, review, 403, { review: async () => undefined }],
    [admin, review, 403, { review: async () => stale }],
    [admin, review, 403, { review: async () => ({ ...stale, decidedAt: undefined }) }],
    [{ uid: 'member' }, invite, 403, { invitation: async () => undefined }],
    [{ uid: guest }, invite, 403],
    [admin, { ...review, reportId: '../x' }, 400],
    [admin, { ...invite, uid: 'a/b' }, 400],
    [admin, { type: 'text', title: 'halo' }, 400],
    [admin, null, 400],
  ]) {
    const { sent, notify } = setup(overrides);
    assert.equal(await notify(user, 't', event), want, JSON.stringify(event));
    assert.equal(sent.length, 0);
  }
});

test('gateway route requires identity, bounds the body and hides denials', async () => {
  const calls = [];
  const gateway = (notify) => createGateway({ notify,
    verify: async (token) => { if (token !== 'ok') throw Error('bad'); return admin; } });
  const post = (handle, { token = 'ok', body = JSON.stringify(review), path = '/photo/v1/notify' } = {}) =>
    handle(new Request(`https://example.test${path}`, { method: 'POST', body,
      headers: { Authorization: `Bearer ${token}` } }));
  const handle = gateway(async (...args) => { calls.push(args); return 204; });
  assert.equal((await post(handle)).status, 204);
  assert.deepEqual(calls, [[admin, 'ok', review]]);
  assert.equal((await post(handle, { token: 'no' })).status, 401);
  assert.equal((await post(handle, { body: 'x'.repeat(1025) })).status, 413);
  assert.equal((await post(handle, { body: '{' })).status, 400);
  assert.equal((await post(handle, { path: '/photo/v1/other' })).status, 405);
  assert.equal((await post(gateway(undefined))).status, 405);
  assert.equal((await post(gateway(async () => { throw new FirestoreDenied('x'); }))).status, 403);
  assert.equal((await post(gateway(async () => { throw Error('x'); }))).status, 503);
  assert.equal(calls.length, 1);
});

test('push goes to every device and removes installations FCM no longer knows', async () => {
  const calls = [];
  const name = (id) => `projects/p/databases/(default)/documents/users/member/devices/${id}`;
  let status = { live: 200, gone: 404 };
  const send = createPush({ project: 'p', accessToken: async () => 'oauth', fetch: async (url, options) => {
    calls.push([options.method ?? 'GET', url]);
    assert.equal(options.headers.Authorization, 'Bearer oauth');
    if (url.includes('fcm.')) return new Response('{}', { status: status[JSON.parse(options.body).message.fid] });
    return Response.json({ documents: ['live', 'gone'].map((fid) => ({ name: name(fid) })) });
  } });
  const message = { title: 'a', body: 'b', tag: 'c', target: 'invitations' };
  await send('member', message);
  assert.deepEqual(calls.filter(([method]) => method === 'DELETE'),
    [['DELETE', `https://firestore.googleapis.com/v1/${name('gone')}`]]);
  status = { live: 500, gone: 200 };
  await assert.rejects(send('member', message), /delivery/);
});

test('service account token is reused until shortly before it expires', async () => {
  let time = 0;
  let fetched = 0;
  const token = cacheAccessToken(async () => ({ access_token: `t${++fetched}`, expires_in: 3600 }), () => time);
  assert.equal(await token(), 't1');
  time = 3_000_000;
  assert.equal(await token(), 't1');
  time = 3_300_000;
  assert.equal(await token(), 't2');
});
