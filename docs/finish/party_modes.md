# Social and party modes: finished state

Turncoat, Prop Hunt, Hide and Seek, Heist Night, Build Telephone, Time Loop Co-op, Sky Stack.
Marks: **seen** (pictures of the beta 4 merge), **read** (in code), **measured** (by earlier teams), **guess**. I did not start the game. No picture or log shows a round of any of these modes with several real people; the one outside comment is on Sky Stack.

## 1. What it is for

Seven short modes for an evening with friends where the fun comes from the other people: lying (Turncoat), holding your nerve (Prop Hunt, Hide and Seek), being misunderstood (Telephone), outsmarting a friend's vault (Heist), solving something together (Time Loop), greed (Sky Stack). A newcomer should understand the job in one sentence, laugh or gasp once a round, and want the rematch. Telephone, Heist and the building half of Hide and Seek also answer "how is this different from Garry's Mod": there you build or you play, here the building is the game.

## 2. Honest state today

**The shell is good.** Start, end, win, lose and last-ten-seconds cues exist, panels do not overlap in the layout test (measured), roles hear their own words, the rule stands on a card (seen). **The rules underneath have holes a group will find on its first evening.** The tests prove that rounds run, not that they are fair.

| Mode | Works | Does not |
|---|---|---|
| **Turncoat** | secret roles never leave the server, dead-only chat, inspector, shop, karma (read) | Deaths leak: Tab greys out a dead player at once and the public clock jumps 30 s per death, so bodies and the Fake body item mean little. A fake body always reads "something else" and "none noticed" to the inspector (read). Offered from 3 players: one saboteur, two crew, no inspector. End screen: "You win" covers the spectator line, the old body panel stays, "[E] pick up" shows through the vote (seen). |
| **Prop Hunt** | clear role panel, "You look like: Barrel", 200+ loose props in Town (read) | Turning the camera turns the prop: a hider cannot look around without giving himself away. A seeker who dies from misses is back in 2 s with full health, so spraying is nearly free. The taunt key is never mentioned. Nothing helps the seekers late in a round. Seekers wait without a countdown; Hide and Seek shows one (seen). |
| **Hide and Seek** | building a spot is ours alone, tagged players join the hunt, pulse in the last minute | **A sealed hider cannot be caught.** Tag range is 1.3 m; two bodies (radius 0.35) with a one-block wall between them are at least 1.7 m apart, and seekers may not break blocks (read, arithmetic, not played). |
| **Heist Night** | inspector guarantees a way in, night and day equally readable (measured), ordered flow | Long: 8 min build plus up to 2 x 4 min. Defenders are frozen on a balcony with nothing to do. The second break-in runs its full time even after the time to beat has passed and the result is fixed. The build starts in a bare 30 x 30 m hall with a physgun in hand (seen). |
| **Build Telephone** | the best idea of the seven, instant rules, big prompt, "I am done" key | **A skipped name becomes the next task: "(no answer)" is what the builder is told to build** (seen). With 3 players the last namer of every chain is its first builder, who knows the prompt (read). The reveal takes 48 s a chain with 3 to 5 players and 68 s from 6: 3:12 for four, 6:48 for six, 9:04 for eight, longer than eight players' 6:00 of play; skipping needs everybody (read). |
| **Time Loop** | eight rooms, every solution is played by a test, 1 to 4 players, skip and restart keys | Hints give the answer before you try. "Ghost" and "echo" name the same thing. The end panel lists 4 of 8 rooms. The two rooms pictured look alike: grey walls, coloured plates (seen). |
| **Sky Stack** | readable at a glance, earthquake finale, solo par and best; the outside player: "wasn't bad at all" | Drops are random per player, so luck decides. The physgun still works in the earthquake and a held prop counts as height: hold the top and win (read, not tried). The help says "Right click freeze", which the mode undoes at once (seen). |

