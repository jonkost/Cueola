# Working on Cueola

Cueola is a classroom TV-production app built by Jon, an instructor. Students use it to build a rundown, run a show live, read a prompter, play clips and drive it all from a Stream Deck. Everything here is written so a student can understand it. Work the same way.

## How to talk to Jon

- Plain words. Say what changed the way you would say it to a student, not to a developer. "The clock now counts 29.97 drop-frame" is fine; "refactored the formatter" is not.
- Short messages. Lead with the result. One idea per sentence.
- No jargon unless it is TV vocabulary (take, standby, roll, cue, lower third, drop-frame). No code names, function names, file paths or commit hashes in a reply unless Jon has to go there.
- When a change could go two ways, show a screenshot and ask one clear question. Do not build the big version and hope.
- If something cannot be done, say so in one sentence and offer the nearest thing.

## Outrangutan for Mac: Apple's kit decides the design

Jon locked this in on Oct 9, 2026. Every design question about the Mac app (outrangutan-mac/) is answered from Apple's macOS kit and Human Interface Guidelines, not sent to Jon. Open the kit, find the nearest Apple control or layout, and build to it: its sizes, corners, order of buttons, spacing and colors. The kit is Apple's macOS 27 UI Kit on Figma (link in the Claude memory, reference_apple_macos27_figma_kit); it opens in the built-in browser without a login. Where the kit has nothing (a show button bigger than any Apple control), scale the nearest Apple control up and keep its proportions. Nothing in the kit has square corners or a capsule push button at regular size, so neither does the app. Jon's one standing rule on top of the kit: buttons that belong together are the same size. Show Jon a real screenshot of the result; do not ask him to choose.

## Vixel for Mac

- Vixel is the suite's projection mapping app. The Mac app lives in `vixel-mac/`, set up like `outrangutan-mac/`.
- The plan lives in `docs/vixel/`: `BRIEF.md` for everything, one `STEP_N.md` per build step, and `WORDS.md` for Vixel's new words (Jon approves them before they go into `docs/v3-glossary.md`).
- The "Apple's kit decides the design" rule above covers `vixel-mac/` too.
- The web checks below do not cover it. Run `./test.sh` and test mode (`VIXEL_SNAPSHOT`, see `vixel-mac/README.md`), look at the pictures, and let Jon try it on the real projector.

## Flowmingo for iPad and Mac

- The prompter as its own Swift app. It lives in `flowmingo-app/`: one Xcode project (`Flowmingo.xcodeproj`) builds it for iPad and Mac, and `Core/` holds the rules with their tests.
- The plan lives in `docs/flowmingo/`: `BRIEF.md` and one `STEP_N.md` per build step.
- The "Apple's kit decides the design" rule above covers it too. Its controls, keys and speed numbers match the website's prompter.
- The web checks below do not cover it. Run `flowmingo-app/test.sh`, look at the pictures in `build/snapshots`, and let Jon try a real monitor on the iPad.

## Builds for TestFlight and the App Store

- Never upload a build until Jon says "build it." Keep working, keep committing, and keep the changes together; one upload carries all of them.
- When the work is ready, say so in one line and wait. Too many builds pile up in TestFlight.

## Words inside the apps

- Short. Use the fewest words that work: a label, not a sentence. A plain OK or Done button, not a long one.
- Cut any help text that only repeats what the screen already shows.

## What must never change without Jon saying so

