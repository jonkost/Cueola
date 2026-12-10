'use strict';
/* Guest links: the rules a guest link follows, with no cloud and no DOM in
 * here so Node can test them (guest.test.js).
 *
 * A guest link lets someone look at ONE show without signing in. The guest
 * never gets a Firebase sign-in: today any signed-in person may read every
 * show and the class list, so even a light sign-in would open all of it.
 * Instead the guestPass Cloud Function checks the link, then hands back a
 * cleaned copy of that one show: the rundown rows and the script. No names,
 * no paperwork, no crew notes, no presence, no live position.
 *
 * guestPasses/{passId}: the link's id IS the secret (24 random letters and
 * digits), so the collection is closed to everyone but instructors. */

const PASS_ID_RE = /^[A-Za-z0-9]{24}$/;
const DAY_MS = 24 * 60 * 60 * 1000;
const DEFAULT_DAYS = 7;                 // Jon 12/10: a new link lasts 7 days
const NOTE_MAX_CHARS = 2000;
const NOTE_GAP_MS = 5000;               // one note every 5 seconds, at most
const NOTES_PER_PASS = 200;             // a link can leave this many notes, ever
const DEPARTMENTS = ['video', 'audio', 'playback', 'gfx', 'lighting', 'script'];

function newPassId(randomBytes) {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  const bytes = randomBytes(24);
  let out = '';
  for (let i = 0; i < 24; i++) out += alphabet[bytes[i] % alphabet.length];
  return out;
}

function validPassId(id) {
  return typeof id === 'string' && PASS_ID_RE.test(id);
}

// Where a link stands right now: 'good', 'expired' (ran out) or 'off'
// (turned off on the dashboard). expiresAt 0 means it never runs out.
function passStatus(pass, now) {
  if (!pass) return 'missing';
  if (pass.revoked === true) return 'off';
  const ends = Number(pass.expiresAt) || 0;
  if (ends > 0 && now >= ends) return 'expired';
  return 'good';
}

function str(value, max) {
  return typeof value === 'string' ? value.slice(0, max) : '';
}

// One rundown row, cut down to what a guest may see.
function guestRow(b) {
  const row = {
    style: b && b.style === 'segment' ? 'segment' : (b && b.style === 'flex' ? 'flex' : 'timed'),
    info: str(b && b.info, 300),
    notes: str(b && b.notes, 600),
    min: Math.max(0, Math.min(999, Number(b && b.min) || 0)),
    sec: Math.max(0, Math.min(59, Number(b && b.sec) || 0)),
    cues: {},
  };
  if (b && (b.disabled === true || b.executionState === 'disabled')) row.hidden = true;
  const cues = (b && b.cues) || {};
  for (const dept of DEPARTMENTS) {
    const d = cues[dept];
    if (!d || typeof d !== 'object') continue;
    // Same fallback as the app: on = READY, off = TAKE, legacy take/ready.
    const cell = { on: str(d.on || d.take, 300), off: str(d.off || d.ready, 300) };
    if (dept === 'script') {
      const text = d.scriptType === 'Dialogue' ? (d.dialogueNote || d.text) : (d.text || d.dialogueNote);
      const clean = str(text, 20000).trim();
      if (clean) cell.text = clean;
    }
    if (cell.on || cell.off || cell.text) row.cues[dept] = cell;
  }
  return row;
}

// The whole show a guest may see: name, start time and rows. Nothing else
// on the session document leaves the server.
function guestShowView(sessionDoc) {
  const d = sessionDoc || {};
  const beats = Array.isArray(d.beats) ? d.beats : (Array.isArray(d.cues) ? d.cues : []);
  return {
    showName: str(d.showName, 200) || 'Untitled Show',
    startTime: /^\d{1,2}:\d{2}$/.test(String(d.startTime || '')) ? d.startTime : '',
    rows: beats.slice(0, 600).map(guestRow),
    updatedAt: Number(d.rundownUpdatedAt) || 0,
  };
}

function cleanNoteText(raw) {
  const text = String(raw == null ? '' : raw).replace(/\r\n?/g, '\n').trim();
  return text.slice(0, NOTE_MAX_CHARS);
}

// Can this link leave a note right now? Returns '' when yes, or the reason.
function noteBlocked(pass, now) {
  const count = Array.isArray(pass && pass.noteIds) ? pass.noteIds.length : 0;
  if (count >= NOTES_PER_PASS) return 'This link has left as many notes as it can.';
  const last = Number(pass && pass.lastNoteAt) || 0;
  if (last && now - last < NOTE_GAP_MS) return 'Wait a few seconds before the next note.';
  return '';
}

// The note as Production Notes stores it (same shape as the app's own notes,
// so the crew's copy of the app reads it with no change). The Guest tag and
// "(Guest)" after the name are how the crew tells it apart.
function guestNoteDoc(noteId, pass, text, now) {
  const name = str(pass && pass.guestName, 100).trim();
  return {
    id: noteId,
    by: name ? `${name} (Guest)` : 'Guest',
    role: 'student',
    tag: 'guest',
    at: now,
    text,
    clientId: 'guest',
  };
}

// What the guest sees about their own link: their name, when it runs out,
// and the notes they left.
function guestPassView(pass) {
  return {
    guestName: str(pass && pass.guestName, 100) || 'Guest',
    expiresAt: Number(pass && pass.expiresAt) || 0,
  };
}

module.exports = {
  DAY_MS, DEFAULT_DAYS, NOTE_MAX_CHARS, DEPARTMENTS,
  newPassId, validPassId, passStatus, guestRow, guestShowView,
  cleanNoteText, noteBlocked, guestNoteDoc, guestPassView,
};
