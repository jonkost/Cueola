// Guest links: a link shows one show, runs out on time, can be turned off,
// and hands a guest only the rundown and the script. Checks the cloud's own
// rules (functions/guest.js) and the words the screens show
// (cueola-guest-link.js).
import assert from 'node:assert';
import { createRequire } from 'node:module';
import crypto from 'node:crypto';
const require = createRequire(import.meta.url);
const server = require('../../functions/guest.js');
const link = require('../../cueola-guest-link.js');

const NOW = Date.UTC(2026, 11, 10, 15, 0);
const DAY = 24 * 60 * 60 * 1000;

// A link's id is 24 letters and digits, and both sides agree on the shape.
const id = link.newPassId(crypto.webcrypto);
assert.match(id, /^[A-Za-z0-9]{24}$/);
assert.ok(server.validPassId(id));
assert.ok(!server.validPassId('short'));
assert.ok(!server.validPassId('../../sessions/abcdefghijklm'));
assert.match(server.newPassId(crypto.randomBytes), /^[A-Za-z0-9]{24}$/);
assert.notStrictEqual(link.newPassId(crypto.webcrypto), id);

// Where a link stands. Both sides must say the same thing.
for (const fn of [server.passStatus, link.passStatus]) {
  assert.strictEqual(fn(null, NOW), 'missing');
  assert.strictEqual(fn({ expiresAt: NOW + DAY }, NOW), 'good');
  assert.strictEqual(fn({ expiresAt: NOW - 1 }, NOW), 'expired');
  assert.strictEqual(fn({ expiresAt: NOW }, NOW), 'expired');
  assert.strictEqual(fn({ expiresAt: 0 }, NOW), 'good', 'zero means never runs out');
  assert.strictEqual(fn({ expiresAt: NOW + DAY, revoked: true }, NOW), 'off');
  assert.strictEqual(fn({ expiresAt: NOW - DAY, revoked: true }, NOW), 'off', 'off beats ran out');
}
assert.strictEqual(server.DEFAULT_DAYS, 7);
assert.strictEqual(link.DEFAULT_DAYS, 7);

// The dashboard's line for each.
assert.match(link.statusLine({ expiresAt: NOW + DAY }, NOW), /^Good until /);
assert.strictEqual(link.statusLine({ expiresAt: 0 }, NOW), 'Never runs out');
assert.strictEqual(link.statusLine({ revoked: true }, NOW), 'Turned off');
assert.match(link.statusLine({ expiresAt: NOW - DAY }, NOW), /^Ran out /);

// Adding days: from the current end while it is good, from now once it ran out.
assert.strictEqual(link.extendedEnd({ expiresAt: NOW + DAY }, 7, NOW), NOW + 8 * DAY);
assert.strictEqual(link.extendedEnd({ expiresAt: NOW - 3 * DAY }, 7, NOW), NOW + 7 * DAY);

// The show a guest gets: rows and script only. Nothing else leaves the server.
const session = {
  code: '2612AB', showName: 'Campus News', startTime: '18:30', rundownUpdatedAt: 5,
  participants: [{ name: 'Sam Student' }], presence: { x: 1 }, prePro: { crew: 'names' },
  assignments: { a: 1 }, live: { idx: 2 }, createdBy: 'jon',
  beats: [
    { style: 'segment', info: 'Open' },
    { id: 1, style: 'timed', info: 'Countdown', notes: 'Roll to air', min: 0, sec: 30,
      cues: { gfx: { on: 'Standby Countdown', off: 'Insert Countdown', secret: 'x' },
              script: { on: 'Standby Host', off: 'Cue Host', text: 'Good evening.' } } },
    { id: 2, style: 'timed', info: 'Cut row', min: 1, sec: 0, disabled: true, cues: { video: { take: 'Old', ready: 'Legacy' } } },
    { id: 3, style: 'flex', info: 'Chat', min: 2, sec: 0, cues: { audio: { on: 'Standby Mic', off: 'Open Mic' },
      script: { scriptType: 'Dialogue', dialogueNote: 'Ad-lib the vote.', text: 'ignored' } } },
  ],
};
const view = server.guestShowView(session);
assert.deepStrictEqual(Object.keys(view).sort(), ['rows', 'showName', 'startTime', 'updatedAt']);
assert.strictEqual(view.showName, 'Campus News');
assert.strictEqual(view.startTime, '18:30');
assert.strictEqual(view.rows.length, 4);
const json = JSON.stringify(view);
for (const leak of ['Sam Student', 'presence', 'prePro', 'crew', 'assignments', 'secret', '2612AB', 'jon']) {
  assert.ok(!json.includes(leak), `the guest copy must not carry ${leak}`);
}
assert.deepStrictEqual(view.rows[1].cues.gfx, { on: 'Standby Countdown', off: 'Insert Countdown' });
assert.strictEqual(view.rows[1].cues.script.text, 'Good evening.');
assert.strictEqual(view.rows[2].hidden, true);
assert.deepStrictEqual(view.rows[2].cues.video, { on: 'Old', off: 'Legacy' }, 'old rows read the same way the app reads them');
assert.strictEqual(view.rows[3].cues.script.text, 'Ad-lib the vote.', 'dialogue rows show their note');
assert.strictEqual(server.guestShowView({ startTime: '<b>' }).startTime, '');
assert.strictEqual(server.guestShowView({}).showName, 'Untitled Show');