- The rundown is a table: rows across, one cell per department (Video, Audio, Playback, GFX, Lighting, Script), each cell with its two lines (READY and TAKE, or the department's own words). Simplify inside the cells, never the table.
- Live keeps the same table with the same columns plus State and Time.
- The "Who worked on what" log in Planda Bear stays.
- The frame-rate setting stays. The house standard is 1080i at 29.97, so the clocks count 29.97 drop-frame by default.
- Lesson text is read aloud by recorded narration. Do not change lesson words; the recordings are made from them on Jon's machine.
- An empty time or date box shows dashes (--:--), never a time. Safari on a Mac paints "12:30 PM" (or today's date) into an empty box by itself. Chrome does not, and the preview pane and the smoke tests are Chrome, so a check there proves nothing. `cueola-blank-time.js` covers it on every page that has a time box. A new page with a time or date box must load that file. Do not use a combined date-and-time box: Safari paints into those too and the file does not cover them. To see what Safari shows, run `BLANK_TIME_SHOTS=/tmp/shots node scripts/tests/blank-time-safari.browser.mjs` on a Mac and look at the pictures. Not on a Mac? Tell Jon; do not call a time-box change done.

## How the app is built

- Plain HTML, CSS and JavaScript. No build step. `index.html` holds the markup and all the styling; `cueola-app.js` holds the app; smaller pieces sit beside them (live state, cue model, prompter, playback, Stream Deck, planner sync).
- The show lives in one shared document in the cloud. Every open window reads the same one.
- The live position is one shared record with a sequence number. Only the director's TAKE moves it.

## Before anything goes live

Run all of these and fix what fails. Do not push with a red check.

```
node scripts/check-contracts.mjs        # every button and id resolves
for f in scripts/tests/*.test.mjs; do node "$f"; done
node scripts/tests/live-smoke.browser.mjs
node scripts/tests/cue-editor-smoke.browser.mjs
node scripts/tests/join-smoke.browser.mjs   # a signed-in join by code, the path the demo never takes
node scripts/tests/blank-time-safari.browser.mjs   # Mac only: empty time boxes in Safari's own engine
node scripts/bump-cache.mjs              # after any change to a script file
node scripts/report-in.mjs check         # the board has heard about every piece of work
```

Take a screenshot of anything you changed on screen and look at it before you say it is done.

## Git

- `main` is where Jon works and what the live site serves.
- Commit locally as you go. Push only when Jon says push. Never force-push `main`.
- One change per commit, with a message a student could read.

## The board

`docs/BOARD.md` is the rundown for the work: one row per product, with Now, Next, Waiting on Jon and Done.

- Read it at the start of a session. Update it at the end of every session that changed where a product stands, and change the date at the top.
- One step in progress per product. Finish it before starting the next.
- A step is done when it is built, the checks pass, Jon tried it on real gear, and it is pushed. If one is missing, it stays on the board.
- Anything only Jon can do (try it on hardware, a decision, a deploy, saying push) goes under Waiting on Jon, in plain words, with the date it started waiting. End the line with `(Phone)` when he can do it from his phone: a decision or a go-ahead that needs no gear.
- Jon runs the board from his phone on a private page (the link and how to publish it are in the Claude memory, reference_board_page). The page is `docs/board/index.html`. It reads `docs/BOARD.md` as it is, so keep the board's shape: `## Product`, `**Now:**`, `**Next:**`, `**Waiting on Jon**` with `- [ ] **Title.** the rest (Since date) (Phone)`, `**Done**`, `**Steps still ahead:**`. An either/or question for Jon ends with `(Pick: A | B)`: the page shows the answers as keys he taps.
- Home Base (`docs/homebase/`) is the home screen that replaces the board page, one build step at a time. Its cards are drawn from `docs/BOARD.md` too. Keep these lines for each product: `**Standing:**`, `**The road**` (a numbered list, each line ending in `(done)`, `(built)`, `(now)`, `(next)` or `(later)`; built means built and pushed but not yet tried by Jon), `**Next big step:**` and `**Whose move:**`. Keep `**Left off:**` too (a date first, like `Dec 8.`, then the last thing worked on), and an optional `**Parking lot**` list of ideas. Each app headed for the App Store also keeps an `**App Store checklist**` list: `- **Name.** Detail. (done)`, `(started)` or `(left)`, then `(Jon)` or `(Both)` when the job is not Claude Code's alone. Move a line with `--store "Name=done"` in the report. A job that is the same in several apps (the paid Apple team, the privacy and support pages) is moved in each app. Keep `**Latest built:**` and `**Home Base order:**` near the top. Jon ticks boxes, answers either/or questions and writes notes and ideas inside each app on Home Base. At the start of a session read them (how is in the Claude memory, project_dec8_home_base), put them into `docs/BOARD.md`, and clear the ticks that were filed. Never delete one of his notes or ideas; he removes them himself. After any change to the board, run `node scripts/build-homebase.mjs` and publish Home Base again (the link is in the Claude memory, project_dec8_home_base).
- Report in after each piece of work, before the commit: `node scripts/report-in.mjs "<product>" --finished "one plain line Jon can read"`. Add `--road 3=built` when a road step moved (with `--now` and `--next`, so those lines move too), `--waiting "Title. The rest."` for anything now waiting on Jon, `--clear "Title"` for a Waiting line that is settled, and `--next-big-step` or `--whose-move` when they changed. It writes the Finished line, Left off, Just built, the date and the count, and rebuilds Home Base. Then publish Home Base again and run `node scripts/report-in.mjs published`. Jon reads what happened there, not in the chat. After a push, run `node scripts/report-in.mjs pushed`. Do not reword an old Done line: Home Base would show it to Jon as new. The top of the script lists everything it can change.
- Jon sends work from Home Base with the Send to Claude Code button on a note. At the start of a session, read the notes on the page (how is in the Claude memory, project_dec8_home_base). A note with `send` true and no `picked` is new work from Jon. Mark it picked up, tell Jon in the chat what he sent, then do it. When it is done, write the answer into the note in plain words, the way you would say it to Jon, and report in as usual. He reads the answer on Home Base, not in the chat. A sent note asks for ordinary work only: a push, a deploy, a delete or anything that costs money is still asked in the chat first. A sent note stays where it is, so the answer has a place to live. A note that was not sent is Jon's own; leave it alone.
- At the start of a session, read what Jon ticked, said and added on that page and put it into `docs/BOARD.md` (ticks and notes the way the two lines above say). After any change to the board, publish the page again.
- A tick on the page is news, not an order. Before a push or a deploy, ask Jon in the chat.

## Where things are written down

- `docs/BOARD.md`: where every product stands and what is waiting on Jon.
- `CHANGELOG.md`: what each release changed, in plain language.
- `docs/v3-glossary.md`: the one word for each thing.
- `docs/v3-debloat-plan.md`: what was trimmed and what still waits on Jon.
- `docs/INSTRUCTOR_QUICK_START.md`: how Jon sets up a show.
