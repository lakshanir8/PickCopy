'use strict';
import { I18N } from './i18n.js';
import { Tour } from './tour.js';
import { renderHelp } from './help.js';
const $ = (s, r = document) => r.querySelector(s);
const t = I18N.t;
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
let api, on, STUB = false;

const S = { orig: '', out: '', client: { kind: '', path: '', text: '', count: 0 }, ft: 'all',
  previewOK: false, preview: null, busy: '', state: null };

function errText(e) {
  let m = typeof e === 'string' ? e : (e && e.message) || String(e);
  try { const j = JSON.parse(m); if (j && j.message) m = j.message; } catch {}
  return m;
}

/* ---------- backend adapter: generated bindings, then Call.ByName, then stub ---------- */
async function connect() {
  // Real wiring (verified against Wails v3.1.0 source): the app asset server serves /wails/runtime.js,
  // and `wails3 generate bindings` writes the module below. The browser-only stub is used ONLY when
  // there is no Wails runtime at all (a plain browser tab for design review). If the runtime is
  // there but the bindings fail to load, that is a real error and is shown, not hidden.
  let rt;
  try { rt = await import('/wails/runtime.js'); } catch { rt = null; }
  if (!rt) { STUB = true; ({ api, on } = makeStub()); return; }
  const b = await import('./bindings/pickcopy/cmd/pickcopy/pickcopyservice.js');
  api = new Proxy({}, { get: (_, m) => {
    if (typeof b[m] !== 'function') throw new Error('PickCopyService.' + String(m) + ' is not in the generated bindings');
    return (...a) => b[m](...a);
  } });
  on = (n, f) => rt.Events.On(n, ev => f(Array.isArray(ev.data) ? ev.data[0] : ev.data));
}

function makeStub() {
  const h = {}; let timer = null, ok = false;
  const emit = (n, d) => (h[n] || []).forEach(f => f(d));

  const lg = m => emit('pickcopy:log', new Date().toTimeString().slice(0, 8) + '  ' + m);
  const api = {
    GetState: async () => ({ version: '1.0.0 (stub)', settings: {}, firstRun: true, sessionLog: '(stub: no file)',
      defaultLogDir: 'C:\\Users\\You\\Documents\\PickCopy\\Logs' }),
    SaveSettings: async () => {},
    BrowseFolder: async t => prompt(t || 'Folder path', 'D:\\Studio\\Originals') || '',
    PickListFile: async () => prompt('List file path', 'D:\\Jobs\\picks.txt') || '',
    CountNames: async () => 142,
    Preview: async r => {
      lg('Preview started'); await new Promise(x => setTimeout(x, 700)); ok = true;
      lg('Preview: 138 names matched, 4 not found, 2 will be renamed');
      return { matched: 138, notFound: 4, renamed: 2, files: 138, bytes: 0, bytesText: '3.4 GB', dest: r.copyTo,
        missing: ['DSC_4118', 'DSC_4390', 'DSC_4402', 'DSC_4977'], scanned: 412,
        names: Array.from({ length: 142 }, (_, i) => ({ name: 'DSC_' + (4100 + i * 3), found: ![18, 90, 102, 137].includes(i) })),
        pairs: Array.from({ length: 138 }, (_, i) => ({ from: (i % 3 ? 'Day1/' : 'Day2/') + 'DSC_' + (4100 + i * 3) + '.NEF', to: 'DSC_' + (4100 + i * 3) + (i === 5 || i === 60 ? ' (2)' : '') + '.NEF', renamed: i === 5 || i === 60 })), all: Array.from({ length: 412 }, (_, i) => ({ path: (i % 3 ? 'Day1/' : 'Day2/') + 'DSC_' + (4100 + i) + (i % 2 ? '.NEF' : '.JPG'), picked: i % 3 === 0 })), truncated: false };
    },
    StartCopy: async () => {
      if (!ok) throw new Error('Run Preview first.');
      ok = false; let done = 0; const total = 138; lg('Copy started: 138 files');
      timer = setInterval(() => {
        done += 3;
        if (done >= total) {
          clearInterval(timer); timer = null;
          emit('pickcopy:progress', { done: total, total, percent: 100, current: 'DSC_5002.NEF', eta: '' });
          lg('Copy finished: 138 copied');
          emit('pickcopy:done', { copied: total, skipped: 0, failed: 0, canceled: false, error: '', record: '', seconds: 3 });
          return;
        }
        emit('pickcopy:progress', { done, total, percent: Math.round(done * 100 / total), current: 'DSC_' + (4000 + done) + '.NEF',
          eta: 'About ' + Math.ceil((total - done) / 10) + ' s left' });
      }, 250);
    },
    Stop: async () => { if (timer) { clearInterval(timer); timer = null; lg('Stop requested');
      emit('pickcopy:done', { copied: 0, skipped: 0, failed: 0, canceled: true, error: '', record: '', seconds: 0 }); } },

    SaveMissing: async () => { lg('Saved missing list (stub)'); return 'missing.txt'; },
    Reset: async () => { ok = false; lg('Reset (stub)'); },
    ExportLogs: async () => { lg('Export logs (stub)'); return 'PickCopy-logs-demo.zip'; },
    CheckForUpdate: async () => ({ available: false, reason: 'OFF' }),
    Exit: async () => ({ copyRunning: !!timer, exiting: false }),
  };
  return { api, on: (n, f) => { (h[n] = h[n] || []).push(f); } };
}

