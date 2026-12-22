/** Firebase Admin SDK adapter. Credentials stay outside repository. Do not
 * initialize Admin with a service account in the Flutter application. */
export function createFirebaseVerifier(adminAuth) {
  return async (token, project) => {
    const claims = await adminAuth.verifyIdToken(token, true);
    if (claims.aud !== project ||
        claims.iss !== `https://securetoken.google.com/${project}` ||
        !claims.uid) throw new Error('Firebase project mismatch');
    const user = await adminAuth.getUser(claims.uid);
    if (user.disabled) throw new Error('Firebase account disabled');
    return { uid: claims.uid, admin: user.customClaims?.admin === true };
  };
}

export async function createFirebaseAdminVerifier(project, { emulator = false, credentials } = {}) {
  if (emulator && !/^demo-[a-z0-9-]+$/.test(project)) throw new Error('Demo project required');
  if (!emulator && (!credentials?.clientEmail || !credentials?.privateKey)) throw new Error('Firebase credentials required');
  const [{ initializeApp, getApps, cert }, { getAuth }] = await Promise.all([
    import('firebase-admin/app'),
    import('firebase-admin/auth'),
  ]);
  const app = getApps().find((candidate) => candidate.name === project) ??
    initializeApp({ projectId: project,
      ...(emulator ? {} : { credential: cert({ projectId: project,
        clientEmail: credentials.clientEmail, privateKey: credentials.privateKey }) }) }, project);
  return createFirebaseVerifier(getAuth(app));
}
