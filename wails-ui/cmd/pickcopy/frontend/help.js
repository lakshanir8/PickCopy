'use strict';
/* PickCopy Help topics - structured after the LicenseGate docs template
   (H1 title, one-line lead, numbered steps for procedures, "Good to know"
   note blocks for warnings). Topic titles and the Walkthrough lines are
   i18n-keyed (EN + TA); the longer bodies are English first, TA follows. */

export const WALKTHROUGH_LINES = 20; // help.w.1 .. help.w.20 in i18n.js

export const HELP_TOPICS = [
  {
    id: 'walkthrough', tkey: 'help.t.walk',
    lead: 'Every feature in one line each, in the order you use them to get the finished copy.',
    walk: true // rendered from i18n keys help.w.1..help.w.N so TA covers it
  },
  {
    id: 'welcome', tkey: 'help.t.welcome',
    lead: 'PickCopy copies the photos your client picked, from a folder of thousands, without touching the rest.',
    body: `
<p>PickCopy is for one job: a client sends their selection, and you need exactly those photos copied out of the full shoot. PickCopy matches the names, shows you what it found, and copies only those files.</p>
<p>Three steps: <strong>Select</strong> the folders, <strong>Preview</strong> the matches, <strong>Copy</strong>.</p>
<div class="hnote"><strong>Good to know:</strong> PickCopy never overwrites. With the normal flat copy, a name that already exists gets <code>(2)</code> added. With <strong>Keep sub-folders</strong> on, a clashing file is left alone and reported instead - your existing files win, always.</div>`
  },
  {
    id: 'getting-started', tkey: 'help.t.start',
    lead: 'The four steps of every job.',
    body: `
<ol>
<li>Choose the <strong>Originals folder</strong>: the folder that holds every photo.</li>
<li>Choose the <strong>Client Selection</strong>: a folder of picked JPGs, or use <strong>Paste names</strong> / <strong>Load list</strong> (.txt or .csv, one name per line).</li>
<li>Choose the <strong>Copy To</strong> folder, then select <strong>Preview</strong>.</li>
<li>Check <strong>Matched</strong>, <strong>Not found</strong> and <strong>Renamed</strong>, then select <strong>Copy files</strong>.</li>
</ol>
<p>Drop a folder on the Originals or Client Selection box, or a .txt / .csv list anywhere. Duplicate names and blank lines in a list are ignored; extensions are optional.</p>
<div class="hnote"><strong>Good to know:</strong> a drop never sets the Copy To folder, so a dropped folder can never become the destination by accident.</div>
<p>New here? The <strong>Guided tour</strong> button above walks through the whole screen in under a minute - press Esc to leave it early. F1 opens this Help page from anywhere.</p>`
  },
  {
    id: 'folders', tkey: 'help.t.folders',
    lead: 'The three locations PickCopy works with.',
    body: `
<p><strong>Originals Folder</strong> &mdash; every photo from the shoot. PickCopy scans this folder, including sub-folders.</p>
<p><strong>Client Selection</strong> &mdash; how your client&rsquo;s picks reach PickCopy:</p>
<ol>
<li>A folder of picked JPGs (filenames are the selection), or</li>
<li><strong>Paste names</strong>: paste one filename per line, or</li>
<li><strong>Load list</strong>: a .txt or .csv file, one name per line. Lists saved by Windows Notepad (UTF-8 or &ldquo;Unicode&rdquo;) both work.</li>
</ol>
<p><strong>Copy To Folder</strong> &mdash; where matched photos are copied to.</p>
<div class="hnote"><strong>Good to know:</strong> names can be given with or without the extension. <code>IMG_4021</code> matches <code>IMG_4021.CR3</code>.</div>`
  },
  {
    id: 'preview-copy', tkey: 'help.t.preview',
    lead: 'See exactly what will be copied, before anything is.',
    body: `
<ol>
<li>Select <strong>Preview</strong>. PickCopy matches the selection against the Originals folder without copying anything.</li>
<li>Read the three tiles: <strong>Matched</strong> (found and will be copied), <strong>Not found</strong> (names with no match), <strong>Renamed</strong> (matched, but the name exists at the destination, so <code>(2)</code> will be added).</li>
<li>Select <strong>Copy files</strong> to copy the matched originals into your delivery folder. Progress shows the current file, percentage and time left. <strong>Stop</strong> cancels safely; files already copied stay where they are.</li>
</ol>
<p>Copy unlocks only after a Preview, and locks again the moment you change a folder or an option - the copy always matches exactly what you previewed. While a copy runs, the folders and options stay locked too.</p>
<div class="hnote"><strong>Good to know:</strong> a small <code>.pickcopy-ledger.json</code> in the Copy To folder is how re-runs skip finished files. Do not delete it. A leftover <code>.pickcopy-part</code> file from a crash can be deleted; the next run resumes cleanly.</div>`
  },
  {
    id: 'options', tkey: 'help.t.options',
    lead: 'What each option changes.',
    body: `
<p><strong>File Types</strong> &mdash; <em>All</em> copies every matched file (RAW and JPG); <em>RAW only</em> and <em>JPG only</em> restrict to that kind.</p>
<p><strong>Ignore case</strong> &mdash; <code>img_4021</code> matches <code>IMG_4021</code>. On by default.</p>
<p><strong>Keep sub-folders</strong> &mdash; recreates the Originals folder structure inside Copy To instead of copying everything flat. In this mode a name that already exists is left untouched and reported, not renamed.</p>
<p><strong>Verify size after copy</strong> &mdash; checks each copied file has the same size as the original. Fast.</p>
<p><strong>Verify checksum (slower)</strong> &mdash; re-reads the copy and compares it byte-for-byte with the original. Use it for final deliveries.</p>
<p><strong>Put copies in a dated sub-folder</strong> &mdash; on by default: each job lands in a date-named folder inside Copy To, keeping jobs separate.</p>`
  },
  {
    id: 'lists', tkey: 'help.t.lists',
    lead: 'See exactly which files matched, missed and renamed.',
    body: `
<p>After a preview, <strong>View lists&hellip;</strong> opens three lists: matched, not found, and renamed.</p>
<p><strong>Save missing list&hellip;</strong> sends the client the names that were not found: a text file with the complete list, ready to email back instead of hunting names one by one.</p>`
  },
  {
    id: 'settings', tkey: 'help.t.settings',
    lead: 'Starting folders, log folder and language. All optional.',
    body: `
<p>Settings can fill in the three folders automatically when PickCopy starts, set the folder where logs are written, and switch the interface language between English and தமிழ்.</p>
<div class="hnote"><strong>Good to know:</strong> a new log folder applies from the next start; everything else applies when you save.</div>`
  },
  {
    id: 'shortcuts', tkey: 'help.t.keys',
    lead: 'Everything in PickCopy can be done from the keyboard.',
    body: `
<p><strong>Moving around.</strong> <kbd>Tab</kbd> moves to the next control and <kbd>Shift+Tab</kbd> to the previous one. <kbd>Enter</kbd> or <kbd>Space</kbd> presses the focused button; <kbd>Space</kbd> ticks a checkbox; the arrow keys change a radio choice or a drop-down.</p>
<p><strong>Dialogs.</strong> <kbd>Esc</kbd> closes the open dialog. On the first-run Welcome dialog, <kbd>Esc</kbd> is the same as <strong>Skip for now</strong>. <kbd>F1</kbd> opens this Help.</p>
<p><strong>Shortcuts</strong> (hold <kbd>Alt</kbd>). A shortcut does nothing while its button is disabled or while a dialog is open. Hover any button to see its shortcut.</p>
<table class="kbt">
<tr><td><kbd>Alt+1</kbd></td><td>Choose Originals folder</td></tr>
<tr><td><kbd>Alt+2</kbd></td><td>Choose Client selection folder</td></tr>
<tr><td><kbd>Alt+3</kbd></td><td>Choose Copy To folder</td></tr>
<tr><td><kbd>Alt+V</kbd></td><td>Paste names</td></tr>
<tr><td><kbd>Alt+L</kbd></td><td>Load list</td></tr>
<tr><td><kbd>Alt+R</kbd></td><td>Reset</td></tr>
<tr><td><kbd>Alt+P</kbd></td><td>Preview</td></tr>
<tr><td><kbd>Alt+C</kbd></td><td>Copy files</td></tr>
<tr><td><kbd>Alt+M</kbd></td><td>Save missing list</td></tr>
<tr><td><kbd>Alt+W</kbd></td><td>View lists</td></tr>
<tr><td><kbd>Alt+T</kbd></td><td>Stop</td></tr>
<tr><td><kbd>Alt+4</kbd> / <kbd>Alt+5</kbd> / <kbd>Alt+6</kbd></td><td>File types: All / RAW only / JPG only</td></tr>
<tr><td><kbd>Alt+I</kbd></td><td>Ignore case</td></tr>
<tr><td><kbd>Alt+K</kbd></td><td>Keep sub-folders</td></tr>
<tr><td><kbd>Alt+Z</kbd></td><td>Verify size after copy</td></tr>
<tr><td><kbd>Alt+G</kbd></td><td>Verify checksum</td></tr>
<tr><td><kbd>Alt+D</kbd></td><td>Put copies in a dated sub-folder</td></tr>
<tr><td><kbd>Alt+0</kbd></td><td>Home</td></tr>
<tr><td><kbd>Alt+S</kbd></td><td>Settings</td></tr>
<tr><td><kbd>Alt+Enter</kbd></td><td>Save settings (on the Settings page)</td></tr>
<tr><td><kbd>Alt+H</kbd> or <kbd>F1</kbd></td><td>Help</td></tr>
<tr><td><kbd>Alt+A</kbd></td><td>About</td></tr>
<tr><td><kbd>Alt+X</kbd></td><td>Exit</td></tr>
</table>
<div class="hnote"><strong>Good to know:</strong> the list is also shown at the top of this Help page and as a tooltip on each control.</div>`
  },
  {
    id: 'practice', tkey: 'help.t.practice', practice: true,
    lead: 'Learn the shortcuts by doing them. Press the keys shown; PickCopy confirms each one and moves to the next. Nothing is actually run while you practise.',
    body: '<div class="prac"></div>'
  },
  {
    id: 'logs', tkey: 'help.t.logs',
    lead: 'Every session writes a log you can keep with the job.',
    body: `
<p>The <strong>Application Log</strong> in Settings shows what happened this session: matches, copies, skips and errors.</p>
<p>PickCopy also writes a dated log file per day (kept for 14 days), by default in <code>Documents\\PickCopy\\Logs</code>. Failures carry a universal <code>PC-xxxx</code> code you can quote when reporting a problem.</p>
<p>Logs never leave your computer by themselves. When you need help, use <strong>Export logs&hellip;</strong> at the top of this page: it packs the recent logs into one zip you can email us.</p>`
  },
  {
    id: 'security', tkey: 'help.t.security',
    lead: 'What PickCopy can and cannot do to your files and your privacy.',
    body: `
<p><strong>Fully local.</strong> PickCopy makes no network connections at all: no telemetry, no analytics, no update pings without you asking. Everything stays on your computer.</p>
<p><strong>Optional crash reports.</strong> If you switch on crash reports in Settings (they are off by default), PickCopy sends crash details - the error, app version and Windows version, never your photos - to the developer's error tracker so problems get fixed. Switch it off any time; local logs stay on your PC either way.</p>
<p><strong>Originals are never modified.</strong> The Originals folder is only ever read. Nothing is moved, renamed or deleted there.</p>
<p><strong>Nothing is overwritten.</strong> A file that already exists at the destination is never replaced - it is renamed with <code>(2)</code>, or with Keep sub-folders it is left alone and reported.</p>
<p><strong>Safe to stop any time.</strong> A cancelled or crashed copy never leaves a half-written photo that looks finished; incomplete files use a temporary name until they are complete.</p>`
  },
  {
    id: 'troubleshooting', tkey: 'help.t.trouble',
    lead: 'Common situations and what to do.',
    body: `
<p><strong>Preview shows 0 matched</strong> &mdash; check the selection names against the Originals folder. Turn on <strong>Ignore case</strong>; check whether the list uses extensions the originals do not have.</p>
<p><strong>Some names not found</strong> &mdash; open <strong>View lists&hellip;</strong> and check the not-found list. A typo or a photo that was never delivered is the usual cause. Save the missing list and send it to the client.</p>
<p><strong>Copied count differs from Matched</strong> &mdash; Matched counts names; files can outnumber names (one name like <code>IMG_4021</code> matches both the RAW and the JPG). Counts also differ when Stop was pressed or files were skipped as already copied on a re-run.</p>
<p><strong>Setup refused the folders</strong> &mdash; the Copy To folder cannot be the Originals folder, and with Keep sub-folders it cannot be inside it either. Pick a separate destination.</p>
<p><strong>PickCopy will not start</strong> &mdash; the app needs the Microsoft WebView2 Runtime. The installer adds it automatically; if Windows removed it, reinstall PickCopy.</p>`
  },
  {
    id: 'about', tkey: 'help.t.about',
    lead: 'Version and license.',
    body: `
<p><strong>PickCopy V1.01</strong></p>
<p>Free and open source under the GNU General Public License v3.0 (GPL-3.0). The full license text ships with the app.</p>
<p>PickCopy copies files; it never deletes from the Originals folder and never overwrites at the destination.</p>`
  }
];


