'use strict';
// A browser writes whole numbers back as integers: 20.0 returns as 20. The
// review receipt must still count as the same evidence, and nothing else may.
const assert = require('node:assert/strict');
const project = 'projects/demo-reresik/databases/(default)/documents';
const base = 'http://127.0.0.1:8080/v1/';
const identity = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/';
const seedToken = 'owner'; // Emulator token that bypasses rules, for seeding only.

async function post(url, body, token) {
  const response = await fetch(url, { method: 'POST', body: JSON.stringify(body),
    headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) } });
  return { status: response.status, body: await response.json() };
}

async function account(label, admin) {
  const credentials = { email: `review-${label}-${Date.now()}@example.test`, password: 'ReresikTest123!', returnSecureToken: true };
  const created = await post(`${identity}accounts:signUp?key=fake`, credentials);
  assert.equal(created.status, 200);
  if (!admin) return created.body;
  await post(`${identity}projects/demo-reresik/accounts:update`, { localId: created.body.localId, customAttributes: '{"admin":true}' }, seedToken);
  return (await post(`${identity}accounts:signInWithPassword?key=fake`, credentials)).body;
}

const text = (stringValue) => ({ stringValue });
const time = (ms) => ({ timestampValue: new Date(ms).toISOString() });
const id = (letter) => letter.repeat(20);

(async () => {
  const [owner, admin] = await Promise.all([account('owner'), account('admin', true)]);
  const now = Date.now();
  const report = (letter) => `${owner.localId}_${id(letter)}`;
  const path = (letter, attempt = 'x') => `reports/${owner.localId}/${report(letter)}/evidence/${id(attempt)}/after.jpg`;
  const evidence = (letter, change = {}) => ({ photoPath: text(path(letter)), capturedAt: time(now - 6e4), submittedAt: time(now - 5e4),
    distanceMeters: { doubleValue: 3.25 }, accuracyMeters: { doubleValue: 20 }, ...change });
  const whole = { accuracyMeters: { integerValue: '20' } };
  async function seed(letter, stored = {}) {
    const response = await fetch(`${base}${project}/reports/${report(letter)}`, { method: 'PATCH',
      headers: { Authorization: `Bearer ${seedToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ fields: { uid: text(owner.localId), status: text('Menunggu Verifikasi'),
        photoPath: text(`reports/${owner.localId}/${report(letter)}/before.jpg`),
        action: { mapValue: { fields: { kind: text('kerja_bakti'), scheduledAt: time(now - 36e5) } } },
        cleanupEvidence: { mapValue: { fields: evidence(letter, stored) } } } }) });
    assert.equal(response.status, 200);
  }
  const review = async (letter, decision, change = {}) => (await post(`${base}${project}:commit`, { writes: [
    { update: { name: `${project}/reports/${report(letter)}`, fields: { status: text(decision === 'approved' ? 'Selesai' : 'Bukti Ditolak') } },
      updateMask: { fieldPaths: ['status'] }, currentDocument: { exists: true } },
    { update: { name: `${project}/reports/${report(letter)}/cleanupReviews/${id('x')}`, fields: {
      decision: text(decision), note: text(decision === 'approved' ? '' : 'Ulangi'), adminUid: text(admin.localId),
      evidence: { mapValue: { fields: evidence(letter, change) } } } },
    updateTransforms: [{ fieldPath: 'decidedAt', setToServerValue: 'REQUEST_TIME' }], currentDocument: { exists: false } },
  ] }, admin.idToken)).status;
  const resubmit = async (letter) => (await post(`${base}${project}:commit`, { writes: [{
    update: { name: `${project}/reports/${report(letter)}`, fields: { status: text('Menunggu Verifikasi'), cleanupEvidence: { mapValue: { fields: {
      photoPath: text(path(letter, 'y')), capturedAt: time(Date.now()), distanceMeters: { doubleValue: 1 }, accuracyMeters: { doubleValue: 5 } } } } } },
    updateMask: { fieldPaths: ['status', 'cleanupEvidence'] },
    updateTransforms: [{ fieldPath: 'cleanupEvidence.submittedAt', setToServerValue: 'REQUEST_TIME' }], currentDocument: { exists: true } }] }, owner.idToken)).status;

  const checks = [
    ['phone admin approves', 200, 'a', () => review('a', 'approved')],
    ['browser admin approves whole number', 200, 'b', () => review('b', 'approved', whole)],
    ['browser admin rejects whole number', 200, 'c', () => review('c', 'rejected', whole)],
    ['owner resubmits after that rejection', 200, null, () => resubmit('c')],
    ['changed accuracy denied', 403, 'd', () => review('d', 'approved', { accuracyMeters: { integerValue: '21' } })],
    ['changed distance denied', 403, null, () => review('d', 'approved', { distanceMeters: { doubleValue: 3.5 } })],
    ['changed photo denied', 403, null, () => review('d', 'approved', { photoPath: text(path('d', 'z')) })],
    ['changed time denied', 403, null, () => review('d', 'approved', { capturedAt: time(now) })],
    ['extra evidence field denied', 403, null, () => review('d', 'approved', { note: text('x') })],
  ];
  let failed = 0;
  for (const [name, want, letter, run] of checks) {
    if (letter) await seed(letter);
    const got = await run();
    if (got !== want) { failed++; console.log(`FAIL ${name}: ${got}, want ${want}`); }
  }
  if (failed) throw new Error(`${failed} checks`);
  console.log(`PASS ${checks.length} review rules`);
})().catch((error) => { console.error('FAIL', error.message); process.exit(1); });
