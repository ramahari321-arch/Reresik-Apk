import test from 'node:test';
import assert from 'node:assert/strict';
import { jpeg } from './jpeg.mjs';

function image(width = 1280, height = 1280) {
  return new Uint8Array([0xff, 0xd8,
    0xff, 0xc0, 0, 8, 8, height >> 8, height & 255, width >> 8, width & 255, 1,
    0xff, 0xda, 0, 2, 42, 0xff, 0xd9]);
}

test('JPEG structure and max dimensions, not mere SOI/EOI', () => {
  assert.equal(jpeg(image()), true);
  assert.equal(jpeg(image(1281)), false);
  assert.equal(jpeg(image(100, 1281)), false);
  assert.equal(jpeg(new Uint8Array([0xff, 0xd8, 0xff, 0xd9])), false);
  assert.equal(jpeg(image().slice(0, -1)), false);
  const corrupt = image(); corrupt[13] = 0xff;
  assert.equal(jpeg(corrupt), false);
});
