# Step 1: Sign in and see your shows

*December 7, 2026. Committed locally, not pushed.*

## What a student can do

- **Sign in** as a student (username and PIN) or an instructor (username and
  password), the same as cueola.live.
- **Your Sessions** lists the shows on their profile (the first 30, like the
  website). An instructor's hidden shows stay hidden. A removed show says so.
- **Join a Show** by its code. The show opens. (It is not added to the profile
  yet: that is a save, and step 1 only reads.)
- **Open a show** and see its rundown table, read only:
  - one column per department, in the website's order, each cell with its two
    lines and the department's own words (READY/TAKE, STANDBY/GO, ROLL/OUT,
    STANDBY/INSERT, STANDBY/CUE);
  - "Ready CAM 1" under READY shows "CAM 1", like the website;
  - the Script cell says "Script · 3 lines" or "Dialogue · 1 line";
  - the crew note under the cue;
  - segment headings across the table, numbers that skip them, hidden rows as
    one slim line that keeps its number;
  - start time and length for each row; the show's start, length and end;
  - an empty start time shows a dash, never a time.
- **Live.** The on-air row is red with a red edge, and the top line says ON AIR
  and the row. When the director takes a row on any device, the table follows
  by itself. If the line to the cloud drops, it says "Reconnecting…" and tries
  again.
- **iPhone.** The table stays a table. The number and name stay on the left;
  the time and the departments slide sideways under them, headings too.

## How it is built

- `cueola-app/Core`: the rules and 23 tests (department words, the line rule,
  numbering, hidden rows, times, the 29.97 drop-frame clock checked against
  the website's own numbers, reading a profile and a show).
- `cueola-app/Cueola`: the screens. The cloud link is Flowmingo's, with
  writing taken out and profile reading added.
- `cueola-app/test.sh`: all the checks and the Mac pictures.

## Checked

- `./test.sh`: 23 rule tests pass, Mac and iPhone/iPad builds pass, the Mac
  test mode signs in, lists 3 shows (one removed), opens Campus News, follows a
  TAKE, joins a missing code (says there is none) and a real one (opens it).
- iPad simulator (iPad Pro 13-inch): the show list beside the table, a TAKE
  moving the on-air row, the table sliding sideways.
- iPhone simulator (iPhone 17 Pro): the sign-in screen, Your Sessions, a show opening over the list, sideways scrolling
  with the number and name pinned, the on-air row moving by itself.

## Not checked yet

- **The real cloud.** Everything ran against the pretend class. The first real
  sign-in and a real show (with the website taking rows at the same time) are
  owed. Nothing in step 1 writes to the cloud.
- **The Mac sidebar on a real screen.** The Mac's picture tool draws the glass
  sidebar as white; the same list draws correctly on iPad.
- **A long show** (60+ rows) for smooth scrolling on an older iPad.
- **Real devices.** Waits on the signing team in Xcode (Jon's paid account).
- Typing a real sign-in by hand (the PIN number keyboard, the Sign In button).
- The sign-in is not remembered: each launch asks again.
