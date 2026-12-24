# Slipstream and Millrace: finished states

Written for the feature freeze after beta 4. No new content is asked for here. Marks: **seen** (picture or my own run), **read** (code or data), **measured by others**, **guess**.

## 1. What they are for

**Slipstream** is the "one more try" mode: slide along steep ramps, keep speed through the air, beat your own time. It is good alone, starts in seconds, and is the showcase for how well the game moves. Five built courses (20 stages) and a ramp editor in the Sandbox whose courses can be raced. **Millrace** is the "one more machine" mode: mine, smelt, belt and power your way through five deliveries that light a Lighthouse. It is the long, calm, saved world for one to four friends and the only mode where the factory parts have a purpose.

## 2. Honest state today

### Slipstream: the movement is close to finished, the lesson is missing
- Solid. Same result at any frame rate, records checked by re-running them, own ghost and record ghost, practice with saved positions, spectating (read; tests by others). Retry: 0.13 s to 5 m/s, 0.87 s to leaving the pad (measured by others).
- **First Light teaches the wrong thing.** I ran three simple bots through every stage (seen, headless):

| Course (label) | Steers only, no A or D | Holds W all the way | Presses A or D into the wall |
|---|---|---|---|
| First Light (beginner) | 4 of 4 | 4 of 4 | 4 of 4 |
| Clockwork (intermediate) | 3 of 3 | 2 of 3 | 3 of 3 |
| Twin Spiral (intermediate) | **0 of 6** | **0 of 6** | 6 of 6 |
| Overpass (expert) | 0 of 5 | 0 of 5 | 5 of 5 |
| Metronome (expert) | 0 of 2 | 0 of 2 | 2 of 2 |

  First Light can be finished without the one skill surfing is about; the next course cannot be started without it. The hint "A or D into a wall gains speed" shows for 12 s, only on stage 1 and only without a best time; it never says *which* key or that W must be let go. The pad says "Hold W". Surf guides call holding W on a ramp the most common beginner mistake [1]. (A bot is not a person: people will press keys by accident, but the cliff is real.)
- A course is short: about 31 s for First Light, 40 s Overpass, 74 s Twin Spiral, 18 s Clockwork, 12 s Metronome at bot pace (seen). That is fine for "again", as long as "again" is about your time.
- The screen is busy: at the start seven dark boxes, and the rule card still hangs over the middle of the chute 4 s into the run (seen, `P3int/.../slip/slip_run3.png`). "GO!" also covers the course.
- The session clock (10 min) ends the round even in the middle of a run (read). The end panel offers "Custom Course" to somebody who has none and then gives a demo chute (seen, read).
- The server sends the top ten times, and nothing on the screen shows them (read: `top` is sent in `slipstream.gd`, used nowhere).

### Custom courses: works for its maker, not yet a feature
- **A course cannot be named** (read). Every course is "My course": saving a second one overwrites the first (`SLab.save_file`), and personal bests, ghosts and records of all custom courses share one entry, because they are stored under the course name.
- **A test run loses the work** unless F5 was pressed: back in the Sandbox the editor starts empty (read: `SurfLab.program` is always new; `SLab.active` still holds it).
- The panel is loose white text with twelve settings, ten extra keys (F, G, H, J, F5 to F10) and times in "ticks" (read; the older picture shows the same style with seven). Everything else in the game has dark panels.
- Undo takes back the last piece of anybody. There is no check that a course can be finished.

### Millrace: a good first ten minutes, then a cliff
- The guided start works: drill, fuel, smelter and belts, 20 plates. A scripted player does it in 132 s of play, all 17 checks pass (seen, my run). Problem signs over machines, status in every machine window, prices and locks in the spawn menu are good (read, seen).
- **The first line jams by itself after about 7 to 10 minutes.** A drill digs its own column; the starter vein is 222 iron cells, at most 5 deep, 30 ore each, 2 minutes a cell (seen, read). Below the ore the drill goes on into plain stone and puts stone on the belt. The smelter refuses stone, so the belt stands still, and the sign says "Missing iron ore" (read, not played). It happens just when the player is told to make 100 plates.
- **The guide ends where it gets hard.** Phase 2 asks "gear 0/300, glass 0/200". Nothing says that gears need an Assembler, that the Assembler needs a Generator and usually a Pylon, that these cost bricks, and that bricks come from clay. That is four new ideas at once with no line of help (read).
- **You can run out for good.** The starter depot has 40 stone; the guided line uses 36 (seen: "4 left"). Removing or undoing a machine gives nothing back, and stone broken by hand gives nothing in Millrace. Three smelters first means no drill, ever, in that world (read).
- **The amounts are a wait, not a puzzle.** The five phases need about 2,900 iron plates: 3.2 hours of one drill and smelter line, and about 26 drill moves on the starter vein. The 200 bread at the end needs 800 wheat, which is 200 harvests by hand, one E press each, as machines cannot harvest (read, arithmetic).
- **Rewards without use.** Marks buy only the position of a deep vein, but the starter vein holds 6,660 iron ore, more than twice what the whole Lighthouse needs. Circuits, copper wire and motors are asked for by neither the Lighthouse nor the Millrace orders. Trucks with loaders solve a distance the 128 m valley does not have (read).
- The words send people astray: "Place a Drill (Q, Logic tab)" while the menu has a tab called **Machines**, which holds zoo contraptions (seen, read; same line in every branch of the round now being built).
- Belts: Z does not take a belt back, and a fast sweep of the mouse can leave holes in the line, because only the cell under the crosshair is laid (read).
- Nobody has been recorded playing past phase 1. All later numbers are tests with a moved clock (measured by others).

