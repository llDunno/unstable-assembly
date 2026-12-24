# Finished state: the first five minutes

Covers: first launch into the Yard, help lines and key hints, main menu, Play with others, settings, the three lessons, and what tells a stranger why this game is different. Feature freeze: nothing here asks for new content. Paths are under `game/` unless they start with `docs/`.
Marks: **seen** = in a picture or a run, **read** = in the code, **measured** = by a script (whose, is said), **guess** = my opinion. "In the round" = being built now, not repeated as missing.

## 1. What it is and what it is for

The first launch has no menu: after a short graphics check the player stands in the Yard with the physgun in hand, a leaning stack and a car in front. The menu, joining, settings and lessons come after that. The job of these five minutes: the player does something funny alone, sees what this game does that others do not, finds the way to a friend, and never has to look for a setting in panic.

## 2. Honest state today

**The way in is good. The Yard hides the best thing in the game.**

Works well:
- Start to the Yard in 7.5 s, graphics check included (measured by the newcomer review, strong PC; no number for a laptop). No account, no menu, no download queue.
- One help line at a time: grab, carry, car. It follows the real keys. The first grab, the car, the catapult and Q were done with real key presses in a script (measured, `tests/p2y_first10.gd`).
- Continue brings the world back; a crash does not lose it. A failed join gives a plain reason and what to do next (read, tested by the join team).
- Settings are complete for this stage: full rebinding, view angle, hold or toggle, shake, flash, reduced motion, colours, captions, interface size 75 to 150 percent.
- Lessons: three, each with three tasks that tick themselves. All three were completed by a script.

Does not work well:
1. **What our first outside player loved is not shown.** He liked breakable terrain, the grenade and moving a house, then asked how this differs from Garry's Mod or s&box. The nine starting slots hold no grenade; no sign, help line or task mentions breaking anything (read). It all works there already: I set off a blast with the grenade's own numbers in the Yard (my run, headless, host): 67 blocks out of the shed wall, 113 out of the plaza, 141 out of the grass, up to 6 pieces falling. The player has to find this by accident, and the house too: it is a prop in a tab.
2. **The three Yard tasks jump from easy to hard.** Task 1 is a button. Task 2 is "the door is miswired: fix it (Q, Tools, Wire)", which is the content of lesson 2. Task 3 needs the Weld tool and a car on a ramp.
3. **A friend who starts the game to join you is taken to the Yard first.** Then: Esc, Leave, Play with others, Join a friend, paste, Join. The pause menu shows your own address but has no way to join (read).
4. **Join and Host speak the language of server owners.** The Join box reads "Join code (K7Q-M4D or XXXXX-XXXXX) or ip:port" although no code service is switched on; the Internet tab asks for a "master server". Host shows about eleven rows at once: port, UPnP, world size, power for machines (seen).
5. **A help step can be wrong.** If nothing is grabbed for 45 s the line moves on to "Move to carry. Let go of ... to drop" with empty hands (read, `ui/first_hint.gd`).
6. **Much text at once.** In the first picture: "Sandbox", help line, graphics note, a five-part physgun panel, welcome sign, HP bar. In the Sandbox nobody can lose health by default, yet the bar says 100 all the time.
7. **After the Yard comes an empty meadow.** "New world" always opens Meadow. A fresh Yard is only in Host a game, in a list of maps (read).
8. **The menu does not say what the game is.** "Multiplayer physics sandbox" over a parked truck and barrels: nothing breaks, nobody plays (seen). The entry "Store" sounds like money; everything in it is free.
9. Small: the first tip while loading was "T opens the chat" (seen; chosen at random); a Yard screen showed NO SIGNAL in one picture (cause not looked for); in the chip lesson the Wire tool's box covers the counter on the screen (seen).

