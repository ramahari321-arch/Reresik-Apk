'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const admin = require('firebase-admin');
const { configuration, createHandler } = require('./server');

test('live emulator: upload/read, GCS tokenless metadata, denied Firebase metadata', {
  skip: process.env.RERESIK_PHOTO_INTEGRATION !== 'true' && 'Set RERESIK_PHOTO_INTEGRATION=true with running Auth/Firestore/Storage emulators',
}, async () => {
  const projectId = configuration(process.env);
  const bucketName = process.env.RERESIK_PHOTO_BUCKET;
  assert.match(bucketName || '', /^demo-[a-z0-9-]+\.[a-z0-9.-]+$/);
  const app = admin.initializeApp({ projectId, storageBucket: bucketName }, `photo-integration-${Date.now()}`);
  const auth = app.auth();
  const bucket = app.storage().bucket();
  const firestore = app.firestore();
  const uid = `photo${Date.now()}`;
  const reportId = `${uid}_abcdefghijklmnopqrst`;
  const path = `reports/${uid}/${reportId}/before.jpg`;
  const bytes = Buffer.from('ffd8ffe000104a46494600010100000100010000ffc0000b080001000101011100ffda0008010100003f0000ffd9', 'hex');
  const user = await auth.createUser({ uid, email: `${uid}@example.invalid`, password: 'Password123!' });
  const signup = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: user.email, password: 'Password123!', returnSecureToken: true }),
  });
   assert.equal(signup.status, 200, 'emulator sign-in');
  const token = (await signup.json()).idToken;
  const server = http.createServer(createHandler({ auth, firestore, bucket }));
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const url = `http://127.0.0.1:${server.address().port}/v1/reports/${uid}/${reportId}/before`;
  try {
    const upload = await fetch(url, { method: 'PUT', headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'image/jpeg' }, body: bytes });
    assert.equal(upload.status, 204, await upload.text());
    const [metadata] = await bucket.file(path).getMetadata();
    assert.equal(metadata.metadata?.firebaseStorageDownloadTokens, undefined);
    const denied = await fetch(`http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}/v0/b/${bucketName}/o/${encodeURIComponent(path)}`, {
      headers: { Authorization: `Firebase ${token}` },
    });
    assert.equal(denied.status, 403, await denied.text());
    const [afterDenial] = await bucket.file(path).getMetadata();
    assert.equal(afterDenial.metadata?.firebaseStorageDownloadTokens, undefined);
    await firestore.doc(`reports/${reportId}`).set({ uid, photoPath: path, status: 'Dilaporkan' });
    const read = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
    assert.equal(read.status, 200, 'owner photo GET');
    assert.deepEqual(Buffer.from(await read.arrayBuffer()), bytes);
    const [afterRead] = await bucket.file(path).getMetadata();
    assert.equal(afterRead.metadata?.firebaseStorageDownloadTokens, undefined);
  } finally {
    await new Promise((resolve) => server.close(resolve));
    await app.delete();
  }
});
