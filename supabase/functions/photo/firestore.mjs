const idPattern = /^[A-Za-z0-9_-]{1,128}_[A-Za-z0-9]{20}$/;
const attemptPattern = /^[A-Za-z0-9]{20}$/;

export class FirestoreDenied extends Error {}

function fieldsOf(fields = {}) {
  // Sort keys: REST does not promise map order, and the gateway compares reads.
  return Object.fromEntries(Object.keys(fields).sort().map((key) => [key, decode(fields[key])]));
}

function decode(value) {
  const [[type, entry]] = Object.entries(value);
  switch (type) {
    case 'nullValue': return null;
    case 'integerValue':
    case 'doubleValue': return Number(entry);
    case 'mapValue': return fieldsOf(entry.fields);
    case 'arrayValue': return (entry.values ?? []).map(decode);
    default: return entry; // Strings, booleans and RFC 3339 timestamps.
  }
}

/** Firestore REST reader. The Admin SDK's gRPC transport hangs in Edge Runtime.
 * Uses the caller's Firebase token, so firestore.rules apply to every read. */
export function createFirestoreReaders({ project, emulatorHost, timeoutMs = 8000, fetch: request = globalThis.fetch }) {
  const origin = emulatorHost ? `http://${emulatorHost}` : 'https://firestore.googleapis.com';
  const base = `${origin}/v1/projects/${project}/databases/(default)/documents/`;
  async function read(path, token) {
    const response = await request(base + path, {
      headers: { Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (response.ok) return fieldsOf((await response.json()).fields);
    await response.body?.cancel();
    if (response.status === 404) return undefined;
    if (response.status === 403) throw new FirestoreDenied('Firestore rules denied read');
    throw new Error(`Firestore read failed: ${response.status}`);
  }
  return {
    async report(id, token) {
      if (!idPattern.test(id)) throw new Error('Invalid report ID');
      return read(`reports/${id}`, token);
    },
    async review(id, attempt, token) {
      if (!idPattern.test(id) || !attemptPattern.test(attempt)) throw new Error('Invalid review ID');
      return read(`reports/${id}/cleanupReviews/${attempt}`, token);
    },
    async invitation(uid, listingId, token) {
      if (!/^[A-Za-z0-9]{28}$/.test(uid) || !attemptPattern.test(listingId)) throw new Error('Invalid invitation ID');
      return read(`users/${uid}/workPartyInvitations/${listingId}`, token);
    },
  };
}
