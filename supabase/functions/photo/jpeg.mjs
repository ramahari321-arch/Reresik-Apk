/** Mirrors photo_service JPEG segment and dimension validation. */
export function jpeg(bytes) {
  if (!bytes.length || bytes.length > 1024 * 1024 || bytes[0] !== 0xff ||
      bytes[1] !== 0xd8 || bytes[bytes.length - 2] !== 0xff ||
      bytes[bytes.length - 1] !== 0xd9) return false;
  let offset = 2;
  let dimensions = false;
  while (offset < bytes.length - 2) {
    if (bytes[offset++] !== 0xff) return false;
    while (bytes[offset] === 0xff) offset++;
    const marker = bytes[offset++];
    if (marker === 0xd9 || marker === 0x00 || marker === 0xd8 ||
        (marker >= 0xd0 && marker <= 0xd7)) return false;
    if (offset + 2 > bytes.length - 2) return false;
    const size = (bytes[offset] << 8) | bytes[offset + 1];
    if (size < 2 || offset + size > bytes.length - 2) return false;
    if ([0xc0, 0xc1, 0xc2, 0xc3].includes(marker)) {
      if (size < 8) return false;
      const height = (bytes[offset + 3] << 8) | bytes[offset + 4];
      const width = (bytes[offset + 5] << 8) | bytes[offset + 6];
      if (!height || !width || height > 1280 || width > 1280) return false;
      dimensions = true;
    }
    if (marker === 0xda) {
      if (!dimensions) return false;
      for (let i = offset + size; i < bytes.length - 2; i++) {
        if (bytes[i] !== 0xff) continue;
        const next = bytes[++i];
        if (next !== 0x00 && !(next >= 0xd0 && next <= 0xd7)) return false;
      }
      return true;
    }
    offset += size;
  }
  return false;
}