In the round now being built, not listed again: "Quit", "Back" and the last line at 150 percent, the unreadable offer board, the marker beside the wrong task line, wrong or doubled key names, spawn tips in modes that refuse spawning, who gets the driver's seat, hop speed.
**No watching test is filled in.** The only human evidence is one player's comments. Whether newcomers manage is unknown.

### Compared with others

| | They | Us |
|---|---|---|
| Garry's Mod | Newcomers ask where the spawn list is and why their car's wheels barely turn; other players answer "press Q", "use a finished car" [1] | Better: tool in hand, working car, help line. Same risk after minute three |
| s&box | Mixed reviews at launch; reviewers name a steep start, thin or outdated help, weak modes and trouble joining friends [2][3]. Its maker: do not land people on a menu of 60 games [4] | Better: no wall of modes. Joining over the internet is no better |
| Teardown | One tool and a building to smash come first; reviewers praise exactly that [5] | We can do this, with friends, and do not say so |
| Factorio (lesson) | Its team found the first level looked like another game, reached the core after 30 to 45 minutes, and spread its messages over several places [6] | Our points 1 and 6 exactly |
| Roblox advice | Value within minutes, keys on screen, goals in plain sight, a deliberate moment of joy at the end [7] | Joy moment missing: the third task just turns green |

## 3. FINISHED MEANS

| # | Statement | How it is checked | Today |
|---|---|---|---|
| F1 | From double-click to moving in the Yard: at most 15 s on a strong PC, 30 s on the oldest laptop we can borrow, 20 of 20 clean starts, 30 frames a second or more | stopwatch and `tests/pl0a_start.sh`, on both machines | partly |
| F2 | 4 of 5 newcomers wreck or build something unaided within 2 minutes; no two stall on the same thing | `docs/polish/TALLY_SHEET.md` | unknown |
| F3 | Within 5 minutes 4 of 5 have blown a hole in something and carried or thrown something bigger than themselves (car, house) | same recording | unknown; not offered |
| F4 | Asked "what was that game?", 4 of 5 name something Garry's Mod does not do out of the box (walls and ground break, pieces fall) | the sheet's first question | not met by the one person so far |
| F5 | Never more than one instruction in the upper half of the screen; each is true for what the player is doing; it goes when done | test: every step, with and without a grab; pictures at 75, 100, 150 percent | partly |
| F6 | The three Yard tasks take a newcomer under 5 minutes in all, each under 2, without opening a menu for the first two | recording; test that each ticks | not met |
| F7 | A friend on the same network is in the host's world within 60 s of first start, in at most 4 clicks, by the list or by pasting the address | `tests/pl0a_join.sh` plus two people with two PCs | partly |
| F8 | Join and Host show only what works now. No "master server", no code format while none is set; Host shows map, mode, world, password and Start, the rest under "More" | picture; test that reads the visible words | not met |
| F9 | For a friend elsewhere the game says before the attempt what is needed, and after a failure what to do; no code is shown that cannot work | join-error test; one real try between two homes | partly |
| F10 | Five people each change a key, the view angle and the shake in under 60 s, and nobody asks where | stopwatch | unknown |
| F11 | Menu, Join, Host, Settings, Lessons and pause fit at 75, 100 and 150 percent; every key named is the key bound | `nx_ui.gd` and the menu fit test on the merged tree | partly (in the round) |
| F12 | Lessons: 4 of 5 people who finished the Yard finish lesson 1 in 6 minutes; for lessons 2 and 3 one person each who never wired or programmed gets through without help | recording; `tests/l5_lessons.gd` for the ticking | unknown for people, met for the script |

## 4. The gap, in the order a player notices

Sizes: small = under a day, medium = one to three days of one agent.

