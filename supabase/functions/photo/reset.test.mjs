import test from 'node:test';
import assert from 'node:assert/strict';
import { createGateway } from './gateway.mjs';
import { createBrevo, createReset, createResetLimits, createResetLink } from './reset.mjs';
import { resetEmail } from './reset-email.mjs';

const email = 'sinta@example.test';
const sleep = async () => {};

test('answers alike for known, unknown and recently emailed addresses', async () => {
  const sent = [];
  const make = (over) => createReset({ sleep, claim: async () => 'ok', link: async () => 'https://r.test/?a=1&b=2',
    deliver: async (...args) => { sent.push(args); }, ...over });
  assert.equal(await make()({ email: ` ${email.toUpperCase()} ` }), 204);
  assert.equal(sent[0][0], email);
  assert.match(sent[0][1].html, /href="https:\/\/r\.test\/\?a=1&#38;b=2"/);
  assert.equal(await make({ link: async () => null })({ email }), 204);
  assert.equal(await make({ claim: async () => 'recent' })({ email }), 204);
  assert.equal(await make({ claim: async () => 'limited' })({ email }), 429);
  for (const body of [null, {}, { email: 5 }, { email: 'x' }, { email: 'a@b.co, c@d.co' }, { email: '<a@b.co>' }]) {
    assert.equal(await make()(body), 400);
  }
  assert.equal(sent.length, 1);
  await assert.rejects(make({ deliver: async () => { throw Error('down'); } })({ email }));
});

test('waits the same minimum time whether or not an email is sent', async () => {
  const waits = [];
  const reset = createReset({ sleep: async (ms) => { waits.push(ms); }, claim: async () => 'recent' });
  await reset({ email });
  assert.deepEqual(waits, [2500]);
});

test('escapes text placed in the email', () => {
  assert.ok(!resetEmail('"><script>@x.co', 'https://r.test').html.includes('<script>'));
});

test('gateway route needs no login but keeps origin and size checks', async () => {
  const calls = [];
  const gateway = (reset) => createGateway({ reset, allowedOrigins: ['https://ok.test'], verify: async () => { throw Error('no'); } });
  const post = (handle, { body = JSON.stringify({ email }), origin, path = '/photo/v1/password-reset' } = {}) =>
    handle(new Request(`https://example.test${path}`, { method: 'POST', body, headers: origin ? { Origin: origin } : {} }));
  const handle = gateway(async (body) => { calls.push(body); return 204; });
  assert.equal((await post(handle)).status, 204);
  assert.deepEqual(calls, [{ email }]);
  assert.equal((await post(handle, { origin: 'https://ok.test' })).headers.get('Access-Control-Allow-Origin'), 'https://ok.test');
  assert.equal((await post(handle, { origin: 'https://evil.test' })).status, 403);
  assert.equal((await post(handle, { body: '{' })).status, 400);
  assert.equal((await post(handle, { body: 'x'.repeat(1025) })).status, 413);
  assert.equal((await post(handle, { path: '/photo/v1/other' })).status, 405);
  assert.equal((await post(gateway(undefined))).status, 405);
  assert.equal((await post(gateway(async () => 429))).status, 429);
  assert.equal((await post(gateway(async () => { throw Error('x'); }))).status, 503);
  assert.equal(calls.length, 2);
});

test('Brevo gets the key in a header and errors are reported', async () => {
  let seen;
  const deliver = (status) => createBrevo({ key: 'k', from: 'from@example.test',
    fetch: async (url, options) => { seen = { url, options }; return new Response('{}', { status }); } });
  await deliver(201)(email, { subject: 's', html: 'h' });
  assert.equal(seen.url, 'https://api.brevo.com/v3/smtp/email');
  assert.equal(seen.options.headers['api-key'], 'k');
  assert.deepEqual(JSON.parse(seen.options.body), { sender: { name: 'Reresik', email: 'from@example.test' },
    to: [{ email }], subject: 's', htmlContent: 'h' });
  await assert.rejects(deliver(401)(email, { subject: 's', html: 'h' }), /401/);
});

const emulated = process.env.FIREBASE_AUTH_EMULATOR_HOST && process.env.FIRESTORE_EMULATOR_HOST;
test('limits and link against the Firebase emulators', { skip: !emulated }, async () => {
  const project = 'demo-reresik';
  const accessToken = async () => 'owner';
  const auth = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:`;
  const post = async (method, body) => (await fetch(`${auth}${method}?key=demo`, { method: 'POST',
    headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) })).json();

  const link = createResetLink({ project, accessToken, page: 'https://reresik.web.app/akun', emulatorHost: process.env.FIREBASE_AUTH_EMULATOR_HOST });
  await post('signUp', { email, password: 'kata-sandi-lama' });
  const url = new URL(await link(email));
  assert.equal(url.origin + url.pathname, 'https://reresik.web.app/akun');
  assert.equal(url.searchParams.get('mode'), 'resetPassword');
  assert.equal((await post('resetPassword', { oobCode: url.searchParams.get('oobCode') })).email, email);
  assert.equal(await link('nobody@example.test'), null);

  let time = Date.parse('2026-12-24T10:00:00Z');
  const claim = createResetLimits({ project, accessToken, now: () => time, emulatorHost: process.env.FIRESTORE_EMULATOR_HOST });
  assert.equal(await claim(email), 'ok');
  assert.equal(await claim(email), 'recent');
  for (let i = 0; i < 4; i++) { time += 121000; assert.equal(await claim(email), 'ok'); }
  time += 121000;
  assert.equal(await claim(email), 'limited');
  assert.equal(await claim('other@example.test'), 'ok');
  time += 24 * 3600 * 1000;
  assert.equal(await claim(email), 'ok');
  time += 121000;
  const race = await Promise.all([1, 2, 3].map(() => claim(email)));
  assert.equal(race.filter((result) => result === 'ok').length, 1);

  const client = await post('signInWithPassword', { email, password: 'kata-sandi-lama', returnSecureToken: true });
  const read = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents/resetLimits/total`,
    { headers: { Authorization: `Bearer ${client.idToken}` } });
  assert.equal(read.status, 403);
});
