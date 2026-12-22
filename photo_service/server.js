'use strict';

const http = require('node:http');
const crypto = require('node:crypto');
const admin = require('firebase-admin');

const MAX_BYTES = 1024 * 1024;
const idPattern = /^[A-Za-z0-9]{20}$/;
const allowedOrigins = new Set([
  'http://localhost:3000', 'http://127.0.0.1:3000',
  'http://localhost:5000', 'http://127.0.0.1:5000',
  'http://localhost:8085', 'http://127.0.0.1:8085',
]);

function configuration(env) {
  const project = env.GCLOUD_PROJECT || env.GOOGLE_CLOUD_PROJECT || env.FIREBASE_PROJECT_ID;
  if (env.RERESIK_PHOTO_EMULATOR !== 'true' ||
      !/^demo-[a-z0-9-]+$/.test(project || '') ||
      !env.FIREBASE_AUTH_EMULATOR_HOST || !env.FIRESTORE_EMULATOR_HOST ||
      !env.FIREBASE_STORAGE_EMULATOR_HOST ||
      !/^(localhost|127\.0\.0\.1):\d+$/.test(env.FIREBASE_AUTH_EMULATOR_HOST) ||
      !/^(localhost|127\.0\.0\.1):\d+$/.test(env.FIRESTORE_EMULATOR_HOST) ||
      !/^(localhost|127\.0\.0\.1):\d+$/.test(env.FIREBASE_STORAGE_EMULATOR_HOST)) {
    throw new Error('Photo service requires explicit local demo-project emulators');
  }
  return project;
}

function fail(status, message) {
  const error = new Error(message);
  error.status = status;
  throw error;
}

function jpeg(bytes) {
  if (!bytes.length || bytes.length > MAX_BYTES ||
      bytes[0] !== 0xff || bytes[1] !== 0xd8 ||
      bytes[bytes.length - 2] !== 0xff || bytes[bytes.length - 1] !== 0xd9) return false;
  // Decode structure, enforce 1280-pixel maximum, reject truncated or malformed segments.
  let offset = 2;
  let dimensions = false;
  while (offset < bytes.length - 2) {
    if (bytes[offset++] !== 0xff) return false;
    while (bytes[offset] === 0xff) offset++;
    const marker = bytes[offset++];
    if (marker === 0xd9) return false;
    if (marker === 0x00 || marker === 0xd8 || (marker >= 0xd0 && marker <= 0xd7)) return false;
    if (offset + 2 > bytes.length - 2) return false;
    const size = bytes.readUInt16BE(offset);
    if (size < 2 || offset + size > bytes.length - 2) return false;
    if ([0xc0, 0xc1, 0xc2, 0xc3].includes(marker)) {
      if (size < 8) return false;
      const height = bytes.readUInt16BE(offset + 3);
      const width = bytes.readUInt16BE(offset + 5);
      if (!height || !width || height > 1280 || width > 1280) return false;
      dimensions = true;
    }
    if (marker === 0xda) {
      if (!dimensions) return false;
      // Entropy stream: FF 00 escapes, FF D0..D7 restarts; only final EOI accepted.
      for (let i = offset + size; i < bytes.length - 2; i++) {
        if (bytes[i] !== 0xff) continue;
        const next = bytes[++i];
        if (next !== 0x00 && !(next >= 0xd0 && next <= 0xd7)) return false;
      }
      return true;
    }
    offset += size;
  }
  return false;
}

function pathParts(url) {
  const match = /^\/v1\/reports\/([^/]+)\/([^/]+)\/(before|after)(?:\/([^/]+))?$/.exec(url);
  if (!match || !/^[A-Za-z0-9_-]{1,128}$/.test(match[1]) ||
      !match[2].startsWith(`${match[1]}_`) ||
      !idPattern.test(match[2].slice(match[1].length + 1)) ||
      (match[3] === 'after' ? !idPattern.test(match[4] || '') : match[4] !== undefined)) fail(404, 'Unknown photo');
  const [, uid, reportId, kind, attempt] = match;
  return { uid, reportId, kind, attempt,
    path: kind === 'before' ? `reports/${uid}/${reportId}/before.jpg` :
      `reports/${uid}/${reportId}/evidence/${attempt}/after.jpg` };
}

