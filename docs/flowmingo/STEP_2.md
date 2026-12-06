# Step 2: link to a show, and look like the website

## What it does

- **Link a Show** (the antenna button at the top). Sign in the same way as the website's front door: a student types their username and PIN, an instructor their username and password. Then type the show code.
- **The script comes from the rundown.** Every row becomes its heading (`[2] Weather`), its speaker, and its script words, the same as the website. Segment rows and cut rows are left out and do not use up a number. If the Script Op saved their own words, those win. A change to the rundown during the show keeps the talent's place.
- **The director's TAKE.** The row on air gets its number lit in the accent color, and NEXT names the row coming up. A TAKE moves the prompter while Follow is on. It starts the roll only when no operator is linked; otherwise the talent waits for Play.
- **Hold at the next row.** While rolling, the prompter stops when the next row reaches the read line and shows HOLDING until that row's TAKE.
- **STOP lines** in the words stop the roll once.
- **Every operator control works**: the website's operator, the Script Op and KeyWi Bird all send the same desk records (Play, speed, size, Back and Ahead, Prev and Next row, scroll by lines, find, Follow, clocks, wrap, question, slates, theme, align, width, read line, mirror, row info, brake, boost, reverse). A held Back or Ahead from a Stream Deck lets go by itself after 3 seconds.
- **It reports back** every 2 seconds, in the website's words, so every operator screen and the Stream Deck light their keys from it. Each control gets an answer within 300 ms.
- **The director's fix buttons** in the preflight (hello, top, slates off) work. Reload has nothing to reload in an app, and says so.
- **Outrangutan's clock.** While a clip rolls, the top left shows CLIP ENDS IN, the time left and the clip's name, yellow for the last ten seconds. It steps aside when the operator has put up the clip countdown as the clock, so there are never two. Settings can turn it off.

## The look

Matched to the website's talent screen, size for size on a 1080p monitor:

- The nine themes with the same colors (Honey, Glacier, Polar Bear, Eucalyptus, Koala, Planda Bear, Flowmingo, Outrangutan, PrepBear).
- Text 52 by default (24 to 120), line height 1.55, widths 680, 900 and 1240, read line at the center or high (36 percent).
- Clock at the top center, question card at the top right with its yellow QUESTION tag, the red WRAP UP card near the bottom, NEXT and HOLDING at the bottom corners, Standby, Technical Difficulties and the NTSC color bars.
- Settings (the gear) has the same choices as the website's Settings sheet. The look is kept on the device, as the website keeps it in the browser.

## Checked

- 54 rule tests, including the script from the rundown, the desk records, TAKE with and without an operator, hold at the next row, the lost-cue fallback, STOP lines, scroll totals, clocks and the report.
- Test mode draws a pretend show (no cloud): pictures 5 to 9 in `build/snapshots`.
- Mac and iPad builds.

## Not checked yet

- A real show over the cloud: sign in, a TAKE from the website, KeyWi Bird keys, and the website's operator lighting from the app's report.
- A real iPad, and a real monitor on iPad or Mac.
