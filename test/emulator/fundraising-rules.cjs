'use strict';
const assert = require('node:assert/strict');

const project = 'projects/demo-reresik/databases/(default)/documents';
const root = `http://127.0.0.1:8080/v1/${project}`;
const str = stringValue => ({ stringValue });
const int = value => ({ integerValue: String(value) });
const time = date => ({ timestampValue: date.toISOString() });
const map = fields => ({ mapValue: { fields } });
const list = values => ({ arrayValue: { values } });

async function request(path, token, method = 'GET', body) {
  return fetch(`${root}${path}`, {
    method,
    headers: { ...(body && { 'Content-Type': 'application/json' }), ...(token && { Authorization: `Bearer ${token}` }) },
    ...(body && { body: JSON.stringify(body) }),
  });
}

async function account(label) {
  const response = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `fundraising-${label}-${Date.now()}@example.test`, password: 'ReresikTest123!', returnSecureToken: true }),
  });
  assert.equal(response.status, 200, 'create synthetic account');
  return response.json();
}

async function seed(owner, number) {
  const id = `${owner.localId}_${String(number).padStart(20, '0')}`;
  const name = `${project}/reports/${id}`;
  const fields = {
    uid: str(owner.localId), photoPath: str(`reports/${owner.localId}/${id}/before.jpg`),
    latitude: { doubleValue: -7.77 }, longitude: { doubleValue: 110.38 }, accuracy: int(12),
    category: str('Plastik'), volume: str('Sedang'), description: str('Laporan sintetis galang dana.'),
    capturedAt: time(new Date()), status: str('Dilaporkan'),
  };
  const response = await request(':commit', owner.idToken, 'POST', { writes: [{
    update: { name, fields }, updateTransforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }],
    currentDocument: { exists: false },
  }] });
  assert.equal(response.status, 200, `seed report: ${await response.text()}`);
  return id;
}

async function expectStatus(response, expected, label) {
  assert.equal(response.status, expected, `${label}: ${await response.text()}`);
}

async function main() {
  const [owner, other] = await Promise.all([account('owner'), account('other')]);
  const id = await seed(owner, 1);
  const path = `/reports/${id}`;
  const edit = (fields, token = owner.idToken, target = path) => request(
    `${target}?${Object.keys(fields).map(field => `updateMask.fieldPaths=${field}`).join('&')}&currentDocument.exists=true`,
    token, 'PATCH', { fields },
  );
  const item = (description, amount) => map({ description: str(description), amountRupiah: int(amount) });
  const base = {
    kind: str('galang_dana'), targetRupiah: int(300000),
    costBreakdown: list([item('Transport', 100000), item('Peralatan', 200000)]),
    deadlineAt: time(new Date(Date.now() + 7 * 86400000)), timeZone: str('WIB'),
  };
  const save = (action = base) => ({ status: str('Aksi Berjalan'), action: map(action) });
  await expectStatus(await edit(save(), other.idToken), 403, 'foreign owner');
  await expectStatus(await edit(save(), null), 403, 'guest');
  await expectStatus(await edit({ action: map(base) }), 403, 'action alone');
  await expectStatus(await edit({ status: str('Aksi Berjalan') }), 403, 'status alone');
  const bad = {
    'wrong total': { ...base, targetRupiah: int(300001) },
    'fractional amount': { ...base, costBreakdown: list([map({ description: str('Transport'), amountRupiah: { doubleValue: 300000.5 } })]) },
    'extra field': { ...base, secret: str('no') },
    'untrimmed description': { ...base, costBreakdown: list([item(' Transport ', 300000)]) },
    'unicode over limit': { ...base, costBreakdown: list([item('😀'.repeat(81), 300000)]) },
    'empty list': { ...base, costBreakdown: list([]) },
    'six items': { ...base, costBreakdown: list(Array.from({ length: 6 }, (_, index) => item(`Item ${index}`, 50000))) },
    'expired deadline': { ...base, deadlineAt: time(new Date(Date.now() - 1000)) },
    'too distant': { ...base, deadlineAt: time(new Date(Date.now() + 366 * 86400000)) },
    'wrong kind': { ...base, kind: str('kerja_bakti') },
  };
  for (const [label, action] of Object.entries(bad)) {
    await expectStatus(await edit(save(action)), 403, label);
  }
  await expectStatus(await edit(save()), 200, 'owner campaign saved');
  await expectStatus(await edit(save()), 403, 'second action denied');
  await expectStatus(await edit({ status: str('Menunggu Verifikasi') }), 403, 'no cleanup for campaign');
  const read = await request(path, owner.idToken);
  assert.equal(read.status, 200);
  assert.deepEqual((await read.json()).fields.action, map(base));
  await expectStatus(await request(path, other.idToken), 403, 'foreign read');

  const raceId = await seed(owner, 2);
  const racePath = `/reports/${raceId}`;
  const variants = [300000, 400000].map(amount => save({ ...base,
    targetRupiah: int(amount), costBreakdown: list([item('Transport', amount)]),
  }));
  const race = await Promise.all(variants.map(fields => edit(fields, owner.idToken, racePath)));
  assert.deepEqual(race.map(result => result.status).sort(), [200, 403], 'one action wins race');
  const winner = (await (await request(racePath, owner.idToken)).json()).fields;
  assert.deepEqual(winner.action, variants[race[0].status === 200 ? 0 : 1].action);
  console.log('Fundraising rules: valid owner save and race; malformed, wrong owner, mutation and campaign cleanup denied.');
}

main().catch(error => { console.error(error); process.exitCode = 1; });
