'use strict';
/* PickCopy guided walkthrough: step tour with spotlight, hover-tips mode, auto-play.
   Pure UI: it navigates views and highlights controls; it never touches the backend. */
import { I18N } from './i18n.js';

const STEPS = [
  { view: 'home', sel: '.banner', t: 'tour.s1.t', b: 'tour.s1.b' },
  { view: 'home', sel: '#drop-originals', t: 'tour.s2.t', b: 'tour.s2.b' },
  { view: 'home', sel: '#drop-client', t: 'tour.s3.t', b: 'tour.s3.b' },
  { view: 'home', sel: '#drop-copyto', t: 'tour.s4.t', b: 'tour.s4.b' },
  { view: 'home', sel: '.card.opts', t: 'tour.s5.t', b: 'tour.s5.b' },
  { view: 'home', sel: '#btn-preview', t: 'tour.s6.t', b: 'tour.s6.b' },
  { view: 'home', sel: '.tiles', t: 'tour.s7.t', b: 'tour.s7.b' },
  { view: 'home', sel: '.bottom', t: 'tour.s8.t', b: 'tour.s8.b' },
  { view: 'home', sel: '#btn-copy', t: 'tour.s9.t', b: 'tour.s9.b' },
  { view: 'settings', sel: '#v-settings .card', t: 'tour.s10.t', b: 'tour.s10.b' },
];

let ui = null, idx = 0, active = false, hoverMode = false, autoTimer = null, onClose = null;

function buildUI() {
  const wrap = document.createElement('div');
  wrap.id = 'tour-root';
  wrap.innerHTML = `
    <div class="tour-mask m-t"></div><div class="tour-mask m-b"></div>
    <div class="tour-mask m-l"></div><div class="tour-mask m-r"></div>
    <div class="tour-ring" hidden></div>
    <div class="tour-card" role="dialog" aria-live="polite">
      <div class="tour-head"><b class="tour-title"></b><span class="tour-count"></span></div>
      <p class="tour-body"></p>
      <div class="tour-opts">
        <label class="ck"><input type="checkbox" class="tour-autock"><span data-t="auto"></span></label>
        <label class="ck"><input type="checkbox" class="tour-hoverck"><span data-t="hover"></span></label>
      </div>
      <div class="tour-btns">
        <button type="button" class="btn tour-skip" id="tour-skip"></button>
        <span class="sp"></span>
        <button type="button" class="btn tour-back" id="tour-back"></button>
        <button type="button" class="btn primary tour-next" id="tour-next"></button>
      </div>
    </div>
    <div class="tour-tip" hidden></div>`;
  document.body.appendChild(wrap);
  wrap.querySelector('.tour-skip').onclick = () => Tour.stop(true);
  wrap.querySelector('.tour-back').onclick = () => Tour.go(idx - 1);
  wrap.querySelector('.tour-next').onclick = () => Tour.go(idx + 1);
  wrap.querySelector('.tour-autock').onchange = e => Tour.auto(e.target.checked);
  wrap.querySelector('.tour-hoverck').onchange = e => Tour.hoverTips(e.target.checked);
  wrap.querySelectorAll('.tour-mask').forEach(m => m.onclick = () => Tour.stop(true));
  document.addEventListener('keydown', e => {
    if (!active) return;
    if (e.key === 'Escape') { e.stopPropagation(); Tour.stop(true); }
    if (e.key === 'ArrowRight') Tour.go(idx + 1);
    if (e.key === 'ArrowLeft') Tour.go(idx - 1);
  }, true);
  document.addEventListener('mousemove', e => {
    if (!active || !hoverMode) return;
    const tip = wrap.querySelector('.tour-tip');
    const el = document.elementFromPoint(e.clientX, e.clientY);
    const step = el && STEPS.find(s => { const t = document.querySelector(s.sel); return t && t.contains(el); });
    if (step) {
      tip.hidden = false;
      tip.innerHTML = `<b></b><p></p>`;
      tip.querySelector('b').textContent = I18N.t(step.t);
      tip.querySelector('p').textContent = I18N.t(step.b);
      const w = Math.min(320, innerWidth - 24);
      tip.style.width = w + 'px';
      tip.style.left = Math.max(12, Math.min(e.clientX + 14, innerWidth - w - 12)) + 'px';
      tip.style.top = Math.max(12, Math.min(e.clientY + 16, innerHeight - tip.offsetHeight - 12)) + 'px';
    } else tip.hidden = true;
  });
  window.addEventListener('resize', () => active && place());
  return wrap;
}

