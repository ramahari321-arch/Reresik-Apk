import test from 'node:test';
import assert from 'node:assert/strict';
import { createPhotoAuth } from './auth.mjs';

const cloud = { FIREBASE_PROJECT_ID: 'reresik-live' };
const demo = {
  RERESIK_PHOTO_EMULATOR: 'true',
  FIREBASE_PROJECT_ID: 'demo-reresik',
  FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9099',
  FIRESTORE_EMULATOR_HOST: '127.0.0.1:8080',
};

test('cloud rejects unsigned emulator token before calling verifier', async () => {
  let calls = 0;
  const auth = createPhotoAuth(cloud, { verifyCloud: async () => { calls++; return { uid: 'x' }; } });
  await assert.rejects(auth.verify('header.eyJzdWIiOiJ4In0.'), /signed token required/i);
  assert.equal(calls, 0);
});

test('cloud passes signed token to verifier, fails closed on invalid result', async () => {
  const auth = createPhotoAuth(cloud, { verifyCloud: async (token, project) => {
    assert.equal(token, 'a.b.signature');
    assert.equal(project, 'reresik-live');
    return { uid: 'member' };
  } });
  assert.equal((await auth.verify('a.b.signature')).uid, 'member');
  await assert.rejects(createPhotoAuth(cloud).verify('a.b.signature'), /verifier unavailable/i);
});

test('emulator requires explicit demo project and loopback hosts', async () => {
  assert.throws(() => createPhotoAuth({ ...demo, FIREBASE_PROJECT_ID: 'real-project' }), /demo project/i);
  assert.throws(() => createPhotoAuth({ ...demo, FIRESTORE_EMULATOR_HOST: '192.168.1.2:8080' }), /loopback/i);
  assert.throws(() => createPhotoAuth({ ...demo, RERESIK_PHOTO_EMULATOR: 'false' }), /forbidden in cloud/i);
  const auth = createPhotoAuth(demo, { verifyEmulator: async () => ({ uid: 'member' }) });
  assert.equal((await auth.verify('header.payload.')).uid, 'member');
});

test('Docker host bridge requires explicit local flag and never permits LAN host', () => {
  const bridged = { ...demo, FIREBASE_AUTH_EMULATOR_HOST: 'host.docker.internal:9099',
    FIRESTORE_EMULATOR_HOST: 'host.docker.internal:8080' };
  assert.throws(() => createPhotoAuth(bridged), /loopback/i);
  assert.doesNotThrow(() => createPhotoAuth({ ...bridged, RERESIK_DOCKER_BRIDGE: 'true' }));
  assert.throws(() => createPhotoAuth({ ...bridged, RERESIK_DOCKER_BRIDGE: 'true',
    FIRESTORE_EMULATOR_HOST: '192.168.1.20:8080' }), /loopback/i);
});

test('cloud mode refuses to start with emulator hosts configured', () => {
  for (const name of ['FIREBASE_AUTH_EMULATOR_HOST', 'FIRESTORE_EMULATOR_HOST']) {
    assert.throws(() => createPhotoAuth({ FIREBASE_PROJECT_ID: 'reresik-test', [name]: '127.0.0.1:9099' }),
      /forbidden in cloud/i);
  }
});
