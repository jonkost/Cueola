/* A made-up show for checking guest.html on this computer only
 * (guest.html?p=demo on localhost). It answers the way the guestPass Cloud
 * Function does. scripts/ never ships to cueola.live. */
(function () {
  'use strict';
  var row = function (info, notes, min, sec, cues, extra) {
    return Object.assign({ style: 'timed', info: info, notes: notes, min: min, sec: sec, cues: cues }, extra || {});
  };
  var show = {
    showName: 'Campus News: Episode 4',
    startTime: '18:30',
    updatedAt: Date.now(),
    rows: [
      { style: 'segment', info: 'Open', notes: '', min: 0, sec: 0, cues: {} },
      row('Countdown Slate', 'Roll to air', 0, 30, {
        gfx: { on: 'Standby Countdown', off: 'Insert Countdown' },
        audio: { on: 'Standby Theme Bed', off: 'Play Theme Bed' } }),
      row('Show Open', 'Theme up full, under at open', 0, 15, {
        video: { on: 'Set OPEN', off: 'Dissolve OPEN' },
        audio: { on: 'Standby Theme Full', off: 'Play Theme Full' },
        gfx: { on: 'Standby Title', off: 'Insert Title' } }),
      row('Anchor Wide: Welcome', '', 0, 20, {
        video: { on: 'Ready CAM 1', off: 'Take CAM 1' },
        audio: { on: 'Standby Anchor Mics', off: 'Open Mics 1+2' },
        lighting: { on: 'Standby Desk Wash', off: 'Go Desk Wash' },
        script: { on: 'Standby Host', off: 'Cue Host', text: "Good evening and welcome to Campus News. I'm your anchor. Tonight, three big stories from around campus." } }),
      { style: 'segment', info: 'Stories', notes: '', min: 0, sec: 0, cues: {} },
      row('PKG: Student Council', 'Nat sound up full', 2, 15, {
        video: { on: 'Set FULL SCREEN', off: 'Dissolve to PKG' },
        playback: { on: 'Roll SC_042', off: 'Back to CAM 2' },
        audio: { on: 'Standby PKG Audio', off: 'Up PKG SOT' } }),
      row('Cut story', '', 1, 0, { video: { on: 'Ready CAM 3', off: 'Take CAM 3' } }, { hidden: true }),
      row('Guest Conversation', '"What surprised you most?"', 5, 0, {
        video: { on: 'Set 2-SHOT', off: 'Dissolve 2-SHOT' },
        audio: { on: 'Standby Guest Mic', off: 'Open Guest Mic' },
        script: { on: 'Standby Host', off: 'Cue Host', text: 'Guest conversation. Ad-lib topic: the student budget vote and what it means for clubs.' } }),
      row('Outro & Signoff', '', 0, 45, {
        video: { on: 'Set WIDE', off: 'Dissolve WIDE' },
        gfx: { on: 'Standby Credits', off: 'Insert Credits' },
        audio: { on: 'Standby Theme Out', off: 'Play Theme Out' },
        script: { on: 'Standby Host', off: 'Cue Host', text: "That's our show. Thanks for watching Campus News. Good night." } })
    ]
  };
  var notes = [{ id: 'n1', text: 'The open looks great. Maybe hold the title a beat longer?', at: Date.now() - 3600000 }];
  window.CueolaGuestDemo = function (data) {
    return new Promise(function (resolve) {
      setTimeout(function () {
        if (data.action === 'note') {
          notes.push({ id: 'n' + (notes.length + 1), text: data.text, at: Date.now() });
          resolve({ ok: true, notes: notes.slice() });
        } else if (data.action === 'download') {
          resolve({ ok: true });
        } else {
          resolve({ ok: true, show: show, notes: notes.slice(),
            pass: { guestName: 'Dean Ortiz', expiresAt: Date.now() + 7 * 24 * 3600 * 1000 } });
        }
      }, 150);
    });
  };
})();
