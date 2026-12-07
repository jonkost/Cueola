# Step 3: insert text, and a bigger Message box

## What it does

- **The Script window is a real editor.** It fills most of the iPad's screen. It uses Apple's own text view (the one in Notes), so fast typing never drops a letter, and Undo works.
- **The Insert bar** sits under the words: New Row, Speaker, Note, Punch, Stop and Paste. Each one goes in where the cursor is.
  - New Row adds the next row number on its own line, like `[6] Name`, with "Name" picked so you type right over it. Words you picked first become the row's name.
  - Speaker adds `HOST:` on its own line, picked to type over.
  - Note wraps the picked words in `[brackets]`: the talent sees them but does not read them.
  - Punch wraps the picked words in `*stars*`: bold and underlined.
  - Stop adds `[STOP]` on its own line: the red STOP line.
  - Paste puts in what you copied, with no "Allow Paste" question.
- **Insert menu** (the + at the top) has the same five, plus From a File, which brings in a text or RTF file.
- **Rows list** on the right shows every row with its word count, and updates as you type. Tap a row to jump to it.
- **Message for the Talent** is now a full window with a big box, Send on Return, and the last five messages one tap away.
- **Keys stay in the window.** While any window is open, typing no longer sets off the prompter's key shortcuts (W for Wrap, S for Slate and so on).

## Checked

- 8 new rule tests for the Insert bar (62 in all).
- On a pretend 13-inch iPad Pro: New Row, fast typing, Stop, Use Script, and the new row on the talent screen with its STOP line. Message: typed, sent, shown, and listed under Recent.
- Mac and iPad builds, and the test-mode pictures.

## Not checked yet

- The editor on the Mac by hand, and on a real iPad with the on-screen keyboard.
- From a File with a real file.
