const projectPattern = /^[a-z][a-z0-9-]{2,128}$/;
const loopbackPattern = /^(localhost|127\.0\.0\.1):\d{1,5}$/;

/** Authentication boundary. Inject a verifier that checks signature, issuer,
 * audience, expiry, disabled and revoked accounts in cloud mode. */
export function createPhotoAuth(env, { verifyCloud, verifyEmulator } = {}) {
  const project = env.FIREBASE_PROJECT_ID;
  if (!projectPattern.test(project || '')) throw new Error('Firebase project required');
  const emulator = env.RERESIK_PHOTO_EMULATOR === 'true';
  if (emulator) {
    if (!project.startsWith('demo-')) throw new Error('Emulator requires demo project');
    const local = (host) => loopbackPattern.test(host || '') ||
      (env.RERESIK_DOCKER_BRIDGE === 'true' && /^host\.docker\.internal:\d{1,5}$/.test(host || ''));
    if (!local(env.FIREBASE_AUTH_EMULATOR_HOST) ||
        !local(env.FIRESTORE_EMULATOR_HOST)) {
      throw new Error('Emulator requires loopback hosts');
    }
  } else if (env.FIREBASE_AUTH_EMULATOR_HOST || env.FIRESTORE_EMULATOR_HOST) {
    // Admin SDK accepts unsigned tokens whenever its emulator host is set.
    throw new Error('Emulator hosts forbidden in cloud mode');
  }
  return {
    async verify(token) {
      if (typeof token !== 'string' || !token) throw new Error('Token required');
      if (!emulator && !/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(token)) {
        throw new Error('Signed token required');
      }
      const verifier = emulator ? verifyEmulator : verifyCloud;
      if (!verifier) throw new Error('Firebase verifier unavailable');
      const result = await verifier(token, project);
      if (typeof result?.uid !== 'string' || !result.uid) throw new Error('Invalid token');
      return result;
    },
  };
}
