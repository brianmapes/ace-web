// Map display registry. Each display: {id, label, cmap, symmetric, needs, compute(ds, st)}
// compute returns {field: Float32Array(nlat*nlon), units, title} or throws.
import { intervalDays, dayLabel } from './state.js';

const SOLSTICE_N = 172, SOLSTICE_S = 355;   // day index of local summer solstice (ace_harmplot.pro)

function intervalTitle(st) {
  const days = intervalDays(st.int);
  return `${dayLabel(days[0])} – ${dayLabel(days[days.length - 1])}`;
}

export const DISPLAYS = [
  {
    id: 'mean', label: 'Mean over interval', cmap: 'sequential',
    async compute(ds, st) {
      return { field: await ds.meanMap(intervalDays(st.int)), units: ds.units,
        title: `${ds.name} mean, ${intervalTitle(st)}` };
    },
  },
  {
    id: 'anom', label: 'HF anomaly (data − harmonic fit)', cmap: 'diverging', symmetric: true,
    async compute(ds, st) {
      const days = intervalDays(st.int);
      const [mean, h] = await Promise.all([ds.meanMap(days), ds.harm()]);
      const n = ds.nlat * ds.nlon, w = 2 * Math.PI / 365;
      // mean of the fit over the same days
      let c1 = 0, s1 = 0, c2 = 0, s2 = 0;
      for (const d of days) { c1 += Math.cos(w * d); s1 += Math.sin(w * d); c2 += Math.cos(2 * w * d); s2 += Math.sin(2 * w * d); }
      const k = 1 / days.length; c1 *= k; s1 *= k; c2 *= k; s2 *= k;
      const two = st.nharm === 2 ? 1 : 0;
      const out = new Float32Array(n);
      for (let i = 0; i < n; i++) {
        const fit = h[i] + h[n + i] * c1 + h[2 * n + i] * s1 + two * (h[3 * n + i] * c2 + h[4 * n + i] * s2);
        out[i] = mean[i] - fit;
      }
      return { field: out, units: ds.units,
        title: `${ds.name} HF anomaly (data − ${st.nharm}-harmonic fit), ${intervalTitle(st)}` };
    },
  },
  {
    // Onset / isochrone map: for each pixel the strongest significant wavelet
    // event of the chosen type, period band and interval. Hue = date within the
    // interval, lightness = amplitude (fading to the background where weak).
    id: 'onset', label: 'Event dates (onset map)', kind2d: true,
    async compute(ds, st) {
      const [P, h] = await Promise.all([ds.peaksTable(), ds.harm()]);
      const days = intervalDays(st.int), pos = new Int16Array(365).fill(-1);
      days.forEach((d, k) => { pos[d] = k; });
      const want = { crest: [0, 1], dip: [0, -1], rise: [1, -1], fall: [1, 1] }[st.kind] || [1, -1];
      const [b0, b1] = st.band || [25, 140], minsig = st.sig ?? 0.8;
      const n = ds.nlat * ds.nlon;
      const amp = new Float32Array(n), when = new Float32Array(n).fill(NaN);
      for (let r = 0; r < P.n; r++) {
        if (P.kind[r] !== want[0] || Math.sign(P.amp[r]) !== want[1]) continue;
        if (P.sig[r] < minsig || P.period[r] < b0 || P.period[r] > b1 || pos[P.day[r]] < 0) continue;
        const p = P.ilat[r] * ds.nlon + P.ilon[r], a = Math.abs(P.amp[r]);
        if (a > amp[p]) { amp[p] = a; when[p] = P.day[r]; }
      }
      const valid = new Uint8Array(n); for (let i = 0; i < n; i++) valid[i] = h[i] === h[i] ? 1 : 0;
      const vals = []; for (let i = 0; i < n; i++) if (amp[i] > 0) vals.push(amp[i]);
      vals.sort((a, b) => a - b);
      const amax = vals.length ? vals[Math.floor(0.95 * (vals.length - 1))] : 1;
      return {
        field: when, amp, amax, days, pos, valid, bg: st.bg || 'white', count: vals.length, units2: ds.units,
        units: 'date', hover: (i) => (!valid[i] ? 'no data' : amp[i] > 0 ? `${st.kind} on ${dayLabel(when[i])}, amplitude ${+amp[i].toPrecision(3)} ${ds.units}` : `no ${st.kind} event`),
        title: `${ds.name}: ${st.kind} events, periods ${b0}–${b1} d, I_sig ≥ ${minsig}, ${intervalTitle(st)} (${vals.length} cells)`,
      };
    },
  },
  ampDisplay('a1amp', 'Annual harmonic amplitude', 1),
  phaseDisplay('a1phase', 'Annual harmonic phase', 1),
  ampDisplay('a2amp', 'Semiannual harmonic amplitude', 2),
  phaseDisplay('a2phase', 'Semiannual harmonic phase', 2),
];

function ampDisplay(id, label, k) {
  return {
    id, label, cmap: 'sequential', static: true,
    async compute(ds) {
      const h = await ds.harm(), n = ds.nlat * ds.nlon, out = new Float32Array(n);
      for (let i = 0; i < n; i++) out[i] = Math.hypot(h[(2 * k - 1) * n + i], h[2 * k * n + i]);
      return { field: out, units: ds.units, title: `${ds.name} ${label.toLowerCase()} (full amplitude)` };
    },
  };
}

// Day of the harmonic's maximum, as days after the local summer solstice
// (172 north of the equator, 355 south; IDL ace_harmplot.pro convention).
function phaseDisplay(id, label, k) {
  return {
    id, label, cmap: 'cyclic', static: true, range: k === 1 ? [0, 365] : [0, 182.5],
    async compute(ds) {
      const h = await ds.harm(), n = ds.nlat * ds.nlon, out = new Float32Array(n);
      const period = 365 / k;
      for (let j = 0; j < ds.nlat; j++) {
        const ref = ds.lat[j] > 0 ? SOLSTICE_N : ds.lat[j] < 0 ? SOLSTICE_S : 0;
        for (let i = 0; i < ds.nlon; i++) {
          const p = j * ds.nlon + i, a = h[(2 * k - 1) * n + p], b = h[2 * k * n + p];
          const tmax = Math.atan2(b, a) / (2 * Math.PI) * period;   // day of max within one period
          out[p] = ((tmax - ref) % period + period) % period;
        }
      }
      return { field: out, units: 'days after local summer solstice',
        title: `${ds.name} ${label.toLowerCase()}: day of maximum after local summer solstice (break at equator)` };
    },
  };
}

export const displayById = (id) => DISPLAYS.find((d) => d.id === id) || DISPLAYS[0];