/* ---------- rendering ---------- */
function setHint(t, cls = '') { const el = $('#hint'); el.className = 'hint ' + cls; $('#hint-t').textContent = t; }
function setTiles(r) { $('#btn-lists').disabled = !r; $('#t-match').textContent = r ? r.matched : 0; $('#t-miss').textContent = r ? r.notFound : 0; $('#t-ren').textContent = r ? r.renamed : 0; }
function ready() { return !!(S.orig && S.out && S.client.kind); }
function idleHint() { setHint(ready() ? t('hint.ready') : t('hint.idle')); }

function render() {
  $('#f-orig').value = S.orig; $('#f-out').value = S.out;
  const c = S.client;
  $('#f-client').value = c.kind === 'text' ? 'Pasted list' : c.path;
  $('#s-client').textContent = c.kind && c.count ? c.count + ' names' : '';
  refresh();
}

function refresh() {
  const idle = !S.busy;
  $('#btn-preview').disabled = !(idle && ready());
  $('#btn-copy').disabled = !(idle && S.previewOK && S.preview && S.preview.files > 0);
  $('#btn-stop').disabled = !S.busy;
  $('#btn-missing').disabled = !(idle && S.preview && S.preview.notFound > 0);
  $$('.lockable').forEach(e => { if (e.id !== 'btn-missing') e.disabled = !idle; });
}

// Any change to the inputs or matching options cancels the Preview: Copy must wait for a new one.
function invalidate() {
  if (S.previewOK || S.preview) { S.previewOK = false; S.preview = null; setTiles(null); }

  idleHint(); refresh();
}

function appendLog(line) {
  const d = $('#log'); d.textContent += (d.textContent ? '\n' : '') + line; d.scrollTop = d.scrollHeight;
}
function setProgress(p, cls = '') {
  $('#fill').style.width = p + '%'; $('#fill').className = 'fill ' + cls; $('#pct').textContent = p + '%';
}


