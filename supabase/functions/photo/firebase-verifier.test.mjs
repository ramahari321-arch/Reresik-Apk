import test from 'node:test';
import assert from 'node:assert/strict';
import { createFirebaseVerifier, createFirebaseAdminVerifier } from './firebase-verifier.mjs';
import { createPhotoAuth } from './auth.mjs';

const project = 'reresik-test';
const valid = { uid: 'member', aud: project, iss: `https://securetoken.google.com/${project}` };

test('cloud cannot initialize without server credentials', async () => {
  await assert.rejects(createFirebaseAdminVerifier(project), /credentials required/i);
});

test('cloud verifies signed token and current Firebase account', async () => {
  let checkedRevocation = false;
  const verifier = createFirebaseVerifier({
    verifyIdToken: async (token, checkRevoked) => {
      assert.equal(token, 'header.payload.signature');
      checkedRevocation = checkRevoked;
      return valid;
    },
    getUser: async (uid) => {
      assert.equal(uid, 'member');
      return { disabled: false, customClaims: { admin: true } };
    },
  });
  const auth = createPhotoAuth({ FIREBASE_PROJECT_ID: project }, { verifyCloud: verifier });
  assert.deepEqual(await auth.verify('header.payload.signature'), { uid: 'member', admin: true });
  assert.equal(checkedRevocation, true);
});

test('cloud refuses wrong project, disabled user and failed verification', async () => {
  for (const claims of [{ ...valid, aud: 'other' }, { ...valid, iss: 'wrong' }]) {
    await assert.rejects(createFirebaseVerifier({
      verifyIdToken: async () => claims,
      getUser: async () => ({ disabled: false }),
    })('a.b.c', project), /project mismatch/);
  }
  await assert.rejects(createFirebaseVerifier({
    verifyIdToken: async () => valid,
    getUser: async () => ({ disabled: true }),
  })('a.b.c', project), /disabled/);
  await assert.rejects(createFirebaseVerifier({
    verifyIdToken: async () => { throw new Error('revoked'); },
  })('a.b.c', project), /revoked/);
});
