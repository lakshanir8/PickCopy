// Drive PickCopy via WebView2 CDP: tour step + Tamil UI screenshots + tofu check.
import { chromium } from 'playwright-core';
import { spawn } from 'node:child_process';
import fs from 'node:fs';

const exe = process.argv[2], out = process.argv[3];
const env = { ...process.env, WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS: '--remote-debugging-port=9222' };
const child = spawn(exe, [], { env, detached: false });
const wait = ms => new Promise(r => setTimeout(r, ms));
const res = [];
const rec = (name, ok, note='') => { res.push({name, result: ok?'PASS':'FAIL', note}); if(!ok) process.exitCode=1; };

let browser;
for (let i=0;i<30 && !browser;i++){ try { browser = await chromium.connectOverCDP('http://127.0.0.1:9222'); } catch { await wait(1000); } }
if (!browser) { rec('cdp-connect', false, 'no CDP endpoint after 30s'); fs.writeFileSync(out+'/tour-i18n.json', JSON.stringify(res,null,2)); child.kill(); process.exit(1); }
const page = browser.contexts()[0].pages()[0];
await page.waitForLoadState('domcontentloaded');

// Welcome may be up (clean profile): close it via Skip
const skip = await page.$('#w-skip');
if (skip) await skip.click();
await wait(600);

// 1. Start the tour from Help
await page.click('text=Help'); await wait(300);
await page.click('#b-tour'); await wait(700);
const card = await page.$('.tour-card');
rec('tour-opens', !!card);
await page.screenshot({ path: out+'/tour-step1.png' });
// step forward twice
await page.click('.tour-card button:not(.ghost)'); await wait(500);
await page.screenshot({ path: out+'/tour-step2.png' });
const stepTxt = await page.$eval('.tour-card .tour-step', el => el.textContent).catch(()=> '');
rec('tour-advances', /2\s*\/\s*10|2 of 10/.test(stepTxt||''), stepTxt);
// hover-tips mode: enable then move over an element with a tip
await page.keyboard.press('Escape'); await wait(300);

// 2. Language switch to Tamil
await page.click('text=Settings'); await wait(300);
await page.selectOption('#s-lang', 'ta'); await wait(600);
await page.screenshot({ path: out+'/tamil-settings.png' });
const bodyTa = await page.evaluate(() => document.body.innerText);
rec('tamil-applied', /[\u0B80-\u0BFF]/.test(bodyTa), 'tamil chars present: '+/[\u0B80-\u0BFF]/.test(bodyTa));
// tofu check: canvas-measure a known Tamil label vs .notdef box width
const tofu = await page.evaluate(() => {
  const c = document.createElement('canvas').getContext('2d');
  c.font = '14px ' + getComputedStyle(document.body).fontFamily;
  const ta = c.measureText('\u0BA4\u0BAE\u0BBF\u0BB4\u0BCD').width;
  const box = c.measureText('\uFFFF\uFFFF\uFFFF\uFFFF\uFFFF').width;
  return { ta, box, same: Math.abs(ta-box) < 0.5 };
});
rec('tamil-no-tofu', !tofu.same, JSON.stringify(tofu));
// 3. persistence: reload app state via Settings save then check localStorage-free settings roundtrip
const st = await page.evaluate(async () => { const s = await window.go.main.PickCopyService.GetState(); return s.settings && s.settings.language; });
rec('language-persisted-backend', st === 'ta', 'settings.language='+st);
// back to English
await page.selectOption('#s-lang', 'en'); await wait(400);
await page.screenshot({ path: out+'/english-restored.png' });

fs.writeFileSync(out+'/tour-i18n.json', JSON.stringify(res,null,2));
console.log(JSON.stringify(res));
await browser.close(); child.kill();
