#!/usr/bin/env node
// Smoke-test the web build (build/site) in headless Chrome, driven over the
// DevTools protocol with Node's built-in WebSocket: no test framework needed.
//
// usage: CHROME=/path/to/chrome node scripts/browser-test.mjs [SHOTDIR]
//
// Serves build/site, loads the page, plays a little of each game, checks
// the terminal text at each step, and (with SHOTDIR) saves screenshots.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const chrome = process.env.CHROME;
if (!chrome) {
  console.error('Set CHROME to a Chrome or Chromium binary.');
  process.exit(2);
}
const shotDir = process.argv[2];
if (shotDir) mkdirSync(shotDir, { recursive: true });
const HTTP_PORT = 8765, CDP_PORT = 9333;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const server = spawn('python3', ['-m', 'http.server', String(HTTP_PORT), '--bind', '127.0.0.1'],
  { cwd: join(root, 'build', 'site'), stdio: 'ignore' });
const browser = spawn(chrome, ['--headless', `--remote-debugging-port=${CDP_PORT}`,
  '--window-size=1280,800', '--no-first-run', '--no-default-browser-check',
  '--enable-unsafe-swiftshader', 'about:blank'], { stdio: 'ignore' });
const cleanup = () => { browser.kill(); server.kill(); };
process.on('exit', cleanup);

async function retry(fn) {
  for (let i = 0; i < 50; i++) {
    try { return await fn(); } catch { await sleep(200); }
  }
  throw new Error('timed out connecting');
}
const targets = await retry(async () => (await fetch(`http://127.0.0.1:${CDP_PORT}/json/list`)).json());
const page = targets.find((t) => t.type === 'page');
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
let nextId = 1;
const pending = new Map();
const consoleLines = [];
ws.onmessage = (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.id && pending.has(msg.id)) {
    const { resolve, reject } = pending.get(msg.id);
    pending.delete(msg.id);
    msg.error ? reject(new Error(msg.error.message)) : resolve(msg.result);
  } else if (msg.method === 'Runtime.consoleAPICalled') {
    consoleLines.push(msg.params.args.map((a) => a.value ?? a.description).join(' '));
  } else if (msg.method === 'Runtime.exceptionThrown') {
    consoleLines.push('EXCEPTION ' + JSON.stringify(msg.params.exceptionDetails.exception?.description));
  }
};
const send = (method, params = {}) => new Promise((resolve, reject) => {
  const id = nextId++;
  pending.set(id, { resolve, reject });
  ws.send(JSON.stringify({ id, method, params }));
});

await send('Runtime.enable');
await send('Page.enable');
await send('Page.navigate', { url: `http://127.0.0.1:${HTTP_PORT}/#amiga` });

const screenText = async () => (await send('Runtime.evaluate', {
  expression: `(() => { const b = agTerm.buffer.active, out = [];
    for (let y = 0; y < agTerm.rows; y++) out.push(b.getLine(y).translateToString(true));
    return out.join('\\n'); })()`,
  returnByValue: true,
})).result.value;

const KEYS = {
  Enter: { key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13, text: '\r' },
  ArrowUp: { key: 'ArrowUp', code: 'ArrowUp', windowsVirtualKeyCode: 38 },
  ArrowRight: { key: 'ArrowRight', code: 'ArrowRight', windowsVirtualKeyCode: 39 },
  Escape: { key: 'Escape', code: 'Escape', windowsVirtualKeyCode: 27 },
};
async function press(name) {
  const k = KEYS[name] || { key: name, text: name,
    windowsVirtualKeyCode: name === ' ' ? 32 : name.toUpperCase().charCodeAt(0) };
  await send('Input.dispatchKeyEvent', { type: 'keyDown', ...k });
  await send('Input.dispatchKeyEvent', { type: 'keyUp', ...k });
}
async function type(text) {
  for (const ch of text) await press(ch);
  await press('Enter');
}

let fails = 0, shot = 0;
async function expect(label, text) {
  const screen = await screenText();
  if (shotDir) {
    const png = await send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(join(shotDir, `${String(++shot).padStart(2, '0')}-${label}.png`),
      Buffer.from(png.data, 'base64'));
  }
  if (screen.includes(text)) console.log(`  ok    ${label}: ${text}`);
  else {
    fails++;
    console.log(`  FAIL  ${label}: expected "${text}"; screen was:`);
    console.log(screen.split('\n').filter((l) => l.trim()).map((l) => '        | ' + l).join('\n'));
  }
}

await sleep(2500);
const size = (await send('Runtime.evaluate', { expression: '[agTerm.cols, agTerm.rows]', returnByValue: true })).result.value;
console.log(`terminal is ${size[0]}x${size[1]}`);
await expect('intro', 'Computer Room');
await type('switch on amiga');
await sleep(600);
await expect('menu', '3. Brass Halls');
await press('1');
await sleep(2000);
await expect('boing', 'BOING!');
await press('q');
await sleep(500);
await type('invaders');
await sleep(1500);
await press(' ');
await sleep(300);
await expect('invaders', 'INVADERS  Score');
await press('q');
await sleep(500);
await expect('invaders-quit', 'You quit INVADERS');
await type('brass');
await sleep(2500);
await expect('brass', 'BRASS HALLS  F1');
for (let i = 0; i < 6; i++) { await press('ArrowUp'); await sleep(80); }
await press(' ');
await sleep(400);
await expect('brass-fired', 'Rivets 19');
await press('Escape');
await sleep(600);
await expect('brass-quit', 'You power down BRASS HALLS');

if (consoleLines.length) console.log('console:\n  ' + consoleLines.join('\n  '));
ws.close();
cleanup();
console.log(fails ? `${fails} check(s) failed` : 'all checks passed');
process.exit(fails ? 1 : 0);