const PRACTICE_STEPS = [
  { label: 'Move to the next control', hint: 'Tab', test: e => e.key === 'Tab' && !e.shiftKey },
  { label: 'Move back to the previous control', hint: 'Shift+Tab', test: e => e.key === 'Tab' && e.shiftKey },
  { label: 'Choose the Originals folder', hint: 'Alt+1', code: 'Digit1' },
  { label: 'Choose the Client selection folder', hint: 'Alt+2', code: 'Digit2' },
  { label: 'Choose the Copy To folder', hint: 'Alt+3', code: 'Digit3' },
  { label: 'Run Preview', hint: 'Alt+P', code: 'KeyP' },
  { label: 'Copy files', hint: 'Alt+C', code: 'KeyC' },
  { label: 'Save the missing list', hint: 'Alt+M', code: 'KeyM' },
  { label: 'Pick the JPG only file type', hint: 'Alt+6', code: 'Digit6' },
  { label: 'Toggle Ignore case', hint: 'Alt+I', code: 'KeyI' },
  { label: 'Open Settings', hint: 'Alt+S', code: 'KeyS' },
  { label: 'Go back Home', hint: 'Alt+0', code: 'Digit0' },
  { label: 'Open Help', hint: 'Alt+H (or F1)', test: e => (e.altKey && e.code === 'KeyH') || e.key === 'F1' },
  { label: 'Close a dialog', hint: 'Esc', test: e => e.key === 'Escape' },
  { label: 'Exit PickCopy', hint: 'Alt+X', code: 'KeyX' },
];

