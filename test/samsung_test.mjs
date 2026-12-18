// Runs the Samsung version on this Mac the way a Samsung TV runs it: Google Chrome with a Tizen TV user agent,
// driven over the debugger protocol with the same calls TizenBrew makes on the TV (same package.json, same
// injection), then a video and Samsung remote keys.
// Run: node test/samsung_test.mjs   Needs Google Chrome and the internet; takes about a minute.
// node test/samsung_test.mjs --without-filter   The same without the filter: passes only if an ad is shown,
// which shows the ad check works (YouTube does not serve an ad every time).
// node test/samsung_test.mjs --manual   Opens the same Chrome in a window for you to use with the keyboard as the
// Samsung remote (see REMOTE). Can be combined with --without-filter.
import assert from 'node:assert';
import { execFileSync, spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';

const root = path.join(import.meta.dirname, '..');
const pkg = JSON.parse(readFileSync(path.join(root, 'package.json'), 'utf8'));
const mod = readFileSync(path.join(root, pkg.main), 'utf8');
const filter = !process.argv.includes('--without-filter');
const manual = process.argv.includes('--manual');
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
// The Samsung UN55RU7100 (2019): Tizen 5.0, Chromium 63 engine. Only the user agent: the engine is this Chrome.
const UA = process.env.UA || 'Mozilla/5.0 (SMART-TV; LINUX; Tizen 5.0) AppleWebKit/537.36 (KHTML, like Gecko) Version/5.0 TV Safari/537.36';
const VIDEO = 'nIHyr_fp_yI'; // opened with a 20 s ad without the filter (2026-12-16)
// Samsung remote key codes.
const KEY = { Right: 39, Down: 40, Enter: 13, Return: 10009, MediaPlayPause: 10252, MediaRewind: 412, MediaFastForward: 417 };
// --manual: Mac keys for the remote buttons a keyboard lacks. Arrows and Enter are the same on both.
const REMOTE = { Backspace: ['Return', KEY.Return], p: ['Play/Pause', KEY.MediaPlayPause], '[': ['Rewind', KEY.MediaRewind], ']': ['Fast-forward', KEY.MediaFastForward] };
const AD = `(() => { // what shows an ad is playing, or ''
  const p = document.querySelector('.html5-video-player');
  const ui = [...document.querySelectorAll('ytlr-ad-notify, ytlr-ad-attribution')].find((e) => e.innerText.trim()); // empty ones stay in the page
  return (p && (/ad-(showing|interrupting)/.exec(p.className) || [''])[0]) || (ui ? ui.tagName + ': ' + ui.innerText.trim().slice(0, 40) : '');
})()`;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const step = (name) => console.log('·', name);

step('package.json is a TizenBrew site modification module');
assert.equal(pkg.packageType, 'mods');
assert.match(pkg.websiteURL, /^https:\/\/www\.youtube\.com\/tv/);
// TizenBrew would send Page.addScriptToEvaluateOnNewDocument({ expression }): Chrome rejects it (wants
// "source"), and without Page.enable it would not run anyway. So the filter would never load.
assert.ok(!pkg.evaluateScriptOnDocumentStart, 'evaluateScriptOnDocumentStart must stay off');

step(`${pkg.main} parses on Chrome 47 (Samsung 2017)`);
execFileSync('npx', ['--yes', 'acorn@8', '--ecma2016', '--silent', path.join(root, pkg.main)], { stdio: 'inherit' });

const profile = mkdtempSync(path.join(tmpdir(), 'bravetube-samsung-'));
const chrome = spawn(CHROME, [
  ...(manual ? ['--window-size=1280,720'] : ['--headless=new', '--window-size=1920,1080', '--mute-audio']),
  '--remote-debugging-port=0', `--user-data-dir=${profile}`, `--user-agent=${UA}`,
  '--autoplay-policy=no-user-gesture-required', '--no-first-run', '--no-default-browser-check', 'about:blank',
]);
const exited = new Promise((r) => chrome.on('exit', r));
process.on('SIGINT', async () => { // Ctrl+C: still close Chrome and delete its profile
  chrome.kill();
  await exited;
  rmSync(profile, { recursive: true, force: true });
  process.exit(130);
});
let diagnose = async () => {};

try {
  const port = await new Promise((resolve, reject) => {
    chrome.stderr.on('data', (d) => { const m = /DevTools listening on ws:\/\/127\.0\.0\.1:(\d+)/.exec(d); if (m) resolve(m[1]); });
    exited.then(() => reject(new Error(`Chrome did not start: ${CHROME}`)));
  });
  const target = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page');
  const ws = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((r) => { ws.onopen = r; });
  let seq = 0;
  const pending = new Map();
  const listeners = [];
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id) { pending.get(d.id)(d); pending.delete(d.id); } else listeners.forEach((f) => f(d));
  };
  const send = (method, params = {}) => new Promise((r) => { pending.set(++seq, r); ws.send(JSON.stringify({ id: seq, method, params })); });
  const on = (method, f) => listeners.push((d) => d.method === method && f(d.params));
  const page = async (expression) => (await send('Runtime.evaluate', { expression, returnByValue: true })).result?.result?.value;
  const until = async (what, expression, seconds, each = () => {}) => {
    for (let i = 0; i < seconds * 2; i++) {
      await each();
      if (await page(expression)) return;
      await sleep(500);
    }
    assert.fail(`timed out after ${seconds} s: ${what}`);
  };
  diagnose = async () => {
    const shot = path.join(tmpdir(), 'bravetube-samsung-failed.png');
    writeFileSync(shot, Buffer.from((await send('Page.captureScreenshot')).result.data, 'base64'));
    console.log(`  screen: ${shot}`);
    console.log('  page:', await page(`JSON.stringify({ url: location.href, text: document.body.innerText.slice(0, 200),
      video: (v => v && { t: v.currentTime, d: v.duration, paused: v.paused, ready: v.readyState, error: v.error && v.error.message })(document.querySelector('video')) })`));
  };
  const press = async (code) => {
    for (const type of ['rawKeyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, windowsVirtualKeyCode: code, nativeVirtualKeyCode: code });
  };

  // TizenBrew's debugger.js: Runtime and Debugger on, then the module evaluated in every new context.
  await send('Runtime.enable');
  await send('Debugger.enable');
  if (filter) on('Runtime.executionContextCreated', ({ context }) => send('Runtime.evaluate', { expression: mod, contextId: context.id }));

  if (manual) {
    // A Mac key becomes a real (trusted) key event with the Samsung code, so the page gets what the remote sends.
    await send('Runtime.addBinding', { name: 'samsungKey' });
    on('Runtime.bindingCalled', ({ name, payload }) => name === 'samsungKey' && press(Number(payload)));
    const codes = Object.fromEntries(Object.entries(REMOTE).map(([key, [, code]]) => [key, code]));
    const keymap = `addEventListener('keydown', (e) => {
      const code = ${JSON.stringify(codes)}[e.key];
      if (code) { e.preventDefault(); e.stopImmediatePropagation(); samsungKey(String(code)); }
    }, true)`;
    on('Runtime.executionContextCreated', ({ context }) => send('Runtime.evaluate', { expression: keymap, contextId: context.id }));
    await send('Page.navigate', { url: pkg.websiteURL });
    console.log(`Chrome is posing as a Samsung TV${filter ? '' : ', without the filter'}. The keyboard is the remote:`);
    console.log('  arrows      arrows\n  Enter       OK');
    for (const [key, [button]] of Object.entries(REMOTE)) console.log(`  ${key.toUpperCase().padEnd(10)}  ${button}`);
    console.log('Close the Chrome window or press Ctrl+C here to end. Its profile is deleted then.');
    await exited;
  } else {
    await send('Page.navigate', { url: pkg.websiteURL });

    step('YouTube serves its TV app to a Samsung TV');
    await until('YouTube TV home', `!!document.querySelector('ytlr-app')?.childElementCount`, 30);
    if (filter) assert.equal(await page('JSON.parse.bravetube'), true, 'the filter is not in the page');

    // A new TV gets YouTube's account picker before the first video, even with no account on it. It comes in
    // two layouts: a "Watch as guest" button below the accounts, or a "Guest" tile beside them.
    const GUEST = /^(Watch as guest|Guest)$/;
    const PICKER = `/(^|\\n)(Watch as guest|Guest)(\\n|$)/.test(document.body.innerText)`;
    const FOCUS = `(document.activeElement && document.activeElement.innerText || '').trim()`;
    await page(`location.hash = '#/watch?v=${VIDEO}'`);
    await until('the account picker or the video', `${PICKER} || !!document.querySelector('video')?.currentSrc`, 20);
    if (await page(PICKER)) {
      step('account picker: arrows to the guest choice, OK');
      const toGuest = (await page(`document.body.innerText.includes('Watch as guest')`)) ? KEY.Down : KEY.Right;
      for (let i = 0; i < 4 && !GUEST.test(await page(FOCUS)); i++) { await press(toGuest); await sleep(700); }
      assert.match(await page(FOCUS), GUEST, 'the guest choice is not focused');
      await press(KEY.Enter);
    }

    step(`video ${VIDEO} plays${filter ? ' with no ad' : ''}`);
    let adSeen = '';
    await until('the video itself playing (over 10 min long, 3 s in)', `(() => { const v = document.querySelector('video');
      return !!v && v.duration > 600 && v.currentTime > 3 && !v.paused; })()`, 90, async () => { adSeen = adSeen || await page(AD); });
    console.log(`  ad shown: ${adSeen || 'no'}`);
    if (filter) assert.ok(!adSeen, 'an ad was shown');
    else assert.ok(adSeen, 'no ad seen: YouTube served none this time, or the ad check is broken');

    step('Play/Pause key pauses and resumes');
    await press(KEY.MediaPlayPause);
    await until('paused', `document.querySelector('video').paused`, 5);
    await press(KEY.MediaPlayPause);
    await until('playing again', `!document.querySelector('video').paused`, 5);

    step('Return key leaves the video');
    await until('back on the home screen', `!location.hash.startsWith('#/watch')`, 9, async () => { await press(KEY.Return); await sleep(1000); });

    console.log('samsung ok');
    ws.close();
  }
} catch (e) {
  await diagnose();
  throw e;
} finally {
  chrome.kill();
  await exited;
  rmSync(profile, { recursive: true, force: true });
}
