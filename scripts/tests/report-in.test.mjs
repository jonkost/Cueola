// Claude Code reports in: one command files finished work on the board.
// This runs the real report script against a small pretend board.
import assert from 'node:assert';
import { applyReport, markPushed, productFor, checkWords, reportedPart } from '../report-in.mjs';

const board = `# The board

*Last updated: December 1, 2026.*

| Product | Now | Next | Waiting on Jon |
|---|---|---|---|
| Alpha for Mac | Step 1 | Step 2 | 2 things |
| Beta app (iPad, Mac) | Nothing | Step 1 | 1 thing |

**Latest built:** Old news. (Beta app)

**Home Base order:** Alpha for Mac | Beta app (iPad, Mac)

**Pushed Dec 1.** Everything on this Mac is on the live site. Nothing is waiting for a push.

---

## Alpha for Mac

The first one.

**Now:** step 1.

**Next:** step 2.

**Standing:** Early.

**The road**

1. **First.** One. (now)
2. **Second.** Two. (next)
3. **Third.** Three. (later)

**Next big step:** Finish step 1.

**Whose move:** Claude Code

**Left off:** Nov 30. Started step 1.

**Waiting on Jon**

- [ ] **Add the team.** Needed first. (Shared)
- [ ] **Try the old thing.** On the rig. (Since Nov 2)

**Done**

- Nov 30: the plan.

---

## Beta app (iPad, Mac)

The second one.

**Now:** nothing.

**Next:** step 1.

**Standing:** Not started.

**Next big step:** Start.

**Whose move:** Jon

**Left off:** Nov 1. Nothing yet.

**Waiting on Jon**

- [ ] **Add the team.** Needed first. (Shared)

**Done**

- Nov 1: the idea.

---

## Parked

- Nothing.
`;

const day = new Date(2026, 11, 9);
const r = applyReport(board, 'alpha for mac', {
  finished: 'step 1 works',
  road: ['1=built', '2=now', '3=next'],
  waiting: ['Try step 1 on the rig. Play a clip and stop it. (Tag: Try on gear)', 'Pick a color? (Phone) (Pick: Red | Blue)'],
  clear: ['Try the old'],
  park: ['A second screen'],
  whoseMove: 'jon, then claude code',
  nextBigStep: 'Try step 1, then step 2',
  now: 'step 2, the second one. It is the big one.',
  next: 'step 3',
}, day).text;

