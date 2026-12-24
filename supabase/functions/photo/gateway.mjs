import { FirestoreDenied } from './firestore.mjs';
import { jpeg } from './jpeg.mjs';

const suffix = /^[A-Za-z0-9]{20}$/;
const uidPattern = /^[A-Za-z0-9_-]{1,128}$/;
const maxBytes = 1024 * 1024;
const notifyPath = /^(?:\/functions\/v1\/photo|\/photo)?\/v1\/notify$/;
const resetPath = /^(?:\/functions\/v1\/photo|\/photo)?\/v1\/password-reset$/;

function pathFrom(url) {
  const match = /^(?:\/functions\/v1\/photo|\/photo)?\/v1\/reports\/([^/]+)\/([^/]+)\/(before|after)(?:\/([^/]+))?$/.exec(new URL(url).pathname);
  if (!match || !uidPattern.test(match[1]) ||
      !match[2].startsWith(`${match[1]}_`) ||
      !suffix.test(match[2].slice(match[1].length + 1)) ||
      (match[3] === 'after' ? !suffix.test(match[4] || '') : match[4] !== undefined)) return null;
  const [, uid, id, kind, attempt] = match;
  return { uid, id, kind, attempt, path: kind === 'before'
    ? `reports/${uid}/${id}/before.jpg`
    : `reports/${uid}/${id}/evidence/${attempt}/after.jpg` };
}

function reply(status, message) {
  return new Response(message ? JSON.stringify({ error: message }) : null, {
    status, headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff',
      ...(message ? { 'Content-Type': 'application/json' } : {}) },
  });
}

function sameBytes(a, b) {
  if (!a || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

/** Hosted Edge Functions hold the response while an upload body is unread (not
 * reproducible in the local runtime), so a refused
 * photo would leave the app waiting. Discard the body, up to a bounded size. */
async function discardBody(request) {
  if (!request.body || request.bodyUsed) return;
  const reader = request.body.getReader();
  try {
    for (let size = 0; size <= 2 * maxBytes;) {
      const { done, value } = await reader.read();
      if (done) return;
      size += value.length;
    }
    await reader.cancel();
  } catch { /* Client went away; the response no longer matters. */ }
}

/** Reads at most [limit] bytes; null when there is more. */
async function smallText(request, limit) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request.body ?? []) {
    size += chunk.length;
    if (size > limit) return null;
    chunks.push(chunk);
  }
  return new TextDecoder().decode(await new Blob(chunks).arrayBuffer());
}

