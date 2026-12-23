'use strict';
// Reports may say their photo came from the gallery, and nothing else.
const assert = require('node:assert/strict');
const project = 'projects/demo-reresik/databases/(default)/documents';
const base = 'http://127.0.0.1:8080/v1/';

(async () => {
  const response = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `source-${Date.now()}@example.test`, password: 'ReresikTest123!', returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  const { localId: uid, idToken } = await response.json();
  const text = (stringValue) => ({ stringValue });
  const create = async (letter, extra) => {
    const id = `${uid}_${letter.repeat(20)}`;
    const result = await fetch(`${base}${project}:commit`, { method: 'POST',
      headers: { Authorization: `Bearer ${idToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ writes: [{ update: { name: `${project}/reports/${id}`, fields: {
        uid: text(uid), photoPath: text(`reports/${uid}/${id}/before.jpg`), latitude: { doubleValue: -7.7 }, longitude: { doubleValue: 110.3 },
        accuracy: { doubleValue: 5 }, category: text('Campuran'), volume: text('Kecil'), description: text('Uji'),
        capturedAt: { timestampValue: '2026-12-20T02:30:00Z' }, status: text('Dilaporkan'), ...extra } },
      updateTransforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }], currentDocument: { exists: false } }] }) });
    await result.text();
    return result.status;
  };
  assert.equal(await create('a', {}), 200, 'camera photo');
  assert.equal(await create('b', { photoSource: text('gallery') }), 200, 'gallery photo');
  assert.equal(await create('c', { photoSource: text('camera') }), 403, 'unknown source');
  assert.equal(await create('d', { photoSource: { booleanValue: true } }), 403, 'wrong type');
  assert.equal(await create('e', { note: text('x') }), 403, 'extra field');
  console.log('PASS 5 photo source rules');
})().catch((error) => { console.error('FAIL', error.message); process.exit(1); });