**All modes with twists:** from the second round a twist is drawn even when nobody votes. In the pictures the second Sky Stack round was in fog. A newcomer's second round is then not the game he just learned.

**In the round now being built, not counted as missing:** pads 8 x 8; no "Q spawn menu" tip where spawning is refused; "You lose" after a Time Loop loss; Heist result one line per team, "Heist" on the day map, day dressing brighter; new art for Whisper Hall and Vault Row.

**Against the best of the kind**
- *Trouble in Terrorist Town*: a death is not shown until someone searches the body; only the dead see "Missing In Action". Clock extensions and credits are like ours. The secrecy is the part we lack. [1]
- *Prop Hunt (Enhanced, X)*: prop rotation control and auto-taunt are standard, and hunters are hurt by wrong props. [2][3]
- *Gartic Phone*: the album is shown to all at the end and the host can set how. [4] Our reveal has the right shape but the wrong length.
- *Meet Your Maker*: praised for tense raids and for watching others die in your traps; criticised because bases look alike and raids get tedious. [5] Heist has the good part, but its watching needs to be shorter and closer.
- *The Talos Principle*: some players dread its recording puzzles for timing, waiting and redoing. [6] Our 30 s loop and skip key are the right answer; keep loops cheap.
- *Tricky Towers*: loved with friends, "boring" alone, wears thin. [7] Sky Stack is a five-minute filler; that is enough.

## 3. FINISHED MEANS

1. **No unbeatable place or move.** For each mode a test plays the cheapest trick and it fails: sealed hider, held stack, sprayed props, skipped name. *Today: not met.*
2. **Turncoat keeps its secret.** Until a body is searched, a living player's client shows no sign of the death: Tab, clock, sound, feed. Test on the client's state. *Not met.*
3. **Turncoat evidence is fair.** A fake body gives the same lines as a real one to crew and inspector; the vote offers the mode only from 5 players (host may still start it with 3). Test. *Not met.*
4. **Prop Hunt hiding is possible.** A disguised player can look all round while the prop does not turn; one key turns it on purpose. Test: prop yaw constant over a 360 degree look. *Not met.*
5. **Seekers find people by looking.** Prop Hunt and Hide and Seek: over 20 real rounds with 4 or more players each side wins 30 to 70 %. Round log. *Unknown.*
6. **Telephone never hands on an empty task and never lets a player name a chain he began.** Test for 3 to 8 players. *Not met.*
7. **Telephone's reveal lasts at most 3 minutes with 8 players**, each build is still seen for 6 s, and a laugh is not cut off. Number plus owner. *Not met.*
8. **Heist fits in 12 minutes** with default settings, ends as soon as it is decided, and nobody is without something to do or watch closely for more than 60 s. Test plus one real evening. *Not met.*
9. **Time Loop: two people who never saw it clear room 3 without outside help and finish in one sitting (25 min).** All eight solutions pass the test. *Partly: solutions pass, people unknown.*
10. **Sky Stack is decided by hands.** Same prop order for all, held props do not count, nothing can be held in the earthquake. Test. *Not met.*
11. **Each role knows its job in 10 seconds** from the screen alone, with no key or tool named that does not work there. Picture per role plus a newcomer. *Partly.*
12. **The end screen is only the end screen**: result, why, vote, no leftover panels; the rematch is the same game unless someone votes for a twist. Pictures and test. *Partly.*

**A mode is finished when** (numbers above): Turncoat 2, 3, 11, 12 - Prop Hunt 1, 4, 5, 11 - Hide and Seek 1, 5, 11 - Heist 8, 11, 12 - Telephone 1, 6, 7 - Time Loop 9, 11, 12 - Sky Stack 1, 10, 11.

## 4. The gap, in the order a player notices it

Sizes: small = hours, medium = a day or two, large = more. All of it changes existing rules and screens; nothing is a new mode, map or tool.