async function readObject(file) {
  const [metadata] = await file.getMetadata(); // GCS API ONLY: Firebase Storage metadata GET mints tokens.
  if (metadata.contentType !== 'image/jpeg' || Number(metadata.size) < 1 ||
      Number(metadata.size) > MAX_BYTES || metadata.metadata?.firebaseStorageDownloadTokens) fail(409, 'Invalid photo metadata');
  const [bytes] = await file.download();
  if (bytes.length !== Number(metadata.size) || !jpeg(bytes)) fail(409, 'Invalid photo bytes');
  return bytes;
}

async function createObject(file, bytes) {
  try {
    await file.save(bytes, { resumable: false, contentType: 'image/jpeg',
      preconditionOpts: { ifGenerationMatch: 0 } });
    return;
  } catch (error) {
    if (error.code !== 412) throw error;
  }
  const existing = await readObject(file);
  if (existing.length !== bytes.length ||
      !crypto.timingSafeEqual(existing, bytes)) fail(409, 'Photo ID already used');
}

function createHandler({ auth, firestore, bucket }) {
  return async (req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    const origin = req.headers.origin;
    if (origin && allowedOrigins.has(origin)) {
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
      res.setHeader('Access-Control-Allow-Headers', 'Authorization, Content-Type');
      res.setHeader('Access-Control-Allow-Methods', 'GET, PUT, OPTIONS');
    }
    try {
      if (origin && !allowedOrigins.has(origin)) fail(403, 'Origin denied');
      if (req.method === 'OPTIONS') {
        if (!origin) fail(403, 'Origin required');
        res.writeHead(204).end(); return;
      }
      if (!['GET', 'PUT'].includes(req.method)) fail(405, 'Method denied');
      const token = /^Bearer ([^\s]+)$/.exec(req.headers.authorization || '')?.[1];
      if (!token) fail(401, 'Authentication required');
      let verified;
      try { verified = await auth.verifyIdToken(token, true); }
      catch { fail(401, 'Invalid or revoked token'); }
      let user;
      try { user = await auth.getUser(verified.uid); }
      catch { fail(401, 'Account unavailable'); }
      if (user.disabled) fail(403, 'Account disabled');
      const { uid, reportId, kind, attempt, path } = pathParts(req.url);
      const own = user.uid === uid;
      if (!own && (req.method !== 'GET' || user.customClaims?.admin !== true))
        fail(403, 'Access denied');
      const snapshot = await firestore.doc(`reports/${reportId}`).get();
      const report = snapshot.data();
      if (report && report.uid !== uid) fail(403, 'Access denied');
      if (!report && (req.method !== 'PUT' || kind !== 'before' || !own)) fail(404, 'Report missing');
      if (report && kind === 'before' && report.photoPath !== path) fail(403, 'Photo mismatch');
      if (!own && (report?.status !== 'Menunggu Verifikasi' ||
          (kind === 'after' && report.cleanupEvidence?.photoPath !== path))) fail(403, 'Access denied');
      const matchingRetry = kind === 'after' && report?.cleanupEvidence?.photoPath === path;
      if (kind === 'after' && own && req.method === 'PUT' && report?.status === 'Bukti Ditolak') {
        const oldPath = report.cleanupEvidence?.photoPath;
        const oldAttempt = typeof oldPath === 'string' ? /^reports\/[^/]+\/[^/]+\/evidence\/([A-Za-z0-9]{20})\/after\.jpg$/.exec(oldPath)?.[1] : null;
        if (!oldAttempt || (!matchingRetry && oldAttempt === attempt)) fail(403, 'Rejected attempt cannot be reused');
        const reviewed = (await firestore.doc(`reports/${reportId}/cleanupReviews/${oldAttempt}`).get()).data();
        if (reviewed?.decision !== 'rejected' || reviewed?.evidence?.photoPath !== oldPath ||
            !reviewed.decidedAt?.toDate || !reviewed.decidedAt.toDate()) fail(403, 'Rejection not confirmed');
        // Camera capture time cannot be trusted by this endpoint. Firestore commit
        // must verify capturedAt against immutable review decidedAt.
      }
      const workParty = report?.action?.kind === 'kerja_bakti';
      const fundraising = report?.action?.kind === 'galang_dana' &&
        /^[A-Za-z0-9]{20}$/.test(report.fundraisingListingId || '') &&
        report.fundraisingPublishedAt?.toDate?.() instanceof Date;
      if (kind === 'after' && own && req.method === 'PUT' &&
          !matchingRetry && (!(workParty || fundraising) ||
          !['Aksi Berjalan', 'Bukti Ditolak'].includes(report.status)))
        fail(403, 'Action not eligible');
      if (kind === 'after' && own && req.method === 'PUT' && !matchingRetry) {
        const due = workParty ? report.action.scheduledAt?.toDate?.() :
          report.fundraisingPublishedAt?.toDate?.();
        if (!(due instanceof Date) || due.getTime() > Date.now()) fail(403, 'Action not due');
      }
      if (kind === 'after' && own && req.method === 'GET' && report?.cleanupEvidence?.photoPath !== path)
        fail(403, 'Photo not current');
      async function requireUnchanged() {
        const latest = (await firestore.doc(`reports/${reportId}`).get()).data();
        if (report && (latest?.uid !== uid || latest?.status !== report.status ||
            latest?.cleanupEvidence?.photoPath !== report.cleanupEvidence?.photoPath))
          fail(409, 'Report changed during upload');
        if (!report && latest) fail(409, 'Report created during upload');
      }
      if (req.method === 'PUT') await requireUnchanged();
      const file = bucket.file(path);
      if (req.method === 'PUT') {
        if (!own) fail(403, 'Access denied');
        if (req.headers['content-type'] !== 'image/jpeg') fail(415, 'JPEG required');
        if (matchingRetry) {
          const existing = await readObject(file);
          const chunks = []; let count = 0;
          for await (const chunk of req) { count += chunk.length; if (count > MAX_BYTES) fail(413, 'Photo too large'); chunks.push(chunk); }
          const retry = Buffer.concat(chunks);
          if (!jpeg(retry) || existing.length !== retry.length || !crypto.timingSafeEqual(existing, retry)) fail(409, 'Photo ID already used');
          res.writeHead(204).end(); return;
        }
        if (kind === 'before' && report && report.status !== 'Dilaporkan') {
          // Existing reports remain readable; only matching-byte retry allowed.
          const existing = await readObject(file);
          const chunks = []; let count = 0;
          for await (const chunk of req) { count += chunk.length; if (count > MAX_BYTES) fail(413, 'Photo too large'); chunks.push(chunk); }
          const retry = Buffer.concat(chunks);
          if (!jpeg(retry) || existing.length !== retry.length || !crypto.timingSafeEqual(existing, retry)) fail(409, 'Photo ID already used');
          res.writeHead(204).end(); return;
        }
        const chunks = []; let count = 0;
        for await (const chunk of req) {
          count += chunk.length;
          if (count > MAX_BYTES) fail(413, 'Photo too large');
          chunks.push(chunk);
        }
        const bytes = Buffer.concat(chunks);
        if (!jpeg(bytes)) fail(422, 'Invalid JPEG');
        await requireUnchanged();
        await createObject(file, bytes);
        res.writeHead(204).end(); return;
      }
      const bytes = await readObject(file);
      res.setHeader('Content-Type', 'image/jpeg');
      res.writeHead(200).end(bytes);
    } catch (error) {
      const status = error.status || (error.code === 404 ? 404 : 503);
      res.writeHead(status, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: status === 503 ? 'Service unavailable' : error.message }));
    }
  };
}

if (require.main === module) {
  const projectId = configuration(process.env);
  const storageBucket = process.env.RERESIK_PHOTO_BUCKET;
  if (!storageBucket || !/^[a-z0-9][a-z0-9.-]{2,220}$/.test(storageBucket))
    throw new Error('Explicit RERESIK_PHOTO_BUCKET required');
  admin.initializeApp({ projectId, storageBucket });
  const port = Number(process.env.RERESIK_PHOTO_PORT || 5100);
  http.createServer(createHandler({ auth: admin.auth(), firestore: admin.firestore(),
    bucket: admin.storage().bucket() })).listen(port, '127.0.0.1');
}

module.exports = { configuration, createHandler, jpeg, pathParts };