/* ---------- keyboard shortcuts (Alt + key). One table drives the handler, tooltips and the Help list ---------- */
const SHORTCUTS = [
  ['1', '[data-pick=orig]', 'Choose Originals folder'], ['2', '[data-pick=client]', 'Choose Client selection folder'], ['3', '[data-pick=out]', 'Choose Copy To folder'],
  ['V', '#b-paste', 'Paste names'], ['L', '#b-list', 'Load list'], ['R', '#b-reset', 'Reset'],
  ['P', '#btn-preview', 'Preview'], ['C', '#btn-copy', 'Copy files'], ['M', '#btn-missing', 'Save missing list'], ['W', '#btn-lists', 'View lists'], ['T', '#btn-stop', 'Stop'],
  ['4', 'input[name=ft][value=all]', 'File types: All'], ['5', 'input[name=ft][value=raw]', 'File types: RAW only'], ['6', 'input[name=ft][value=jpg]', 'File types: JPG only'],
  ['I', '#o-ci', 'Ignore case'], ['K', '#o-keep', 'Keep sub-folders'], ['Z', '#o-size', 'Verify size after copy'], ['G', '#o-sum', 'Verify checksum'], ['D', '#o-dated', 'Put copies in a dated sub-folder'],
  ['0', '#side .nav[data-view=home]', 'Home'], ['S', '#nav-settings', 'Settings'], ['H', '#mi-help', 'Help (also F1)'], ['A', '#mi-about', 'About'], ['X', '#side .nav[data-act=exit]', 'Exit'],
];
function initShortcuts() {
  SHORTCUTS.forEach(([k, sel, name]) => { const el = document.querySelector(sel); if (el) el.title = (el.title ? el.title + ' ' : '') + '(Alt+' + k + ')'; });
  const card = document.getElementById('kb-card');
  if (card) card.innerHTML = '<h3>Keyboard shortcuts</h3><ul class="kb">' + SHORTCUTS.map(([k, , n]) => '<li><kbd>Alt+' + k + '</kbd> ' + n + '</li>').join('') + '<li><kbd>Alt+Enter</kbd> Save settings</li><li><kbd>Esc</kbd> Close a dialog</li></ul>';
  document.addEventListener('keydown', e => {
    if (e.altKey && e.key !== 'Alt') { try { appendLog('key: alt+' + e.code + ' (' + e.key + ')' + (document.querySelector('dialog[open]') ? ' [dialog open, ignored]' : '')); } catch (_) {} }
    if (!e.altKey || e.ctrlKey || e.metaKey) return;
    if (document.querySelector('dialog[open]')) return;
    if (e.key === 'Enter') { const sv = document.getElementById('s-save'); if (sv && sv.offsetParent) { e.preventDefault(); sv.click(); } return; }
    const code = e.code.replace(/^(Key|Digit)/, '').toUpperCase();
    const hit = SHORTCUTS.find(([k]) => k === code); if (!hit) return;
    e.preventDefault();
    const el = document.querySelector(hit[1]); try { appendLog('shortcut Alt+' + hit[0] + ' -> ' + hit[1] + (el ? (el.disabled ? ' (disabled)' : ' click') : ' (not found)')); } catch (_) {} if (el && !el.disabled) el.click();
  });
}

/* ---------- inputs ---------- */
async function browse(w) {
  if (S.busy) return;
  const bt = { orig: t('hint.origfolder'), client: t('hint.clientfolder'), out: t('hint.outfolder') }[w];
  try {
    const p = await api.BrowseFolder(bt); if (!p) return;
    if (w === 'orig') { S.orig = p; render(); invalidate(); }
    else if (w === 'out') { S.out = p; render(); invalidate(); }
    else setClient({ kind: 'folder', path: p, text: '' });
  } catch (e) { setHint(errText(e), 'err'); }
}

async function setClient(c) {
  S.client = { ...c, count: 0 }; render(); invalidate();
  try { S.client.count = await api.CountNames({ kind: c.kind, path: c.path, text: c.text }); }
  catch (e) { S.client = { kind: '', path: '', text: '', count: 0 }; setHint(errText(e), 'err'); }
  render();
}

async function loadList() {
  if (S.busy) return;
  try { const p = await api.PickListFile(); if (p) setClient({ kind: 'file', path: p, text: '' }); }

  catch (e) { setHint(errText(e), 'err'); }
}