1. **Hide and Seek: sealed hiders.** Give the normal rules what the variant "Inside The Walls" already has: ten digs and a clear line to tag. *Medium, high.* `modes/hide_seek.gd`, `modes/rv_walls.gd`
2. **Telephone: empty names.** No answer passes on the last real words of the chain (the prompt or the last name); the reveal says "no answer". *Small, high.* `party/telephone_mode.gd`
3. **Telephone: reveal length.** Prompt 3 s, name 4 s, build 6 s gives 33 s for a six-step chain, 4:24 for eight. To reach 3 min show each name together with its build (3 + 3 x 6 = 21 s, 2:48 for eight). More than half may skip. *Medium, high.* `party/telephone_mode.gd`, `party/tele_client.gd`
4. **Telephone: three players.** Two steps (build, name) for 3, four from 4, six from 6. *Small, medium.* `party/telephone_mode.gd`
5. **Prop Hunt: looking without turning.** Freeze the prop's yaw while disguised, a key turns it to the view; name that key and the taunt in the role panel. *Medium, high.* `player/avatar.gd`, `player/local_controller.gd`, `player/remote_player.gd`, `modes/prop_hunt.gd`
6. **Turncoat: hide deaths.** Tab shows a dead player as alive to the living until the body is searched; the extra 30 s are added when the body is found; fake bodies get a believable cause and contact line. Check sound and the player state on the wire. *Medium, high.* `modes/traitor.gd`, `ui/scoreboard.gd`, `core/game.gd`, `player/player_manager.gd`
7. **Heist: shorter and decided.** Default build 6 min (4 for up to 4 players), end the build when all are ready, end break-in two when the time to beat has passed and show that time to the thieves. *Medium, high.* `party/heist_mode.gd`, `party/heist_client.gd`, `modes/mode_options.gd`
8. **Heist: watching.** Let defenders follow a thief with the existing spectator camera instead of standing frozen. *Medium, medium.* `party/heist_mode.gd`, `player/local_controller.gd`
9. **Twists only when voted.** "No twist" is the default choice. Touches every round mode, so decide it once. *Small, high.* `modes/round_mode.gd`, `modes/mutators.gd`, the vote panel
10. **Sky Stack: fair.** One shared drop order, held props do not count, let go when the quake starts, remove the freeze help. *Small, medium.* `modes/sky_stack.gd`, `tools_game/tool_server.gd`, the item help
11. **Prop Hunt: price of a miss and a late round.** Death by misses costs 8 to 10 s; the pulse of Hide and Seek in the last minute; the blind screen counts down. *Small, medium.* `modes/prop_hunt.gd`
12. **Turncoat: end screen and offer.** Clear body panel, spectator line and prompts at the end; vote from 5 players. *Small, medium.* `modes/traitor.gd`, `modes/round_mode.gd`, `ui/use_prompt.gd`
13. **Time Loop: words and hints.** One word (echo), the hint after the second failed loop (room 1 keeps its lesson), all eight rooms on the end panel. *Small, medium.* `party/tl_rooms.gd`, `party/tl_hud.gd`, `party/time_loop_mode.gd`
14. **Balance evenings.** Log winner, side sizes and length, play 20 rounds, change numbers only. *Small to build, needs people.* `connect/records.gd`
15. **Leftovers.** "or tap to whistle" (phones are dropped). *Small, low.* `modes/hide_seek.gd`

## 5. Cut, hide, simplify (proposals; no mode goes without the owner's yes)

- **Fold "Inside The Walls" into Hide and Seek.** One rule set instead of a normal game with a hole and a variant that fixes it.
- **Hide Turncoat below 5 players** from the vote; the host list says "best with 5 or more".
- **No automatic twists** in these modes; drop Fog from Sky Stack and Double speed from Turncoat.
- **Turncoat shop:** keep barrel, knife, fake body, scanner, station; hide the Wire jammer outside the Bunker, where there is little to jam (guess).
- **Do not grow** Sky Stack or Time Loop: no more pads, rooms or variants. With the items above they are done.
- Keep Prop Hunt and Hide and Seek apart: once sealing is solved, one is acting and the other is building.