1. **Let the Yard show the wrecking** (small, high). Put the grenade in a starting slot of the Yard, for example in place of glass; the lesson kits stay. Task 2 becomes "Blow a hole in the brick shed", ticked when shed blocks are gone. After the car, the help line says one last thing: slot number and "throw it at the brick shed". Welcome sign: "Everything here breaks." No new item, map or system. `modes/sandbox.gd`, `maps/yard_guide.gd`, `maps/yard.gd`, `ui/first_hint.gd`. Before that, check on a client at 100 ms and on Low that the blast is as good as on the host.
2. **Tasks in rising order** (small, high). 1 catapult, 2 hole in the shed, 3 "Weld two things and drive them off the ramp". The miswired door stays as a thing to find; its text moves to its own sign with "Lesson 2 shows how". The last tick gets the end sound and one line with two ways on: build, or play with a friend. `maps/yard_guide.gd`, `ui/yard_prompts.gd`, `tests/p2y_first10.gd`.
   - Not "pick up a fallen piece": falling pieces are not props, so the physgun cannot hold them, and they turn back into blocks after about a second at rest (read). A player who tries gets no grip; have the physgun say why (`tools_game/tool_handler.gd`). The house he moved is most likely one of the ready buildings in the Props tab, City (10 m wide, 2.5 t; guess).