function openLists() {
  const r = S.preview; if (!r) return;
  const nm = r.names || [], pr = r.pairs || [], al = r.all || [];
  $('#ls-sum').textContent = `Scanned ${r.scanned} files in the Originals folder. ${r.matched} of ${r.matched + r.notFound} selected names matched.` + (r.truncated ? ` Each list shows its first ${Math.max(nm.length, pr.length, al.length)} rows; the counts are exact.` : '');
  $('#ls-h1').textContent = `${t('lists.selected')} (${r.matched + r.notFound})`;
  $('#ls-h2').textContent = `${t('lists.copy')} (${r.files})`;
  $('#ls-h3').textContent = `${t('lists.all')} (${r.scanned})`;
  const fill = (ul, rows) => {
    // Chunked render: append in batches so a 5000-row list never blocks the window.
    ul.replaceChildren();
    let i = 0;
    const step = () => {
      const frag = document.createDocumentFragment();
      for (const end = Math.min(i + 500, rows.length); i < end; i++) {
        const [txt, c] = rows[i];
        const li = document.createElement('li');
        li.textContent = txt; if (c) li.className = c; li.title = txt;
        frag.appendChild(li);
      }
      ul.appendChild(frag);
      if (i < rows.length) requestAnimationFrame(step);
    };
    step();
  };
  fill($('#ls-names'), nm.map(n => [(n.found ? '\u2713 ' : '\u2717 not found  ') + n.name, n.found ? '' : 'no']));
  fill($('#ls-pairs'), pr.map(p => [p.from + '  \u2192  ' + p.to + (p.renamed ? '  (renamed)' : ''), p.renamed ? 'rn' : '']));
  fill($('#ls-all'), al.map(f => [(f.picked ? '\u2713 ' : '   ') + f.path, f.picked ? 'pk' : '']));
  $('#dlg-lists').showModal();
}

async function doReset() {
  if (S.busy) { setHint('Wait for the current job to finish or select Stop first.', 'err'); return; }
  try { await api.Reset(); } catch (e) { setHint(errText(e), 'err'); return; }
  S.orig = ''; S.out = ''; S.client = { kind: '', path: '', text: '', count: 0 }; S.preview = null; S.previewOK = false;
  setTiles(null); setProgress(0); $('#cur').textContent = 'Current file: \u2014'; $('#eta').textContent = 'Time left: \u2014';
  render(); idleHint();
}

function openPaste() { if (!S.busy) { $('#paste-text').value = ''; $('#dlg-paste').showModal(); $('#paste-text').focus(); } }

function applyDrop(r) {
  if (!r) return;
  if (!r.accepted) { setHint(r.message, 'err'); return; }
  if (r.field === 'originals') { S.orig = r.path; render(); invalidate(); }
  else if (r.field === 'client') setClient({ kind: r.kind, path: r.path, text: '' });
  setHint(r.message);
}

/* ---------- preview / copy / stop ---------- */
const jobRequest = () => ({
  originals: S.orig, copyTo: S.out,
  client: { kind: S.client.kind, path: S.client.path, text: S.client.text },
  fileType: S.ft, ignoreCase: $('#o-ci').checked, keepSubfolders: $('#o-keep').checked, dated: $('#o-dated').checked,
  verify: $('#o-size').checked, checksum: $('#o-sum').checked,
});

async function doPreview() {
  S.busy = 'preview'; S.previewOK = false; S.preview = null; setTiles(null); refresh();
  setHint(t('hint.scan')); setProgress(0);
  try {
    const r = await api.Preview(jobRequest());
    S.preview = r; S.previewOK = true; setTiles(r);
    setHint(`Preview complete: ${r.matched} names matched, ${r.files} files (${r.bytesText}). Nothing has been copied yet.`, 'ok');
  } catch (e) { setHint('Preview failed: ' + errText(e), 'err'); }
  S.busy = ''; refresh();
}


async function doCopy() {
  if ($('#btn-copy').disabled) return;
  S.busy = 'copy'; refresh(); setProgress(0);
  $('#cur').textContent = 'Current file: starting...'; $('#eta').textContent = 'Time left: \u2014';
  setHint(t('hint.copying'));
  try { await api.StartCopy(jobRequest()); }
  catch (e) { S.busy = ''; S.previewOK = false; setHint(errText(e), 'err'); refresh(); }
}

