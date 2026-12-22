import test from 'node:test';
import assert from 'node:assert/strict';
import { createFirestoreReaders, FirestoreDenied } from './firestore.mjs';

const id = 'owner_01234567890123456789';
const attempt = 'ABCDEFGHIJKLMNOPQRST';

test('reads report and review over REST with the caller token', async () => {
  const calls = [];
  const readers = createFirestoreReaders({ project: 'demo-test', fetch: async (url, options) => {
    calls.push([url, options.headers.Authorization]);
    return Response.json({ fields: url.includes('cleanupReviews/')
      ? { decision: { stringValue: 'rejected' }, decidedAt: { timestampValue: '2026-12-23T00:00:00Z' } }
      : { uid: { stringValue: 'owner' }, action: { mapValue: { fields: {
        volunteerQuota: { integerValue: '5' }, scheduledAt: { timestampValue: '2026-12-22T00:00:00Z' },
        costs: { arrayValue: { values: [{ doubleValue: 1.5 }, { booleanValue: true }, { nullValue: null }] } },
        empty: { arrayValue: {} } } } } } });
  } });
  assert.deepEqual(await readers.report(id, 'token'), { uid: 'owner', action: {
    volunteerQuota: 5, scheduledAt: '2026-12-22T00:00:00Z', costs: [1.5, true, null], empty: [] } });
  assert.equal((await readers.review(id, attempt, 'token')).decidedAt, '2026-12-23T00:00:00Z');
  const base = 'https://firestore.googleapis.com/v1/projects/demo-test/databases/(default)/documents';
  assert.deepEqual(calls, [
    [`${base}/reports/${id}`, 'Bearer token'],
    [`${base}/reports/${id}/cleanupReviews/${attempt}`, 'Bearer token'],
  ]);
  await assert.rejects(readers.report('../other', 'token'), /invalid/i);
});

test('field order does not change the decoded report', async () => {
  const entries = [['a', { stringValue: '1' }], ['b', { stringValue: '2' }]];
  const read = (list) => createFirestoreReaders({ project: 'demo-test',
    fetch: async () => Response.json({ fields: Object.fromEntries(list) }) }).report(id, 'token');
  assert.equal(JSON.stringify(await read(entries)), JSON.stringify(await read([...entries].reverse())));
});

test('missing is undefined; denied and failed reads fail closed', async () => {
  const read = (status) => createFirestoreReaders({ project: 'demo-test',
    fetch: async () => new Response('{}', { status }) }).report(id, 'token');
  assert.equal(await read(404), undefined);
  await assert.rejects(read(403), FirestoreDenied);
  await assert.rejects(read(500), /500/);
});

test('stalled Firestore read is aborted', async () => {
  const keepAlive = setTimeout(() => {}, 5000);
  try {
    await assert.rejects(createFirestoreReaders({ project: 'demo-test', timeoutMs: 20,
      fetch: (_, { signal }) => new Promise((_, reject) =>
        signal.addEventListener('abort', () => reject(signal.reason))) }).report(id, 'token'), /timeout/i);
  } finally { clearTimeout(keepAlive); }
});
