// Data layer: a list of sources (each a store with catalog.json), datasets
// opened lazily, and the reductions the views need (interval means, box series).
import { fetchJSON, join, openArray } from './zarr.js';
import { NDAYS } from './state.js';

export class Library {
  constructor() {
    this.sources = [];      // [{name, url, ok, error, datasets: [entry]}]
    this.byName = new Map();// dataset name -> {source, entry}
    this.open = new Map();  // dataset name -> Promise<Dataset>
  }

  async load(configUrl = 'config.json') {
    const cfg = await fetchJSON(configUrl);
    this.config = cfg;
    for (const src of cfg.sources || []) {
      const s = { name: src.name, url: src.url, ok: false, datasets: [] };
      try {
        const cat = await fetchJSON(join(src.url, 'catalog.json'));
        s.datasets = cat.datasets || [];
        s.ok = true;
      } catch (e) {
        s.error = String(e);
      }
      this.sources.push(s);
      for (const entry of s.datasets) {
        if (!this.byName.has(entry.name)) this.byName.set(entry.name, { source: s, entry });
      }
    }
    return this;
  }

  names() { return [...this.byName.keys()].sort(); }
  entry(name) { return this.byName.get(name)?.entry; }

  dataset(name) {
    if (!this.byName.has(name)) return Promise.reject(new Error(`dataset ${name} is not in any source`));
    if (!this.open.has(name)) {
      const { source, entry } = this.byName.get(name);
      this.open.set(name, Dataset.open(join(source.url, name), entry));
    }
    return this.open.get(name);
  }
}

// "field.level.source[.sub]" -> parts
export function parseName(name) {
  const p = name.split('.');
  return { field: p[0], level: p[1] ?? '0', source: p.slice(2).join('.') || '?' };
}

export class Dataset {
  static async open(url, entry) {
    const d = new Dataset();
    d.url = url; d.entry = entry; d.name = entry.name;
    const [lat, lon] = await Promise.all([openArray(join(url, 'lat')), openArray(join(url, 'lon'))]);
    d.lat = Float64Array.from((await lat.get()).data);
    d.lon = Float64Array.from((await lon.get()).data);
    d.nlat = d.lat.length; d.nlon = d.lon.length;
    d.dlon = d.nlon > 1 ? (d.lon[d.nlon - 1] - d.lon[0]) / (d.nlon - 1) : 360;
    d.global = Math.abs(d.dlon * d.nlon - 360) < 1e-3 * 360;
    d.units = entry.units;
    d.coslat = Float64Array.from(d.lat, (v) => Math.cos(v * Math.PI / 180));
    d._arrays = {};
    return d;
  }

  array(name) {
    if (!this._arrays[name]) this._arrays[name] = openArray(join(this.url, name));
    return this._arrays[name];
  }

  // Mean over a list of days (0..364) of clim_map -> Float32Array(nlat*nlon), NaN-aware.
  async meanMap(days) {
    const a = await this.array('clim_map');
    const n = this.nlat * this.nlon, csz = a.chunks[0];
    const sum = new Float64Array(n), cnt = new Uint16Array(n);
    const byChunk = new Map();
    for (const d of days) {
      const c = Math.floor(d / csz);
      if (!byChunk.has(c)) byChunk.set(c, []);
      byChunk.get(c).push(d);
    }
    await Promise.all([...byChunk.entries()].map(async ([c, ds]) => {
      const block = await a.chunk([c, 0, 0]);
      for (const d of ds) {
        const off = (d - c * csz) * n;
        for (let i = 0; i < n; i++) {
          const v = block[off + i];
          if (v === v) { sum[i] += v; cnt[i]++; }
        }
      }
    }));
    const out = new Float32Array(n);
    for (let i = 0; i < n; i++) out[i] = cnt[i] ? sum[i] / cnt[i] : NaN;
    return out;
  }