// The table the guest sees, counted the way the app's rundown PDF counts.
const table = link.tableRows(view.rows, view.startTime);
assert.deepStrictEqual(table.map(r => r.kind), ['segment', 'row', 'row']);
assert.strictEqual(table[0].title, 'Segment 1: Open');
assert.strictEqual(table[1].num, 1);
assert.strictEqual(table[1].start, '6:30 PM');
assert.strictEqual(table[1].length, '0:30');
assert.strictEqual(table[2].num, 3, 'a hidden row keeps its number');
assert.strictEqual(table[2].start, '6:30 PM', 'a hidden row adds no time');
assert.strictEqual(table[2].total, '2:30');
const gfx = table[1].cells.find(c => c.dept === 'gfx');
assert.deepStrictEqual(gfx.lines, [{ word: 'STANDBY', text: 'Standby Countdown' }, { word: 'INSERT', text: 'Insert Countdown' }]);
assert.strictEqual(table[1].script, 'Good evening.');
assert.strictEqual(link.tableRows(view.rows, '')[1].start, '', 'no start time, no clock');
assert.deepStrictEqual(link.DEPARTMENTS.map(d => d.label), ['Video', 'Audio', 'Playback', 'GFX', 'Lighting', 'Script']);

// Notes from a guest.
assert.strictEqual(server.cleanNoteText('  hi\r\nthere  '), 'hi\nthere');
assert.strictEqual(server.cleanNoteText('x'.repeat(5000)).length, server.NOTE_MAX_CHARS);
assert.strictEqual(server.cleanNoteText(null), '');
assert.strictEqual(server.noteBlocked({}, NOW), '');
assert.ok(server.noteBlocked({ lastNoteAt: NOW - 1000 }, NOW));
assert.strictEqual(server.noteBlocked({ lastNoteAt: NOW - 6000 }, NOW), '');
assert.ok(server.noteBlocked({ noteIds: new Array(200).fill('n') }, NOW));
const note = server.guestNoteDoc('pbn_g1', { guestName: 'Dean Ortiz' }, 'Nice open.', NOW);
assert.deepStrictEqual(note, { id: 'pbn_g1', by: 'Dean Ortiz (Guest)', role: 'student', tag: 'guest', at: NOW, text: 'Nice open.', clientId: 'guest' });
assert.strictEqual(server.guestNoteDoc('n', {}, 't', NOW).by, 'Guest', 'no name, just Guest');
// The note fits the shape the cloud rules allow for a production note.
const allowed = ['id', 'text', 'by', 'role', 'tag', 'assignee', 'done', 'doneBy', 'doneAt', 'at', 'clientId', 'replyTo', 'editedAt', 'pinned', 'avatar', 'likes', 'mentions', 'checklist', 'attachments', 'replies', 'seenBy'];
for (const k of Object.keys(note)) assert.ok(allowed.includes(k), `note field ${k} is allowed by the rules`);

// What the guest sees about their own link: no show code, no id.
assert.deepStrictEqual(server.guestPassView({ guestName: 'Dean', expiresAt: 9, code: '2612AB', createdBy: 'jon' }), { guestName: 'Dean', expiresAt: 9 });

// The link and the file name.
assert.strictEqual(link.guestUrl('https://cueola.live/', 'ABC'), 'https://cueola.live/guest.html?p=ABC');
assert.strictEqual(link.fileName('Campus News: Ep 3'), 'campus-news-ep-3-rundown.pdf');
assert.strictEqual(link.fileName(''), 'rundown.pdf');

console.log('guest-link: all checks pass');