## 6. What only a person can judge

1. Owner and friends, Telephone with 4 or more: "Did you laugh in the reveal, and was there a moment you wanted it to go faster?"
2. Turncoat with 6 or more: "Did you accuse someone for a reason you could name?" And to the inspector: "Did the first letter of a name give it away too easily?"
3. Heist, 2 against 2: "As a defender, were you glued to the break-in or waiting for it to end?"
4. Prop Hunt: "Did you ever hold your breath while a seeker walked past?"
5. Hide and Seek: "Was the seeker's digging fair, or did it make building pointless?"
6. Time Loop, a pair who never saw it: "In which room did you stop having fun, and why?"
7. Sky Stack, the first outside player again: "Is the pad big enough now, and did the best stacker win?"
8. Owner: may the twists stop being automatic, and may "Inside The Walls" become the normal rule?

## 7. Sources

Own: `game/modes/{traitor,prop_hunt,hide_seek,sky_stack,rv_walls,round_mode,mutators}.gd`, `game/party/*`, `docs/MODES.md`, `docs/polish/next/party.md`, `docs/TODO.md`, pictures in `P3int/scratch/gate/data` and `P3int/scratch/rev_modes_a`, `rev_modes_b`; branches NX_play, NX_minor_b, NX_art_* (changes read, their pictures not judged).

1. https://www.troubleinterroristtown.com/help/gameplay/ (page read through a summariser)
2. https://wiki.facepunch.com/gmod/gamemodes/PropHunt (search summary only: rotation, auto-taunt, damage for wrong props)
3. https://github.com/Wolvin-NET/prophuntx/blob/master/CHANGES.MD (page read through a summariser: rotation lock, auto-taunt, blind time)
4. https://medium.com/gartic/unlocking-gartic-phone-how-to-fully-customize-your-gartic-phone-match-3c3d67f418de (page refused, search summary only)
5. https://pushsquare.com/reviews/ps5/meet-your-maker (page read through a summariser)
6. https://www.electrondance.com/i-hate-playing-with-myself/ (search summary only; single opinions, no survey)
7. https://pushsquare.com/reviews/ps4/tricky_towers (page read through a summariser)

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Hide and Seek:** not the whole variant. Folding in "Inside The Walls" does not close the hole (hiders may refill dug holes; frozen props are not blocks) and brings three extra rules. Smallest rule instead: hiders build only in the build phase, seekers break blocks and knock loose frozen props by hand with a short delay, and a tag needs a clear line. Test three seals (one block, five blocks, frozen props): one seeker opens each in under 20 s.
- **Heist defaults that really fit:** 5 or 6 minutes to build and 3 to break in, both ended early. The proposed 6 plus 2 x 4 was already 14 minutes. The idle statement becomes: a defender always has a moving view of a thief and is never frozen without one.
- **Twists are decided in one place,** the round frame (see `clips_progress.md`): no vote means no twist, ballot off. The job here is struck; only the check "round two is the same game if nobody votes" stays. Per-mode twist lists are not touched.
- **"No unbeatable place" becomes "the listed tricks fail",** with a named list per mode that grows when a trick is found.
- **Win shares are not a finish line.** A number changes only when one side wins 8 of 10 real rounds.
- **Prop Hunt, fuller:** while looking around, neither the prop nor its hit body moves on another client; while walking the prop keeps its direction; the key turns it over about 0.3 s.
- **Telephone keeps four steps with three players,** or is offered from four players. Two steps would leave no chain.
- **Tiers:** Sky Stack and Prop Hunt are front row, finished with people. Hide and Seek, Telephone, Time Loop and Turncoat are second row. Heist Night is kept in the full list, out of votes; only its defaults are planned.