function place() {
  const s = STEPS[idx];
  const target = document.querySelector(s.sel);
  const masks = { t: ui.querySelector('.m-t'), b: ui.querySelector('.m-b'), l: ui.querySelector('.m-l'), r: ui.querySelector('.m-r') };
  const ring = ui.querySelector('.tour-ring');
  if (!target) return;
  target.scrollIntoView({ block: 'nearest' });
  const r = target.getBoundingClientRect(), pad = 6;
  const top = Math.max(0, r.top - pad), left = Math.max(0, r.left - pad);
  const bottom = Math.min(innerHeight, r.bottom + pad), right = Math.min(innerWidth, r.right + pad);
  masks.t.style.cssText = `top:0;left:0;right:0;height:${top}px`;
  masks.b.style.cssText = `top:${bottom}px;left:0;right:0;bottom:0`;
  masks.l.style.cssText = `top:${top}px;left:0;width:${left}px;height:${bottom - top}px`;
  masks.r.style.cssText = `top:${top}px;left:${right}px;right:0;height:${bottom - top}px`;
  ring.hidden = false;
  ring.style.cssText = `top:${top}px;left:${left}px;width:${right - left}px;height:${bottom - top}px`;
  const card = ui.querySelector('.tour-card');
  const cw = Math.min(380, innerWidth - 24);
  card.style.width = cw + 'px';
  let cy = bottom + 12; if (cy + card.offsetHeight > innerHeight - 12) cy = Math.max(12, top - card.offsetHeight - 12);
  let cx = left; if (cx + cw > innerWidth - 12) cx = innerWidth - cw - 12;
  card.style.top = cy + 'px'; card.style.left = Math.max(12, cx) + 'px';
}

function paint() {
  const s = STEPS[idx];
  ui.querySelector('.tour-title').textContent = I18N.t(s.t);
  ui.querySelector('.tour-body').textContent = I18N.t(s.b);
  ui.querySelector('.tour-count').textContent = `${idx + 1} ${I18N.t('tour.stepof')} ${STEPS.length}`;
  ui.querySelector('.tour-back').textContent = I18N.t('tour.back');
  ui.querySelector('.tour-skip').textContent = I18N.t('tour.skip');
  ui.querySelector('.tour-next').textContent = idx === STEPS.length - 1 ? I18N.t('tour.done') : I18N.t('tour.next');
  ui.querySelector('.tour-back').disabled = idx === 0;
  ui.querySelector('[data-t=auto]').textContent = I18N.t('tour.auto');
  ui.querySelector('[data-t=hover]').textContent = I18N.t('tour.hover');
  place();
}

export const Tour = {
  get active() { return active; },
  start(showView, onDone) {
    if (active) return;
    active = true; idx = 0; onClose = onDone || null;
    Tour._showView = showView;
    ui = ui || buildUI();
    ui.hidden = false;
    showView(STEPS[0].view);
    paint();
  },
  go(n) {
    if (!active) return;
    if (n >= STEPS.length) { Tour.stop(false); return; }
    idx = Math.max(0, n);
    if (Tour._showView) Tour._showView(STEPS[idx].view);
    paint();
  },
  auto(onoff) {
    clearInterval(autoTimer); autoTimer = null;
    if (onoff && active) autoTimer = setInterval(() => { idx >= STEPS.length - 1 ? Tour.stop(false) : Tour.go(idx + 1); }, 3200);
    if (ui) ui.querySelector('.tour-autock').checked = !!onoff;
  },
  hoverTips(onoff) {
    hoverMode = !!onoff;
    if (ui) { ui.querySelector('.tour-hoverck').checked = hoverMode; if (!hoverMode) ui.querySelector('.tour-tip').hidden = true; }
  },
  stop(skipped) {
    clearInterval(autoTimer); autoTimer = null;
    active = false; hoverMode = false;
    if (ui) { ui.hidden = true; ui.querySelector('.tour-tip').hidden = true; }
    if (Tour._showView) Tour._showView('home');
    if (onClose) onClose(skipped);
  },
};
