// Makes levels.json: deals of Klondike that can be won, each with a way to win.
//
// This is a tool, not a part of the game: the game only reads levels.json. Run it
// only to make new deals, with plain Node 18 or newer (nothing to install), from
// godot/:
//   node games/patience/generate.mjs
// It takes about two minutes on four threads. It is not GDScript like the other
// generators because the search is heavy. Afterwards run the checks of
// `patience`, which replay the wins.
//
// Deals are shuffled fairly; a search that knows every card then has to win one
// before it is kept. Easy deals, which a plain player without undo wins often,
// come first. Moves are written as patience.gd reads them:
//   D     turn stock cards, or turn the pile over when the stock is empty
//   WF/W3 pile to a home / to column 3
//   2F    column 2 to a home
//   254   from column 2, 5 cards to column 4 (count in base 16)
import { Worker, isMainThread, parentPort, workerData } from 'node:worker_threads';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const rngOf = (a) => () => { a |= 0; a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const suit = (c) => Math.floor(c / 13), rank = (c) => c % 13, red = (c) => suit(c) & 1;

function shuffled(r) {
  const d = Array.from({ length: 52 }, (_, i) => i);
  for (let i = 51; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [d[i], d[j]] = [d[j], d[i]]; }
  return d;
}

// The first 28 cards go to the columns, row by row as at a table; the rest is
// the stock, first card on top.
function deal(d, turn) {
  const s = { cols: [[], [], [], [], [], [], []], down: [0, 1, 2, 3, 4, 5, 6], homes: [0, 0, 0, 0], talon: d.slice(28), at: 0, turn };
  let i = 0;
  for (let row = 0; row < 7; row++) for (let c = row; c < 7; c++) s.cols[c].push(d[i++]);
  return s;
}
const copy = (s) => ({ cols: s.cols.map((c) => c.slice()), down: s.down.slice(), homes: s.homes.slice(), talon: s.talon.slice(), at: s.at, turn: s.turn });
const fits = (card, col) => col.length ? rank(card) + 1 === rank(col[col.length - 1]) && red(card) !== red(col[col.length - 1]) : rank(card) === 12;
const homely = (s, card) => s.homes[suit(card)] === rank(card);
const won = (s) => s.homes[0] + s.homes[1] + s.homes[2] + s.homes[3] === 52;
const flip = (s, c) => { if (s.cols[c].length && s.down[c] >= s.cols[c].length) s.down[c] = s.cols[c].length - 1; };

function play(s, m) {
  if (m === 'D') { s.at = s.at >= s.talon.length ? 0 : Math.min(s.at + s.turn, s.talon.length); return; }
  if (m[0] === 'W') {
    const card = s.talon.splice(--s.at, 1)[0];
    if (m[1] === 'F') s.homes[suit(card)]++; else s.cols[+m[1]].push(card);
    return;
  }
  const from = +m[0];
  if (m[1] === 'F') s.homes[suit(s.cols[from].pop())]++;
  else s.cols[+m[2]].push(...s.cols[from].splice(-parseInt(m[1], 16)));
  flip(s, from);
}

// Safe to send home: nothing could still want to lie on it.
function safe(s, card) {
  const r = rank(card);
  if (r <= 1) return true;
  const a = red(card) ? 0 : 1;
  return s.homes[a] >= r && s.homes[a + 2] >= r;
}

// Every sensible move as [score, [moves]]. Turning cards is folded into playing
// one of them.
function options(s, r, noise) {
  const out = [];
  const top = (c) => s.cols[c][s.cols[c].length - 1];
  for (let c = 0; c < 7; c++) if (s.cols[c].length && homely(s, top(c))) {
    if (safe(s, top(c))) return [[0, [c + 'F']]];
    out.push([(s.down[c] === s.cols[c].length - 1 && s.down[c] > 0 ? 60 : 25), [c + 'F']]);
  }
  for (let c = 0; c < 7; c++) {
    const col = s.cols[c], up = col.length - s.down[c];
    for (let n = up; n >= 1; n--) {
      const card = col[col.length - n];
      if (n < up && !homely(s, col[col.length - n - 1])) continue;
      if (n === up && s.down[c] === 0 && rank(card) === 12) continue;
      let blank = false;
      for (let t = 0; t < 7; t++) {
        if (t === c || !fits(card, s.cols[t])) continue;
        if (!s.cols[t].length) { if (blank) continue; blank = true; }
        const v = n === up ? (s.down[c] > 0 ? 50 + s.down[c] * 3 : 14) : 12;
        out.push([v, [c + n.toString(16) + t]]);
      }
    }
  }
  const seen = new Set();
  let at = s.at, len = s.talon.length;
  const draws = [];
  for (let i = 0; i < 60 && len; i++) {
    if (!seen.has(at) && at > 0) {
      seen.add(at);
      const card = s.talon[at - 1];
      const cost = Math.min(draws.length, 30) * 0.5;
      if (homely(s, card)) out.push([(safe(s, card) ? 48 : 22) - cost, [...draws, 'WF']]);
      let blank = false;
      for (let t = 0; t < 7; t++) if (fits(card, s.cols[t])) {
        if (!s.cols[t].length) { if (blank) continue; blank = true; }
        out.push([(rank(card) === 12 ? 35 : 20) - cost, [...draws, 'W' + t]]);
      }
    } else if (seen.has(at) && i > len / s.turn + 2) break;
    draws.push('D');
    at = at >= len ? 0 : Math.min(at + s.turn, len);
  }
  for (const o of out) o[0] += r() * noise;
  return out.sort((a, b) => b[0] - a[0]);
}

const keyOf = (s) => s.cols.map((c, i) => s.down[i] + ':' + c.slice(s.down[i]).join()).sort().join('|') + '/' + s.homes.join() + '/' + s.at + '/' + s.talon.length;

function solve(start, r, limit, most) {
  const seen = new Set();
  let nodes = 0;
  const path = [];
  const go = (s, length, depth) => {
    if (won(s)) return true;
    if (++nodes > limit || length > most || depth > 400) return false;
    const key = keyOf(s);
    if (seen.has(key)) return false;
    seen.add(key);
    for (const [, moves] of options(s, r, 14)) {
      const next = copy(s);
      for (const m of moves) play(next, m);
      path.push(moves);
      if (go(next, length + moves.length, depth + 1)) return true;
      path.pop();
      if (nodes > limit) return false;
    }
    return false;
  };
  return go(copy(start), 0, 0) ? path.flat() : null;
}

// A plain player: best looking move, no undo, does not know hidden cards.
function plain(start, r) {
  const s = copy(start);
  const seen = new Set();
  for (let i = 0; i < 300; i++) {
    if (won(s)) return 1;
    const k = keyOf(s);
    if (seen.has(k)) return 0;
    seen.add(k);
    // It drops moves that only shuffle cards about.
    const list = options(s, r, 10).filter((o) => o[0] >= 14.1 || o[0] === 0 || o[1].length > 1 || o[1][0][0] === 'W');
    if (!list.length) return won(s) ? 1 : 0;
    for (const m of list[0][1]) play(s, m);
  }
  return 0;
}

if (!isMainThread) {
  const { seed, turn, count } = workerData;
  const r = rngOf(seed);
  let tried = 0;
  const found = [];
  while (found.length < count) {
    tried++;
    const d = shuffled(r), s = deal(d, turn);
    let best = null;
    for (let i = 0; i < 3 && !best; i++) best = solve(s, r, 15000, 400);
    if (!best) continue;
    for (let i = 0; i < 40; i++) { const p = solve(s, r, 1500, best.length - 1); if (p) best = p; }
    let wins = 0;
    for (let i = 0; i < 60; i++) wins += plain(s, r);
    found.push({ d, turn, path: best, ease: wins / 60 });
  }
  parentPort.postMessage({ found, tried });
} else {
  const jobs = [[1, 1, 70], [2, 1, 70], [3, 3, 45], [4, 3, 45]];
  const all = { 1: [], 3: [] };
  await Promise.all(jobs.map(([seed, turn, count]) => new Promise((ok, no) => {
    const w = new Worker(fileURLToPath(import.meta.url), { workerData: { seed, turn, count } });
    w.on('message', ({ found, tried }) => { all[turn].push(...found); console.log('draw', turn, 'kept', found.length, 'of', tried); });
    w.on('error', no); w.on('exit', ok);
  })));
  const say = (l) => l.map((x) => x.ease.toFixed(2)).join(' ');
  for (const t of [1, 3]) all[t].sort((a, b) => b.ease - a.ease);
  // 20 easy deals turning one card; after that every third deal turns three.
  const levels = all[1].splice(0, 20);
  while (all[1].length || all[3].length) {
    const three = levels.length % 3 === 2 && all[3].length || !all[1].length;
    // Mostly harder as it goes, with an easier one now and then.
    levels.push(all[three ? 3 : 1].shift());
  }
  console.log('ease', say(levels));
  console.log('moves', levels.map((l) => l.path.length).join(' '));
  const code = (c) => String.fromCharCode(c < 26 ? 65 + c : 71 + c);
  const file = fileURLToPath(new URL('levels.json', import.meta.url));
  fs.writeFileSync(file, '[\n' + levels.map((l) => JSON.stringify({ deck: l.d.map(code).join(''), turn: l.turn, path: l.path.join(' ') })).join(',\n') + '\n]\n');
}
