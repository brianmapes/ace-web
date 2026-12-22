// Minimal Zarr v3 reader for ACE stores: regular chunk grid, default "c/i/j/k"
// keys, "bytes" (little-endian) + "gzip" codecs. Gzip is decoded with the
// browser's built-in DecompressionStream, so there are no dependencies.

const DTYPES = {
  float32: Float32Array, float64: Float64Array, int16: Int16Array, int32: Int32Array,
  uint8: Uint8Array, int8: Int8Array, uint16: Uint16Array, uint32: Uint32Array,
};

async function gunzip(buf) {
  const stream = new Blob([buf]).stream().pipeThrough(new DecompressionStream('gzip'));
  return new Response(stream).arrayBuffer();
}

export async function fetchJSON(url) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(`${r.status} ${url}`);
  return r.json();
}

export async function openGroup(url) {
  const meta = await fetchJSON(join(url, 'zarr.json'));
  if (meta.node_type !== 'group') throw new Error(`not a Zarr group: ${url}`);
  return meta.attributes || {};
}

export async function openArray(url) {
  const meta = await fetchJSON(join(url, 'zarr.json'));
  return new ZArray(url, meta);
}

export function join(...parts) {
  return parts.map((p, i) => (i ? String(p).replace(/^\/+/, '') : String(p)).replace(/\/+$/, ''))
    .join('/');
}

export class ZArray {
  constructor(url, meta) {
    if (meta.node_type !== 'array') throw new Error(`not a Zarr array: ${url}`);
    this.url = url;
    this.meta = meta;
    this.shape = meta.shape;
    this.chunks = meta.chunk_grid.configuration.chunk_shape;
    this.T = DTYPES[meta.data_type];
    if (!this.T) throw new Error(`unsupported dtype ${meta.data_type}`);
    const names = meta.codecs.map((c) => c.name);
    this.gzip = names.includes('gzip');
    if (names.some((n) => !['bytes', 'gzip'].includes(n))) throw new Error(`unsupported codecs ${names}`);
    const endian = meta.codecs.find((c) => c.name === 'bytes')?.configuration?.endian;
    if (endian === 'big') throw new Error('big-endian chunks not supported');
    const fv = meta.fill_value;
    this.fill = fv === 'NaN' ? NaN : fv === 'Infinity' ? Infinity : fv === '-Infinity' ? -Infinity : (fv ?? 0);
    this.sep = meta.chunk_key_encoding?.configuration?.separator ?? '/';
    this.attrs = meta.attributes || {};
    this.dims = meta.dimension_names || [];
    this.cache = new Map();          // chunk key -> Promise<TypedArray>
    this.maxCache = 256;
  }

  chunkSize() { return this.chunks.reduce((a, b) => a * b, 1); }

  // Fetch one chunk (cached). coords: chunk indices.
  chunk(coords) {
    const key = ['c', ...coords].join(this.sep);
    let p = this.cache.get(key);
    if (p) { this.cache.delete(key); this.cache.set(key, p); return p; }   // LRU bump
    p = (async () => {
      const r = await fetch(join(this.url, key));
      if (r.status === 404) return new this.T(this.chunkSize()).fill(this.fill);
      if (!r.ok) throw new Error(`${r.status} ${this.url}/${key}`);
      let buf = await r.arrayBuffer();
      if (this.gzip) buf = await gunzip(buf);
      return new this.T(buf);
    })();
    p.catch(() => this.cache.delete(key));
    this.cache.set(key, p);
    if (this.cache.size > this.maxCache) this.cache.delete(this.cache.keys().next().value);
    return p;
  }

  // Read a hyper-rectangle. sel: [[start, stop), ...] per dimension (default: all).
  // Returns {data: TypedArray (C order), shape}.
  async get(sel) {
    const nd = this.shape.length;
    sel = sel || this.shape.map((n) => [0, n]);
    const outShape = sel.map(([a, b]) => b - a);
    const out = new this.T(outShape.reduce((a, b) => a * b, 1));
    // chunk index ranges per dim
    const cr = sel.map(([a, b], d) => [Math.floor(a / this.chunks[d]), Math.floor((b - 1) / this.chunks[d])]);
    const coordsList = [];
    const rec = (d, acc) => {
      if (d === nd) { coordsList.push(acc.slice()); return; }
      for (let c = cr[d][0]; c <= cr[d][1]; c++) { acc[d] = c; rec(d + 1, acc); }
    };
    rec(0, new Array(nd));
    const chunks = await Promise.all(coordsList.map((c) => this.chunk(c)));
    const cstr = strides(this.chunks), ostr = strides(outShape);
    coordsList.forEach((cc, k) => {
      const src = chunks[k];
      // overlap of this chunk with sel, in global coords
      const lo = [], hi = [];
      for (let d = 0; d < nd; d++) {
        const c0 = cc[d] * this.chunks[d];
        lo[d] = Math.max(sel[d][0], c0);
        hi[d] = Math.min(sel[d][1], c0 + this.chunks[d]);
      }
      copyBlock(src, out, lo, hi, cc.map((c, d) => c * this.chunks[d]), sel.map((s) => s[0]), cstr, ostr, nd);
    });
    return { data: out, shape: outShape };
  }
}

function strides(shape) {
  const s = new Array(shape.length);
  let acc = 1;
  for (let d = shape.length - 1; d >= 0; d--) { s[d] = acc; acc *= shape[d]; }
  return s;
}

function copyBlock(src, out, lo, hi, srcOrigin, outOrigin, sstr, ostr, nd) {
  const last = nd - 1;
  const rec = (d, sOff, oOff) => {
    if (d === last) {
      const n = hi[d] - lo[d];
      const s0 = sOff + (lo[d] - srcOrigin[d]) * sstr[d];
      const o0 = oOff + (lo[d] - outOrigin[d]) * ostr[d];
      out.set(src.subarray(s0, s0 + n), o0);
      return;
    }
    for (let i = lo[d]; i < hi[d]; i++) {
      rec(d + 1, sOff + (i - srcOrigin[d]) * sstr[d], oOff + (i - outOrigin[d]) * ostr[d]);
    }
  };
  rec(0, 0, 0);
}
