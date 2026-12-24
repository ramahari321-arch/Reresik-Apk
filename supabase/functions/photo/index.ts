import { cert } from 'firebase-admin/app';
import { createPhotoAuth } from './auth.mjs';
import { createFirebaseAdminVerifier } from './firebase-verifier.mjs';
import { createFirestoreReaders } from './firestore.mjs';
import { createGateway } from './gateway.mjs';
import { createNotify } from './notify.mjs';
import { cacheAccessToken, createPush } from './push.mjs';
import { createBrevo, createReset, createResetLimits, createResetLink } from './reset.mjs';
import { createStorage } from './storage.mjs';

const env = {
  FIREBASE_PROJECT_ID: Deno.env.get('FIREBASE_PROJECT_ID') ?? '',
  RERESIK_PHOTO_EMULATOR: Deno.env.get('RERESIK_PHOTO_EMULATOR') ?? '',
  FIREBASE_AUTH_EMULATOR_HOST: Deno.env.get('FIREBASE_AUTH_EMULATOR_HOST') ?? '',
  FIRESTORE_EMULATOR_HOST: Deno.env.get('FIRESTORE_EMULATOR_HOST') ?? '',
  RERESIK_DOCKER_BRIDGE: Deno.env.get('RERESIK_DOCKER_BRIDGE') ?? '',
};

const emulator = env.RERESIK_PHOTO_EMULATOR === 'true';
const credentials = emulator ? undefined : {
  clientEmail: Deno.env.get('FIREBASE_CLIENT_EMAIL'),
  privateKey: Deno.env.get('FIREBASE_PRIVATE_KEY')?.replaceAll('\\n', '\n'),
};
const verifier = await createFirebaseAdminVerifier(env.FIREBASE_PROJECT_ID, { emulator, credentials });
const auth = createPhotoAuth(env, {
  verifyCloud: verifier,
  verifyEmulator: emulator ? verifier : undefined,
});
const readers = createFirestoreReaders({
  project: env.FIREBASE_PROJECT_ID,
  emulatorHost: emulator ? env.FIRESTORE_EMULATOR_HOST : undefined,
});
const storage = createStorage({
  url: Deno.env.get('SUPABASE_URL') ?? '',
  key: (emulator && env.RERESIK_DOCKER_BRIDGE === 'true'
    ? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    : Deno.env.get('RERESIK_STORAGE_SECRET_KEY')) ?? '',
  bucket: Deno.env.get('RERESIK_PHOTO_BUCKET') ?? '',
  allowLoopback: emulator,
  allowDockerKong: emulator && env.RERESIK_DOCKER_BRIDGE === 'true',
});

const allowedOrigins = (Deno.env.get('RERESIK_WEB_ORIGINS') ?? '')
  .split(',').map((origin) => origin.trim()).filter(Boolean);
// FCM has no emulator, so push only exists in cloud mode.
const project = env.FIREBASE_PROJECT_ID;
const accessToken = credentials && cacheAccessToken(() =>
  cert({ projectId: project, ...credentials }).getAccessToken());
const notify = accessToken && createNotify({ ...readers, send: createPush({ project, accessToken }) });
// Optional: without these secrets the app keeps using Firebase's own email.
const brevoKey = Deno.env.get('BREVO_API_KEY');
const emailFrom = Deno.env.get('RERESIK_EMAIL_FROM');
const reset = accessToken && brevoKey && emailFrom ? createReset({
  claim: createResetLimits({ project, accessToken }),
  link: createResetLink({ project, accessToken, page: 'https://reresik.web.app/akun' }),
  deliver: createBrevo({ key: brevoKey, from: emailFrom }),
}) : undefined;
Deno.serve(createGateway({ verify: auth.verify, ...readers, storage, notify, reset, allowedOrigins }));
