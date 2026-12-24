# Wave 8, team slip: Slipstream and the three races (branch agent/pol2_slip, ports 34485-34499, one new message id: 691)

Base: 3507985a. Pictures (not committed): `deliver/slip/`, pairs in `deliver/slip/pairs/` and, for the repair pass, `deliver/slip/pairs2/` (arrows before/after, the pad, a high goal). Everything below was run on a busy shared PC: timings of the machine are noisy, the tick counts are not.

## What was built, and how to use it

**Slipstream (`modes/slipstream.gd`, `s_*.gd`, `maps/surf_*.gd`)**
- **The goal on the screen** (`modes/s_goal_mark.gd`, class `GoalMark`, shared with the races): the Goal mark (amber diamond, Marks language) with "Gate 43 m", always on top of the world; at the edge of the screen with a small chevron when the gate is behind a ramp or off to a side; kept inside the middle column so the side panels never hide it and above the speed readout. The last stage says "Finish". A diamond billboard stands over every checkpoint in the world (`SCourseView._diamond`; the gate of the stage has the screen mark, a second diamond over every gate in view would have named the goals of later stages too).
- **The line to follow** (`modes/s_guide.gd`, class `SGuide`, now a screen-space `Control` in the layer of `SClient`, under the goal mark): up to nine arrowheads, each at the screen spot of a point of the path ahead and pointing the way the path goes on the screen, a dark backing so they read on a pale ramp, never smaller than 16 px, none behind the speed digits. (Repair, review finding: as 3D chevrons 1.2 m over the path they were cut by the walls of the V-chute and seen edge-on, so First Light showed slivers; no depth test and a view-plane shape fixed it. The hint "Follow the arrows" is only shown when the stage has a path.) They are switched off for a stage that has a personal best, so a veteran sees a clean course. Courses without a stored path (a custom course received from a server) show none.
- **Light course.** `assets/models/surf/surf_surface.gdshader`: the base colours were dark slate (black against the daylight sky, no ramp shape readable); now light steel with the same accent rims. Pillars keep their own dark colours.
- **Start is a start.** A high beep (`countdown` at pitch 1.6) and a small pop of the clock when the run leaves the first pad (`SClient.started_at`, Comfort-aware); later stages keep the quiet click. The warm-up of a time trial is capped at 4 s (`WARM_CAP`; the base gave 15 s to the first player of a fresh server).
- **Text.** The pad line names the bound key ("Hold W to roll off: the clock starts at the pad edge"); one extra line for a stage without a personal best ("Follow the arrows. A or D into a wall gains speed", only in the first 12 s of stage 1 without a best); the key hints are four short lines on the pad and one ("R retry stage") while running; after the finish "Shift+R runs it again". Taken away: the HP bar (see below), the "verified" toast of every accepted time (a server record has the server's big message), the second "New personal best" toast (one line: "FINISHED 34.87 new personal best"), the key hints while running, the speed readout behind the result panel.
- **Splits** are measured against the best before this run (`SClient.split_ref`), not against the time just set (it showed "0.00" green for a first time).
- **Speed readout** moved up (235 px above the foot at 1080p) so the stage-time lines of the warning slot no longer print over "m/s". Speed lines are off with reduced motion (they flickered 18 times a second).
- **Session end:** "No finished runs. Furthest: Ada, 3 gates." instead of the bare "No finished runs this session." when somebody got somewhere. Repair: "furthest" is the stage reached (`far` in the runner state, set by the server on a gate or the finish), not the number of gate events: five retries of stage 1 no longer beat a runner on stage 4. The scoreboard score (gate events) is unchanged.

**Races (`race/`, `maps/race_*.gd`)**
- **The builder faces the own cart** (`RaceMode.pick_spawn`, `RaceMapBase.stand()`: 6.5 m from the bay, 4.6 on Switchback where the road starts at z 10). Before, everybody stood on the +z side of the bay looking away from the cart at the next bay. The bench of Switchback moved into the gap between two pads; no tree within 11 m of a bay on Gravel Ring (and none on the Switchback plateau).
- **The build card** says what to do with the keys the player has: "Your cart already drives. Weld parts on it, or pick a chassis (6 to 9). F fires thrusters, E drives. J when you are ready to race (0 of 3 ready)." The banner objective of the build phase is empty (the card says it).
- **Ready key** (`race_ready`, J by default, setting `bind_race_ready`, not in the settings list like `race_reset`; message **691** `RaceMsg.READY`, C->S, rate 4/s): toggles "I am done". When every racer is ready the build clock runs out in `READY_GAP` = 1 s ("To the grid!"); taking it back inside that second gives the clock back. State key `race.ready` (peer ids, only in the build phase). A solo racer waits 1 s instead of 150. A racer who joins while everybody else is ready gives the clock back (`joined` asks `_check_ready` deferred; repair).
- **A car that works is one key away.** The cart in the bay already drives (it did before; nobody was told). Choosing another chassis (6 to 9) while the cart is bare replaces it; with parts welded on it the old refusal stays ("take them off first"). Repair: `rule_can_spawn_prop` only notes the old cart (`_swap_chassis`); it is removed when the new chassis exists (`_swap_after`, on `PropManager.prop_added`, within 2 s), so a click the server refuses afterwards (a player stands there) leaves the builder his cart.
- **The next gate** carries the Goal mark with the distance ("Gate 53 m", "Finish" on the line), only in the play phase. The green pane of the next gate thins out within 19 m of the camera (it was a green wash over 70 % of the screen at the gate).
- **Retry.** A reset inside its cooldown (3 s, unchanged) is answered ("Reset again in 2 s") instead of being dropped; the downhill new run keeps the 3 s as in the base game (repair: it had lost it).
- **Grid rows 8 m apart** (was 5.5): with a full grid the car behind stood in the chase camera of the one in front (its lamps filled the foot of the picture).
- HP bar gone in all four modes (`state()["no_hp"]`, one line in `ui/hud.gd`). "Race: 1 laps" now "Race: 1 lap".

## Gate items and the tests that answer them

| item | test | printed values |
|---|---|---|
| 75 no overlap | `game/tests/pl1m_layout.sh <port> <dir> slipstream racecircuit racedownhill racerelay` (one at a time) | `layout.<mode>.overlaps` = 0 for all four; `top_stack` 0.52 slipstream (at 150 %: the limit is 0.60), 0.39 circuit and downhill, 0.47 relay |
| 91 start, end, win, lose | `game/tests/pl1m_cues.sh <port> <dir> <mode>` | PASS for the four |
| 97 shape as well as colour | `p2s_slip.gd`, pictures | goal mark = diamond over the next gate (screen), the next race gate (screen) and every checkpoint (world); start and finish stay outline/pane |
| retry under 2 s (plan 5.4) | `tests/p2s_slip.gd` (R in Slipstream), `tests/p2_race.gd` (reset key, three versions), `tests/p2_race_net.sh` (real client) | Slipstream: R to 5 m/s after 8 ticks = 0.13 s (to leaving the pad 52 ticks = 0.87 s; walking speed on the pad is capped at 9 m/s); race, server side: 13 physics frames to 2 m/s = 0.22 s; race, a real client over loopback: key to the car at the gate 217 ms, to moving 1034 ms |
| newcomer finishes the first course | `tests/p2s_slip.gd` (default map surf_light, `--newcomer=1`: forward and the mouse only, no strafing) | all 4 stages of First Light in 34.9 s, 0 falls; stage 1 in 8.2 s |
| `a_maps` 38 failures | `tests/a_maps.gd` | 38 -> 2. 36 were the six `surf_*` maps and the **test** was wrong: a Slipstream course floats (no voxel ground, no pickups, drones or cars, the spawn is on the start pad, `SSim` places the runner there). The test now checks the spawn against `course().in_start(0, ...)` and skips pickups, drones and vehicles for `SurfBase`. The other 2 are `machine_zoo` (4 pickups instead of 8, no vehicle points): not ours, the zoo team decides whether the map or the test is wrong |

Repair pass (six review findings, run on a busy PC, one Godot process at a time):

| finding | reproduced by | fixed and checked by |
|---|---|---|
| arrows do not read on First Light | pictures `deliver/slip/pairs2/1..3_arrows_*_before.png` (slivers cut by the chute walls) | `p2s_slip.gd`: "a row of arrows shows on the way (8, then 8)" (`SGuide.shown`), pictures `..._after.png` |
| refused chassis click deletes the cart | read of `_sv_spawn` order; the old predicate removed the cart | `p2_race.gd` (3 versions): predicate alone takes nothing; a click refused for a player in the way leaves the cart; the accepted click still gives exactly one chassis |
| joiner not waited for | `p2_race.gd`: ready, then `joined()` of a second racer | `p2_race.gd`: clock back (14.1 s) after the joiner, ready again and the clock runs out (0.88 s) when he leaves |
| downhill new run lost its 3 s | read: `RaceDownhill._reset_pressed` skipped `_reset_ok` | `p2_race.gd` downhill: a second new run inside 3 s is answered, not started |
| "Furthest" counted gate events | new `tests/p2s_far.gd` (server side, two runners): on the old code it printed "Furthest: Ada, 5 gates." (FAIL) | same test: "Furthest: Bo, 3 gates" (3 checks pass); score of the scoreboard unchanged (Ada 5, Bo 3) |
| goal above the screen behind the clock | `p2s_slip.gd` `_high_goal`, picture `5_goal_high_after.png` | mark at y 422 under the stack (bottom 392; canvas units), diamond and "Gate 81 m" fully visible |

Run after the repairs: `p2s_far.gd` (3 checks), `p2_race.gd` circuit 37, downhill 38 and relay 36 checks, 0 failed, `p2_relay.gd` 10, `p2_race_net.sh` PASSED (retry to moving 934 ms over loopback, noisy), `p2s_slip.gd` PASS (12 pictures, newcomer finishes First Light in 34.9 s, 0 falls, retry to 5 m/s in 8 ticks), `p2s_race.gd` circuit PASS (10 pictures), `s_run.sh full` PASSED (it caught a real error of my first SGuide, drawn once before the driver exists; fixed), `pl1m_layout` slipstream and racecircuit PASS, `pl_comfort.gd` 47 checks, 0 failed. Not run again: `s_run.sh practice` and `anticheat` (four processes), `a_maps.gd`, `pl1m_cues`.

Other tests run and passing before the repairs: `p2_race.gd` for circuit, downhill and relay (35, 35, 34 checks, 0 failed), `p2_race_net.sh`, `s_run.sh full` (server, a runner and a late joiner; new `SPORT=<port>` variable for teams with other ports, and the server's timeout is 22 s over the limit instead of 8: on a busy PC the server was killed before it printed its verdict in 2 of 3 runs), `pl_comfort.gd` (47 checks), `pl1m_layout` and `pl1m_cues` for the four modes. Not run: `s_run.sh practice` and `anticheat` (four processes), `p2_flood`, `s_maps.gd`, `p2s_race.gd` (round with pictures for each race mode), `a_maps.gd`.

New tests: `tests/p2s_slip.gd` (a real Slipstream round with the real interface, the newcomer bot, pictures, the retry numbers, the full run; `scratch`-style command in its header), `tests/p2s_far.gd` (server side: who is "furthest" at the end of a session), `tests/p2s_race.gd` (the same for a race: build start, ready key, grid, lights, driving, reset, end; `--dbg-near=1` lists what hangs near the camera).

## Every line changed outside the team's own files

- `ui/hud.gd`, 1 line (`_hp_panel.visible = ... and not bool(_state.get("no_hp", false))`): a mode can say that nothing can hurt the player. Slipstream and the race modes set it in `state()`.
- `tests/a_maps.gd` (asked for), `tests/s_run.sh` (`SPORT`), `tests/p2_race.gd`, `tests/p2_race_net.gd` (race tests: ours).
- `assets/models/surf/surf_surface.gdshader` (a Slipstream asset).

## What the integrator must watch

- A new `class_name` was added twice (`GoalMark`, `SGuide`): run `./gd import` once after the merge, or the first start prints "Could not find type".
- `RaceMsg.READY = 691`; nothing else uses 690 to 699 (grepped over `game/`).
- `RaceMode.rule_can_spawn_prop` has no side effect any more (repair): the bare cart goes in `_swap_after`, connected to `world.props.prop_added` the first time a chassis is asked for. Nothing outside `race/` changed for this.
- The goal mark of the races sits in its own CanvasLayer (8, under the interface); the Slipstream one is in the layer of `SClient` (9). Neither is above a menu. The mark keeps under the lowest panel of the screen slots banner, score, card and announce (`GoalMark._top_floor`, repair: a goal far above was drawn behind the clock).
- Merge notes for the other team's fixes: the review team may touch `modes/s_*.gd` only through `Comfort` (`pl_comfort.gd` audit): my camera-free additions ask `Comfort.reduced_motion()` (clock pop, speed lines).
- The commit lines say `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>` (the attribution of the session) and not the line the task text gave.

## Not done, seen on the way (outside our files or out of scope)

- "E Get out" stays on the screen at the right edge for the whole race (use prompt of the vehicle team): a driver rarely wants it; a mode hook to hide it would do.
- The first-run toasts "LMB break / RMB place, Q spawn menu, Z undo" appear in any mode when the player has never seen them (seen in Slipstream when hints_done is false): they belong to the Yard. Our scripts set `hints_done`.
- Slipstream: another runner standing on the same pad is not drawn near the camera (existing `heads_clear`), but runners still overlap each other on the pad; there is no collision between runners.
- The finish freezes the runner in the air at the gate (the sim stops). It reads as an end (message, toast, sound, the speed readout goes to 0) but a short fly-through would be nicer.
- `machine_zoo` fails two `a_maps` checks (see above); `tests/b_feel.gd` and others not run here.
- Pictures with fake players do not show the build card of a real second player or the baton (Relay) in motion; the relay baton was checked only by `p2_race.gd` numbers. `p2_relay.gd` (a second, fake runner: the baton goes to the pit lane and the second car is released, 10 checks) passes after the repairs; real teammates were not played.
- Not tested: a real keyboard (the scripts press by the input dictionary), real audio (the start beep, countdown and win sounds are checked as sent, not heard), a weak PC.
