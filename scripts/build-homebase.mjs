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
const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 80);

// The one tag on a waiting line. A (Tag: ...) note on the board wins; otherwise the title decides.
const TAGS = ['Try on gear', 'Decide', 'OK to publish', 'Yours to do'];
const tagFor = (title, rest, pick) => {
  const m = rest.match(/\(Tag:\s*([^)]+)\)/i);
  if (m) {
    const t = TAGS.find((x) => x.toLowerCase() === m[1].trim().toLowerCase());
    if (t) return t;
    warn(`"${title}" has a tag Home Base does not know: ${m[1]}`);
  }
  if (/\b(publish|push|deploy|rule updates?)\b/i.test(title)) return 'OK to publish';
  if (pick.length || /^(pick|say ok|decide|design calls)\b/i.test(title)) return 'Decide';
  if (/^(try|drag|run)\b/i.test(title)) return 'Try on gear';
  return 'Yours to do';
};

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
  const finished = [];
  const parking = [];
  const store = [];
  for (const raw of lines) {
    const l = raw.trim();
    if (/^\*\*The road\*\*/.test(l)) { mode = 'road'; continue; }
    if (/^\*\*Waiting on Jon\*\*/.test(l)) { mode = 'wait'; continue; }
    if (/^\*\*Done\*\*/.test(l)) { mode = 'done'; continue; }
    if (/^\*\*Parking lot\*\*/.test(l)) { mode = 'park'; continue; }
    if (/^\*\*App Store checklist\*\*/.test(l)) { mode = 'store'; continue; }
    if (/^\*\*[^*]+\*\*/.test(l) || /^---/.test(l)) { mode = ''; continue; }
    if (mode === 'road' && /^\d+\./.test(l)) {
      const m = l.match(/^(\d+)\.\s+\*\*(.+?)\*\*\s*(.*?)\s*\(\**(done|built|now|next|later)\**\)\.?$/i);
      if (!m) { warn(`${name}: this road line is not in the right shape: "${l}"`); continue; }
      if (Number(m[1]) !== road.length + 1) warn(`${name}: road step ${m[1]} is out of order.`);
      road.push({ n: Number(m[1]), name: plain(m[2]).replace(/\.$/, ''), detail: plain(m[3]), status: m[4].toLowerCase() });
    }
    // Waiting on Jon: every open line. The bold part is the title, the rest is the detail.
    if (mode === 'wait') {
      const m = l.match(/^- \[ \]\s*(.+)$/);
      if (!m) continue;
      const t = m[1].match(/^\*\*(.+?)\*\*\s*(.*)$/);
      const notes = /\s*\((Since|Asked|Phone|Pick|Tag|Shared)\b[^)]*\)/gi;
      if (!t) warn(`${name}: this waiting line has no bold title: "${m[1]}"`);
      const title = plain(t ? t[1] : m[1].replace(notes, '')).replace(/[.:]$/, '');
      const rest = t ? t[2] : '';
      const pk = m[1].match(/\(Pick:\s*([^)]+)\)/i);
      const pick = pk ? pk[1].split('|').map((x) => x.trim()).filter(Boolean) : [];
      const detail = plain(rest.replace(notes, ''));
      waiting.push({ title, detail: detail.charAt(0).toUpperCase() + detail.slice(1), tag: tagFor(title, m[1], pick), pick, shared: /\(Shared\)/i.test(m[1]) });
    }
    // Done: "- Dec 7: what was finished". Newest first on the board already.
    if (mode === 'done' && /^- /.test(l)) {
      const m = l.match(/^- ([A-Z][a-z]{2} \d{1,2}):\s*(.+)$/);
      if (!m) { warn(`${name}: this Done line has no date in front: "${l}"`); continue; }
      // A finished line is known by its date and its words, whole, so two long lines never share a name.
      const fid = (m[1] + ' ' + plain(m[2])).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
      if (finished.some((f) => f.id === fid)) warn(`${name}: two Done lines say the same thing on the same day: "${l}"`);
      finished.push({ id: fid, date: m[1], text: plain(m[2]) });
    }
    if (mode === 'park' && /^- /.test(l)) parking.push(plain(l.slice(2)));
    // App Store checklist:  - **Name.** Detail. (done | started | left)  with (Jon) after it when the job is his.
    if (mode === 'store' && /^- /.test(l)) {
      const m = l.match(/^- \*\*(.+?)\*\*\s*(.*?)\s*\((done|started|left)\)(?:\s*\((Jon|Both)\))?$/i);
      if (!m) { warn(`${name}: this App Store checklist line is not in the right shape: "${l}"`); continue; }
      const nm = plain(m[1]).replace(/\.$/, '');
      if (store.some((x) => x.name === nm)) warn(`${name}: two App Store checklist lines are named "${nm}".`);
      store.push({ name: nm, detail: plain(m[2]), status: m[3].toLowerCase(), who: m[4] ? m[4].charAt(0).toUpperCase() + m[4].slice(1).toLowerCase() : 'Claude Code' });
    }
  }
  if (!one(sec, 'Standing')) warn(`${name}: no Standing line.`);
  if (!one(sec, 'Whose move')) warn(`${name}: no Whose move line.`);
  if (!order.includes(name)) warn(`${name} is not in the Home Base order line.`);
  const lo = one(sec, 'Left off').match(/^([A-Z][a-z]{2} \d{1,2})\.\s+(.+)$/);
  if (!lo) warn(`${name}: no Left off line, or it does not start with a date like "Dec 8."`);

  apps.push({
    name,
    short: name.replace(/\s*\(.*\)$/, ''),
    id: slug(name.replace(/\s*\(.*\)$/, '')),
    standing: plain(one(sec, 'Standing')),
    nextBigStep: plain(one(sec, 'Next big step')),
    whoseMove: plain(one(sec, 'Whose move')),
    leftOff: lo ? { date: lo[1], text: plain(lo[2]) } : null,
    road,
    waiting,
    finished,
    parking,
    store,
  });
}

