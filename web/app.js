// The browser front end: xterm.js as the terminal for glulxe-ansi compiled
// to WebAssembly. AnsiGlk's Emscripten layer (ansiglk/agscreen.c) calls the
// Module.ag* functions below for output, size and input.
import createGlulxe from './glulxe-ansi.mjs';

const STORIES = [
  {
    id: 'amiga',
    title: 'The Amiga',
    file: 'stories/Boing.ulx',
    hint: 'Type SWITCH ON AMIGA for the menu, or BOING, INVADERS or BRASS. ' +
      'In the games: arrows move, Space fires, P pauses, Q quits. ' +
      'Brass Halls: A/D strafe, E opens doors.',
  },
  {
    id: 'probe',
    title: 'Glk Probe',
    file: 'stories/GlkProbe.ulx',
    hint: 'Reports what this interpreter can draw: half blocks, colours, timers, keys.',
  },
];

const FONT_SIZES = [8, 9, 10, 11, 12, 13, 14, 16, 18, 20, 24];
let fontIndex = FONT_SIZES.indexOf(+(localStorage.getItem('fontSize') || 13));
if (fontIndex < 0) fontIndex = FONT_SIZES.indexOf(13);

const term = new Terminal({
  fontFamily: '"DejaVu Sans Mono", Menlo, Consolas, "Liberation Mono", monospace',
  fontSize: FONT_SIZES[fontIndex],
  lineHeight: 1,
  letterSpacing: 0,
  scrollback: 0,
  cursorBlink: false,
  customGlyphs: true,
  drawBoldTextInBrightColors: false,
  minimumContrastRatio: 1,
  theme: { background: '#181818', foreground: '#cccccc', cursor: '#cccccc' },
});
const fit = new FitAddon.FitAddon();
term.loadAddon(fit);
term.open(document.getElementById('terminal'));
try {
  const webgl = new WebglAddon.WebglAddon();
  webgl.onContextLoss(() => webgl.dispose());
  term.loadAddon(webgl);
} catch (e) {
  console.warn('WebGL renderer unavailable, using the DOM renderer', e);
}
fit.fit();
// For tests (scripts/browser-test.mjs) and the curious, from the console.
window.agTerm = term;

const overlay = document.getElementById('overlay');
const overlayText = document.getElementById('overlay-text');
const overlayButton = document.getElementById('overlay-button');
const hint = document.getElementById('hint');
const encoder = new TextEncoder();

function showOverlay(text, button) {
  overlayText.textContent = text;
  overlayButton.hidden = !button;
  overlay.hidden = false;
}

// ---- The running story ----

// Each run gets its own session. When a run is abandoned (another story is
// picked), its session is marked dead: its output is dropped and its next
// wait for input never returns, so the old interpreter just stops.
let session = null;
let current = null;

function wake(s, value) {
  if (s.waiter) {
    const w = s.waiter;
    s.waiter = null;
    w(value);
  }
}

term.onData((data) => {
  if (!session || session.dead) return;
  session.queue.push(...encoder.encode(data));
  wake(session, 1);
});
term.onBinary((data) => {
  if (!session || session.dead) return;
  for (let i = 0; i < data.length; i++) session.queue.push(data.charCodeAt(i) & 255);
  wake(session, 1);
});
term.onResize(() => {
  if (!session || session.dead) return;
  session.resized = true;
  wake(session, 2);
});

let lastSync = 0;
function syncSaves(s) {
  // Copy the in-memory save folder out to IndexedDB.
  if (!s || !s.persist || !s.mod || !s.mod.FS) return;
  const mod = s.mod;
  lastSync = Date.now();
  mod.FS.syncfs(false, (err) => { if (err) console.warn('Saving to IndexedDB failed', err); });
}