3. **The invited friend** (small, high). "Join a friend" in the pause menu of your own world, opening the existing Join screen; the cursor in the box; an address in the clipboard is offered, never sent by itself. `ui/pause_menu.gd`, `ui/ui_root.gd`, `ui/server_browser.gd`.
4. **Plain Join and Host screens** (medium, high). Join: box says "Address your friend gave you"; code wording and Internet tab only when a service is set; an empty network list says what the host must do. Host: "More" fold. `ui/server_browser.gd`, `ui/host_dialog.gd`.
5. **Correct help steps** (small, medium). Step 2 only while something is held; after 45 s without a grab repeat step 1 in other words ("point at the stack") and go to the car, not to carrying. `ui/first_hint.gd`, `tests/p2y_hint.gd`.
6. **Less on the first screen** (small, medium). No HP bar where nothing can hurt; the graphics note only if the level went down or is Low; physgun panel shows two keys until the first grab. `ui/hud.gd`, `ui/ui_root.gd`, `ui/hint_lines.gd`.
7. **New world gives something to start from** (small, medium). Offer two buttons, Yard and Meadow, or open the Yard until the player has chosen another map. `ui/ui_root.gd`, `ui/main_menu.gd`.
8. **Menu tells the truth about the game** (small, medium). Subtitle such as "Build it, break it, together". "Store" becomes "Items". The scene behind gets props we already have in mid-collapse, still, so it costs weak PCs nothing. `ui/main_menu.gd`, `ui/menu_scene.gd`.
9. **Small faults** (small, low). First loading tip fixed to the physgun; find the NO SIGNAL cause; Wire box beside the counter in lesson 3. `ui/loading_screen.gd`, `maps/yard.gd`, `logic/gadget_view.gd`.
10. **Watching test, twice** (a person's time, high). Three people before items 1 to 8, three others after. Without it F2, F3, F4, F6, F10, F12 stay unknown however much we polish.

**Finished, leave alone:** launch without menu, safe start, Continue and world keeping, join-failure texts, settings content, the ticking of the lessons.

## 5. Cut, hide or simplify (proposals)

- Hide the Internet tab and code wording until the owner switches a service on.
- Drop the Sky Stack offer at minute 6: it takes the player out of the world they are building. Keep the friend offer, once, after the third task instead of by clock.
- Move "Clips" and "Items" below Settings in the menu, or keep them only in the pause menu. A new player needs Play, Play with others, Lessons, Settings, Quit.
- Take the empty Records board out of the Yard's spawn view: "No records yet" is no welcome.
- "AI access" tab: show it only to someone hosting, or fold it into a last "Advanced" tab.
- No fourth lesson and no video tutorial. In a test with over 45,000 players tutorials helped only the most complex of three games [8]: teach wiring and chips, not walking and throwing.

## 6. What only a person can judge

1. Newcomers, after ten silent minutes: **"What was that game?"** and **"What do you want to try next?"** (word for word).
2. The first outside player, on the changed Yard: **"You asked how this differs from Garry's Mod. After these five minutes, what would you answer?"**
3. The same player: **"How did you get into the game with your friend, step by step, and where did you wait or ask?"** We do not know this today.
4. Owner: **"May a grenade take the place of glass in the Yard's starting slots, and may the shed be the thing people blow up first?"**
5. Owner: **"Should New world open the Yard, the Meadow, or ask?"**
6. Owner: **"Which subtitle says it best: 'Build it, break it, together', 'Build it, wire it, change the rules', or the present one?"**
7. Someone with an old laptop: **"How long until you could move, and did it feel smooth while things broke?"**
8. Anyone who gets motion sick: **"Did you want to stop? When?"**

## 7. Sources

Ours: `docs/POLISH_PLAN.md` 5.1 and 5.2, `docs/polish/AFTER_BETA_4.md`, `docs/polish/next/yard.md`, `docs/VISION.md`, `docs/TODO.md` (outside playtest), the last quality report (68 sure of 100), the newcomer review in `P3int/scratch/reviews.json` with its pictures in `rev_newcomer/`, and `docs/research/pop_*.md`. My own run: one headless probe, `scratch/first_minutes/probe.gd` and `.log` (not committed): a direct blast on the host, not a thrown grenade, not looked at in a picture.

Web:
- [1] Garry's Mod newcomer thread, https://steamcommunity.com/app/4000/discussions/1/619569608624496792 (read through a page summariser; one thread, anecdotal)
- [2] s&box review digest, https://vaporlens.app/app/590830/s_box (read through a page summariser; itself an automatic digest)
- [3] s&box launch, https://www.pcgamer.com/games/eventually-the-slop-will-just-fall-to-the-bottom-garrys-mod-sequel-launches-to-mixed-reviews-but-garry-himself-isnt-worried-about-ai-games-on-the-main-page/ (search summary only)
- [4] Quoted from `docs/research/pop_industry.md`, https://www.dexerto.com/gaming/gmod-creator-ashamed-by-new-game-reviews-as-it-hasnt-taken-off-3419079/ (not opened by me)
- [5] Teardown reviews, https://www.pcgamer.com/teardown-review/ and https://www.nme.com/reviews/teardown-review-3214653 (search summary only; the first page gave no text)
- [6] Factorio FFF-241, https://factorio.com/blog/post/fff-241 (read through a page summariser)
- [7] Roblox onboarding guide, https://create.roblox.com/docs/production/game-design/onboarding (read through a page summariser; its reward and season-pass advice is ignored on purpose)
- [8] Andersen et al. 2012, https://doi.org/10.1145/2207676.2207687 (from `docs/research/pop_academic.md`, not opened by me)

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **The Yard does not wait for the collapse work.** It depends only on this check: ten grenades at the chosen wall, on a client at 100 ms, and the door, the keypad and the spawn still work.
- **Aim the task at a shed wall without the keypad door.** The Yard is a kept world: Continue brings back a wrecked shed. Say what Continue shows afterwards, and point to the existing fresh Yard.
- **F3 is reduced:** a hole blown, or the car lifted. Nothing planned offers carrying a house. An existing help line may say once that the physgun also lifts the car.
- **The new menu scene is dropped** (new art; first launch skips the menu). The subtitle and "Store" becoming "Items" stay: words only.
- **People:** not six newcomers for this area alone. Three newcomers in all are shared by every area. F2, F3, F4, F6 and F12 are confirmed by those sessions, 2 of 3 is enough, one repeat at most. F10 becomes a test that the three settings are reachable in three clicks.
- **Added to this area:** getting and updating the game. "Your friend has version X" in plain words, games of another version greyed instead of hidden, and old meets new tried once (wave 1).
- Each area's main moment is measured on Low before and after; here: start to moving.
