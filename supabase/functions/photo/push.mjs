/** Sends FCM messages to every phone an account registered. Uses the service
 * account over REST, so the device list never passes through a client. */
export function createPush({ project, accessToken, timeoutMs = 8000, fetch: request = globalThis.fetch }) {
  const firestore = 'https://firestore.googleapis.com/v1/';
  const root = `projects/${project}/databases/(default)/documents`;
  async function call(url, token, options = {}) {
    return request(url, { ...options, signal: AbortSignal.timeout(timeoutMs),
      headers: { Authorization: `Bearer ${token}`, ...(options.body ? { 'Content-Type': 'application/json' } : {}) } });
  }
  return async function send(uid, { title, body, tag, target }) {
    const token = await accessToken();
    const list = await call(`${firestore}${root}/users/${uid}/devices?pageSize=10`, token);
    if (!list.ok) {
      await list.body?.cancel();
      throw new Error(`Device list failed: ${list.status}`);
    }
    const devices = (await list.json()).documents ?? [];
    const results = await Promise.all(devices.map(async (device) => {
      const sent = await call(`https://fcm.googleapis.com/v1/projects/${project}/messages:send`, token, {
        method: 'POST',
        body: JSON.stringify({ message: {
          fid: device.name.split('/').pop(), // Firebase installation ID.
          notification: { title, body },
          // The app ignores a tap that belongs to another account on the phone.
          data: { uid, target },
          android: { priority: 'HIGH', collapse_key: tag.slice(0, 64),
            notification: { channel_id: 'reresik_updates', tag } },
        } }),
      });
      await sent.body?.cancel();
      // FCM answers 404 once the app is uninstalled or unregistered.
      if (sent.status === 404) await (await call(firestore + device.name, token, { method: 'DELETE' })).body?.cancel();
      return sent.ok || sent.status === 404;
    }));
    if (results.includes(false)) throw new Error('Push delivery failed');
  };
}

/** Service account tokens last an hour; reuse one until shortly before that. */
export function cacheAccessToken(fetchToken, now = Date.now) {
  let cached;
  let expires = 0;
  return async () => {
    if (!cached || now() >= expires) {
      const { access_token: token, expires_in: seconds } = await fetchToken();
      cached = token;
      expires = now() + (seconds - 300) * 1000;
    }
    return cached;
  };
}
