/* Cueola guest links: the words and numbers the guest page and the
 * dashboard both show.
 *
 * A guest link lets someone look at one show without signing in. The
 * cloud check lives in functions/guest.js; this file only decides what the
 * screens say: where a link stands, when it runs out, and the rows of the
 * rundown with their numbers and times. No cloud and no DOM in here, so
 * Node can test it (scripts/tests/guest-link.test.mjs).
 */
(function (root, factory) {
  var api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.CueolaGuestLink = api;
})(typeof globalThis !== 'undefined' ? globalThis : this, function () {
  'use strict';

  var DAY_MS = 24 * 60 * 60 * 1000;
  var DEFAULT_DAYS = 7;
  var DEPARTMENTS = [
    { key: 'video', label: 'Video', ready: 'READY', take: 'TAKE' },
    { key: 'audio', label: 'Audio', ready: 'STANDBY', take: 'GO' },
    { key: 'playback', label: 'Playback', ready: 'ROLL', take: 'OUT' },
    { key: 'gfx', label: 'GFX', ready: 'STANDBY', take: 'INSERT' },
    { key: 'lighting', label: 'Lighting', ready: 'STANDBY', take: 'GO' },
    { key: 'script', label: 'Script', ready: 'STANDBY', take: 'CUE' }
  ];
  var ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';

  // 24 random letters and digits. The link's id is its secret.
  function newPassId(cryptoObj) {
    var bytes = new Uint8Array(24);
    cryptoObj.getRandomValues(bytes);
    var out = '';
    for (var i = 0; i < 24; i++) out += ALPHABET[bytes[i] % ALPHABET.length];
    return out;
  }

  function passStatus(pass, now) {
    if (!pass) return 'missing';
    if (pass.revoked === true) return 'off';
    var ends = Number(pass.expiresAt) || 0;
    if (ends > 0 && now >= ends) return 'expired';
    return 'good';
  }

  function shortDate(ms) {
    var d = new Date(ms);
    var months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    var h = d.getHours(), m = d.getMinutes();
    var time = (h % 12 || 12) + ':' + (m < 10 ? '0' : '') + m + ' ' + (h >= 12 ? 'PM' : 'AM');
    return months[d.getMonth()] + ' ' + d.getDate() + ', ' + time;
  }

  // One plain line about where a link stands, for the dashboard.
  function statusLine(pass, now) {
    var s = passStatus(pass, now);
    if (s === 'off') return 'Turned off';
    if (s === 'expired') return 'Ran out ' + shortDate(Number(pass.expiresAt));
    if (!Number(pass.expiresAt)) return 'Never runs out';
    return 'Good until ' + shortDate(Number(pass.expiresAt));
  }

  // The new end time after "add N days". Adds to whatever is later: now or
  // the current end, so extending a link that ran out starts from today.
  function extendedEnd(pass, days, now) {
    var ends = Number(pass && pass.expiresAt) || 0;
    var from = Math.max(now, ends);
    return from + days * DAY_MS;
  }

  function pad(n) { return (n < 10 ? '0' : '') + n; }

  function clockAt(start, offsetSecs) {
    var m = /^(\d{1,2}):(\d{2})$/.exec(String(start || ''));
    if (!m) return '';
    var total = Number(m[1]) * 60 + Number(m[2]) + Math.floor(offsetSecs / 60);
    var h = Math.floor(total / 60) % 24, mm = total % 60;
    return (h % 12 || 12) + ':' + pad(mm) + ' ' + (h >= 12 ? 'PM' : 'AM');
  }

  function lengthText(secs) {
    var h = Math.floor(secs / 3600), m = Math.floor((secs % 3600) / 60), s = secs % 60;
    return (h ? h + ':' + pad(m) : m) + ':' + pad(s);
  }

  // The rundown as the table shows it: cue numbers, start times, lengths and
  // the running total, the same way the app's own rundown PDF counts them.
  // Segments get no number. A hidden row keeps its number but stays off.
  function tableRows(rows, startTime) {
    var out = [];
    var offset = 0, cueNum = 0, segNum = 0;
    (rows || []).forEach(function (r) {
      if (r.style === 'segment') {
        segNum++;
        out.push({ kind: 'segment', title: 'Segment ' + segNum + ': ' + (r.info || 'Untitled') });
        return;
      }
      cueNum++;
      if (r.hidden) return;
      var secs = (Number(r.min) || 0) * 60 + (Number(r.sec) || 0);
      var start = clockAt(startTime, offset);
      offset += secs;
      var cells = DEPARTMENTS.map(function (d) {
        var c = (r.cues || {})[d.key] || {};
        var lines = [];
        if (c.on) lines.push({ word: d.ready, text: c.on });
        if (c.off) lines.push({ word: d.take, text: c.off });
        return { dept: d.key, lines: lines };
      });
      var script = r.cues && r.cues.script && r.cues.script.text ? r.cues.script.text : '';
      out.push({
        kind: 'row', num: cueNum, title: r.info || '', notes: r.notes || '',
        start: start, length: secs ? lengthText(secs) : '', total: lengthText(offset),
        cells: cells, script: script
      });
    });
    return out;
  }

  function fileName(showName) {
    var base = String(showName || '').replace(/[^\w\-]+/g, '-').replace(/-+/g, '-').replace(/^-|-$/g, '').toLowerCase();
    return base ? base + '-rundown.pdf' : 'rundown.pdf';
  }

  function guestUrl(origin, passId) {
    return String(origin || 'https://cueola.live').replace(/\/+$/, '') + '/guest.html?p=' + passId;
  }

  return {
    DAY_MS: DAY_MS, DEFAULT_DAYS: DEFAULT_DAYS, DEPARTMENTS: DEPARTMENTS,
    newPassId: newPassId, passStatus: passStatus, statusLine: statusLine,
    shortDate: shortDate, extendedEnd: extendedEnd, tableRows: tableRows,
    lengthText: lengthText, fileName: fileName, guestUrl: guestUrl
  };
});
