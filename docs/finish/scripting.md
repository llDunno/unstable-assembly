# Scripting and logic: finished state

Wires and gadgets, signal blocks, BlockLua chips and their editor, block coding, script UI, AI access (MCP), Arcade Plaza, Robot League.
Marks: **seen** (pictures, or my own runs of 2026-12-23), **read** (in code), **measured** (by earlier teams), **guess**.
"In the round" = in the round now being built (NX_ui, NX_blocks, NX_minor_a), not merged when this was written.

## 1. What it is for

The area that makes things *do* something. A ladder of four steps: a signal block or a wire (no code), a ready recipe on a chip, a changed recipe, an own program. Arcade Plaza and Robot League show what the ladder leads to. It is also the honest answer to "how is this different from Garry's Mod?": wiring, scripting and script windows are built in, need no addon, and joining a server never runs its code on your PC. Finished means that a person who never programmed gets a door to open by a button without help, and a person who can program is never stopped by the editor.

## 2. Honest state today

**The engine room is strong, the front door is not.** The language, the budgets, the safety and the tests are far ahead of what a newcomer meets. No record exists of any outside person using a wire, a chip, a robot or AI access.

| Part | Good | Not good |
|---|---|---|
| **Wires, gadgets** | clear port popup with types; dash pattern doubles the colour (read); lesson with three tasks; answers in the frame of the click | Wires are always drawn for everybody, also across arcade screens (seen). The popup lists inputs that cannot take the chosen signal and lets you click them; the refusal comes after (read). The only way to undo one wire is R, which clears **all** wires of the gadget. "Wires removed" also shows when the server refused because it is not yours (read). |
| **Signal x-ray** | live values on wires, last event of a chip: the best teaching aid we have | On the `\` key and in the blueprint panel only. No lesson, sign or wire tool hint mentions it (searched the code). |
| **Logic tab** | one place, search works | In the one picture (Millrace) the first 24 of 55 tiles are factory machines; Button, Chip and Lamp come after them in rows 3 and 4 (seen; the list code is the same in every mode). Block port has no picture (seen). |
| **Signal blocks** | Minecraft-easy: place, press E; state saved, replicated, prompt on the crosshair (read) | They live among all blocks in the Blocks tab, not in Logic. Not in any lesson. |
| **Chip editor (beta 4)** | hot swap keeps `state`, errors jump to the line, examples | Closing loses unsent work without a word; opens on a template; no word list; no find (read). |
| **Block coding** (in the round) | blocks and text are one program; start page of 7 recipes; drafts; hints in plain words; ask before closing; about 1100 checks (measured) | Still typed fields: no list of your port names, no suggestions. No live values. The Trust row (name, Trust, Untrust, List) sits in the editor of every host. |
| **Script UI** (in the round) | panels in the game's own look with a fixed "SCRIPT, by ..." header, Hide in the pause menu, one window at a time | Every sign over a chip has a second label "Chip running" next to it (seen, picture with ten chips). Two choices of the plan are built but not confirmed by the owner. |
| **AI access** | off by default, local only, own rights only, asks before big steps, undo, log | Never tried with a real AI program (written in TODO since beta 2). The page is one long text; the token and the connection lines are below the fold (seen). |
| **Arcade Plaza** | Pong, Snake and Brick Breaker really work and look good | "Chip running" stands on the screen you play on, a wire crosses the picture, the general Sandbox rule card covers the cabinet's own sign, the record board's title is cut off (all seen in my run). Large empty plaza. |
| **Robot League** | the whole flow works: my run of its test passed 30 of 30; clear refusals; house robots fill the field | See below. |

**Robot League is the weakest front door of the area.** You stand in an empty white garage with 4 minutes and nothing that says how a robot starts (seen). Three finished robots are in your blueprint library (read) and the blueprint tool is in slot 8, but no text says so. Building from zero means wheels, hinges, a radar, wires *and* a program: not a 4 minute job for a newcomer (guess, but a safe one). In the fight the camera is wherever you stand; the robots are small in the middle and carry a "running" label each (seen). In my run of `p3_skill` 4 of 6 fights ended on the clock, not by a push, and the test failed its own demand of 3 clear falls (short fights of 35 s, busy PC: a sign, not proof).

**One real fairness bug (read, not reproduced).** The tick watchdog does not know league robots. On a slow server it puts the heaviest machine to sleep, and that is a fighting robot: it did so to the arena's machines in my `p3_skill` run, which is outside the league mode. If it slows chips it also overwrites the league's fixed budget (4000 per event becomes 5000, 60000 per second becomes 50000) and never puts it back. The docs promise that "a slow server never decides a fight". `watchdog/tick_watchdog.gd:295-311`.

**How others do it**
- *Wiremod (Garry's Mod)*: the deepest system, and the wiki itself says it is "vastly underdeveloped", most tools undocumented, tutorials perhaps outdated. First-time users ask for help on the forum. We win by having the help inside the game, not by having more gates.
- *Scrap Mechanic*: a gate lights up when it sends, so you see the circuit work. Players ask for clearer wires in dense builds and for a label that tells what a part is connected to. Even there, a three-gate loop puzzles people.
- *Stormworks*: logic blocks get confusing as they grow and people move to Lua; then the loudest complaint is the limit of 4096 characters. Ours is 16,384 (read; comments count here too): enough.
- *Roblox Studio*: suggestions while typing, function hints, find and replace. That is the measure for anyone who has scripted before.
- *Gladiabots* (robots by blocks): praised for a tutorial and for choices you pick instead of write; criticised for sameness.

## 3. FINISHED MEANS

| # | Statement | How it is checked | Today |
|---|---|---|---|
| 1 | **First wire without help.** A person who never played wires a button to a lamp or door within 5 minutes of opening the lesson or the Yard. | 3 newcomers, stopwatch, nobody speaks | unknown |
| 2 | **No click that can only fail.** The wire popup greys out ports that do not fit and says why; one wire can be removed alone; every message is what the server really did. | test over all port type pairs; test: remove one of three wires, two stay; test: foreign gadget gives a refusal text | not met |
| 3 | **You see the signal.** With the wire tool in hand, wires show their live state; without it, wires are quiet and none crosses a screen that is being played. | picture pair tool in hand / away; test that no wire is drawn over the seat's screen | not met |
| 4 | **First program without typing code.** A newcomer picks a recipe, changes one value, uploads and wires it, in under 10 minutes. | 3 newcomers; the machine version exists (`f_net_client_blocks`) | partly (in the round) |
| 5 | **No work is ever lost.** Close, map change, kick, quit and a failed upload keep the text. | tests: each of the five ways, text identical afterwards | partly (in the round; not all five as one test) |
| 6 | **The editor helps.** Port names, `state` names and all functions are offered while typing, in blocks and in text; each error has one plain sentence and the right line. Editing 16,384 characters answers within 150 ms. | test: every API name is offered; list of the 10 commonest mistakes with expected text; timing test | not met (names), nearly met (time: 131 ms) |
| 7 | **A script panel cannot be mistaken for the game and never gets in the way.** Header always there, Esc always closes, no overlap at 75, 100, 150 percent, gone when the chip goes. One label per chip, not two. | `sui_*` tests plus pictures at three sizes | partly (in the round) |
| 8 | **A bad chip hurts nobody.** One player's worst chips (endless loop, full memory, event storm) keep the server's step at the 95th percentile under 16.6 ms on Town with 8 players, and the owner reads why the chip was slowed or stopped. | soak with three hostile chips | unknown (budgets and watchdog are tested apart) |
| 9 | **AI access works with a real program.** Two different AI programs connect by following only our page, build a wired door, and undo restores the world. | done by hand once per release, dated note in MCP_SETUP | not met (only our own test client) |
| 10 | **Arcade: walk up, sit, play.** From spawn to the first point in Pong in under 60 seconds; nothing covers the screen; the sign is readable. | pictures from the seat of all three cabinets; one newcomer | partly |
| 11 | **Robot League: everyone has a robot in the first minute.** One button puts a working robot in your garage; the fight is watchable; most fights end by a push or a flip. | test: button, enter, fight, no other action; 30 fights with the house robots, at least 20 end before the clock; picture of a fight from the default view | not met |
| 12 | **Robot League is fair.** With the server slowed to 40 ms a step both robots keep the same budget and nothing puts them to sleep. | test with injected step times (`p3_watchdog` can already inject) | not met |

Finished already, leave alone: the language and its sandbox (352 checks), hot swap, permission tiers, pixel screens and control seats as gadgets, the rule check of robots, AI access as a safety design, signal block simulation.

## 4. The gap, in the order a player notices it

S = up to a day, M = two to four days, L = more (guesses, for one helper).

1. **Merge and prove the round** (block coding, script UI). They touch the same editor, examples and chip labels. Then run all `f_*` and `sui_*` tests on the merged tree and repair `f_logic.gd`, which has not compiled for weeks. M. `logic/code_editor.gd`, `logic/blocks/`, `scriptui/`, `logic/logic_examples.gd`, `tests/f_logic.gd`
2. **Quiet chips and wires.** "Chip running" only with the wire tool or x-ray in hand; errors always. Wires hidden or faint without the tool; never over a screen that is played; one label when a chip has a sign. S. `logic/gadget_view.gd`, `logic/wire_view.gd`, `ui/world_labels.gd`
3. **Robot League first minute.** A button "Put a robot here" in the garage panel, using the three robots that exist; its first line says "take a ready robot, change it, enter it". No new robot. S to M. `robots/robot_panel.gd`, `modes/robot_league.gd`, `maps/robot_arena.gd`
4. **Wire tool honesty.** Grey out unfit ports, remove one wire, true messages, live values on the aimed gadget's wires (the x-ray data exists). M. `logic/wire_tool.gd`, `logic/logic_manager.gd`, `share_builds/xray_view.gd`
5. **League and watchdog.** Robots in a fight get the mark `keep_awake` that the Fortress truck already has; the league budget is never touched. S. `watchdog/tick_watchdog.gd`, `robots/robot_match.gd`
6. **Logic tab order.** Basics first (Button, Switch, Lamp, Door, Timer, Screen, Chip), then sensors, movers, arcade, robot; factory machines last, under their own heading; a picture for Block port; signal blocks shown here too. S. `ui/spawn_menu.gd`, `data/gadgets*.json`
7. **Suggestions while typing.** Ports of this chip, `state` names, function names with their arguments; the same list for block fields and the text view. This is the open part of the plan already being built, not a new feature. M. `logic/code_editor.gd`, `logic/blocks/code_block_view.gd`, `logic/blocks/block_defs.gd`
8. **Fights worth watching.** A start position with a clear view of the platform, no "running" labels, winner and reason large; tune only the platform shrink and time until most fights end by a push. M. `modes/robot_league.gd`, `robots/robot_match.gd`, `robots/robot_hud.gd`, `tests/p3_skill.gd`
9. **Arcade Plaza dressing.** No Sandbox rule card there, record board title fits, the bench nearer the cabinets. S. `maps/arcade_hall.gd`, `ui/hud.gd`
10. **Lessons say the two things that help most:** the x-ray key (lesson 2) and "you can do this in Blocks" (lesson 3); check that lesson 3 still works when the editor opens in Both. S. `lessons/lessons.gd`, `lessons/lesson_chip.gd`
11. **AI page.** Three steps on top (token, tick, copy the connection text), the long text folded; then one evening with two real AI programs. S plus a person. `mcp/ai_ui.gd`, `docs/MCP_SETUP.md`
12. **Hostile chip soak** (statement 8) as a script the gate can run. S. `tests/`
13. **Put the area in the gate.** `p3_arcade`, `p3_games`, `p3_league`, `l4_mcp` and `v1_explain` are listed as run by nothing (`docs/polish/UNRUN_TESTS.md`). S. `tools/polish_gate.sh`

## 5. Cut, hide or simplify (proposals)

- **Freeze the language and the APIs.** No new functions, gates, gadgets or example programs. Live values for local variables, stepping and breakpoints stay out: the x-ray and `print` do that job.
- **Hide the Trust row** of the chip editor behind a small "Server" button; most hosts never need it.
- **One Examples list.** After the round there are a start page, an Examples menu and a Template button for the same purpose. Keep the start page and one button that opens it; group arcade, robot and script UI examples there.
- **Move factory machines to the end of the Logic tab**, under a heading, and first only in Millrace. (The Machines tab holds the ready-made zoo machines: the easiest way into this area, so lessons and signs should point there.)
- **Robot League: "basic is fine"** (POLISH_PLAN) stays right. Do items 3, 5 and 8 and stop. Proposal for the owner: list it as a side event under "Play with others", not on the front row. The mode stays.
- **Arcade Plaza: finished after items 2 and 9.** No fourth game.
- **AI access stays a quiet expert option** in Settings; no hint or lesson mentions it.
- Weight classes with fewer than two robots already merge; the panel need not explain classes, instructions per second and box sizes before anything is built. Show the limits only when one is broken.

## 6. What only a person can judge

1. *Newcomers, three, watched in silence:* "Make this lamp light with that button." Then: "Make the door stay open longer." Where did they stop, and what did they expect to happen?
2. *Somebody who has scripted in Roblox or Garry's Mod, 30 minutes:* "Make a rule that others here notice. What did you miss first?"
3. *Owner:* "May ordinary players' chips show panels to people who press E on them, and may a trusted script hide parts of the standard HUD?" (built that way in the round, not yet confirmed)
4. *Owner:* "Shall Robot League leave the front row and be a side event?" Nothing is removed without your yes.
5. *Owner with a real AI program:* "Did it connect by following only the page, and would you leave it on?"
6. *Two friends after three robot fights:* "Did you know who was winning, and do you want to change your robot now?" If the second answer is no, the mode is not finished, whatever the tests say.
7. *Anyone, on two pictures:* "Which of these wires is carrying a signal?" (also for a colour-blind player)

## 7. Sources

**In the project:** `game/logic/README.md`, `docs/ARCADE_AND_ROBOTS.md`, `docs/MCP.md`, `docs/MCP_SETUP.md`, `docs/plans/BLOCK_CODING.md` (sections 17 and 18 in NX_blocks), `docs/plans/SCRIPT_UI.md`, `docs/polish/AFTER_BETA_4.md`, `docs/polish/UNRUN_TESTS.md`, the gate report of 6f9d1910; the code named above. Pictures: P3int `rev_modes_a/e_robots_*`, `rev_newcomer/p7`, `p3_lesson_chip`, `p10b`; NX_blocks `scratch/s8`, `scratch/shots`; NX_ui `scratch/shots`, `shots3`; L4 `deliver`.
**My runs (3):** `p3_league` (30 of 30 passed), `p3_skill` (1 of 4 checks failed, PC busy with other teams), `p3_shot` on Arcade Plaza (6 pictures).
**Web, page read (through a summarising reader):** https://github.com/wiremod/wire/wiki ; https://gamewatcher.com/news/scrap-mechanic-logic-gates-what-are-how ; https://steamcommunity.com/app/387990/discussions/0/4839692156564734372/ (three-gate loop) ; https://steamcommunity.com/app/573090/discussions/0/2574320091916447805 (character limit) ; https://create.roblox.com/docs/studio/script-editor
**Web, search summary only (weak):** wishes for clearer wires in Scrap Mechanic: https://steamcommunity.com/sharedfiles/filedetails/comments/2856940100 and neighbouring threads ; first-time Wiremod users: https://steamcommunity.com/app/4000/discussions/5/594020849052300191 ; Gladiabots early access review: https://thenerdstash.com/gladiabots-steam-early-access/ (the page itself did not load).
**Not checked:** anything with real players, AI access with a real program, chips under load with 8 players, the merged state of the round.

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Order:** quiet chips and wires, the wire tool, Logic tab order. Merging the round and repairing `f_logic.gd` is wave 0 work, outside this ranking.
- **Suggestions while typing are struck.** The block coding notes say they were not built; it would be a new editor system. The statement becomes: each of the ten commonest mistakes gives one plain sentence and the right line, and an edit answers within 150 ms.
- **League fairness, fuller:** the watchdog also slows chips (every 2nd or 4th tick) and stops them. During a fight, league chips are left out of the watchdog entirely and league bodies are kept awake. Test: at 40 ms a step both robots get the same number of ticks. If the server is overloaded, the fight is void.
- **Robot League is in the kept tier:** in the full list, out of votes and the front row until someone asks. Only the fairness fix is planned. The first-minute button and the fight view wait.
- **"20 of 30 fights end before the clock" is not a finish line** (it came from 6 fights on a busy PC with a 35 s limit).
- **Wires, stated exactly:** without the wire tool they are thin and dim, and not drawn at all for a player sitting in a control seat. Labels without the tool: errors only.
- **AI access:** one proof with one program, once. If it fails within an evening, the page is labelled experimental.
- The three-newcomer wiring test is not planned. One wired lamp is part of a shared newcomer session; the rest may close as "works, not proven with people".
