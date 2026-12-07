# Cueola for Mac, iPad and iPhone

The rundown, Live and Planda Bear as one Swift app. The plan is in
`docs/cueola-app/BRIEF.md`, one `STEP_N.md` per step.

- `Core/` holds the rules (the show record, rows and cues, each department's
  words, the clocks) and their tests. `cd Core && swift test` runs them.
- `Cueola/` holds the screens. `Cueola.xcodeproj` builds them for all three.

## Checks

```
./test.sh
```

Rule tests, a Mac build, an iPhone and iPad build, then test-mode pictures in
`build/snapshots`. Look at them.

## Test mode

Test mode uses a pretend class kept in memory. Nothing is sent to the cloud.

- `CUEOLA_SNAPSHOT=<folder>` (Mac): signs in, takes pictures of each screen,
  saves them in the folder, and quits.
- `CUEOLA_DEMO=signin`: starts at the sign-in screen. Any username, PIN 1234.
- `CUEOLA_DEMO=list`: starts signed in, on Your Sessions.
- `CUEOLA_DEMO=show`: also opens Campus News. The pretend director takes the
  next row every 4 seconds.

On the simulator, put `SIMCTL_CHILD_` in front:
`SIMCTL_CHILD_CUEOLA_DEMO=show xcrun simctl launch <device> live.cueola.cueola`.