// Practice mode swallows the keys it checks, so nothing real runs while practising.
function mountPractice(el) {
  let step = 0, done = false, flash = '';
  const draw = () => {
    const total = PRACTICE_STEPS.length;
    if (done) {
      el.innerHTML = `<div class="pdone" role="status"><strong>All ${total} steps done.</strong> You now know every main shortcut.</div><button type="button" class="btn primary" id="prac-again">Practise again</button>`;
      el.querySelector('#prac-again').onclick = () => { step = 0; done = false; flash = ''; draw(); };
      return;
    }
    const s = PRACTICE_STEPS[step];
    const dots = PRACTICE_STEPS.map((_, i) => `<span class="pdot ${i < step ? 'ok' : i === step ? 'now' : ''}"></span>`).join('');
    el.innerHTML = `<div class="pdots" aria-hidden="true">${dots}</div>
<p class="pstep">Step ${step + 1} of ${total}</p>
<p class="ptask" role="status">${s.label}</p>
<p class="pkeys">Press <kbd>${s.hint}</kbd></p>
<p class="pflash" role="status">${flash}</p>
<button type="button" class="btn" id="prac-skip">Skip this step</button> <button type="button" class="btn" id="prac-restart">Start over</button>`;
    el.querySelector('#prac-skip').onclick = () => advance(false);
    el.querySelector('#prac-restart').onclick = () => { step = 0; flash = ''; draw(); };
  };
  const advance = ok => {
    const s = PRACTICE_STEPS[step];
    flash = ok ? `Correct: ${s.hint} works.` : '';
    step++; if (step >= PRACTICE_STEPS.length) done = true;
    draw();
  };
  const onKey = e => {
    if (!el.isConnected) { window.removeEventListener('keydown', onKey, true); return; }
    if (el.offsetParent === null || done) return;
    if (e.key === 'Alt' || e.key === 'Shift' || e.key === 'Control') return;
    const s = PRACTICE_STEPS[step];
    const buttonFocused = (e.key === 'Enter' || e.key === ' ') && e.target && e.target.closest && e.target.closest('button');
    if (buttonFocused) return; // let Skip / Start over work from the keyboard
    const hit = s.test ? s.test(e) : (e.altKey && !e.ctrlKey && e.code === s.code);
    if (hit) { e.preventDefault(); e.stopImmediatePropagation(); advance(true); return; }
    if (e.altKey || e.key === 'F1') { // a different shortcut: swallow it, say what was expected
      e.preventDefault(); e.stopImmediatePropagation();
      const f = el.querySelector('.pflash'); if (f) f.textContent = `Not quite. For this step press ${s.hint}.`;
    }
  };
  window.addEventListener('keydown', onKey, true);
  draw();
}

export function renderHelp(root, t) {
  const nav = root.querySelector('.helpnav');
  const body = root.querySelector('.helpbody');
  nav.innerHTML = '';
  body.innerHTML = '';
  const show = (topic, btn) => {
    nav.querySelectorAll('button').forEach(b => b.classList.toggle('on', b === btn));
    const lead = topic.walk ? t('help.w.lead') : topic.lead;
    let content;
    if (topic.walk) {
      const items = [];
      for (let i = 1; i <= WALKTHROUGH_LINES; i++) items.push(`<li>${t('help.w.' + i)}</li>`);
      content = `<ol class="walk">${items.join('')}</ol>`;
    } else {
      content = topic.body;
    }
    content = `<p class="hlead">${lead}</p>` + content;
    body.innerHTML = `<h3 class="ht">${t(topic.tkey)}</h3>${content}`;
    body.scrollTop = 0;
    if (topic.practice) mountPractice(body.querySelector('.prac'));
  };
  HELP_TOPICS.forEach((topic, i) => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'hnavbtn'; b.dataset.topic = topic.id;
    b.textContent = t(topic.tkey);
    b.onclick = () => show(topic, b);
    nav.appendChild(b);
    if (i === 0) show(topic, b);
  });
}