### In the round now being built
Slipstream no longer opens the spawn menu (`NX_minor_b`). Nothing else in these two modes is touched there.

## 3. How the best ones do it
- **Momentum Mod and Counter-Strike surf**: courses carry difficulty tiers; tier 1 is wide and forgiving; stages let you practise one piece [1]. Momentum gives every submitted run a replay and a leaderboard place [2, 3]. We have replays and checks; we lack an honest ladder and a visible list.
- **Factorio** threw out its first demo: hand mining made it look like another game, assemblers and power came too late, goals were grindy without a clear purpose, and information was scattered [4]. This is our phase 2 almost word for word.
- **shapez**: loved for being calm, without limits or enemies; blamed for a tutorial that stops abruptly, copy tools that come late and lag in big factories [5]. **Satisfactory**: guidance praised, slow start blamed [6].

## 4. Finished means

### Slipstream
1. **The first course teaches the skill.** At least one stage of First Light cannot be finished by the "steers only" bot, and the pressing bot finishes all. *Test: the table above, as a script.* Today: not met.
2. **A newcomer gets on.** Three people who never surfed finish First Light within 5 minutes and stage 1 of Twin Spiral within 15, without being told anything. *Test: stopwatch, three people.* Unknown.
3. **Labels tell the truth.** No course is easier for all bots than one with a lower label. *Same script.* Not met (Clockwork).
4. **Again is instant.** R to 5 m/s in 0.25 s or less, to leaving the pad under 1 s. Met (0.13 s, 0.87 s).
5. **The way is free.** From 1 s after GO no box lies in the middle third of the screen except the goal mark, arrows and speed. *Picture at 2 s, on all five courses.* Not met.
6. **A run is never cut off.** When the session time ends, a run in progress may finish (at most 90 s more). *Test.* Not met.
7. **You see whom to beat.** The finish and end panel show your time, your best and the top list of that course. *Picture.* Partly.
8. **It feels smooth.** 99 % of frames within the frame budget on the owner's PC, and the owner calls it the smoothest thing in the game. Unknown.

### Custom courses
9. **Named and safe.** Two courses with two names are two files with separate bests; edit, test, return, and all pieces are there. *Test.* Not met.
10. **A friend can make one.** From empty Sandbox to a raced course of eight pieces in 10 minutes with only the panel's help. *One person.* Unknown.

### Millrace
11. **The line keeps running or says why.** A drill that started on ore stops at the end of the ore with "No ore below"; no stone reaches the belt. *Test: 15 minutes simulated.* Not met.
12. **No dead end.** From any order of placing and removing in the first 10 minutes a drill and a smelter can still be had. *Test: buy smelters first; undo pays back in full.* Not met.
13. **There is always a next step.** For every phase the goal line names the next missing machine or good, until each has been made once. *Test: walk all five phases, the line never only repeats the totals while a needed machine kind is missing.* Partly (phase 1 only).
14. **The start holds.** A newcomer delivers the first 20 plates within 10 minutes and has the first gear within 45, unaided. *Stopwatch, two people.* Unknown (script: 132 s for the plates).
15. **The Lighthouse is one good weekend.** Alone 4 to 6 hours, two to four friends 3 to 4, and never more than 5 minutes in a row with nothing useful to do. *Clock in the save, one full playthrough.* Not met by arithmetic.
16. **Nothing is made for nothing.** Every good is asked for by a phase, an order or a price, and marks always have something useful to buy. *Test over the data files.* Not met.
17. **Building is forgiving.** Belts undo with Z; a sweep of 20 cells at full mouse speed leaves no hole. *Test.* Not met.
18. **It stays quick and whole.** 100 machines and 1,000 belt cells: 60 frames on the owner's PC; save, quit, return loses no item. Saving has tests; the frame number is unknown.

## 5. The gap, in the order a player notices