assert.match(r, /^\*Last updated: December 9, 2026\.\*$/m);
assert.match(r, /^\*\*Latest built:\*\* Step 1 works\. \(Alpha for Mac\)$/m);
assert.match(r, /^\*\*Not pushed yet\.\*\*/m);
assert.match(r, /^1\. \*\*First\.\*\* One\. \(built\)$/m);
assert.match(r, /^2\. \*\*Second\.\*\* Two\. \(now\)$/m);
assert.match(r, /^3\. \*\*Third\.\*\* Three\. \(next\)$/m);
assert.match(r, /\*\*Done\*\*\n\n- Dec 9: Step 1 works\.\n- Nov 30: the plan\./);
assert.match(r, /^\*\*Left off:\*\* Dec 9\. Step 1 works\.$/m);
assert.match(r, /^- \[ \] \*\*Try step 1 on the rig\.\*\* Play a clip and stop it\. \(Since Dec 9\) \(Tag: Try on gear\)$/m);
assert.match(r, /^- \[ \] \*\*Pick a color\?\*\* \(Since Dec 9\) \(Phone\) \(Pick: Red \| Blue\)$/m);
assert.ok(!/Try the old thing/.test(r), 'the cleared line is gone');
assert.match(r, /\*\*Parking lot\*\*\n\n- A second screen\.\n\n---\n\n## Beta/);
assert.match(r, /^\*\*Whose move:\*\* Jon, then Claude Code$/m);
assert.match(r, /^\*\*Next big step:\*\* Try step 1, then step 2\.$/m);
assert.match(r, /^\| Alpha for Mac \| Step 2, the second one \| Step 3 \| 3 things \|$/m);
assert.match(r, /^\*\*Now:\*\* Step 2, the second one\. It is the big one\.$/m);
assert.match(r, /^\*\*Next:\*\* Step 3\.$/m);
assert.match(r, /8 thing|1 thing \|\n\n\*\*Latest built/);
assert.match(r, /^\| Beta app \(iPad, Mac\) \| Nothing \| Step 1 \| 1 thing \|$/m);
// Beta was not touched.
assert.ok(r.includes(board.slice(board.indexOf('## Beta app'))));

// A shared job comes off every app in one go.
const s = applyReport(board, 'Beta app', { clear: ['Add the team'], finished: 'The team is in' }, day).text;
assert.ok(!/Add the team/.test(s));
assert.match(s, /^\| Alpha for Mac \| Step 1 \| Step 2 \| 1 thing \|$/m);
assert.match(s, /^\| Beta app \(iPad, Mac\) \| Nothing \| Step 1 \| Nothing \|$/m);
assert.match(s, /\*\*Waiting on Jon\*\*\n\n\*\*Done\*\*\n\n- Dec 9: The team is in\./);

// It says no to what would break the board.
assert.throws(() => applyReport(board, 'Alpha', { road: ['2=now'], now: 'a', next: 'b' }, day), /Two road steps/);
assert.throws(() => applyReport(board, 'Alpha', { road: ['1=built'] }, day), /Now and Next lines/);

// Words keep their own shape.
const w = applyReport(board, 'Alpha', { finished: 'iPad mini fits. Tickets cost $& and $\' now', waiting: ['Try on the real rig: sound and pads', 'Try it on the No. 2 projector. Full screen.', 'Run it at 29.97 on the rig. Watch the clock.'] }, day).text;
assert.match(w, /^\*\*Latest built:\*\* iPad mini fits\. Tickets cost \$& and \$' now\. \(Alpha for Mac\)$/m);
assert.equal(w.split('\n').length, board.split('\n').length + 4);
assert.match(w, /^- \[ \] \*\*Try on the real rig:\*\* Sound and pads\. \(Since Dec 9\)$/m);
assert.match(w, /^- \[ \] \*\*Try it on the No\. 2 projector\.\*\* Full screen\. \(Since Dec 9\)$/m);
assert.match(w, /^- \[ \] \*\*Run it at 29\.97 on the rig\.\*\* Watch the clock\. \(Since Dec 9\)$/m);
// Only Done lines and Left off count as a report.
assert.notEqual(reportedPart(w, 'Alpha for Mac'), reportedPart(board, 'Alpha for Mac'));
assert.equal(reportedPart(applyReport(board, 'Alpha', { clear: ['Try the old'] }, day).text, 'Alpha for Mac'), reportedPart(board, 'Alpha for Mac'));
assert.throws(() => applyReport(board, 'Gamma', { finished: 'x' }, day), /not a product/);
assert.throws(() => applyReport(board, 'Alpha', {}, day), /Nothing to report/);
assert.throws(() => applyReport(board, 'Alpha', { clear: ['Nope'] }, day), /matches 0/);
assert.throws(() => applyReport(board, 'Alpha', { waiting: ['Add the team. Again.'] }, day), /already waiting/);
assert.throws(() => applyReport(board, 'Alpha', { whoseMove: 'Nobody' }, day), /one of/);
assert.throws(() => checkWords('Fixed it — at last'), /dashes/);
assert.throws(() => checkWords('Changed cueola-app.js'), /file names/);
assert.throws(() => checkWords('Landed in 9b14f59'), /commit numbers/);
assert.equal(checkWords('The clock counts 29.97 drop-frame at 1080i.'), 'The clock counts 29.97 drop-frame at 1080i.');

// After a push the board says so again.
assert.match(markPushed(r, day), /^\*\*Pushed Dec 9\.\*\* Everything on this Mac is on the live site\./m);
assert.match(markPushed(board, day), /^\*Last updated: December 1, 2026\.\*$/m);

// The App Store checklist: one line moves, the others stay.
{
  const withList = board.replace('**Next big step:** Finish step 1.', '**Next big step:** Finish step 1.\n\n**App Store checklist**\n\n- **The app icon.** Your art. (left) (Jon)\n- **The safety rules.** Only what it needs. (started)');
  const t = applyReport(withList, 'Alpha for Mac', { store: ['the safety=done'] }, day).text;
  assert.match(t, /^- \*\*The safety rules\.\*\* Only what it needs\. \(done\)$/m);
  assert.match(t, /^- \*\*The app icon\.\*\* Your art\. \(left\) \(Jon\)$/m);
  assert.throws(() => applyReport(withList, 'Alpha for Mac', { store: ['the=done'] }, day), /matches 2/);
  // A bracket inside the words is not where it stands.
  const odd = withList.replace('Your art. (left) (Jon)', 'A stand in (left) over. (started) (Jon)');
  assert.match(applyReport(odd, 'Alpha for Mac', { store: ['the app icon=done'] }, day).text, /A stand in \(left\) over\. \(done\) \(Jon\)$/m);
  // The same line in another app: a reminder, not a silent change.
  const two = withList + '\n## Beta app (iPad, Mac)\n\n**Now:** nothing.\n\n**App Store checklist**\n\n- **The safety rules.** Same job. (left)\n';
  const rr = applyReport(two, 'Alpha for Mac', { store: ['the safety=done'] }, day);
  assert.equal(rr.reminders.length, 1);
  assert.match(rr.reminders[0], /Beta app/);
  assert.match(rr.text, /Same job\. \(left\)/);
  assert.throws(() => applyReport(withList, 'Alpha for Mac', { store: ['the app icon=finished'] }, day), /like/);
  assert.throws(() => applyReport(board, 'Alpha for Mac', { store: ['the app icon=done'] }, day), /no App Store checklist/);
}

// Which product a file belongs to.
assert.equal(productFor('outrangutan-mac/Sources/App.swift'), 'Outrangutan for Mac');
assert.equal(productFor('cueola-app.js'), 'Cueola website');
assert.equal(productFor('outrangutan/player.js'), 'Cueola website');
assert.equal(productFor('cueola-app/Cueola.xcodeproj/project.pbxproj'), '');
assert.equal(productFor('docs/BOARD.md'), '');
assert.equal(productFor('_config.yml'), 'Cueola website');
assert.equal(productFor('scripts/report-in.mjs'), '');

console.log('report-in: all checks pass');