const doStop = () => api.Stop().catch(e => setHint(errText(e), 'err'));

async function saveMissing() {
  if ($('#btn-missing').disabled) return;
  try { const p = await api.SaveMissing(); if (p) setHint('Missing list saved: ' + p, 'ok'); }
  catch (e) { setHint(errText(e), 'err'); }
}

/* ---------- exit ---------- */
async function exitApp() {
  try { const r = await api.Exit(false); if (r.copyRunning) $('#dlg-exit').showModal(); else if (STUB && !r.exiting) alert('Exit: the real app saves the log and closes here.'); }
  catch (e) { setHint(errText(e), 'err'); }
}

/* ---------- views, menu, settings ---------- */
function showView(v) {
  ['home', 'settings', 'help'].forEach(n => { $('#v-' + n).hidden = n !== v; });
  $$('#side .nav[data-view]').forEach(n => { n.classList.toggle('on', n.dataset.view === v); if (n.dataset.view === v) n.setAttribute('aria-current','page'); else n.removeAttribute('aria-current'); });
  if (v === 'settings') { fillForm('s', S.state.settings); fillCrash(S.state.settings); }
  if (v === 'help') { $('#h-log').textContent = S.state.sessionLog || '\u2014'; renderHelp($('#v-help'), t); }
}

const FIELDS = [['log', () => t('field.log'), 'logDir'], ['orig', () => t('field.orig'), 'originalsDir'],

  ['cli', () => t('field.cli'), 'clientDir'], ['out', () => t('field.out'), 'copyToDir']];
function formHTML(p) {
  return FIELDS.map(([k, l]) => `<div class="frow"><label for="${p}-${k}">${typeof l === 'function' ? l() : l}</label>
    <input id="${p}-${k}" placeholder="${k === 'log' ? S.state.defaultLogDir.replace(/"/g, '') : t('field.notset')}">
    <button class="btn" data-fpick="${p}-${k}"><svg class="i"><use href="#i-folder"/></svg>Browse</button></div>`).join('');
}
function fillForm(p, st) { FIELDS.forEach(([k, , f]) => { $(`#${p}-${k}`).value = st[f] || ''; }); }
function fillCrash(st) {
  const cb = $('#s-crash'); if (!cb) return;
  cb.checked = !!(st && st.crashReportEnabled);
  $('#s-crashdsn').value = (st && st.crashReportDSN) || '';
  $('#s-crashdsnrow').hidden = !cb.checked;
}
function readCrash(o) {
  const cb = $('#s-crash'); if (!cb) return o;
  o.crashReportEnabled = cb.checked;
  o.crashReportDSN = cb.checked ? $('#s-crashdsn').value.trim() : '';
  return o;
}
function readForm(p) {
  const o = { firstRunDone: true, language: I18N.lang() };
  FIELDS.forEach(([k, , f]) => { o[f] = $(`#${p}-${k}`).value.trim(); });
  return p === 's' ? readCrash(o) : o;
}
function applyStart(st) {
  if (st.originalsDir && !S.orig) S.orig = st.originalsDir;
  if (st.copyToDir && !S.out) S.out = st.copyToDir;
  if (st.clientDir && !S.client.kind) setClient({ kind: 'folder', path: st.clientDir, text: '' });
  render(); idleHint();
}
async function saveSettings(st, note) {
  try { await api.SaveSettings(st); S.state.settings = st; if (note) note(); applyStart(st); return true; }
  catch (e) { if (note) $('#s-note').textContent = errText(e); else setHint(errText(e), 'err'); return false; }
}

let welcomeHandled = false;
function openWelcome() { welcomeHandled = false; fillForm('w', {}); $('#dlg-welcome').showModal(); }
async function closeWelcome(save) {
  if (welcomeHandled) return; welcomeHandled = true;
  const st = save ? readForm('w') : { logDir: '', originalsDir: '', clientDir: '', copyToDir: '', firstRunDone: true };
  await saveSettings(st);
  $('#dlg-welcome').close();
}