/** Storage adapter must provide atomic create-if-absent; never expose public URLs. */
export function createGateway({ verify, report, review, storage, notify, reset, validPhoto = jpeg, now = Date.now, allowedOrigins = [] }) {
  async function handle(request) {
    let respond = reply;
    try {
      const origin = request.headers.get('Origin');
      if (origin && !allowedOrigins.includes(origin)) return reply(403, 'Origin denied');
      const cors = origin ? { 'Access-Control-Allow-Origin': origin, 'Vary': 'Origin',
        'Access-Control-Allow-Headers': 'Authorization, Content-Type',
        'Access-Control-Allow-Methods': 'GET, PUT, POST, OPTIONS' } : {};
      if (request.method === 'OPTIONS') {
        if (!origin) return reply(403, 'Origin required');
        return new Response(null, { status: 204, headers: { ...cors, 'Cache-Control': 'no-store' } });
      }
      respond = (status, message) => {
        const response = reply(status, message);
        for (const [key, value] of Object.entries(cors)) response.headers.set(key, value);
        return response;
      };
      // The only route without a login: whoever forgot a password has none.
      if (request.method === 'POST' && reset && resetPath.test(new URL(request.url).pathname)) {
        const text = await smallText(request, 1024);
        if (text === null) return respond(413, 'Request too large');
        let body;
        try { body = JSON.parse(text); } catch { return respond(400, 'Invalid request'); }
        const status = await reset(body);
        return respond(status, status === 204 ? null : 'Email not sent');
      }
      const notifying = request.method === 'POST' && notify && notifyPath.test(new URL(request.url).pathname);
      if (!notifying && !['GET', 'PUT'].includes(request.method)) return respond(405, 'Method denied');
      const token = /^Bearer ([^\s]+)$/.exec(request.headers.get('Authorization') || '')?.[1];
      if (!token) return respond(401, 'Authentication required');
      let user;
      try { user = await verify(token); } catch { return respond(401, 'Invalid token'); }
      if (!user?.uid) return respond(401, 'Invalid token');
      if (notifying) {
        const text = await smallText(request, 1024);
        if (text === null) return respond(413, 'Event too large');
        let event;
        try { event = JSON.parse(text); } catch { return respond(400, 'Invalid event'); }
        const status = await notify(user, token, event);
        return respond(status, status === 204 ? null : 'Event not confirmed');
      }
      const target = pathFrom(request.url);
      if (!target) return respond(404, 'Unknown photo');
      const own = user.uid === target.uid;
      if (!own && (request.method !== 'GET' || user.admin !== true)) return respond(403, 'Access denied');
      const doc = await report(target.id, token);
      if (doc && doc.uid !== target.uid) return respond(403, 'Access denied');
      if (!doc && (!own || request.method !== 'PUT' || target.kind !== 'before')) return respond(404, 'Report missing');
      if (doc && target.kind === 'before' && doc.photoPath !== target.path) return respond(403, 'Photo mismatch');
      if (!own && (doc?.status !== 'Menunggu Verifikasi' ||
          (target.kind === 'after' && doc.cleanupEvidence?.photoPath !== target.path))) return respond(403, 'Access denied');
      if (target.kind === 'after' && request.method === 'GET' && doc?.cleanupEvidence?.photoPath !== target.path) return respond(403, 'Photo not current');
      const matchingRetry = target.kind === 'after' && doc?.cleanupEvidence?.photoPath === target.path;
      if (target.kind === 'after' && request.method === 'PUT' && doc?.status === 'Bukti Ditolak') {
        const oldPath = doc.cleanupEvidence?.photoPath;
        const oldAttempt = typeof oldPath === 'string' ? /^reports\/[^/]+\/[^/]+\/evidence\/([A-Za-z0-9]{20})\/after\.jpg$/.exec(oldPath)?.[1] : null;
        if (!oldAttempt || (!matchingRetry && oldAttempt === target.attempt)) return respond(403, 'Rejected attempt cannot be reused');
        const receipt = await review?.(target.id, oldAttempt, token);
        if (receipt?.decision !== 'rejected' || receipt.evidence?.photoPath !== oldPath ||
            !Number.isFinite(new Date(receipt.decidedAt).getTime())) return respond(403, 'Rejection not confirmed');
      }
      if (target.kind === 'after' && request.method === 'PUT' && !matchingRetry) {
        const workParty = doc?.action?.kind === 'kerja_bakti';
        const fundraising = doc?.action?.kind === 'galang_dana' && suffix.test(doc.fundraisingListingId || '') &&
          Number.isFinite(new Date(doc.fundraisingPublishedAt).getTime());
        if (!(workParty || fundraising) || !['Aksi Berjalan', 'Bukti Ditolak'].includes(doc.status)) return respond(403, 'Action not eligible');
        const due = workParty ? doc.action.scheduledAt : doc.fundraisingPublishedAt;
        if (!due || !Number.isFinite(new Date(due).getTime()) || new Date(due).getTime() > now()) return respond(403, 'Action not due');
      }
      const existing = await storage.read(target.path);
      if (request.method === 'GET') {
        if (!existing) return respond(404, 'Photo missing');
        return new Response(existing, { status: 200, headers: { ...cors, 'Content-Type': 'image/jpeg',
          'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' } });
      }
      if (!own) return respond(403, 'Access denied');
      if (request.headers.get('Content-Type') !== 'image/jpeg') return respond(415, 'JPEG required');
      const bytes = new Uint8Array(await request.arrayBuffer());
      if (bytes.length > maxBytes) return respond(413, 'Photo too large');
      if (!validPhoto(bytes)) return respond(422, 'Invalid JPEG');
      if (matchingRetry && !existing) return respond(404, 'Photo missing');
      if (existing) {
        if (target.kind === 'before' && doc && doc.status !== 'Dilaporkan' && doc.photoPath !== target.path) return respond(403, 'Photo mismatch');
        const equal = sameBytes(existing, bytes);
        return respond(equal ? 204 : 409, equal ? null : 'Photo ID already used');
      }
      if (target.kind === 'before' && doc && doc.status !== 'Dilaporkan') return respond(403, 'Report not editable');
      const latest = await report(target.id, token);
      if (JSON.stringify(latest) !== JSON.stringify(doc)) return respond(409, 'Report changed during upload');
      if (!await storage.create(target.path, bytes)) {
        const concurrent = await storage.read(target.path);
        return respond(sameBytes(concurrent, bytes) ? 204 : 409, sameBytes(concurrent, bytes) ? null : 'Photo ID already used');
      }
      return respond(204);
    } catch (error) {
      if (error instanceof FirestoreDenied) return respond(403, 'Access denied');
      return respond(503, 'Service unavailable');
    }
  }
  return async (request) => {
    const response = await handle(request);
    await discardBody(request);
    return response;
  };
}
