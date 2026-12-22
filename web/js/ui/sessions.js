// Sessions: saved views with titles and notes, as plain ace-session/1 files
// (docs/session-format.md). Sources:
//   Library   - published files listed in sessions/index.json (read-only)
//   Workspace - sessions saved in this browser (localStorage), exported to files
// Every entry is an <a href="#state"> link, so Cmd/Ctrl/middle-click opens a
// new tab in any browser. Unknown fields in sessions are kept.
import { sessionTextFromFigure } from '../figure/png.js';
import { DEFAULTS, parseHash, toHash } from '../state.js';
import { fetchJSON } from '../zarr.js';

const FORMAT = 'ace-session/1';
const WS_KEY = 'ace.workspace.v1';
const LAST_KEY = 'ace.last.v1';
const AUTHOR_KEY = 'ace.author';
const $ = (id) => document.getElementById(id);

// ---------------------------------------------------------------- helpers
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
// Simple Markdown, drawn safely: escape first, then a few inline rules.
export function renderNotes(text) {
  return esc(text).split(/\n\s*\n/).map((p) => '<p>' + p
    .replace(/`([^`]+)`/g, '<code>$1</code>')
    .replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>')
    .replace(/\*([^*]+)\*/g, '<i>$1</i>')
    .replace(/\[([^\]]+)\]\((https?:\/\/[^)\s]+)\)/g, '<a href="$2" target="_blank" rel="noopener">$1</a>')
    .replace(/\n/g, '<br>') + '</p>').join('');
}
const uuid = () => (crypto.randomUUID ? crypto.randomUUID()
  : 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => { const r = Math.random() * 16 | 0; return (c === 'x' ? r : (r & 3 | 8)).toString(16); }));
const nowIso = () => new Date().toISOString().replace(/\.\d+Z$/, 'Z');
const stamp = () => new Date().toISOString().slice(0, 10).replace(/-/g, '');

// state object <-> URL; a session's link also names it (s=lib:path or s=ws:id)
export function stateHash(st, ref) {
  const h = toHash({ ...DEFAULTS, ...st });
  return ref ? `${h}&s=${encodeURIComponent(ref)}` : h;
}
// the non-default keys of the current state, plus any unknown keys a session carried
function compactState(st, extra = {}) {
  const out = { ...extra };
  for (const k of Object.keys(DEFAULTS)) {
    if (k === 'ds' || JSON.stringify(st[k]) !== JSON.stringify(DEFAULTS[k])) out[k] = st[k];
  }
  return out;
}

function download(name, doc) {
  const blob = new Blob([JSON.stringify(doc, null, 2) + '\n'], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob); a.download = name;
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}

// Parse a dropped or picked file: a collection or a bare session.
export function parseSessionFile(text, name = 'file') {
  const doc = JSON.parse(text);
  if (doc && Array.isArray(doc.sessions)) {
    if (doc.format && doc.format !== FORMAT) throw new Error(`${name}: format ${doc.format}, expected ${FORMAT}`);
    return doc.sessions;
  }
  if (doc && doc.state) return [doc];
  throw new Error(`${name}: not an ACE session file`);
}

// ---------------------------------------------------------------- workspace
class Workspace {
  constructor() { this.load(); }
  load() {
    try { this.doc = JSON.parse(localStorage.getItem(WS_KEY)) || null; } catch { this.doc = null; }
    if (!this.doc || !Array.isArray(this.doc.sessions)) this.doc = { format: FORMAT, sessions: [], lastExport: null };
  }
  save() { localStorage.setItem(WS_KEY, JSON.stringify(this.doc)); }
  get sessions() { return this.doc.sessions; }
  get(id) { return this.sessions.find((s) => s.id === id); }
  put(s) {
    const i = this.sessions.findIndex((x) => x.id === s.id);
    if (i >= 0) this.sessions[i] = s; else this.sessions.push(s);
    this.save();
  }
  remove(id) { this.doc.sessions = this.sessions.filter((s) => s.id !== id); this.save(); }
  unexported() { const t = this.doc.lastExport || ''; return this.sessions.filter((s) => (s.modified || '') > t).length; }
  markExported() { this.doc.lastExport = nowIso(); this.save(); }
}

// ---------------------------------------------------------------- main
export function initSessions(state, lib, { arrivedWithHash, initialRef, shortLink, status }) {
  const ws = new Workspace();
  let library = [];          // [{...session, path}]
  let libFolders = [];
  let libError = '';
  let selecting = false;
  const selected = new Set();// refs: lib:path | ws:id
  const libPath = lib.config?.sessions || 'sessions/index.json';
  const libBase = libPath.replace(/[^/]*$/, '');

  const drawer = $('drawer'), list = $('drawer-list'), search = $('drawer-search');
  const bar = $('sessionbar');

  const byRef = (ref) => {
    if (!ref) return null;
    if (ref.startsWith('ws:')) { const s = ws.get(ref.slice(3)); return s && { s, ref, where: 'ws' }; }
    if (ref.startsWith('lib:')) { const s = library.find((x) => x.path === ref.slice(4)); return s && { s, ref, where: 'lib' }; }
    return null;
  };

  // ----- library
  fetchJSON(libPath).then((idx) => {
    library = idx.sessions || []; libFolders = idx.folders || [];
    render(); showOpened();
  }).catch((e) => { libError = /404/.test(String(e)) ? 'No published library yet.' : `Library not available (${e.message || e}).`; render(); });

  // ----- drawer
  $('btn-sessions').addEventListener('click', () => toggleDrawer());
  $('drawer-close').addEventListener('click', () => toggleDrawer(false));
  function toggleDrawer(open = drawer.hidden) {
    drawer.hidden = !open;
    $('btn-sessions').setAttribute('aria-expanded', String(open));
    if (open) { render(); search.focus(); }
  }
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !drawer.hidden && !document.querySelector('dialog[open]')) toggleDrawer(false); });
  search.addEventListener('input', () => render());
  $('btn-select').addEventListener('click', () => { selecting = !selecting; if (!selecting) selected.clear(); render(); });

  function matches(s, q) {
    if (!q) return true;
    const hay = [s.title, s.notes, s.folder, s.author, s.state?.ds].join(' ').toLowerCase();
    return q.split(/\s+/).every((w) => hay.includes(w));
  }

  function entryHTML(s, ref, where) {
    const has = lib.byName.has(s.state?.ds);
    const href = stateHash(s.state || {}, ref);
    const notes = (s.notes || '').replace(/\s+/g, ' ').slice(0, 300);
    return `<div class="entry${has ? '' : ' missing'}" data-ref="${esc(ref)}">
      ${selecting ? `<input type="checkbox" class="sel" ${selected.has(ref) ? 'checked' : ''} aria-label="select">` : ''}
      <a href="${esc(href)}" title="${esc(notes || s.title)}">${esc(s.title || '(untitled)')}</a>
      <span class="ds" title="${has ? 'dataset' : 'dataset not in the available sources'}">${esc(s.state?.ds || '')}${has ? '' : ' ⚠'}</span>
      ${where === 'ws' ? `<button class="mini" data-act="edit" title="Edit title, folder, notes">✎</button><button class="mini" data-act="del" title="Delete from this browser">×</button>` : ''}
    </div>`;
  }

  // group entries into a folder tree of <details>
  function treeHTML(items, where, folderOrder = []) {
    const q = search.value.trim().toLowerCase();
    const shown = items.filter(({ s }) => matches(s, q));
    if (!shown.length) return `<p class="muted small">${q ? 'No matches.' : 'Empty.'}</p>`;
    const root = { name: '', kids: new Map(), items: [] };
    for (const it of shown) {
      let node = root;
      for (const part of (it.s.folder || '').split('/').filter(Boolean)) {
        if (!node.kids.has(part)) node.kids.set(part, { name: part, kids: new Map(), items: [] });
        node = node.kids.get(part);
      }
      node.items.push(it);
    }
    const order = (path) => { const i = folderOrder.indexOf(path); return i < 0 ? 1e9 : i; };
    const walk = (node, path) => {
      const kids = [...node.kids.values()].sort((a, b) => {
        const pa = path ? `${path}/${a.name}` : a.name, pb = path ? `${path}/${b.name}` : b.name;
        return order(pa) - order(pb) || a.name.localeCompare(b.name);
      });
      let html = node.items.map(({ s, ref }) => entryHTML(s, ref, where)).join('');
      for (const k of kids) {
        const p = path ? `${path}/${k.name}` : k.name;
        html += `<details ${q || path === '' ? 'open' : ''}><summary>${esc(k.name)}</summary><div class="kids">${walk(k, p)}</div></details>`;
      }
      return html;
    };
    return walk(root, '');
  }

  function render() {
    if (drawer.hidden) return;
    const libItems = library.map((s) => ({ s, ref: `lib:${s.path}` }));
    const wsItems = ws.sessions.map((s) => ({ s, ref: `ws:${s.id}` }));
    const un = ws.unexported();
    list.innerHTML = `
      <section><h3>Library <span class="muted small">published</span></h3>
        ${libError ? `<p class="muted small">${esc(libError)}</p>` : treeHTML(libItems, 'lib', libFolders)}</section>
      <section><h3>Workspace <span class="muted small">this browser only</span></h3>
        <p class="small ${un ? 'warn' : 'muted'}">${ws.sessions.length} saved${un ? ` · ${un} not yet exported to a file` : ''}
          ${ws.doc.lastExport ? ` · last export ${ws.doc.lastExport.slice(0, 10)}` : ''}
          ${ws.sessions.length ? '<button class="mini wide" data-act="export-ws">Export workspace…</button>' : ''}</p>
        ${treeHTML(wsItems, 'ws')}</section>`;
    $('select-tools').hidden = !selecting;
    $('btn-select').textContent = selecting ? 'Done' : 'Select…';
    $('sel-count').textContent = `${selected.size} selected`;
  }

  list.addEventListener('change', (e) => {
    if (!e.target.classList.contains('sel')) return;
    const ref = e.target.closest('.entry').dataset.ref;
    e.target.checked ? selected.add(ref) : selected.delete(ref);
    $('sel-count').textContent = `${selected.size} selected`;
  });
  list.addEventListener('click', (e) => {
    const b = e.target.closest('button[data-act]');
    if (!b) return;
    const act = b.dataset.act;
    if (act === 'export-ws') return exportSessions(ws.sessions, `ace-workspace-${stamp()}.ace.json`, true);
    const ref = b.closest('.entry').dataset.ref, hit = byRef(ref);
    if (!hit) return;
    if (act === 'del' && confirm(`Delete "${hit.s.title}" from this browser's workspace?`)) { ws.remove(hit.s.id); render(); }
    if (act === 'edit') openSave(hit.s);
  });

  // ----- opened-session bar (shows title + notes of the session a link named)
  let openedRef = initialRef;
  function showOpened() {
    const ref = parseHash(location.hash).s || null;
    if (ref) openedRef = ref;
    const hit = byRef(openedRef);
    if (!hit) { bar.hidden = true; return; }
    const { s } = hit;
    // a short link (#s=lib:path with no state) opens that session's view, once
    if (shortLink && openedRef === initialRef && s.state) {
      shortLink = false;
      location.replace(stateHash(s.state, initialRef));
      return;
    }
    bar.hidden = false;
    bar.innerHTML = `<details><summary><b>${esc(s.title)}</b>
      <span class="muted">${esc(s.folder || '')}${s.author ? ' · ' + esc(s.author) : ''}${hit.where === 'lib' ? ' · library' : ' · workspace'}</span>
      ${lib.byName.has(s.state?.ds) ? '' : `<span class="warn"> · needs dataset ${esc(s.state?.ds)}, not in these sources (try the Full library or Pro mode)</span>`}</summary>
      <div class="notes">${renderNotes(s.notes || '(no notes)')}</div></details>
      <button class="mini" id="bar-close" title="Hide">×</button>`;
    $('bar-close').onclick = () => { openedRef = null; bar.hidden = true; };
  }
  window.addEventListener('hashchange', showOpened);

  // ----- save / edit dialog
  const dlg = $('dlg-save');
  let editing = null;        // session being edited (workspace), or null for a new one
  $('btn-save').addEventListener('click', () => {
    const hit = byRef(openedRef);
    openSave(null, hit?.where === 'ws' ? hit.s : null);
  });
  function folderList() {
    return [...new Set([...libFolders, ...ws.sessions.map((s) => s.folder).filter(Boolean)])].sort();
  }
  function openSave(edit, updatable = null) {
    editing = edit;
    const base = edit || updatable;
    $('save-heading').textContent = edit ? 'Edit session' : 'Save this view';
    $('save-title').value = base?.title || '';
    $('save-folder').value = base?.folder || '';
    $('save-notes').value = base?.notes || '';
    $('save-author').value = base?.author || localStorage.getItem(AUTHOR_KEY) || '';
    $('folder-options').innerHTML = folderList().map((f) => `<option value="${esc(f)}">`).join('');
    $('save-update-row').hidden = !updatable || !!edit;
    $('save-update').checked = !!updatable;
    $('save-update-title').textContent = updatable?.title || '';
    dlg._updatable = updatable;
    $('save-state-row').hidden = !edit;
    $('save-state').checked = false;
    dlg.showModal();
    $('save-title').focus();
  }
  function collect() {
    const author = $('save-author').value.trim();
    if (author) localStorage.setItem(AUTHOR_KEY, author);
    const upd = editing || ($('save-update').checked ? dlg._updatable : null);
    const s = upd ? { ...upd } : { id: uuid(), created: nowIso() };
    s.title = $('save-title').value.trim() || 'Untitled view';
    s.folder = $('save-folder').value.trim();
    s.notes = $('save-notes').value;
    if (author) s.author = author; else delete s.author;
    if (!editing || $('save-state').checked) {
      const known = new Set(Object.keys(DEFAULTS));
      const extra = Object.fromEntries(Object.entries(upd?.state || {}).filter(([k]) => !known.has(k)));
      s.state = compactState(state.all, extra);
    }
    s.modified = nowIso();
    return s;
  }
  $('save-ws').addEventListener('click', (e) => {
    e.preventDefault();
    const s = collect(); ws.put(s); dlg.close();
    openedRef = `ws:${s.id}`;
    history.replaceState(null, '', stateHash(state.all, openedRef));
    showOpened(); render();
    status(`Saved “${s.title}” to this browser's workspace. Export it to a file to keep or share it.`);
  });
  $('save-file').addEventListener('click', (e) => {
    e.preventDefault();
    const s = collect(); ws.put(s); dlg.close(); render();
    download(`${(s.title || 'session').replace(/[^\w.-]+/g, '_').slice(0, 60)}.ace.json`, { format: FORMAT, sessions: [s] });
  });
  $('save-cancel').addEventListener('click', (e) => { e.preventDefault(); dlg.close(); });

  // ----- export
  function selectedSessions() { return [...selected].map(byRef).filter(Boolean).map((h) => h.s); }
  function exportSessions(arr, name, fromWorkspace) {
    if (!arr.length) return status('Nothing selected to export.', true);
    const clean = arr.map(({ path, ...s }) => s);       // drop the library's index-only field
    download(name, { format: FORMAT, sessions: clean });
    if (fromWorkspace || arr.some((s) => ws.get(s.id))) { ws.markExported(); render(); }
    status(`Exported ${arr.length} session${arr.length > 1 ? 's' : ''} to ${name} (in your downloads).`);
  }
  $('btn-export-sel').addEventListener('click', () => exportSessions(selectedSessions(), `ace-sessions-${stamp()}.ace.json`));
  const dlgLib = $('dlg-library');
  $('btn-export-lib').addEventListener('click', () => {
    const arr = selectedSessions();
    if (!arr.length) return status('Select sessions first (tick the boxes).', true);
    $('lib-rows').innerHTML = arr.map((s, i) => `<tr><td>${esc(s.title)}</td>
      <td><input list="folder-options-lib" data-i="${i}" value="${esc(s.folder || 'Start here')}"></td></tr>`).join('');
    $('folder-options-lib').innerHTML = ['Start here', ...folderList()].map((f) => `<option value="${esc(f)}">`).join('');
    dlgLib._arr = arr;
    dlgLib.showModal();
  });
  $('lib-all').addEventListener('change', (e) => {
    if (e.target.value) $('lib-rows').querySelectorAll('input').forEach((inp) => { inp.value = e.target.value; });
  });
  $('lib-ok').addEventListener('click', (e) => {
    e.preventDefault();
    const out = dlgLib._arr.map((s, i) => ({ ...s, folder: $('lib-rows').querySelector(`[data-i="${i}"]`).value.trim(), modified: nowIso() }));
    const name = `for-library-${stamp()}.ace.json`;
    exportSessions(out, name);
    dlgLib.close();
    status(`Wrote ${name}. To publish: aceprep sessions add ~/Downloads/${name}, then commit web/sessions/.`);
  });
  $('lib-cancel').addEventListener('click', (e) => { e.preventDefault(); dlgLib.close(); });

  // ----- import (picker or drag-drop)
  const dlgImp = $('dlg-import');
  $('btn-import').addEventListener('click', () => $('import-file').click());
  $('import-file').addEventListener('change', (e) => { importFiles([...e.target.files]); e.target.value = ''; });
  window.addEventListener('dragover', (e) => { if ([...e.dataTransfer.types].includes('Files')) { e.preventDefault(); document.body.classList.add('dropping'); } });
  window.addEventListener('dragleave', (e) => { if (!e.relatedTarget) document.body.classList.remove('dropping'); });
  window.addEventListener('drop', (e) => {
    document.body.classList.remove('dropping');
    if (!e.dataTransfer.files.length) return;
    e.preventDefault();
    importFiles([...e.dataTransfer.files]);
  });

  async function importFiles(files) {
    const rows = [], errors = [];
    for (const f of files) {
      try {
        let text;
        if (/\.(png|svg)$/i.test(f.name) || /^image\/(png|svg)/.test(f.type)) {      // an ACE figure carries its session
          text = await sessionTextFromFigure(f);
          if (!text) throw new Error(`${f.name}: no ACE view embedded in this image`);
        } else text = await f.text();
        for (const s of parseSessionFile(text, f.name)) rows.push({ s, file: f.name });
      } catch (e) { errors.push(String(e.message || e)); }
    }
    if (!rows.length) return status(errors.join('; ') || 'No sessions found.', true);
    $('imp-errors').textContent = errors.join('; ');
    $('imp-rows').innerHTML = rows.map(({ s, file }, i) => {
      const clash = s.id && ws.get(s.id);
      const has = lib.byName.has(s.state?.ds);
      return `<tr><td><input type="checkbox" data-i="${i}" checked></td>
        <td>${esc(s.title || '(untitled)')}<div class="muted small">${esc(file)}</div></td>
        <td>${esc(s.author || '')}</td><td>${esc(s.folder || '')}</td>
        <td>${esc(s.state?.ds || '')}${has ? '' : ' <span class="warn" title="not in the available sources">⚠ not available</span>'}</td>
        <td>${clash ? `<select data-c="${i}"><option value="replace">replace mine</option><option value="both">keep both</option><option value="skip">skip</option></select>` : '<span class="muted">new</span>'}</td></tr>`;
    }).join('');
    dlgImp._rows = rows;
    $('imp-folder').value = '';
    dlgImp.showModal();
  }
  $('imp-ok').addEventListener('click', (e) => {
    e.preventDefault();
    const prefix = $('imp-folder').value.trim().replace(/\/+$/, '');
    let n = 0;
    dlgImp._rows.forEach(({ s }, i) => {
      if (!$('imp-rows').querySelector(`[data-i="${i}"]`).checked) return;
      const how = $('imp-rows').querySelector(`[data-c="${i}"]`)?.value || 'new';
      if (how === 'skip') return;
      const t = { ...s };
      if (!t.id || how === 'both') { t.id = uuid(); if (how === 'both') t.title = `${t.title} (imported)`; }
      if (prefix) t.folder = t.folder ? `${prefix}/${t.folder}` : prefix;
      if (!t.state) return;
      t.modified = t.modified || nowIso();
      ws.put(t); n++;
    });
    dlgImp.close();
    toggleDrawer(true); render();
    status(`Imported ${n} session${n === 1 ? '' : 's'} into this browser's workspace.`);
  });
  $('imp-cancel').addEventListener('click', (e) => { e.preventDefault(); dlgImp.close(); });

  // ----- copy link, open with another dataset
  $('btn-link').addEventListener('click', async () => {
    const url = location.href;
    try { await navigator.clipboard.writeText(url); status('Link to this view copied.'); }
    catch { prompt('Copy this link:', url); }
  });
  const pop = $('openwith');
  $('btn-openwith').addEventListener('click', (e) => {
    e.stopPropagation();
    if (!pop.hidden) { pop.hidden = true; return; }
    const cur = state.get('ds'), [field, level] = cur.split('.');
    const names = lib.names().filter((n) => n !== cur);
    const same = names.filter((n) => n.split('.')[0] === field);
    const groups = [['Same field, other sources and levels', same.filter((n) => n.split('.')[1] === level).concat(same.filter((n) => n.split('.')[1] !== level))],
      ['Other fields', names.filter((n) => n.split('.')[0] !== field)]];
    pop.innerHTML = '<p class="small muted">Opens this same box, interval and display with another dataset in a new tab, for side-by-side comparison.</p>' +
      groups.filter(([, l]) => l.length).map(([h, l]) => `<h4>${h}</h4>` + l.map((n) =>
        `<a href="${esc(stateHash({ ...state.all, ds: n }))}" target="_blank" rel="noopener">${esc(n)}</a>`).join('')).join('');
    pop.hidden = false;
  });
  document.addEventListener('click', (e) => { if (!pop.hidden && !pop.contains(e.target)) pop.hidden = true; });

  // ----- auto-resume: remember the view; offer it back when arriving without a link
  let tm = null;
  state.on(() => {
    clearTimeout(tm);
    tm = setTimeout(() => localStorage.setItem(LAST_KEY, JSON.stringify({ hash: toHash(state.all), t: nowIso(), ds: state.get('ds') })), 800);
  });
  if (!arrivedWithHash) {
    let last = null;
    try { last = JSON.parse(localStorage.getItem(LAST_KEY)); } catch { /* ignore */ }
    if (last && last.hash && last.hash !== toHash(state.all)) {
      const r = $('resume');
      r.innerHTML = `Resume where you left off (${esc(last.ds || '')}, ${esc((last.t || '').slice(0, 10))})?
        <a href="${esc(last.hash)}" id="resume-yes">Resume</a> <button class="mini" id="resume-no">No thanks</button>`;
      r.hidden = false;
      $('resume-yes').addEventListener('click', () => { r.hidden = true; });
      $('resume-no').addEventListener('click', () => { r.hidden = true; });
      setTimeout(() => { r.hidden = true; }, 30000);
    }
  }
  showOpened();
  return { workspace: ws, current: () => byRef(openedRef)?.s || null };
}
