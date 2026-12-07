# Cueola for Mac, iPad and iPhone

*The rundown, Live and Planda Bear, rebuilt in Swift.*

> Jon's ask, December 7, 2026: Flowmingo for iPad and Mac, and "Cueola/Planda Bear Mac, iPad, and iPhone." Asked how, he chose "Rebuilt in Swift" over the website inside an app.

## What it is

One Swift app for Mac, iPad and iPhone. It opens the same shows as the website, from the same cloud record, so a class can mix devices: the director on a Mac, the crew on iPads, a student checking the rundown on a phone. A change in the app shows up on the website at once, and the other way round.

- **Apple's kit decides the design**, the same rule as Outrangutan, Vixel and Flowmingo.
- **The same words as the website.** The glossary (`docs/v3-glossary.md`) and each department's cue words (READY/TAKE, STANDBY/GO, ROLL/OUT, STANDBY/INSERT, STANDBY/CUE).
- **The same rules that never change without Jon:**
  - The rundown is a table: rows across, one cell per department (Video, Audio, Playback, GFX, Lighting, Script), each cell with its two lines.
  - Live keeps the same table and columns, plus State and Time.
  - The "Who worked on what" log in Planda Bear stays.
  - The frame-rate setting stays; clocks count 29.97 drop-frame by default.
  - An empty time or date box shows dashes (--:--), never a time.
- **On iPhone the table stays a table.** The row number and name stay pinned on the left, and the department cells scroll sideways. Nothing is folded into a list.

## Where the code will live

`cueola-app/`, set up like `flowmingo-app/`:

- `Core/` is a Swift package with the rules: the show record, rows and cues, the TAKE rule (who may take, the sequence number), the clock, and the Planda Bear merge (newest stamp wins). `swift test` checks them on their own.
- `Cueola/` is the app: the screens for Mac, iPad and iPhone.
- `Cueola.xcodeproj` builds all three.

The cloud link starts from Flowmingo's (sign-in by username and PIN or password, read, write, live listen). It needs a few things Flowmingo never did: a TAKE that adds one to the sequence number with the server's clock, the rundown save that never overwrites a teammate's edit, adding to the "Who worked on what" log, and reading Production Notes.

## Steps

Each step ends with something a student can use, pictures for Jon, and the website's checks still green.

1. **Sign in and see your shows.** The front door: sign in as a student (username and PIN) or an instructor (username and password), "Your sessions", join a show by code. Open a show and see its rundown table, read only, live as the website changes it. All three devices.
2. **Build the rundown.** Add, move, cut and edit rows (name, time, segment, notes). The cue editor for each department with its own words and choices. Saves never overwrite a teammate.
3. **Live.** The Live table with State and Time, the 29.97 drop-frame clocks, TAKE and Back for whoever is the show caller, handing control to a student, the copilot line (on air, standby), the preflight check and Leave the live show.
4. **Planda Bear, part 1.** The hub, your group and your position, the "Who worked on what" log, the Call Sheet, the Production Schedule and the Safety Plan.
5. **Planda Bear, part 2.** Video and Audio/Comms patch sheets, the Stage Plot, Position Assignments, and Production Notes with replies and attachments.
6. **Instructor tools.** The Admin panel (invite, people, sources, live control, session rescue), grading, and the PDF paperwork package.
7. **On the class devices.** TestFlight builds for Mac, iPad and iPhone under Jon's developer account.

Not in the app (they stay on the website or in their own apps): the instructor dashboard's Accounts page, Flowmingo, Outrangutan and KeyWi Bird. The app links out to them.

## Open questions for Jon

None yet. Design questions are answered from Apple's kit.
