# Flowmingo for iPad and Mac

*Flow + flamingo. The suite's prompter, as its own app.*

> Jon's ask, December 6, 2026: "It can be its own thing made in Swift. This will also be a Mac app as well. The big feature is that when an external monitor goes to it, it auto sends on the talent display while keeping the operator controls on the iPad display."

## What it is

One Swift app that runs on iPad and on the Mac. It is the prompter: the talent reads from it and the operator rolls it.

- **The big feature.** Plug a monitor (or the prompter glass's monitor) into the iPad or the Mac. The talent screen goes to that monitor by itself. The operator controls stay on the iPad or the Mac's own screen. Unplug it and the controls stay put.
- **No monitor?** The operator sees a picture of the talent screen above the controls, and can turn the iPad itself into the talent screen.
- **The same controls as the website.** The fifteen controls, in the same three rows of five, with the same names and keys (Prev row, Back, Play, Ahead, Next row / Top, Follow, Slower, Speed, Faster / Clock, Slate, Message, Wrap, Clear).
- **The same motion as the website.** Speed is the same number (5 to 200), a cue glides the way the website's does, and Back and Ahead are hold buttons.
- **Apple's kit decides the design**, the same rule as Outrangutan and Vixel.

## Where the code lives

`flowmingo-app/`:

- `Core/` is a Swift package with the rules: the motion, the controls and the script rows. No screen in it, so `swift test` checks every rule on its own.
- `Flowmingo/` is the app: the screens for iPad and Mac.
- `Flowmingo.xcodeproj` builds both. Open it in Xcode.

## Steps

1. **The app on its own** (this step, [STEP_1.md](STEP_1.md)). Type or paste a script, roll it, external monitor auto-send on iPad and Mac, keyboard keys, settings.
2. **Link to a show.** Read the script from the rundown in the cloud, follow the director's TAKE, and take orders from the website's operator and the Stream Deck (the `prompter.desk` records), so the website and the app can run the same show.
3. **Put it on the class iPads.** Needs the paid Apple developer account (or the university's) for TestFlight. Until then, Xcode installs it on Jon's own iPad for 7 days at a time.