  // cos(lat)-weighted box-mean series (365,), NaN-aware per day, from clim_ts tiles.
  async boxSeries(box) {
    const { lats, lons } = this.boxCells(box);
    if (!lats.length || !lons.length) throw new Error('the box contains no grid cells');
    const a = await this.array('clim_ts');
    const [cy, cx, cz] = a.chunks;
    const tiles = new Map();                    // "ty,tx" -> [[j, i], ...]
    for (const j of lats) for (const i of lons) {
      const key = `${Math.floor(j / cy)},${Math.floor(i / cx)}`;
      if (!tiles.has(key)) tiles.set(key, []);
      tiles.get(key).push([j, i]);
    }
    const num = new Float64Array(NDAYS), den = new Float64Array(NDAYS);
    await Promise.all([...tiles.entries()].map(async ([key, cells]) => {
      const [ty, tx] = key.split(',').map(Number);
      const block = await a.chunk([ty, tx, 0]);
      for (const [j, i] of cells) {
        const w = this.coslat[j];
        const off = ((j - ty * cy) * cx + (i - tx * cx)) * cz;
        for (let t = 0; t < NDAYS; t++) {
          const v = block[off + t];
          if (v === v) { num[t] += w * v; den[t] += w; }
        }
      }
    }));
    const out = new Float64Array(NDAYS);
    for (let t = 0; t < NDAYS; t++) out[t] = den[t] ? num[t] / den[t] : NaN;
    return { series: out, ncells: lats.length * lons.length, lats, lons };
  }

  // All box cells: {lats, lons, block: Float32Array(nla*nlo*365) cell-major,
  // latv (row latitudes), lonv (column longitudes, unwrapped and increasing)}.
  async boxBlock(box) {
    const { lats, lons } = this.boxCells(box);
    if (!lats.length || !lons.length) throw new Error('the box contains no grid cells');
    const a = await this.array('clim_ts');
    const [cy, cx, cz] = a.chunks;
    const nlo = lons.length, block = new Float32Array(lats.length * nlo * NDAYS).fill(NaN);
    const tiles = new Map();
    lats.forEach((j, r) => lons.forEach((i, q) => {
      const key = `${Math.floor(j / cy)},${Math.floor(i / cx)}`;
      if (!tiles.has(key)) tiles.set(key, []);
      tiles.get(key).push([j, i, r * nlo + q]);
    }));
    await Promise.all([...tiles.entries()].map(async ([key, cells]) => {
      const [ty, tx] = key.split(',').map(Number);
      const b = await a.chunk([ty, tx, 0]);
      for (const [j, i, c] of cells) {
        const off = ((j - ty * cy) * cx + (i - tx * cx)) * cz;
        block.set(b.subarray(off, off + NDAYS), c * NDAYS);
      }
    }));
    const latv = lats.map((j) => this.lat[j]);
    const lonv = lons.map((i, q) => this.lon[lons[0]] + q * this.dlon);
    return { lats, lons, block, latv, lonv };
  }

  // Interannual data (catalog "interann" entry and <name>/interann/ arrays), if any.
  get hasInterann() { return !!this.entry.interann; }

  // cos(lat)-weighted box mean of each year's daily values, NaN-aware:
  // {years: Int32Array(ny), rows: Float64Array(ny*365) (year-major, day 0 = Jan 1), ncells}
  async boxInterann(box) {
    if (!this.hasInterann) throw new Error(`no interannual data for ${this.name}`);
    const { lats, lons } = this.boxCells(box);
    if (!lats.length || !lons.length) throw new Error('the box contains no grid cells');
    if (!this._iyears) this._iyears = this.array('interann/years').then((a) => a.get()).then((r) => Int32Array.from(r.data));
    const a = await this.array('interann/data');
    a.maxCache = 24;                               // chunks hold every day of every year: keep few
    const years = await this._iyears, ny = years.length;
    const [cy, cx, , cz] = a.chunks, per = ny * cz;
    const tiles = new Map();
    for (const j of lats) for (const i of lons) {
      const key = `${Math.floor(j / cy)},${Math.floor(i / cx)}`;
      if (!tiles.has(key)) tiles.set(key, []);
      tiles.get(key).push([j, i]);
    }
    const num = new Float64Array(ny * NDAYS), den = new Float64Array(ny * NDAYS);
    await Promise.all([...tiles.entries()].map(async ([key, cells]) => {
      const [ty, tx] = key.split(',').map(Number);
      const block = await a.chunk([ty, tx, 0, 0]);
      for (const [j, i] of cells) {
        const w = this.coslat[j], off = ((j - ty * cy) * cx + (i - tx * cx)) * per;
        for (let k = 0; k < ny * NDAYS; k++) {
          const v = block[off + k];
          if (v === v) { num[k] += w * v; den[k] += w; }
        }
      }
    }));
    const rows = new Float64Array(ny * NDAYS);
    for (let k = 0; k < rows.length; k++) rows[k] = den[k] ? num[k] / den[k] : NaN;
    return { years, rows, ncells: lats.length * lons.length };
  }

