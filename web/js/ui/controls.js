// Header controls: cascading Source -> Field -> Level pickers, display, fit,
// interval, projection. Keeps widgets and state in step both ways.
import { parseName } from '../data.js';
import { DISPLAYS } from '../displays.js';
import { intervalDays, dayLabel } from '../state.js';

const $ = (id) => document.getElementById(id);

export function initControls(lib, state) {
  const names = lib.names();
  const parsed = names.map((n) => ({ name: n, ...parseName(n) }));
  const src = $('pick-source'), fld = $('pick-field'), lev = $('pick-level');

  const fill = (sel, values, current, label = (v) => v) => {
    sel.innerHTML = '';
    for (const v of values) {
      const o = document.createElement('option');
      o.value = v; o.textContent = label(v);
      sel.appendChild(o);
    }
    if (values.includes(current)) sel.value = current;
  };
  const uniq = (a) => [...new Set(a)];
  const levelLabel = (l) => (l === '0' ? 'surface / column' : `${l} hPa`);

  function syncPickers() {
    const cur = parseName(state.get('ds') || names[0] || '');
    const sources = uniq(parsed.map((p) => p.source)).sort();
    fill(src, sources, cur.source);
    const fields = uniq(parsed.filter((p) => p.source === src.value).map((p) => p.field)).sort();
    fill(fld, fields, cur.field);
    const levels = uniq(parsed.filter((p) => p.source === src.value && p.field === fld.value).map((p) => p.level))
      .sort((a, b) => Number(a) - Number(b));
    fill(lev, levels, cur.level, levelLabel);
  }
  // choose the dataset best matching the pickers after one changes
  // keep as much of the current field/level as the new choice allows
  function choose(changed) {
    const cur = parseName(state.get('ds'));
    const s = src.value;
    const f = changed === 'source' ? cur.field : fld.value;
    const l = changed === 'level' ? lev.value : cur.level;
    const inSrc = parsed.filter((p) => p.source === s);
    const pick = inSrc.find((p) => p.field === f && p.level === l)
      || inSrc.find((p) => p.field === f) || inSrc[0];
    if (pick) state.set({ ds: pick.name });
  }
  src.addEventListener('change', () => choose('source'));
  fld.addEventListener('change', () => choose('field'));
  lev.addEventListener('change', () => choose('level'));

  const disp = $('pick-disp');
  fill(disp, DISPLAYS.map((d) => d.id), state.get('disp'), (id) => DISPLAYS.find((d) => d.id === id).label);
  disp.addEventListener('change', () => state.set({ disp: disp.value }));

  const nh = $('pick-nharm');
  nh.addEventListener('change', () => state.set({ nharm: Number(nh.value) }));

  const ic = $('int-centre'), is = $('int-span');
  const setInt = () => {
    const c = ((Math.round(Number(ic.value)) % 365) + 365) % 365;
    const s = Math.min(365, Math.max(1, Math.round(Number(is.value))));
    state.set({ int: [c, s] });
  };
  ic.addEventListener('change', setInt);
  is.addEventListener('change', setInt);

  const t0 = $('pick-t0'), sig = $('pick-sig');
  t0.addEventListener('change', () => state.set({ t0: Number(t0.value), tszoom: null }));
  sig.addEventListener('change', () => state.set({ sig: Number(sig.value) }));

  const proj = $('pick-proj'), lonc = $('pick-lonc');
  proj.addEventListener('change', () => state.set({ proj: proj.value, mapzoom: null }));
  lonc.addEventListener('change', () => state.set({ lonc: Number(lonc.value), mapzoom: null }));
  $('btn-fullmap').addEventListener('click', () => state.set({ mapzoom: null }));

  const onsetCtl = $('onset-ctl'), kind = $('pick-kind'), bg = $('pick-bg'), blo = $('band-lo'), bhi = $('band-hi');
  kind.addEventListener('change', () => state.set({ kind: kind.value }));
  bg.addEventListener('change', () => state.set({ bg: bg.value }));
  const setBand = () => {
    let a = Number(blo.value), b = Number(bhi.value);
    if (!(a > 0 && b > 0)) return;
    if (a > b) [a, b] = [b, a];
    state.set({ band: [a, b] });
  };
  blo.addEventListener('change', setBand); bhi.addEventListener('change', setBand);

  function syncAll() {
    onsetCtl.hidden = state.get('disp') !== 'onset';
    kind.value = state.get('kind'); bg.value = state.get('bg');
    [blo.value, bhi.value] = state.get('band');
    syncPickers();
    disp.value = state.get('disp');
    nh.value = String(state.get('nharm'));
    const [c, s] = state.get('int');
    ic.value = c; is.value = s;
    const days = intervalDays([c, s]);
    $('int-label').textContent = `${dayLabel(days[0])} – ${dayLabel(days[days.length - 1])}`;
    t0.value = String(state.get('t0'));
    sig.value = String(state.get('sig'));
    proj.value = state.get('proj');
    const lc = String(state.get('lonc'));
    if (![...lonc.options].some((o) => o.value === lc)) {
      const o = document.createElement('option'); o.value = lc; o.textContent = `${lc}°`; lonc.appendChild(o);
    }
    lonc.value = lc;
  }
  state.on(syncAll);
  syncAll();
}
