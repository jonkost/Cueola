// Claude Code reports in. After each piece of work this files it on the board
// (docs/BOARD.md) and rebuilds Home Base from it, so Home Base is never stale.
//
//   node scripts/report-in.mjs "Outrangutan for Mac" \
//     --finished "The app remembers your clips after you quit." \
//     --road 3=built --road 4=now \
//     --waiting "Try reopening a show. Quit the app, open it, and check the clips are still there." \
//     --next-big-step "The App Store page." --whose-move "Jon"
//
//   node scripts/report-in.mjs published   run right after Home Base is published again
//   node scripts/report-in.mjs pushed      the work on this Mac is now on the live site
//   node scripts/report-in.mjs check       is there work the board has not heard about?
//
// Everything it can change:
//   --finished "..."        a new line in Finished (and Left off, and Just built)
//   --left-off "..."        Left off, when it should say something else than --finished
//   --road N=status         done | built | now | next | later   (repeat for more steps)
//                           a road that moves needs --now and --next too
//   --waiting "Title. The rest. (Phone) (Pick: A | B) (Tag: Decide) (Shared)"   (repeat)
//   --clear "Title"         take a Waiting line off; a (Shared) one comes off every app (repeat)
//   --park "..."            an idea for the Parking lot (repeat)
//   --store "Name=status"   an App Store checklist line: done | started | left; the start of its name is enough (repeat)
//   --standing "..."  --next-big-step "..."  --whose-move "..."
//   --now "..."  --next "..."   the Now and Next lines; their first sentence goes in the table on top
//   --date "Dec 9"          when it is not today
//   --dry                   show the board it would write, and write nothing
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { execFileSync, spawnSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const BOARD = 'docs/BOARD.md';
const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const STATUSES = ['done', 'built', 'now', 'next', 'later'];
const MOVES = ['Jon', 'Claude Code', 'Claude Code, then Jon', 'Jon, then Claude Code', 'Both'];

// Which folders belong to which product. The website is everything students load.
export const FOLDERS = {
  'Cueola app (Mac, iPad, iPhone)': [/^cueola-app\//],
  'Outrangutan for Mac': [/^outrangutan-mac\//],
  'Flowmingo app (iPad, Mac)': [/^flowmingo-app\//],
  'Vixel for Mac': [/^vixel-mac\//],
  'Cueola website': [/^[^/]+\.(html|js|css|webmanifest|rules)$/, /^(outrangutan|functions|assets|sound-check)\//, /^(_config\.yml|firebase\.json|CNAME)$/],
};
// Xcode rewrites these by itself. They are not news.
const HOUSEKEEPING = [/\.xcodeproj\//, /\.xcworkspace\//, /(^|\/)\.swiftpm\//, /(^|\/)package-lock\.json$/];

const short = (name) => name.replace(/\s*\(.*\)$/, '');
const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
// A capital to start, unless the word carries its own (iPad, iPhone, macOS). A period to end.
const cap = (s) => (/^[a-z][^A-Z]/.test(s) || /^[a-z]$/.test(s) ? s.charAt(0).toUpperCase() + s.slice(1) : s);
const tidy = (s, ends = /[.!?)]$/) => {
  const t = cap(String(s).trim().replace(/\s+/g, ' '));
  return ends.test(t) ? t : t + '.';
};
// Where a Waiting line's title stops: the first . ? ! or : that really ends it.
// Not after Mr. or No., and not when the next word is a number or starts small.
const titleEnd = (body) => {
  const re = /[.?!:](?=\s|$)/g;
  let m;
  while ((m = re.exec(body))) {
    const before = (body.slice(0, m.index).match(/(\w+)$/) || [])[1] || '';
    const after = body.slice(m.index + 1).trim();
    if (m[0] === '.' && /^(Mr|Mrs|Ms|Dr|No|St|vs|etc)$/i.test(before)) continue;
    if (m[0] === '.' && after && !/^[A-Z("']/.test(after)) continue;
    return m.index;
  }
  return -1;
};
const firstSentence = (s) => { const t = tidy(s); const i = titleEnd(t); return (i < 0 ? t : t.slice(0, i)).replace(/[.:]$/, ''); };
const shortDate = (d) => MONTHS[d.getMonth()].slice(0, 3) + ' ' + d.getDate();
const longDate = (d) => MONTHS[d.getMonth()] + ' ' + d.getDate() + ', ' + d.getFullYear();

// Jon reads these words on his phone. Plain words only.
export function checkWords(s) {
  if (/[–—]/.test(s)) throw new Error(`No dashes in the writing: "${s}"`);
  if (/`/.test(s)) throw new Error(`No code marks in a line Jon reads: "${s}"`);
  if (/\b[\w-]+\.(mjs|cjs|js|json|md|html|css|swift|plist|yml)\b/i.test(s)) throw new Error(`No file names in a line Jon reads: "${s}"`);
  if (/\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b/.test(s)) throw new Error(`No commit numbers in a line Jon reads: "${s}"`);
  return s;
}

// The product sections of the board: every "## Name" that has a Now line.
export function sections(text) {
  const out = [];
  const re = /^## (.+)$/gm;
  let m;
  const heads = [];
  while ((m = re.exec(text))) heads.push({ name: m[1].trim(), start: m.index });
  heads.forEach((h, i) => {
    const end = i + 1 < heads.length ? heads[i + 1].start : text.length;
    if (/^\*\*Now:\*\*/m.test(text.slice(h.start, end))) out.push({ name: h.name, start: h.start, end });
  });
  return out;
}

export function findProduct(text, want) {
  const all = sections(text);
  const w = slug(want);
  const exact = all.filter((s) => slug(s.name) === w || slug(short(s.name)) === w);
  const near = exact.length ? exact : all.filter((s) => slug(s.name).startsWith(w));
  if (near.length !== 1) {
    throw new Error(`"${want}" is ${near.length ? 'more than one product' : 'not a product'} on the board. The products are: ${all.map((s) => s.name).join('; ')}.`);
  }
  return near[0];
}

const waitTitle = (line) => {
  const m = line.match(/^- \[ \]\s*\*\*(.+?)\*\*/);
  return m ? m[1].replace(/[.:]$/, '').trim() : '';
};

// Change one product's section. Works on its lines.
function editSection(sec, o, day) {
  let lines = sec.split('\n');
  const changed = [];
  const find = (re) => lines.findIndex((l) => re.test(l));
  // The last line of real content: before the closing rule, if the section has one.
  const tail = () => {
    let i = lines.length;
    while (i > 0 && (lines[i - 1].trim() === '' || lines[i - 1].trim() === '---')) i--;
    return i;
  };
  // The lines of a block such as **Done**: from its heading to the next bold heading or the end.
  const block = (label) => {
    const at = find(new RegExp('^\\*\\*' + label + '\\*\\*\\s*$'));
    if (at < 0) return null;
    let end = at + 1;
    while (end < tail() && !/^\*\*[^*]+\*\*/.test(lines[end])) end++;
    while (end > at + 1 && lines[end - 1].trim() === '') end--;
    return { at, end };
  };
  const addBlock = (label, before) => {
    let at = before ? find(new RegExp('^\\*\\*' + before + '\\*\\*')) : -1;
    if (at < 0) { at = tail(); lines.splice(at, 0, '', '**' + label + '**'); return block(label); }
    lines.splice(at, 0, '**' + label + '**', '');
    return block(label);
  };
  const setLine = (label, value) => {
    const text = `**${label}:** ${value}`;
    const at = find(new RegExp('^\\*\\*' + label + ':\\*\\*'));
    if (at >= 0) lines[at] = text;
    else {
      const w = find(/^\*\*Waiting on Jon\*\*/);
      const to = w >= 0 ? w : tail();
      lines.splice(to, 0, text, '');
    }
    changed.push(label);
  };

  for (const r of o.road || []) {
    const m = String(r).match(/^(\d+)\s*=\s*(\w+)$/);
    if (!m || !STATUSES.includes(m[2].toLowerCase())) throw new Error(`--road wants a step and where it stands, like 3=built. It got "${r}".`);
    const at = find(new RegExp('^' + m[1] + '\\.\\s+\\*\\*'));
    if (at < 0) throw new Error(`There is no step ${m[1]} on this road.`);
    const next = lines[at].replace(/\(\**(done|built|now|next|later)\**\)\.?\s*$/i, '(' + m[2].toLowerCase() + ')');
    if (next === lines[at] && !new RegExp('\\(' + m[2] + '\\)\\s*$', 'i').test(lines[at])) throw new Error(`Road step ${m[1]} does not end with where it stands.`);
    lines[at] = next;
    changed.push('road step ' + m[1]);
  }
  if ((o.road || []).length) {
    if (!o.now || !o.next) throw new Error('The road moved, so the Now and Next lines must move with it. Add --now "..." and --next "...".');
    const st = lines.filter((l) => /^\d+\.\s+\*\*/.test(l)).map((l) => (l.match(/\((done|built|now|next|later)\)\s*$/) || [])[1]);
    if (st.filter((s) => s === 'now').length > 1) throw new Error('Two road steps would be "now". One step in progress per product.');
    if (st.filter((s) => s === 'next').length > 1) throw new Error('Two road steps would be "next". Mark the others later.');
  }

  for (const c of o.clear || []) {
    const b = block('Waiting on Jon');
    const want = slug(c);
    const hits = [];
    if (b) for (let i = b.at + 1; i < b.end; i++) if (slug(waitTitle(lines[i])).startsWith(want) && want) hits.push(i);
    if (hits.length !== 1) throw new Error(`--clear "${c}" matches ${hits.length} Waiting lines here. Use the start of one title.`);
    lines.splice(hits[0], 1);
    if (lines[hits[0] - 1].trim() === '' && (lines[hits[0]] || '').trim() === '') lines.splice(hits[0], 1);
    changed.push('cleared: ' + c);
  }

  for (const w of o.waiting || []) {
    checkWords(w);
    const notes = w.match(/(\s*\((Phone|Pick|Tag|Shared|Since|Asked)\b[^)]*\))+\s*$/i);
    const body = (notes ? w.slice(0, notes.index) : w).trim();
    const cut = titleEnd(body);
    const title = tidy(cut < 0 ? body : body.slice(0, cut + 1), /[.!?):]$/);
    const rest = cut < 0 ? '' : body.slice(cut + 1).trim();
    const since = notes && /\((Since|Asked)\b/i.test(notes[0]) ? '' : ` (Since ${day})`;
    const line = `- [ ] **${title}**${rest ? ' ' + tidy(rest) : ''}${since}${notes ? ' ' + notes[0].trim() : ''}`;
    let b = block('Waiting on Jon') || addBlock('Waiting on Jon', 'Done');
    if (lines.slice(b.at, b.end).some((l) => slug(waitTitle(l)) === slug(waitTitle(line)))) throw new Error(`"${waitTitle(line)}" is already waiting here.`);
    let at = b.end;
    if (at === b.at + 1) { lines.splice(at, 0, ''); at++; }
    lines.splice(at, 0, line);
    changed.push('waiting: ' + waitTitle(line));
  }

  if (o.finished) {
    checkWords(o.finished);
    const b = block('Done') || addBlock('Done', 'Steps still ahead:');
    let at = b.at + 1;
    if (lines[at] !== undefined && lines[at].trim() === '' && at < b.end) at++;
    else if (at >= b.end) { lines.splice(at, 0, ''); at++; }
    const text = tidy(o.finished);
    lines.splice(at, 0, `- ${day}: ${text}`);
    changed.push('finished');
  }
  if (o.finished || o.leftOff) {
    checkWords(o.leftOff || o.finished);
    setLine('Left off', `${day}. ${tidy(o.leftOff || o.finished)}`);
  }

  for (const p of o.park || []) {
    checkWords(p);
    const b = block('Parking lot') || addBlock('Parking lot');
    let at = b.end;
    if (at === b.at + 1) { lines.splice(at, 0, ''); at++; }
    lines.splice(at, 0, '- ' + tidy(p));
    changed.push('parked');
  }

  for (const c of o.store || []) {
    const m = String(c).match(/^(.+?)\s*=\s*(done|started|left)$/i);
    if (!m) throw new Error(`--store wants a checklist line and where it stands, like "The app icon=done". It got "${c}".`);
    const b = block('App Store checklist');
    if (!b) throw new Error('This product has no App Store checklist on the board.');
    const want = slug(m[1]);
    const hits = [];
    for (let i = b.at + 1; i < b.end; i++) {
      const t = lines[i].match(/^- \*\*(.+?)\*\*/);
      if (t && slug(t[1]).startsWith(want)) hits.push(i);
    }
    if (hits.length !== 1) throw new Error(`--store "${m[1]}" matches ${hits.length} checklist lines here. Use the start of one name.`);
    // Where it stands is the last bracket on the line, before (Jon) or (Both). The same place Home Base reads.
    const STATUS = /\((done|started|left)\)(?=(?:\s*\((?:Jon|Both)\))?\s*$)/i;
    const next = lines[hits[0]].replace(STATUS, '(' + m[2].toLowerCase() + ')');
    if (!STATUS.test(lines[hits[0]])) throw new Error(`That checklist line does not say where it stands: "${lines[hits[0]]}"`);
    lines[hits[0]] = next;
    changed.push('App Store checklist: ' + m[1]);
  }

  if (o.whoseMove) {
    const mv = MOVES.find((x) => x.toLowerCase() === o.whoseMove.trim().toLowerCase());
    if (!mv) throw new Error(`--whose-move is one of: ${MOVES.join(' | ')}.`);
    setLine('Whose move', mv);
  }
  for (const [flag, label] of [['standing', 'Standing'], ['nextBigStep', 'Next big step'], ['now', 'Now'], ['next', 'Next']]) {
    if (o[flag]) setLine(label, tidy(checkWords(o[flag])));
  }
  return { text: lines.join('\n'), changed };
}

// The whole report: one product's section, then the lines at the top of the board.
export function applyReport(text, product, o, today = new Date()) {
  const day = o.date || shortDate(today);
  if (!/^[A-Z][a-z]{2} \d{1,2}$/.test(day)) throw new Error(`--date looks like "Dec 9". It got "${day}".`);
  const sec = findProduct(text, product);
  // A shared job comes off every app it holds up.
  const sharedClears = [];
  for (const c of o.clear || []) {
    const line = text.slice(sec.start, sec.end).split('\n').find((l) => slug(waitTitle(l)).startsWith(slug(c)) && slug(c));
    if (line && /\(Shared\)/i.test(line)) sharedClears.push(waitTitle(line));
  }
  const done = editSection(text.slice(sec.start, sec.end), o, day);
  let out = text.slice(0, sec.start) + done.text + text.slice(sec.end);
  for (const t of sharedClears) {
    for (const other of sections(out).filter((s) => s.name !== sec.name).reverse()) {
      const body = out.slice(other.start, other.end);
      if (!body.split('\n').some((l) => waitTitle(l) === t)) continue;
      out = out.slice(0, other.start) + editSection(body, { clear: [t] }, day).text + out.slice(other.end);
    }
  }
  // The same checklist line in another app does not move by itself. Say so.
  const reminders = [];
  const storeLine = (body, nm) => body.split('\n').find((l) => (l.match(/^- \*\*(.+?)\*\*/) || [])[1] === nm && /\((done|started|left)\)/i.test(l));
  for (const c of o.store || []) {
    const want = slug(c.replace(/\s*=\s*\w+$/, ''));
    const mine = out.slice(sec.start).split('\n').find((l) => /^- \*\*/.test(l) && slug((l.match(/^- \*\*(.+?)\*\*/) || [])[1] || '').startsWith(want) && /\((done|started|left)\)/i.test(l));
    if (!mine) continue;
    const nm = mine.match(/^- \*\*(.+?)\*\*/)[1];
    const st = (mine.match(/\((done|started|left)\)(?=(?:\s*\((?:Jon|Both)\))?\s*$)/i) || [])[1];
    const others = sections(out).filter((s) => s.name !== sec.name).filter((s) => { const l = storeLine(out.slice(s.start, s.end), nm); return l && !new RegExp('\\(' + st + '\\)', 'i').test(l); }).map((s) => short(s.name));
    if (others.length) reminders.push(`"${nm.replace(/\.$/, '')}" is also on the checklist for ${others.join(', ')} and stands differently there. Run --store there too if it is one job.`);
  }
  for (const t of sharedClears) reminders.push(`"${t}" came off Waiting in every app. Check the App Store checklist lines for the same job.`);
  if (!done.changed.length) throw new Error('Nothing to report. Say what changed, like --finished "..." or --road 3=built.');

  out = out.replace(/^\*Last updated:.*\*$/m, `*Last updated: ${longDate(today)}.*`);
  if (o.finished) {
    out = out.replace(/^\*\*Latest built:\*\*.*$/m, () => `**Latest built:** ${tidy(o.finished)} (${short(sec.name)})`);
    out = out.replace(/^\*\*Pushed [A-Z][a-z]{2} \d{1,2}\.\*\*.*$/m, '**Not pushed yet.** The newest work is on this Mac only. It goes to the live site when Jon says push.');
  }
  // The table at the top: how many things wait on Jon for each product.
  out = out.split('\n').map((line) => {
    if (!line.startsWith('| ')) return line;
    const cells = line.split('|').slice(1, -1).map((c) => c.trim());
    const s = sections(out).find((x) => x.name === cells[0]);
    if (!s || cells.length !== 4) return line;
    const n = out.slice(s.start, s.end).split('\n').filter((l) => /^- \[ \]/.test(l)).length;
    cells[3] = n === 0 ? 'Nothing' : n === 1 ? '1 thing' : n + ' things';
    if (s.name === sec.name && o.now) cells[1] = firstSentence(o.now).replace(/\|/g, '/');
    if (s.name === sec.name && o.next) cells[2] = firstSentence(o.next).replace(/\|/g, '/');
    return '| ' + cells.join(' | ') + ' |';
  }).join('\n');
  return { text: out, product: sec.name, changed: done.changed, reminders };
}

export function markPushed(text, today = new Date()) {
  const line = `**Pushed ${shortDate(today)}.** Everything on this Mac is on the live site. Nothing is waiting for a push.`;
  if (!/^\*\*(Pushed [A-Z][a-z]{2} \d{1,2}|Not pushed yet)\.\*\*.*$/m.test(text)) throw new Error('The board has no Pushed line near the top.');
  // The date on top is the last report, and a push is not a report: it stays as it is.
  return text.replace(/^\*\*(Pushed [A-Z][a-z]{2} \d{1,2}|Not pushed yet)\.\*\*.*$/m, line);
}

// Which product a changed file belongs to, or '' when it is not product work.
export function productFor(file) {
  if (HOUSEKEEPING.some((re) => re.test(file))) return '';
  for (const [name, res] of Object.entries(FOLDERS)) if (res.some((re) => re.test(file))) return name;
  return '';
}

// ---------- The check: work the board has not heard about ----------
const git = (...args) => execFileSync('git', args, { cwd: root, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
const sectionOf = (text, name) => { const s = sections(text).find((x) => x.name === name); return s ? text.slice(s.start, s.end) : ''; };
// The part of a product's section that means "work was reported": its Done lines and its Left off line.
export function reportedPart(text, name) {
  const lines = sectionOf(text, name).split('\n');
  const at = lines.findIndex((l) => /^\*\*Done\*\*\s*$/.test(l));
  const done = [];
  if (at >= 0) for (let i = at + 1; i < lines.length && !/^\*\*[^*]+\*\*/.test(lines[i]) && lines[i].trim() !== '---'; i++) if (/^- /.test(lines[i])) done.push(lines[i].trim());
  return done.join('\n') + '\n' + (lines.find((l) => /^\*\*Left off:\*\*/.test(l)) || '');
}

const STAMP = 'docs/homebase/published.txt';
const homeFiles = ['docs/homebase/index.html', 'docs/homebase/home.json'];
const fingerprint = () => createHash('sha256').update(homeFiles.map((f) => readFileSync(join(root, f), 'utf8')).join('\0')).digest('hex').slice(0, 16);
const rebuild = () => spawnSync(process.execPath, [join(root, 'scripts/build-homebase.mjs')], { cwd: root, encoding: 'utf8' });

function check() {
  const now = readFileSync(join(root, BOARD), 'utf8');
  const products = sections(now).map((s) => s.name);
  const boardCommits = git('log', '-60', '--format=%H', '--', BOARD).trim().split('\n').filter(Boolean);
  const at = (h) => { try { return git('show', `${h}:${BOARD}`); } catch { return ''; } };
  const versions = boardCommits.map((h) => ({ h, text: at(h) }));
  const head = at('HEAD');
  const unreported = [];   // work with no report
  const other = [];        // anything else that would leave Jon looking at old news
  // Files changed on this Mac and not committed yet.
  const loose = git('status', '--porcelain', '--untracked-files=all').split('\n').filter(Boolean).map((l) => l.slice(3).replace(/^.* -> /, '').replace(/^"|"$/g, ''));
  for (const name of products) {
    if (!FOLDERS[name]) { other.push(`${name}: the report script does not know which folder this product lives in. Add it to FOLDERS in scripts/report-in.mjs.`); continue; }
    // A report is being written right now for this product: nothing to flag.
    if (reportedPart(now, name) !== reportedPart(head, name)) continue;
    const mine = loose.filter((f) => productFor(f) === name);
    if (mine.length) { unreported.push(`${name}: ${mine.length} changed file${mine.length === 1 ? '' : 's'} not committed yet, and no report.\n` + mine.slice(0, 6).map((f) => '    ' + f).join('\n')); continue; }
    // The newest commit that added to this product's Done lines or moved its Left off line.
    let last = '';
    for (let i = 0; i < versions.length; i++) {
      const older = versions[i + 1] ? reportedPart(versions[i + 1].text, name) : null;
      if (older === null || reportedPart(versions[i].text, name) !== older) { last = versions[i].h; break; }
    }
    if (!last) continue;
    const log = git('log', '--format=%x00%h %s', '--name-only', `${last}..HEAD`).split('\0').slice(1);
    const news = log.map((c) => { const [subject, ...files] = c.trim().split('\n'); return { subject, hit: files.some((f) => productFor(f.trim()) === name) }; }).filter((c) => c.hit);
    if (news.length) unreported.push(`${name}: ${news.length} piece${news.length === 1 ? '' : 's'} of work since its last report.\n` + news.map((c) => '    ' + c.subject).join('\n'));
  }
  // The Pushed line must tell the truth both ways.
  try {
    const ahead = git('log', '--format=%x00%h %s', '--name-only', '@{upstream}..HEAD').split('\0').slice(1)
      .filter((c) => c.trim().split('\n').slice(1).some((f) => productFor(f.trim())));
    if (ahead.length && /^\*\*Pushed /m.test(now)) other.push(`The board says everything is pushed, but ${ahead.length} piece${ahead.length === 1 ? ' of work is' : 's of work are'} on this Mac only. Report in for that work, or fix the Pushed line near the top of the board.`);
    if (!ahead.length && /^\*\*Not pushed yet\.\*\*/m.test(now)) other.push('The board says the newest work is not pushed, but it is. Run: node scripts/report-in.mjs pushed');
  } catch { /* no upstream to compare with */ }

  // Home Base must match the board, and Jon's page must match Home Base.
  const file = join(root, 'docs/homebase/home.json');
  const before = existsSync(file) ? readFileSync(file, 'utf8') : '';
  const built = rebuild();
  if (built.status !== 0) other.push('Home Base could not be built from the board:\n' + (built.stderr || built.stdout).trim());
  else {
    if (readFileSync(file, 'utf8') !== before) other.push('Home Base was behind the board. This check just rebuilt it.');
    const stamp = existsSync(join(root, STAMP)) ? readFileSync(join(root, STAMP), 'utf8').trim() : '';
    if (stamp !== fingerprint()) other.push('Home Base on Jon\'s phone is behind. Publish it again, then run: node scripts/report-in.mjs published');
  }

  if (unreported.length) console.error('The board has not heard about this work:\n\n  ' + unreported.join('\n\n  ') + '\n\nReport in:  node scripts/report-in.mjs "<product>" --finished "..."\n');
  if (other.length) console.error('Home Base is not current:\n\n  ' + other.join('\n\n  ') + '\n');
  if (unreported.length || other.length) process.exit(1);
  console.log('The board is current, and Home Base matches it.');
}

// ---------- The command line ----------
function parse(argv) {
  const o = { road: [], waiting: [], clear: [], park: [], store: [] };
  const many = { '--road': 'road', '--waiting': 'waiting', '--clear': 'clear', '--park': 'park', '--store': 'store' };
  const single = { '--finished': 'finished', '--left-off': 'leftOff', '--standing': 'standing', '--next-big-step': 'nextBigStep', '--whose-move': 'whoseMove', '--now': 'now', '--next': 'next', '--date': 'date' };
  const rest = [];
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--dry') { o.dry = true; continue; }
    if (many[a] || single[a]) {
      const v = argv[++i];
      if (v === undefined || v.startsWith('--')) throw new Error(`${a} needs words after it.`);
      if (many[a]) o[many[a]].push(v); else o[single[a]] = v;
      continue;
    }
    if (a.startsWith('--')) throw new Error(`"${a}" is not something this script knows. Open scripts/report-in.mjs to see the list.`);
    rest.push(a);
  }
  return { o, rest };
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  try {
    const { o, rest } = parse(process.argv.slice(2));
    const file = join(root, BOARD);
    const said = Object.keys(o).filter((k) => (Array.isArray(o[k]) ? o[k].length : o[k]));
    if (['check', 'pushed', 'published'].includes(rest[0])) {
      if (rest.length > 1 || said.length) throw new Error(`"${rest[0]}" takes nothing after it.`);
      if (rest[0] === 'check') check();
      else if (rest[0] === 'pushed') {
        writeFileSync(file, markPushed(readFileSync(file, 'utf8')));
        console.log('The board says: everything is pushed.');
      } else {
        writeFileSync(join(root, STAMP), fingerprint() + '\n');
        console.log('Noted: Home Base on Jon\'s phone matches this Mac.');
      }
    } else {
      if (rest.length !== 1) throw new Error('Name one product, in quotes. Like: node scripts/report-in.mjs "Vixel for Mac" --finished "..."');
      const r = applyReport(readFileSync(file, 'utf8'), rest[0], o);
      if (o.dry) { process.stdout.write(r.text); process.exit(0); }
      writeFileSync(file, r.text);
      console.log(`Reported in for ${r.product}: ${r.changed.join(', ')}.`);
      for (const n of r.reminders) console.log('Remember: ' + n);
      const built = spawnSync(process.execPath, [join(root, 'scripts/build-homebase.mjs')], { cwd: root, stdio: 'inherit' });
      if (built.status !== 0) { console.error('Fix the board lines above, then run node scripts/build-homebase.mjs.'); process.exit(1); }
      console.log('Now publish Home Base again so Jon sees it, then run: node scripts/report-in.mjs published');
    }
  } catch (e) {
    console.error(e.message);
    process.exit(1);
  }
}
