import { resetEmail } from './reset-email.mjs';

const emailPattern = /^[^\s@<>"]{1,64}@[^\s@<>"]{1,190}\.[^\s@<>"]{2,63}$/;
const cooldownMs = 2 * 60 * 1000;
const perAddress = 5; // each UTC day
const perDay = 200; // below the 300 of Brevo's free plan

/** Emails a password reset link that opens the Reresik page. Anyone may call
 * it, so the answer never tells whether the address has an account, and every
 * request counts towards the limits. The app falls back to Firebase's own
 * email for any answer other than 204. */
export function createReset({ link, claim, deliver, floorMs = 2500,
  sleep = (ms) => new Promise((done) => setTimeout(done, ms)) }) {
  async function run(email) {
    const allowed = await claim(email);
    if (allowed === 'recent') return 204; // The previous email is still fresh.
    if (allowed !== 'ok') return 429;
    const url = await link(email);
    if (url) await deliver(email, resetEmail(email, url));
    return 204;
  }
  return async function reset(body) {
    const email = typeof body?.email === 'string' ? body.email.trim().toLowerCase() : '';
    if (!emailPattern.test(email)) return 400;
    // Sending takes longer than skipping, so hide the difference.
    const [result] = await Promise.allSettled([run(email), sleep(floorMs)]);
    if (result.status === 'rejected') throw result.reason;
    return result.value;
  };
}

/** Counts requests in Firestore, since every function instance forgets. No
 * security rule matches `resetLimits`, so clients cannot read or write it. */
export function createResetLimits({ project, accessToken, emulatorHost, now = Date.now, timeoutMs = 8000, fetch: request = globalThis.fetch }) {
  const root = `projects/${project}/databases/(default)/documents`;
  const base = `${emulatorHost ? `http://${emulatorHost}` : 'https://firestore.googleapis.com'}/v1/`;
  return async function claim(email) {
    const day = new Date(now()).toISOString().slice(0, 10);
    const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(email)));
    const id = [...hash].map((byte) => byte.toString(16).padStart(2, '0')).join('');
    const headers = { Authorization: `Bearer ${await accessToken()}`, 'Content-Type': 'application/json' };
    const call = (path, body) => request(`${base}${root}${path}`, { method: 'POST', headers,
      body: JSON.stringify(body), signal: AbortSignal.timeout(timeoutMs) });
    const names = [`${root}/resetLimits/${id}`, `${root}/resetLimits/total`];
    const read = await call(':batchGet', { documents: names });
    if (!read.ok) throw new Error(`Limit read failed: ${read.status}`);
    const found = (await read.json()).flatMap((entry) => entry.found ?? []);
    const [own, total] = names.map((name) => {
      const document = found.find((entry) => entry.name === name);
      const fields = document?.fields ?? {};
      return { name, version: document?.updateTime, at: Number(fields.at?.integerValue ?? 0),
        count: fields.day?.stringValue === day ? Number(fields.count?.integerValue ?? 0) : 0 };
    });
    if (now() - own.at < cooldownMs) return 'recent';
    if (own.count >= perAddress || total.count >= perDay) return 'limited';
    const saved = await call(':commit', { writes: [own, total].map(({ name, version, count }) => ({
      update: { name, fields: { day: { stringValue: day }, count: { integerValue: String(count + 1) },
        at: { integerValue: String(now()) } } },
      // Two requests at once cannot both take the same slot.
      currentDocument: version ? { updateTime: version } : { exists: false },
    })) });
    await saved.body?.cancel();
    if ([400, 409].includes(saved.status)) return 'limited';
    if (!saved.ok) throw new Error(`Limit write failed: ${saved.status}`);
    return 'ok';
  };
}

/** Asks Firebase for a reset code and points it at our own page. Null when no
 * active account uses the address. */
export function createResetLink({ project, accessToken, page, emulatorHost, timeoutMs = 8000, fetch: request = globalThis.fetch }) {
  const base = emulatorHost ? `http://${emulatorHost}/identitytoolkit.googleapis.com` : 'https://identitytoolkit.googleapis.com';
  return async function link(email) {
    const response = await request(`${base}/v1/projects/${project}/accounts:sendOobCode`, {
      method: 'POST', signal: AbortSignal.timeout(timeoutMs),
      headers: { Authorization: `Bearer ${await accessToken()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ requestType: 'PASSWORD_RESET', email, returnOobLink: true }),
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) {
      if (/^(EMAIL_NOT_FOUND|USER_NOT_FOUND|USER_DISABLED)\b/.test(data.error?.message ?? '')) return null;
      throw new Error(`Reset link failed: ${response.status}`);
    }
    if (!data.oobLink) return null; // Email enumeration protection.
    const given = new URL(data.oobLink).searchParams;
    const url = new URL(page);
    for (const [key, value] of [['mode', 'resetPassword'], ['oobCode', given.get('oobCode')], ['apiKey', given.get('apiKey')], ['lang', 'id']]) {
      if (!value) throw new Error(`Reset link lacks ${key}`);
      url.searchParams.set(key, value);
    }
    return url.href;
  };
}

/** Brevo's HTTPS API; hosted functions may not reach SMTP servers. */
export function createBrevo({ key, from, timeoutMs = 10000, fetch: request = globalThis.fetch }) {
  return async function deliver(email, { subject, html }) {
    const response = await request('https://api.brevo.com/v3/smtp/email', {
      method: 'POST', signal: AbortSignal.timeout(timeoutMs),
      headers: { 'api-key': key, 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify({ sender: { name: 'Reresik', email: from }, to: [{ email }], subject, htmlContent: html }),
    });
    await response.body?.cancel();
    if (!response.ok) throw new Error(`Email delivery failed: ${response.status}`);
  };
}
