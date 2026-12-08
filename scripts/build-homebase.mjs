// Home Base reads the board. This turns docs/BOARD.md into docs/homebase/home.json,
// the one file the Home Base page draws its cards from. Nothing is typed twice.
// Run: node scripts/build-homebase.mjs
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const text = readFileSync(join(root, 'docs/BOARD.md'), 'utf8');

const one = (src, label) => {
  const m = src.match(new RegExp('^\\*\\*' + label + ':\\*\\*[ \\t]*(.*)$', 'm'));
  return m ? m[1].trim() : '';
};
const warnings = [];
const warn = (msg) => { warnings.push(msg); console.warn('Check the board: ' + msg); };
const plain = (s) => s.replace(/\*\*/g, '').replace(/`/g, '').trim();

const updated = (text.match(/\*Last updated:\s*(.+?)\.?\*/) || [])[1] || '';
const latest = one(text, 'Latest built');
const order = one(text, 'Home Base order').split('|').map((s) => s.trim()).filter(Boolean);

const apps = [];
for (const sec of text.split(/^## /m).slice(1)) {
  if (!/^\*\*Now:\*\*/m.test(sec)) continue;
  const name = sec.split('\n')[0].trim();
  const lines = sec.split('\n');

  // The road: the numbered lines under **The road**, up to the next bold label.
  // Each is  N. **Name.** Detail. (done | built | now | next | later)
  const road = [];
  let mode = '';
  const waiting = [];
  for (const raw of lines) {
    const l = raw.trim();
    if (/^\*\*The road\*\*/.test(l)) { mode = 'road'; continue; }
    if (/^\*\*Waiting on Jon\*\*/.test(l)) { mode = 'wait'; continue; }
    if (/^\*\*[^*]+\*\*/.test(l) || /^---/.test(l)) { mode = ''; continue; }
    if (mode === 'road' && /^\d+\./.test(l)) {
      const m = l.match(/^(\d+)\.\s+\*\*(.+?)\*\*\s*(.*?)\s*\(\**(done|built|now|next|later)\**\)\.?$/i);
      if (!m) { warn(`${name}: this road line is not in the right shape: "${l}"`); continue; }
      if (Number(m[1]) !== road.length + 1) warn(`${name}: road step ${m[1]} is out of order.`);
      road.push({ n: Number(m[1]), name: plain(m[2]).replace(/\.$/, ''), detail: plain(m[3]), status: m[4].toLowerCase() });
    }
    // Waiting on Jon: the bold title of every open line (or the whole line if it has none).
    if (mode === 'wait') {
      const m = l.match(/^- \[ \]\s*(.+)$/);
      if (!m) continue;
      const t = m[1].match(/^\*\*(.+?)\*\*/);
      waiting.push(plain(t ? t[1] : m[1].replace(/\s*\((Since|Asked|Phone|Pick)[^)]*\)/gi, '')).replace(/[.:]$/, ''));
    }
  }
  if (!one(sec, 'Standing')) warn(`${name}: no Standing line.`);
  if (!one(sec, 'Whose move')) warn(`${name}: no Whose move line.`);
  if (!order.includes(name)) warn(`${name} is not in the Home Base order line.`);

  apps.push({
    name,
    short: name.replace(/\s*\(.*\)$/, ''),
    standing: plain(one(sec, 'Standing')),
    nextBigStep: plain(one(sec, 'Next big step')),
    whoseMove: plain(one(sec, 'Whose move')),
    road,
    waiting,
  });
}

apps.sort((a, b) => {
  const ia = order.indexOf(a.name), ib = order.indexOf(b.name);
  return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib);
});

// One job that holds up more than one app shows once, above the cards.
const seen = new Map();
for (const a of apps) for (const w of a.waiting) {
  if (!seen.has(w)) seen.set(w, []);
  seen.get(w).push(a.short);
}
for (const o of order) if (!apps.some((a) => a.name === o)) warn(`The Home Base order line names "${o}", which is not a product.`);
const blockers = [...seen].filter(([, who]) => who.length > 1).map(([title, who]) => ({ title, apps: who }));

const home = {
  updated,
  latestBuilt: plain(latest),
  waitingCount: seen.size,
  blockers,
  apps,
};

const out = join(root, 'docs/homebase/home.json');
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify(home, null, 1) + '\n');
console.log(`Home Base: ${apps.length} apps, ${seen.size} waiting on Jon. Shared: ${blockers.map((b) => b.title).join('; ') || 'none'}.`);
if (warnings.length) process.exit(1);