apps.sort((a, b) => {
  const ia = order.indexOf(a.name), ib = order.indexOf(b.name);
  return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib);
});

// One job that holds up more than one app shows once, above the cards.
// The board marks such a line (Shared) in every app it holds up; the titles must match.
const seen = new Map();
const key = (a, w) => (w.shared ? 'all-' + slug(w.title) : a.id + '-' + slug(w.title));
for (const a of apps) {
  if (apps.some((b) => b !== a && b.id === a.id)) warn(`Two products would share the name "${a.id}".`);
  for (const w of a.waiting) {
    w.id = key(a, w);
    if (!seen.has(w.id)) seen.set(w.id, { title: w.title, apps: [] });
    else if (!w.shared) warn(`${a.name}: two waiting lines have the same title: "${w.title}"`);
    seen.get(w.id).apps.push(a.short);
  }
}
for (const a of apps) for (const w of a.waiting) {
  w.alsoHolds = w.shared ? seen.get(w.id).apps.filter((n) => n !== a.short) : [];
  if (w.shared && !w.alsoHolds.length) warn(`${a.name}: "${w.title}" is marked (Shared) but no other app has it.`);
  const twin = apps.find((b) => b !== a && b.waiting.some((x) => x.title === w.title && !(x.shared && w.shared)));
  if (twin) warn(`"${w.title}" is in ${a.name} and ${twin.name}. Mark both lines (Shared) if it is one job, or reword one.`);
}
for (const a of apps) for (const w of a.waiting) delete w.shared;
for (const o of order) if (!apps.some((a) => a.name === o)) warn(`The Home Base order line names "${o}", which is not a product.`);
const blockers = [...seen].filter(([, v]) => v.apps.length > 1).map(([id, v]) => ({ id, title: v.title, apps: v.apps }));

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
