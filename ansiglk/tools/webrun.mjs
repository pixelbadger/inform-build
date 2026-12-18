#!/usr/bin/env node
// Run the WebAssembly glulxe-ansi under Node with a scripted terminal,
// the counterpart of ptyrun.py for the web build.
//
// usage: node tools/webrun.mjs --cols C --rows R --out CAPTURE [--step S]... STORY.ulx
//
// Steps are as for ptyrun.py: w<ms> wait, k<text> type (with \r, \x1b and
// \xNN escapes), m<name> record a mark, r<C>x<R> resize. Writes CAPTURE and
// CAPTURE.marks for ansishot.py.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const args = process.argv.slice(2);
let cols = 80, rows = 24, out = null, story = null;
const steps = [];
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === '--cols') cols = +args[++i];
  else if (a === '--rows') rows = +args[++i];
  else if (a === '--out') out = args[++i];
  else if (a === '--step') steps.push(args[++i]);
  else story = a;
}
if (!out || !story) {
  console.error('usage: webrun.mjs --cols C --rows R --out CAPTURE [--step S]... STORY.ulx');
  process.exit(2);
}

const unescape = (t) => t.replace(/\\(r|n|t|x([0-9a-fA-F]{2})|\\)/g, (m, c, h) =>
  h ? String.fromCharCode(parseInt(h, 16)) : ({ r: '\r', n: '\n', t: '\t', '\\': '\\' })[c]);

const chunks = [];
let captured = 0;
const marks = [];
let queue = [];
let resized = false;
let waiter = null;
let exited = null;

function wake(v) {
  if (waiter) {
    const w = waiter;
    waiter = null;
    w(v);
  }
}

const here = dirname(fileURLToPath(import.meta.url));
const { default: createGlulxe } = await import(join(here, '..', 'glulxe-ansi.mjs'));
const storyBytes = readFileSync(story);
const started = Date.now();

const mod = createGlulxe({
  arguments: ['/story.ulx'],
  preRun: [(m) => m.FS.writeFile('/story.ulx', storyBytes)],
  print: (t) => console.log('[stdout]', t),
  printErr: (t) => console.error('[stderr]', t),
  onExit: (code) => { exited = code; wake(0); },
  agWrite: (bytes) => { chunks.push(Buffer.from(bytes)); captured += bytes.length; },
  agCols: () => cols,
  agRows: () => rows,
  agTakeInput: (max) => {
    const n = Math.min(max, queue.length);
    const taken = Uint8Array.from(queue.slice(0, n));
    queue = queue.slice(n);
    return taken;
  },
  agWaitInput: (timeout) => {
    if (queue.length) return Promise.resolve(1);
    if (resized) { resized = false; return Promise.resolve(2); }
    return new Promise((resolve) => {
      let timer = null;
      waiter = (v) => { if (timer) clearTimeout(timer); resolve(v); };
      if (timeout >= 0) timer = setTimeout(() => { waiter = null; resolve(0); }, timeout);
    });
  },
});

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
for (const s of steps) {
  const kind = s[0], arg = s.slice(1);
  if (kind === 'w') await sleep(+arg);
  else if (kind === 'k') {
    queue.push(...Buffer.from(unescape(arg), 'utf8'));
    wake(1);
  }
  else if (kind === 'm') marks.push(`${arg} ${captured}`);
  else if (kind === 'r') {
    [cols, rows] = arg.split('x').map(Number);
    resized = true;
    wake(2);
  }
  if (exited !== null) break;
}
writeFileSync(out, Buffer.concat(chunks));
writeFileSync(out + '.marks', marks.join('\n') + '\n');
console.log(`captured ${captured} bytes in ${((Date.now() - started) / 1000).toFixed(1)} s, ` +
  `exit ${exited === null ? 'still running' : exited}, marks: ${marks.join(', ')}`);
process.exit(0);
