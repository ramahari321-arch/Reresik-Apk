import test from 'node:test';
import assert from 'node:assert/strict';
import { createStorage } from './storage.mjs';

test('private bucket reads and creates without overwrite or public URL', async () => {
  const calls = [];
  const storage = createStorage({ url: 'https://example.supabase.co', key: 'server-secret', bucket: 'reresik-photos',
    fetch: async (url, options) => {
      calls.push({ url, ...options });
      if (options.method === 'POST') return new Response('', { status: 409 });
      return new Response(new Uint8Array([1, 2]), { status: 200 });
    } });
  assert.equal(await storage.create('reports/member/id/before.jpg', new Uint8Array([1])), false);
  assert.deepEqual(await storage.read('reports/member/id/before.jpg'), new Uint8Array([1, 2]));
  assert.equal(calls[0].headers['x-upsert'], 'false');
  assert.equal(calls[0].headers.Authorization, 'Bearer server-secret');
  assert.match(calls[0].url.toString(), /\/storage\/v1\/object\/reresik-photos\/reports\/member\/id\/before\.jpg$/);
  assert.match(calls[1].url.toString(), /\/storage\/v1\/object\/reresik-photos\/reports\/member\/id\/before\.jpg$/);
});

test('missing object returns null; other storage errors fail closed', async () => {
  const config = { url: 'https://example.supabase.co', key: 'secret', bucket: 'private' };
  assert.equal(await createStorage({ ...config, fetch: async () => new Response('', { status: 404 }) }).read('a.jpg'), null);
  await assert.rejects(createStorage({ ...config, fetch: async () => new Response('', { status: 403 }) }).read('a.jpg'));
  assert.throws(() => createStorage({ ...config, bucket: '../public' }), /bucket/i);
});

test('Docker Kong HTTP permitted only with explicit local option', () => {
  const config = { url: 'http://kong:8000', key: 'secret', bucket: 'private' };
  assert.throws(() => createStorage(config), /configuration/);
  assert.doesNotThrow(() => createStorage({ ...config, allowDockerKong: true }));
  assert.throws(() => createStorage({ ...config, url: 'http://lan.example:8000', allowDockerKong: true }), /configuration/);
});
