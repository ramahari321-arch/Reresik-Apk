/** Supabase Storage REST adapter. Secret key belongs only in server runtime. */
export function createStorage({ url, key, bucket, allowLoopback = false, allowDockerKong = false, fetch: request = globalThis.fetch }) {
  const base = new URL(url);
  if (!(base.protocol === 'https:' || (base.protocol === 'http:' &&
      ((allowLoopback && ['127.0.0.1', 'localhost'].includes(base.hostname)) ||
       (allowDockerKong && base.hostname === 'kong' && base.port === '8000')))) || base.pathname !== '/' || !key ||
      !/^[a-z0-9][a-z0-9_-]{0,62}$/.test(bucket || '')) throw new Error('Invalid private bucket configuration');
  const headers = { apikey: key, Authorization: `Bearer ${key}` };
  const objectUrl = (path) => {
    if (!/^[A-Za-z0-9_/-]+\.jpg$/.test(path) || path.includes('..')) throw new Error('Invalid photo path');
    return new URL(`/storage/v1/object/${bucket}/${path.split('/').map(encodeURIComponent).join('/')}`, base);
  };
  return {
    async read(path) {
      const response = await request(objectUrl(path), { method: 'GET', headers });
      if (response.status === 404) return null;
      if (response.status === 400) {
        const error = await response.json().catch(() => null);
        if (error?.code === 'NoSuchKey' && error?.statusCode === '404') return null;
      }
      if (!response.ok) throw new Error(`Storage read failed: ${response.status}`);
      const bytes = new Uint8Array(await response.arrayBuffer());
      if (bytes.length > 1024 * 1024) throw new Error('Storage object too large');
      return bytes;
    },
    async create(path, bytes) {
      const response = await request(objectUrl(path), { method: 'POST',
        headers: { ...headers, 'Content-Type': 'image/jpeg', 'x-upsert': 'false' }, body: bytes });
      if (response.status === 409) return false;
      if (response.status === 400) {
        const error = await response.json().catch(() => null);
        if (error?.code === 'KeyAlreadyExists' && error?.statusCode === '409') return false;
      }
      if (!response.ok) throw new Error(`Storage create failed: ${response.status}`);
      return true;
    },
  };
}
