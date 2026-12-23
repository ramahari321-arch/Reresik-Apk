'use strict';
// Rules for publicCards: owners choose what is shown; withdrawn or invited
// listings stay hidden from everyone else.
const assert = require('node:assert/strict');
const project = 'projects/demo-reresik/databases/(default)/documents';
const base = 'http://127.0.0.1:8080/v1/';
const admin = 'owner'; // Emulator token that bypasses rules, for seeding only.

async function account(label) {
  const response = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `card-${label}-${Date.now()}@example.test`, password: 'ReresikTest123!', returnSecureToken: true }),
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

const text = (stringValue) => ({ stringValue });
const bytes = (size) => ({ bytesValue: Buffer.alloc(size, 7).toString('base64') });

(async () => {
  const [owner, other, guest] = await Promise.all([account('owner'), account('other'), account('guest')]);
  const id = (letter) => letter.repeat(20);
  const seed = async (path, fields) =>
    assert.equal(await call(`${project}/${path}`, admin, 'PATCH', { fields }), 200, path);
  const report = (letter) => `${owner.localId}_${id(letter)}`;
  const [open, invited, campaign] = [id('a'), id('b'), id('c')];
  await seed(`reports/${report('a')}`, { uid: text(owner.localId), listingId: text(open) });
  await seed(`workPartyListingLinks/${open}`, { reportId: text(report('a')) });
  await seed(`workPartyListings/${open}`, { timeZone: text('WIB') });
  await seed(`reports/${report('b')}`, { uid: text(owner.localId), listingId: text(invited), invitationOnly: { booleanValue: true } });
  await seed(`workPartyListingLinks/${invited}`, { reportId: text(report('b')) });
  await seed(`users/${guest.localId}/workPartyInvitations/${invited}`, { timeZone: text('WIB') });
  await seed(`reports/${report('c')}`, { uid: text(owner.localId), fundraisingListingId: text(campaign) });
  await seed(`fundraisingListingLinks/${campaign}`, { reportId: text(report('c')) });

  const path = (card) => `${project}/publicCards/${card}`;
  const save = (card, token, fields) => call(`${project}:commit`, token, 'POST', { writes: [{
    update: { name: path(card), fields }, updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }] }] });
  const work = { kind: text('kerja_bakti'), title: text('Bersih Selokan Mataram') };
  const fund = { kind: text('galang_dana'), title: text('Angkut sampah Kali Code') };
  const checks = [
    ['missing card is not found', 404, () => call(path(open), other.idToken)],
    ['owner saves title', 200, () => save(open, owner.idToken, work)],
    ['owner adds photo', 200, () => save(open, owner.idToken, { ...work, photo: bytes(100000) })],
    ['anyone signed in reads open card', 200, () => call(path(open), other.idToken)],
    ['anonymous denied', 403, () => call(path(open))],
    ['nobody lists cards', 403, () => call(`${project}/publicCards`, other.idToken)],
    ['other cannot save', 403, () => save(open, other.idToken, work)],
    ['other cannot delete', 403, () => call(path(open), other.idToken, 'DELETE')],
    ['large photo denied', 403, () => save(open, owner.idToken, { ...work, photo: bytes(100001) })],
    ['text photo denied', 403, () => save(open, owner.idToken, { ...work, photo: text('x') })],
    ['empty title denied', 403, () => save(open, owner.idToken, { ...work, title: text('') })],
    ['untrimmed title denied', 403, () => save(open, owner.idToken, { ...work, title: text(' a ') })],
    ['long title denied', 403, () => save(open, owner.idToken, { ...work, title: text('x'.repeat(81)) })],
    ['extra field denied', 403, () => save(open, owner.idToken, { ...work, uid: text('x') })],
    ['wrong kind denied', 403, () => save(open, owner.idToken, fund)],
    ['card without listing denied', 403, () => save(id('z'), owner.idToken, work)],
    ['client timestamp denied', 403, () => call(path(open), owner.idToken, 'PATCH', { fields: { ...work, updatedAt: { timestampValue: '2020-01-01T00:00:00Z' } } })],
    ['owner saves invited card', 200, () => save(invited, owner.idToken, work)],
    ['guest reads invited card', 200, () => call(path(invited), guest.idToken)],
    ['other cannot read invited card', 403, () => call(path(invited), other.idToken)],
    ['owner saves campaign card', 200, () => save(campaign, owner.idToken, fund)],
    ['anyone reads campaign card', 200, () => call(path(campaign), other.idToken)],
    ['other cannot save campaign card', 403, () => save(campaign, other.idToken, fund)],
    ['withdraw listing', 200, () => call(`${project}/workPartyListings/${open}`, admin, 'DELETE')],
    ['withdrawn card hidden', 403, () => call(path(open), other.idToken)],
    ['withdrawn card readable by owner', 200, () => call(path(open), owner.idToken)],
    ['owner removes card', 200, () => call(path(open), owner.idToken, 'DELETE')],
  ];
  for (const [name, want, run] of checks) assert.equal(await run(), want, name);
  console.log(`PASS ${checks.length} card rules`);
})().catch((error) => { console.error('FAIL', error.message); process.exit(1); });