async function start(story) {
  if (session) session.dead = true;
  current = story;
  const s = { queue: [], resized: false, waiter: null, dead: false, mod: null, persist: false };
  session = s;
  location.hash = story.id;
  hint.textContent = story.hint;
  for (const b of document.querySelectorAll('nav button')) {
    b.setAttribute('aria-pressed', String(b.dataset.id === story.id));
  }
  term.reset();
  showOverlay(`Loading ${story.title}…`, false);

  let bytes;
  try {
    const resp = await fetch(story.file);
    if (!resp.ok) throw new Error(`${resp.status} ${resp.statusText}`);
    bytes = new Uint8Array(await resp.arrayBuffer());
  } catch (e) {
    showOverlay(`Couldn't load ${story.file}: ${e.message}`, false);
    return;
  }
  if (s.dead) return;
  overlay.hidden = true;
  fit.fit();
  term.focus();

  s.mod = await createGlulxe({
    arguments: ['/story.ulx'],
    preRun: [(m) => {
      m.FS.writeFile('/story.ulx', bytes);
      // Save files go in /saves, kept in IndexedDB between visits when the
      // browser allows it (otherwise they last until the page is closed).
      m.FS.mkdir('/saves');
      m.FS.chdir('/saves');
      if (!m.IDBFS || !window.indexedDB) return;
      try {
        m.FS.mount(m.IDBFS, {}, '/saves');
      } catch (e) {
        console.warn('IndexedDB saves unavailable', e);
        return;
      }
      s.persist = true;
      m.addRunDependency('saves');
      m.FS.syncfs(true, (err) => {
        if (err) console.warn('Loading saves from IndexedDB failed', err);
        m.removeRunDependency('saves');
      });
    }],
    print: (t) => console.log(t),
    printErr: (t) => console.warn(t),
    onExit: () => {
      syncSaves(s);
      if (s.dead) return;
      showOverlay(`${story.title} has ended.`, true);
    },
    agWrite: (data) => { if (!s.dead) term.write(data); },
    agCols: () => term.cols,
    agRows: () => term.rows,
    agTakeInput: (max) => Uint8Array.from(s.queue.splice(0, max)),
    agWaitInput: (timeout) => {
      if (s.dead) return new Promise(() => {});
      if (Date.now() - lastSync > 3000) syncSaves(s);
      if (s.queue.length) return Promise.resolve(1);
      if (s.resized) { s.resized = false; return Promise.resolve(2); }
      return new Promise((resolve) => {
        let timer = null;
        s.waiter = (v) => { if (timer) clearTimeout(timer); resolve(v); };
        if (timeout >= 0) {
          timer = setTimeout(() => { s.waiter = null; resolve(0); }, timeout);
        }
      });
    },
  });
}

// ---- Controls ----

const nav = document.getElementById('stories');
for (const story of STORIES) {
  const b = document.createElement('button');
  b.textContent = story.title;
  b.dataset.id = story.id;
  b.addEventListener('click', () => start(story));
  nav.appendChild(b);
}

function setFont(delta) {
  fontIndex = Math.max(0, Math.min(FONT_SIZES.length - 1, fontIndex + delta));
  term.options.fontSize = FONT_SIZES[fontIndex];
  localStorage.setItem('fontSize', FONT_SIZES[fontIndex]);
  fit.fit();
  term.focus();
}
document.getElementById('smaller').addEventListener('click', () => setFont(-1));
document.getElementById('bigger').addEventListener('click', () => setFont(1));
document.getElementById('restart').addEventListener('click', () => start(current));
overlayButton.addEventListener('click', () => start(current));
document.getElementById('terminal').addEventListener('click', () => term.focus());

let resizeTimer = null;
window.addEventListener('resize', () => {
  clearTimeout(resizeTimer);
  resizeTimer = setTimeout(() => fit.fit(), 100);
});
window.addEventListener('pagehide', () => syncSaves(session));
window.addEventListener('hashchange', () => {
  const story = STORIES.find((st) => st.id === location.hash.slice(1));
  if (story && story !== current) start(story);
});

start(STORIES.find((st) => st.id === location.hash.slice(1)) || STORIES[0]);