| # | Work | Size | Files |
|---|---|---|---|
| 1 | Drill stops where its ore ends (a drill set on plain stone still digs stone) | small | `factory/machine.gd` |
| 2 | First Light: turn the last two stages into one wide single wall each side; hint names the key for the wall under you ("Let go of W, hold D") until it was done once, on every course | medium | `maps/surf_light.gd`, `modes/s_hud.gd`, `modes/s_guide.gd` |
| 3 | Goal line through phases 2 to 5: assembler, power, bricks, foundry, press, bread | medium | `modes/millrace.gd` |
| 4 | Full refund on remove and undo; stone and logs broken by hand give crates like ore does | small | `modes/millrace.gd`, `factory/factory_manager.gd` |
| 5 | Clear the middle: Slipstream rule in the clock panel, GO small; hide key hints while running | small | `modes/s_hud.gd`, `modes/slipstream.gd`, `ui/` rule card |
| 6 | Retune amounts: first proposal gears 120, glass 80, steel and concrete 150, stamped parts 80, last phase 80 each and bread 30; then one real playthrough | small, plus hours of play | `data/millrace.json` |
| 7 | Name a course; store bests under its content, not its name; keep the course after a test run and in the world save | medium | `modes/s_lab*.gd`, `modes/s_client.gd`, `modes/s_records.gd` |
| 8 | Words: rename the tab or the hint so "Drill" is found at once; one place for all factory machines | small | `ui/spawn_menu.gd`, `modes/millrace.gd` |
| 9 | Belts: undo, and fill the cells between two mouse positions | small | `factory/factory_handler.gd`, `factory/factory_manager.gd` |
| 10 | Let a run finish at session end; top list on the end panel | small | `modes/slipstream.gd`, `modes/s_hud.gd` |
| 11 | Ramp editor panel in the game's style, seconds instead of ticks, motion settings folded away | medium | `modes/s_lab_tool.gd` |
| 12 | Circuit, wire and motor into the existing order list | small | `data/millrace.json` |
| 13 | Measure a big factory (frames, tick) and fix what it shows | medium | `factory/belt_view.gd`, `factory/machine_view.gd` |

1, 4, 8 and 9 are an afternoon's worth of small changes and remove most ways to get stuck in Millrace.

## 6. Cut, hide or simplify (proposals, each needs the owner's yes)
- **Hide "Custom Course"** from votes and map lists until a saved or pasted course exists.
- **Relabel**: Clockwork "easy" and play it second; Twin Spiral "intermediate"; the others stay "expert".
- **Millrace marks**: drop the separate currency on the board, or let marks pay for goods the depot lacks. Two kinds of marks (Millrace and contracts) should be one.
- **Hide outside need**: loaders, unloaders and vehicles in Millrace Valley stay in the menu but out of the guide. They make sense on Frontier.
- **Contracts between players**: keep in the Sandbox, do not polish. Millrace never opens that window.
- **Bread in the last phase**: keep a taste of farming (30), not a chore (200).
- **docs/FACTORY.md**: mark trains, companies, scrappers and fluids as "not planned" so nobody builds them during the freeze.

## 7. Only a person can judge
1. Owner, after ten runs of one course: "Is this the smoothest thing in the game, and did you want an eleventh?"
2. Someone who never surfed, after First Light: "What do your left hand and your mouse do on a wall?" (Right answer: press into it, look along it, no W.)
3. A surf player: "What feels wrong within the first minute compared with Counter-Strike surf?"
4. A newcomer to factories, at minute 45: "What are you doing next, and why?"
5. Owner: "Should the Lighthouse take one evening, a weekend or a month?" The amounts follow from this.
6. Two friends together for an hour: "Was there always something for both of you?"

## 8. Sources
Read (through a tool that summarises pages): [1] counterstrikewiki.com/Surfing; [2] momentum-mod.org; [3] gamingonlinux.com/2025/10/speed-is-the-name-of-the-game-in-the-source-engine-powered-momentum-mod; [4] factorio.com/blog/post/fff-241; [5] vaporlens.app/app/1318690/shapez (a machine summary of player reviews).
Search summary only: [6] reviews of Satisfactory at godisageek.com and pcgamer.com (page refused or cut off).
Own runs: `r_first15.gd` (17 of 17), a bot probe over all courses and veins (`scratch/sm_probe.log`), one failed start (port in use). Not run: a picture run, two players, sound. Pictures looked at: `P3int/scratch/rev_modes_b/slip`, `P2slip/deliver/slip/spiral3`, `P3int/scratch/rev_newcomer/p3_millrace`, `N0/shots/ml_*`, `S/shot_s_lab_editor2.png` (the last two sets are older than beta 4).

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Millrace refund, narrowed:** refund only what this player's purchase paid, stored on the machine, plus its contents as crates. The free starting depot and board pay nothing and cannot be removed. Two fixed tests replace "any order".
- **Lighthouse amounts wait:** owner's answer first, then drill, refund and goal line, then a play of phases 1 and 2, then amounts. Statement: no phase needs more than 45 minutes with the machines the goal line has asked for so far, computed by a script.
- **Struck as growing the game:** circuits, copper wire and motors in the orders, and "marks always have something to buy". Goods that nothing asks for are marked as not needed; marks are dropped from the mode.
- **Slipstream: the hint first,** on the present course, and watch one person. Rebuild the last two stages of First Light only if that person still finishes without A or D.
- **Custom courses, now:** keep the course after a test run, ask for a name on saving, hide from votes until a course exists. Panel restyle and bests by content wait for a second builder.
- **Tiers:** Slipstream is second row (hint, clear screen, a run may finish). Millrace and Custom Course are kept in the full list, out of votes; only "the drill stops at the end of its ore", the refund and the kept course are planned. Belts, the goal line through phases 2 to 5 and a big-factory measurement wait until someone asks for Millrace.
