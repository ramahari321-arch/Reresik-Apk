'use strict';
// Rules for users/{uid}/devices: owners register and remove, nobody lists.
const assert = require('node:assert/strict');
const project = 'projects/demo-reresik/databases/(default)/documents';
const base = 'http://127.0.0.1:8080/v1/';

async function account(label) {
  const response = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `device-${label}-${Date.now()}@example.test`, password: 'ReresikTest123!', returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return response.json();
}

async function call(path, token, method = 'GET', body) {
  const response = await fetch(base + path, { method, body: body && JSON.stringify(body),
    headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body && { 'Content-Type': 'application/json' }) } });
  await response.text();
  return response.status;
}

(async () => {
  const [owner, other] = await Promise.all([account('owner'), account('other')]);
  const path = (id, uid = owner.localId) => `${project}/users/${uid}/devices/${id}`;
  const save = (name, token, fields = {}) => call(`${project}:commit`, token, 'POST', { writes: [{
    update: { name, fields }, updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }] }] });
  const fid = 'cXyZ0123456789_-abcdEF';
  const checks = [
    ['owner registers', 200, () => save(path(fid), owner.idToken)],
    ['owner refreshes', 200, () => save(path(fid), owner.idToken)],
    ['other account denied', 403, () => save(path(fid), other.idToken)],
    ['anonymous denied', 403, () => save(path(fid))],
    ['short ID denied', 403, () => save(path('abc'), owner.idToken)],
    ['extra field denied', 403, () => save(path(fid), owner.idToken, { note: { stringValue: 'x' } })],
    ['client timestamp denied', 403, () => call(path(fid), owner.idToken, 'PATCH', { fields: { updatedAt: { timestampValue: '2020-01-01T00:00:00Z' } } })],
    ['owner cannot read', 403, () => call(path(fid), owner.idToken)],
    ['other cannot list', 403, () => call(`${project}/users/${owner.localId}/devices`, other.idToken)],
    ['other cannot delete', 403, () => call(path(fid), other.idToken, 'DELETE')],
    ['owner deletes', 200, () => call(path(fid), owner.idToken, 'DELETE')],
  ];
  for (const [name, want, run] of checks) assert.equal(await run(), want, name);
  console.log(`PASS ${checks.length} device rules`);
})().catch((error) => { console.error('FAIL', error.message); process.exit(1); });