/* ---------- wiring ---------- */
function act(n) {
  ({ orig: () => browse('orig'), client: () => browse('client'), out: () => browse('out'), paste: openPaste,
     list: loadList, lists: openLists, reset: doReset, missing: saveMissing, exit: exitApp, about: () => { $('#ver').textContent = S.state.version; $('#dlg-about').showModal(); } })[n]?.();
}

(async function main() {
  await connect();
  if (STUB) { $('#fauxbar').hidden = false; }
  S.state = await api.GetState();
  I18N.set((S.state.settings && S.state.settings.language) || 'en');
  $('#s-form').innerHTML = formHTML('s'); $('#w-form').innerHTML = formHTML('w');
  I18N.apply();
  const langSel = $('#s-lang');
  langSel.value = I18N.lang();
  langSel.onchange = async () => {
    I18N.set(langSel.value);
    $('#s-form').innerHTML = formHTML('s'); $('#w-form').innerHTML = formHTML('w'); I18N.apply();
    fillForm('s', S.state.settings); fillCrash(S.state.settings);
    const st = { ...S.state.settings, ...readForm('s') }; await api.SaveSettings(st); S.state.settings = st;
  };
  I18N.onChange(() => { langSel.value = I18N.lang(); if (S.preview) setTiles(S.preview); idleHint(); if (!$('#v-help').hidden) renderHelp($('#v-help'), t); });
  $('#b-export-logs').onclick = async () => {
    try { const p = await api.ExportLogs(); if (p) setHint(t('help.exported') + ' ' + p, 'ok'); }
    catch (e) { setHint(errText(e), 'err'); }
  };
  $('#b-check-update').onclick = async () => {
    try {
      const u = await api.CheckForUpdate();
      const r = (u && u.reason) || 'ERROR';
      if (u && u.available) setHint(t('help.upd.available') + ' ' + u.version, 'ok');
      else if (r === 'UP_TO_DATE') setHint(t('help.upd.current'), 'ok');
      else if (r === 'OFF' || r === 'NO_MANIFEST') setHint(t('help.upd.off'), '');
      else if (r === 'LICENSE_LOCKED') setHint(t('help.upd.locked'), 'err');
      else setHint(t('help.upd.error'), 'err');
    } catch (e) { setHint(errText(e), 'err'); }
  };
  $('#b-tour').onclick = () => Tour.start(showView, () => {
    const st = { ...S.state.settings, ...readForm('s'), tourSeen: true }; api.SaveSettings(st).catch(() => {}); S.state.settings = st;
  });

  // File menu
  const fm = $('#m-file');
  $('#mi-file').onclick = e => { e.stopPropagation(); fm.hidden = !fm.hidden; e.currentTarget.setAttribute('aria-expanded', String(!fm.hidden)); };
  document.addEventListener('click', () => { fm.hidden = true; $('#mi-file').setAttribute('aria-expanded', 'false'); });
  fm.addEventListener('click', e => { const a = e.target.closest('[data-act]'); if (a) act(a.dataset.act); });
  $('#mi-settings').onclick = () => showView('settings');
  $('#mi-help').onclick = () => showView('help');
  $('#mi-about').onclick = () => act('about');

  // Sidebar
  $$('#side .nav').forEach(n => n.onclick = () => n.dataset.view ? showView(n.dataset.view) : act(n.dataset.act));

  // Home controls
  $$('[data-pick]').forEach(b => b.onclick = () => browse(b.dataset.pick));
  $('#b-paste').onclick = openPaste; $('#b-list').onclick = loadList;
  $('#btn-preview').onclick = doPreview; $('#btn-copy').onclick = doCopy; $('#btn-stop').onclick = doStop;
  $('#btn-missing').onclick = saveMissing;
  $$('input[name=ft]').forEach(r => r.onchange = () => { S.ft = r.value; invalidate(); });
  ['#o-ci', '#o-keep', '#o-dated'].forEach(id => $(id).onchange = invalidate); // verify options do not affect the plan


  // Settings / welcome folder pickers
  document.addEventListener('click', async e => {
    const b = e.target.closest('[data-fpick]'); if (!b) return;
    const p = await api.BrowseFolder('Choose a folder'); if (p) $('#' + b.dataset.fpick).value = p;
  });
  $('#s-save').onclick = () => saveSettings(readForm('s'), () => { $('#s-note').textContent = t('settings.saved'); });
  $('#s-crash').onchange = () => { $('#s-crashdsnrow').hidden = !$('#s-crash').checked; };
  $('#w-skip').onclick = () => closeWelcome(false);
  $('#w-start').onclick = () => closeWelcome(true);
  $('#dlg-welcome').addEventListener('close', () => closeWelcome(false)); // Esc counts as Skip

  // Dialogs
  $('#btn-lists').onclick = openLists; $('#b-reset').onclick = doReset; $('#ls-close').onclick = () => $('#dlg-lists').close();
  $('#about-ok').onclick = () => $('#dlg-about').close();
  $('#paste-cancel').onclick = () => $('#dlg-paste').close();
  $('#paste-ok').onclick = () => { const t = $('#paste-text').value; $('#dlg-paste').close(); if (t.trim()) setClient({ kind: 'text', path: '', text: t }); };
  $('#exit-keep').onclick = () => $('#dlg-exit').close();
  $('#exit-stop').onclick = () => { $('#dlg-exit').close(); api.Exit(true); };
  document.addEventListener('keydown', e => { if (e.key === 'F1') { e.preventDefault(); showView('help'); } });
  initShortcuts();
  $('#log-copy').onclick = async () => { try { await navigator.clipboard.writeText($('#log').textContent); appendLog('Log copied to the clipboard'); } catch (e) { appendLog('Copy failed: ' + e); } };
  $('#log-clear').onclick = () => { $('#log').textContent = ''; };

  // Backend events
  on('pickcopy:log', appendLog);
  on('pickcopy:progress', p => {
    setProgress(p.percent);
    $('#cur').textContent = 'Current file: ' + (p.current || '\u2014');
    $('#eta').textContent = 'Time left: ' + (p.eta || '\u2014');
  });
  on('pickcopy:done', d => {
    S.busy = ''; S.previewOK = false; // one Preview allows one copy
    if (d.canceled) { setProgress(+$('#pct').textContent.replace('%', '') || 0, 'bad'); setHint(`Stopped. ${d.copied} copied. Select Preview again before copying.`, 'err'); }
    else if (d.error) { setProgress(+$('#pct').textContent.replace('%', '') || 0, 'bad'); setHint('Copy error: ' + d.error, 'err'); }
    else if (d.aborted) { setProgress(+$('#pct').textContent.replace('%', '') || 0, 'bad'); setHint(`Stopped early: ${d.aborted}. ${d.copied} copied, ${d.notAttempted} not attempted.`, 'err'); }
    else { setProgress(100, 'ok'); setHint(`Copy complete. ${d.copied} copied${d.failed ? ', ' + d.failed + ' failed' : ''}.`, 'ok'); }
    $('#cur').textContent = 'Current file: \u2014'; $('#eta').textContent = 'Time left: \u2014';
    refresh();

  });
  on('pickcopy:drop', applyDrop);
  on('pickcopy:confirm-exit', () => $('#dlg-exit').showModal());

  // Browser only: the native drop event does not exist there
  document.addEventListener('dragover', e => e.preventDefault());
  document.addEventListener('drop', e => { e.preventDefault(); if (STUB) setHint('Drag and drop works in the desktop app only.', 'err'); });

  render(); idleHint(); setTiles(null);
  if (S.state.firstRun) openWelcome(); else applyStart(S.state.settings);
  if (!S.state.firstRun && !(S.state.settings && S.state.settings.tourSeen)) {
    setTimeout(() => { if (!S.busy && !Tour.active) $('#b-tour').classList.add('pulse'); }, 1200);
  }
})();