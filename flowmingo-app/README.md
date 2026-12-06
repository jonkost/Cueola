# Flowmingo for iPad and Mac

The prompter, as its own app. One Xcode project builds it for the iPad and
for the Mac. The plan is in `docs/flowmingo/BRIEF.md`.

## The big feature

Plug a monitor into the iPad (USB-C) or the Mac. The talent screen goes to
it by itself, and the controls stay on the iPad or the Mac's own screen.

- On the iPad, Stage Manager must be off. With it on, the iPad treats the
  monitor as a second desk instead. Turn it off in Control Center.
- On the Mac, the talent screen takes the display that does not have the
  menu bar. Settings has a switch to stop it, for a Mac whose second
  display is a desk monitor.

## Run it on the iPad

1. Open `Flowmingo.xcodeproj` in Xcode.
2. Click the Flowmingo project, then the Signing & Capabilities tab. Under
   Team, pick your own name (your Apple ID). No paid account needed.
3. Plug in the iPad, pick it at the top of the Xcode window, press Run.
4. The first time, the iPad asks you to trust the developer: Settings,
   General, VPN & Device Management, your Apple ID, Trust.

With a free Apple ID the app stops opening after 7 days. Press Run again
to put it back.

## Run it on the Mac

In Xcode, pick "My Mac" at the top and press Run. Or in Terminal:

```
./test.sh
```

That runs the rule tests, builds for the Mac and the iPad, and draws test
pictures into `build/snapshots`. The app it builds is in
`build/dd/Build/Products/Debug/Flowmingo.app`.

## Keys

The same as the website's prompter: Space plays and pauses, the up and down
arrows jump rows, hold the left or right arrow to roll back or ahead, T top,
F follow, [ and ] slower and faster, C clock, S slate, M message, W wrap,
Esc clear.

## Where things are

- `Core/`: the rules (the motion, the controls, the script rows). No screen
  in it, so `swift test` in that folder checks them on their own.
- `Flowmingo/`: the screens. `TalentView` is what the talent reads,
  `OperatorView` the controls, `FlowmingoApp` sends the talent screen to a
  monitor.
