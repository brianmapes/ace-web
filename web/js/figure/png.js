// PNG metadata: write tEXt chunks (the ACE link and session) and a pHYs chunk
// (the print resolution), and read the session back from a dropped figure.

const CRC = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; }
  return t;
})();
function crc32(bytes) {
  let c = 0xffffffff;
  for (const b of bytes) c = CRC[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
// ASCII only (tEXt is Latin-1): escape anything else the JSON way
const ascii = (s) => s.replace(/[^\x20-\x7e\n]/g, (ch) => '\\u' + ch.charCodeAt(0).toString(16).padStart(4, '0'));

function chunk(type, data) {
  const out = new Uint8Array(12 + data.length), dv = new DataView(out.buffer);
  dv.setUint32(0, data.length);
  for (let i = 0; i < 4; i++) out[4 + i] = type.charCodeAt(i);
  out.set(data, 8);
  dv.setUint32(8 + data.length, crc32(out.subarray(4, 8 + data.length)));
  return out;
}
function textChunk(key, value) {
  const s = `${key}\0${ascii(value)}`, b = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i);
  return chunk('tEXt', b);
}

// Insert chunks after IHDR. texts: {key: value}; dpi: number
export async function pngWithMetadata(blob, texts, dpi) {
  const src = new Uint8Array(await blob.arrayBuffer());
  const ihdrEnd = 8 + 8 + 13 + 4;                 // signature + IHDR (len, type, 13 data bytes, crc)
  const parts = [src.subarray(0, ihdrEnd)];
  if (dpi) {
    const ppm = Math.round(dpi / 0.0254), d = new Uint8Array(9), dv = new DataView(d.buffer);
    dv.setUint32(0, ppm); dv.setUint32(4, ppm); d[8] = 1;
    parts.push(chunk('pHYs', d));
  }
  for (const [k, v] of Object.entries(texts)) if (v) parts.push(textChunk(k, v));
  parts.push(src.subarray(ihdrEnd));
  return new Blob(parts, { type: 'image/png' });
}

// Read all tEXt chunks of a PNG -> {key: value}
export function readPngText(buf) {
  const b = new Uint8Array(buf), dv = new DataView(b.buffer, b.byteOffset, b.byteLength), out = {};
  if (b[1] !== 0x50 || b[2] !== 0x4e || b[3] !== 0x47) return out;
  for (let p = 8; p + 8 <= b.length;) {
    const len = dv.getUint32(p), type = String.fromCharCode(...b.subarray(p + 4, p + 8));
    if (type === 'tEXt') {
      const data = b.subarray(p + 8, p + 8 + len), z = data.indexOf(0);
      let s = '';
      for (let i = z + 1; i < data.length; i++) s += String.fromCharCode(data[i]);
      out[String.fromCharCode(...data.subarray(0, z))] = s;
    }
    if (type === 'IEND') break;
    p += 12 + len;
  }
  return out;
}

// The embedded ACE session file text of a figure (PNG or SVG), or null.
export async function sessionTextFromFigure(file) {
  if (/\.png$/i.test(file.name) || file.type === 'image/png') {
    return readPngText(await file.arrayBuffer())['ace-session'] || null;
  }
  if (/\.svg$/i.test(file.name) || file.type === 'image/svg+xml') {
    const doc = new DOMParser().parseFromString(await file.text(), 'image/svg+xml');
    return doc.getElementById('ace-session')?.textContent || null;
  }
  return null;
}