  // harmonic coefficients (5 x ncells) of the given cells
  async harmCells(lats, lons) {
    const h = await this.harm(), n = this.nlat * this.nlon, nc = lats.length * lons.length;
    const out = new Float64Array(5 * nc);
    lats.forEach((j, r) => lons.forEach((i, q) => {
      for (let k = 0; k < 5; k++) out[k * nc + r * lons.length + q] = h[k * n + j * this.nlon + i];
    }));
    return out;
  }

  // Stored survey peaks of one pixel (CSR rows), for the one-cell self-check.
  async pixelPeaks(j, i) {
    const off = await this.array('peaks/pix_offset');
    const p = j * this.nlon + i;
    const o = (await off.get([[p, p + 2]])).data;
    if (o[1] <= o[0]) return [];
    const cols = ['kind', 'period', 'day', 'amp', 'sig'];
    const arrs = await Promise.all(cols.map((c) => this.array(`peaks/${c}`).then((a) => a.get([[o[0], o[1]]]))));
    const out = [];
    for (let r = 0; r < o[1] - o[0]; r++) {
      out.push(Object.fromEntries(cols.map((c, k) => [c, arrs[k].data[r]])));
    }
    return out;
  }

  // The whole sparse peak table (loaded once): columns as typed arrays + pixel index.
  async peaksTable() {
    if (!this._peaks) {
      this._peaks = (async () => {
        const cols = ['ilat', 'ilon', 'kind', 'period', 'day', 'amp', 'sig'];
        const arrs = await Promise.all(cols.map((c) => this.array(`peaks/${c}`).then((a) => a.get())));
        const t = Object.fromEntries(cols.map((c, k) => [c, arrs[k].data]));
        t.n = t.sig.length;
        return t;
      })();
    }
    return this._peaks;
  }

  // Harmonics (5, nlat, nlon) [mean, a1, b1, a2, b2], full amplitudes.
  async harm() {
    if (!this._harm) this._harm = this.array('harm').then((a) => a.get()).then((r) => r.data);
    return this._harm;
  }

  // Grid helpers -----------------------------------------------------------
  // index of the cell whose centre is nearest to lat (lat ascending, possibly irregular)
  latIndex(lat) {
    const L = this.lat;
    if (lat < L[0] - this.halfLat(0) || lat > L[this.nlat - 1] + this.halfLat(this.nlat - 1)) return -1;
    let lo = 0, hi = this.nlat - 1;
    while (hi - lo > 1) { const m = (lo + hi) >> 1; if (L[m] <= lat) lo = m; else hi = m; }
    return Math.abs(L[lo] - lat) <= Math.abs(L[hi] - lat) ? lo : hi;
  }
  halfLat(i) {
    const L = this.lat;
    if (this.nlat < 2) return 90;
    return i === 0 ? (L[1] - L[0]) / 2 : i === this.nlat - 1 ? (L[i] - L[i - 1]) / 2 : (L[i + 1] - L[i - 1]) / 4;
  }
  // index of nearest lon cell; any longitude (wraps for global grids)
  lonIndex(lon) {
    const rel = lon - this.lon[0];
    if (this.global) {
      return ((Math.round(rel / this.dlon) % this.nlon) + this.nlon) % this.nlon;
    }
    const w = ((rel % 360) + 360 + this.dlon / 2) % 360 - this.dlon / 2;
    const i = Math.round(w / this.dlon);
    return i >= 0 && i < this.nlon ? i : -1;
  }
  // cells inside a box [lat0, lat1, lon0, lon1] (lon range may cross the seam / exceed 360)
  boxCells(box) {
    const [la0, la1, lo0, lo1] = box;
    const lats = [], lons = [];
    for (let j = 0; j < this.nlat; j++) if (this.lat[j] >= Math.min(la0, la1) - 1e-6 && this.lat[j] <= Math.max(la0, la1) + 1e-6) lats.push(j);
    const a = Math.min(lo0, lo1), b = Math.max(lo0, lo1);
    const seen = new Set();
    for (let k = Math.ceil((a - this.lon[0]) / this.dlon - 1e-6); this.lon[0] + k * this.dlon <= b + 1e-6; k++) {
      const i = ((k % this.nlon) + this.nlon) % this.nlon;
      if (!this.global && (k < 0 || k >= this.nlon)) continue;
      if (!seen.has(i)) { seen.add(i); lons.push(i); }
    }
    return { lats, lons };
  }
}

export { NDAYS };
