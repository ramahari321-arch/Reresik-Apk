'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const { createHandler, configuration, jpeg } = require('./server');

const uid = 'owner';
const id = `${uid}_abcdefghijklmnopqrst`;
const attempt = '12345678901234567890';
const before = `reports/${uid}/${id}/before.jpg`;
const after = `reports/${uid}/${id}/evidence/${attempt}/after.jpg`;
const image = Buffer.from('ffd8ffe000104a46494600010100000100010000ffc0000b080001000101011100ffda0008010100003f0000ffd9', 'hex');

test('startup rejects production and nonlocal emulators', () => {
  assert.throws(() => configuration({}), /requires explicit/);
  assert.throws(() => configuration({ RERESIK_PHOTO_EMULATOR: 'true', GCLOUD_PROJECT: 'real-project' }), /requires explicit/);
});

test('JPEG limit and dimensions enforced', () => {
  assert.equal(jpeg(image), true);
  assert.equal(jpeg(Buffer.concat([image, Buffer.alloc(1024 * 1024)])), false);
  const big = Buffer.from(image); big.writeUInt16BE(1281, 25);
  assert.equal(jpeg(big), false);
});

test('synthetic HTTP auth, immutable bytes, role, current status, tokenless GCS access', async () => {
  const blobs = new Map();
  let review = null;
  let reads = 0;
  let changeOnRead = 0;
  const record = { uid, photoPath: before, status: 'Dilaporkan',
    action: { kind: 'kerja_bakti', scheduledAt: { toDate: () => new Date(0) } },
    cleanupEvidence: null };
  const bucket = { file: (path) => ({
    getMetadata: async () => {
      if (!blobs.has(path)) throw Object.assign(new Error('missing'), { code: 404 });
      return [{ contentType: 'image/jpeg', size: blobs.get(path).length, metadata: {} }];
    },
    download: async () => [blobs.get(path)],
    save: async (bytes, options) => {
      assert.equal(options.preconditionOpts.ifGenerationMatch, 0);
      assert.equal(options.contentType, 'image/jpeg');
      if (blobs.has(path)) throw Object.assign(new Error('exists'), { code: 412 });
      blobs.set(path, Buffer.from(bytes));
    },
  }) };
  const auth = {
    verifyIdToken: async (token, revoked) => {
      assert.equal(revoked, true);
      if (token === 'revoked') throw new Error('revoked');
      return { uid: token };
    },
    getUser: async (userId) => ({ uid: userId, disabled: userId === 'disabled',
      customClaims: { admin: userId === 'admin' } }),
  };
  const server = http.createServer(createHandler({ auth, bucket,
    firestore: { doc: (path) => ({ get: async () => ({ data: () => {
      if (path.includes('/cleanupReviews/')) return review;
      reads++;
      if (reads === changeOnRead) record.status = 'Menunggu Verifikasi';
      return { ...record };
    } }) }) } }));
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const base = `http://127.0.0.1:${server.address().port}/v1/reports/${uid}/${id}`;
  const request = (route, method, token, body) => fetch(`${base}/${route}`, {
    method, headers: { Authorization: `Bearer ${token}`, ...(body ? { 'Content-Type': 'image/jpeg' } : {}) },
    body,
  });
  try {
    assert.equal((await request('before', 'GET', 'revoked')).status, 401);
    assert.equal((await request('before', 'GET', 'disabled')).status, 403);
    assert.equal((await request('before', 'PUT', uid, image)).status, 204);
    assert.equal((await request('before', 'PUT', uid, image)).status, 204);
    assert.equal((await request('before', 'PUT', uid, Buffer.concat([image, Buffer.from([1])]))).status, 422);
    assert.deepEqual(blobs.get(before), image);
    assert.equal((await request('before', 'GET', uid)).status, 200);
    assert.equal((await request('before', 'GET', 'other')).status, 403);
    record.status = 'Aksi Berjalan';
    assert.equal((await request(`after/${attempt}`, 'PUT', uid, image)).status, 204);
    record.cleanupEvidence = { photoPath: after };
    assert.equal((await request(`after/${attempt}`, 'GET', uid)).status, 200);
    record.cleanupEvidence = null;
    record.action = { kind: 'galang_dana' };
    assert.equal((await request(`after/${attempt}`, 'PUT', uid, image)).status, 403);
    record.fundraisingListingId = 'Abcdefghij1234567890';
    record.fundraisingPublishedAt = { toDate: () => new Date(0) };
    assert.equal((await request(`after/${attempt}`, 'PUT', uid, image)).status, 204);
    record.action = { kind: 'kerja_bakti', scheduledAt: { toDate: () => new Date(0) } };
    delete record.fundraisingListingId;
    delete record.fundraisingPublishedAt;
    record.cleanupEvidence = { photoPath: after };
    record.status = 'Bukti Ditolak';
    assert.equal((await request(`after/${attempt}`, 'PUT', uid, image)).status, 403);
    review = { decision: 'rejected', evidence: { photoPath: after }, decidedAt: { toDate: () => new Date(0) } };
    assert.equal((await request(`after/${attempt}`, 'PUT', uid, image)).status, 204);
    record.status = 'Aksi Berjalan';
    record.cleanupEvidence = null;
    const raceAttempt = 'ABCDEFGHIJ0123456789';
    changeOnRead = reads + 3;
    assert.equal((await request(`after/${raceAttempt}`, 'PUT', uid, image)).status, 409);
    assert.equal(blobs.has(`reports/${uid}/${id}/evidence/${raceAttempt}/after.jpg`), false);
    changeOnRead = 0;
    record.status = 'Aksi Berjalan';
    record.cleanupEvidence = { photoPath: after };
    assert.equal((await request(`after/${attempt}`, 'GET', 'admin')).status, 403);
    record.status = 'Menunggu Verifikasi';
    assert.equal((await request(`after/${attempt}`, 'GET', 'admin')).status, 200);
    assert.equal((await request('before', 'GET', 'admin')).status, 200);
    assert.equal((await request(`after/${attempt}`, 'PUT', uid, image)).status, 204);
    record.status = 'Selesai';
    assert.equal((await request('before', 'GET', 'admin')).status, 403);
    assert.equal((await request(`after/${attempt}`, 'GET', 'admin')).status, 403);
    assert.equal((await request(`after/${attempt}`, 'GET', uid)).status, 200);
    assert.equal([...blobs.keys()].every((path) => !path.includes('token')), true);
  } finally { await new Promise((resolve) => server.close(resolve)); }
});
