# Wave 8, team hold: Barricade and Flood (branch agent/pol2_hold, ports 34500-34514, no new message ids)

Files touched: `modes/barricade.gd`, `modes/z_ui.gd`, `modes/z_view.gd`, `flood/flood_mode.gd`, `flood/flood_hud.gd`, `flood/sea_level.gd`, `flood/tide_mark.gdshader` (new), `maps/town.gd`, `ui/tag_cover.gd` (the name tags).
Tests and tools: `tests/pl2h_hold.gd` (new), `tests/pl2h_net.gd` + `.sh` (new, remote client with the interface), `tests/pl2h_shots.gd` (new, pictures), `tests/p2_flood.gd`, `tests/z_barricade_round.gd` (both repaired, see below).
Pictures (gitignored): `deliver/hold/` (before from `PL1i/deliver/polish_after1`, numbered pairs).

## The known faults, with their true cause

| Fault | Cause | Fix |
|---|---|---|
| Big dark oval over the top of the picture at the start of Barricade on Town | It is a **name tag**. `Label3D` tags are billboards at a fixed world size with an outline of 14: a player standing in the camera (two fake players spawned within a metre of the local player, the Beacon ring was random) puts a tag a few centimetres from the lens, and its outline fills the screen (the letters "Ada" are inside the oval in the before picture). Not a lamp and not the Beacon pad | `TagCover` (10 Hz, every mode): a tag within 2.2 m of the camera fades out (`NEAR`), the existing fade does the rest. Barricade's `pick_spawn` now takes the spot of twelve on the ring that is farthest from everybody standing (at least 4 m is enough; the ring grows by 0.3 m per try when crowded). Flood: crew mates on one raft are spread 0.7 m apart instead of stacked |
| `l5_barricade` "NO PATH" from all four gates | **The game was wrong**, the test right. Town has no `"beacon"` or `"gates"` points, so Barricade took the middle of the map and `_stand_y` climbed to y 20: the top of the lamp pillar in the pool (4 m up, 4 nodes of walkable ground, no way up). The gates were the fallback corners at the same wrong y. Zombies spawned on the ground and could not reach the Beacon at all; the old `z_barricade_round` only passed because bots shot zombies that stood still | `maps/town.gd` gives `"beacon"` (64.5, 16, 57.5: open ground north of the pool) and `"gates"` at the four crossroads (38 to 48 m from the Beacon, like the tuned ring of 46). `l5_barricade`: PASS, all four gates have a path |
| `p2_flood`: "before the storm stage standing on land is safe" (failed about every other run; health 94 or 96) | **The game had two real faults, and the test hit them by chance.** (1) A player who had been under water kept taking "drowned" damage after he reached the surface until the air counter, which falls four times as fast, dropped under 14 s: `if float(_air) > AIR_SECONDS` did not ask whether he was still under (94 = one tick of 6). (2) The same for the storm: `_land > LAND_GRACE` was checked without asking whether he stood on dry land, so after a player steps from the island onto a raft the counter (still above 5 s, falling 2 per second) goes on striking him with 4 damage every half second, up to several seconds (96 = one tick of 4). The test sets the counters by hand and the damage tick depends on the clock's half second, hence the flicker. I found both with a temporary print in `Combat.damage` (`drowned`, `the storm`, `drone`), reverted | game: `under and ...` and `dry and ...` (two words in `flood_mode.gd`); test: clear `_air`, `_cold`, `_land` before the check and print stage, health and phase in its message. two runs after both fixes: PASS (52 checks); before the second fix one of two runs failed |
| Barricade `end` / `end_later` pictures show no result panel | **The picture script**, not the game: `RoundMode.time_up()` of Barricade is `pass` (waves end the match through `_finish`). The panel, "You win" and the vote are fine (`deliver/hold/03_barricade_end_after.png`) | `pl2h_shots.gd` ends the round with `_finish(win, "")` |
| `e_mode_round --mode=barricade` "stalls" | Its fake managers have no weapons (`push_ammo` on Nil): it never was a Barricade test. `z_barricade_round` is the real full match | not changed; use `z_barricade_round` |

## What was built

**Barricade** (one-sentence rule is the shared rule card; goal findable in five seconds because the Beacon has a goal diamond and the gates are marked)
- **Where they come from.** The gates of wave 1 are picked when the build phase starts (`build_started`, `next_gates`; `_begin_wave` keeps them) and everybody sees them while building: a card "BUILD / Wave 1 comes from gate 1, 4: wall them off" with the danger mark, amber gate lights in the world, and **gate marks on the screen** (`ZUi.GateMarks`: a red triangle on the gate while zombies come through it, a hollow one for the coming gates, "Gate 4  44 m"; off screen or behind you the mark sits at the edge of the middle of the view towards the gate). Later waves: red while active; the Scout still sees the next gates early (role perk unchanged; only wave 1 is open to all, say so if you disagree).
- **World markers in the Marks language** (`ZView`): a goal diamond over "BEACON", a danger triangle over every lit gate.
- **Words.** "Here they come!" at the end of building (was "Fight!"), no second "Wave 1" announcement after it, "Final wave" instead of "Wave 10".
- **The last seconds.** Beacon under 25 %: the bar blinks (still red with the word LOW when motion is reduced), a tick every 2 s, once the line "The Beacon is nearly gone". Three zombies left: "Last 3: hunt them down" (once per wave).
- **Store and roles.** A dark scrim behind both (they were see-through over the world); the store's first line mentions that walls and traps (Build tab) go where the crosshair was; the team list header says "Team: health and coins" (the bar is health, the number coins).
- **Screen.** The match-length vote moved from the centre column to the right rail (small, stacked; it covered the build card for two minutes). The wallet buttons wrap when the rail is narrow (interface size 150 %: `pl1m_layout` failed there for `right_low`, now passes).

**Flood**
- **Raft is obvious.** Build card (three lines with marks: spawn wood and barrels with the bound key, weld the parts and stand on it, wood floats and metal sinks) replaces the banner objective while building and goes when play starts.
- **The sea is seen and feared.** Warnings in words at your feet (warn slot, danger mark): "The sea is at your feet: get onto your raft", "Cold water wears you down: climb onto a raft", and from stage 5 "The storm strikes dry land: get onto a raft" (the storm damage had no explanation). The next stage is announced in time: the stage line turns amber 10 s before a rise and orange 5 s before, the gauge marks the next level with an amber tick, and the last three seconds are a big number with a tick (as at a round start). Numbers (times, damage, levels) unchanged.
- **Spawns.** Crew mates on a raft are 0.7 m apart (were on one point).
- The sea starts at the valley floor (level 7), so no water is visible before the first rise; since the review round a **tide-line** (amber band at the level of the coming rise, see the review table) shows where it will come, without hiding the view.

## Review round (fixes after the review of the merge)

| Finding | Reproduced | Fix | Test |
|---|---|---|---|
| Flood "The storm strikes dry land" never shown to a remote client | yes: `pl2h_net` on the old line: `me.position=(0,0,0)`, controller `(87.5, 8.0, 65.8)`, the warning stays empty | `FloodHud` asks with the local controller: `lc.seat == null and mode.dry_at(lc.global_position)`; `FloodMode.dry_at(Vector3)` is the old test for a point (`_on_dry_land(p)` calls it). No other use of `Game.me().position` in my files | `tests/pl2h_net.sh [port]`: dedicated server (stage 5 forced), client with the interface (headless, no `--no-ui`): prints `me.position`, controller, and checks the warning text on the screen; failed before, passes after |
| Barricade spawn on the lamp pillar / roofs | yes: `pl2h_hold` with the line removed: 12 of 300 spawns off the Beacon's level | `_ring_spot` skips a candidate whose floor differs by more than 1.2 m from the Beacon | `pl2h_hold` (Town): "nobody spawns on a lamp pillar or a roof": 0 of 300 |
| Lone "BUILD" card in the warm-up | yes (picture of the review) | the card in `setup` shows only when the gates are picked (`_gates_text() != ""`) | `pl2h_hold`: the card is gone with `next = []` and back with the gates; picture `24_barricade_warmup_no_lone_card_after.png` |
| No water seen for 2:50 in Flood | yes | **Tide-line**: `flood/tide_mark.gdshader` on a second plane in `SeaLevel` (`mark_level`, set by `FloodHud`): clear everywhere except an amber band of 0.5 m where the level of the coming rise meets cliffs, rocks, lamp posts and props. Shown while building, before the first rise, and in the last 10 s before every later rise; the stage line while building says "The sea will reach the amber line". Quality Low: no line (the gauge tick and the words stay). No particles, no motion, nothing filled, so the view stays open | pictures `21_flood_build_tidemark_after.png`, `22_flood_start_tidemark_after.png`; not scripted |
| `z_barricade_round --case=loss` 1 of 4 timed out | not reproduced in 4 runs after the spawn fix (59, 65, 68, 72 s). The likely cause is the same fault: defenceless bots that spawned on a roof or the pillar cannot be reached by zombies, so nobody dies and the Beacon holds | the end check prints phase, sub, wave, zombies left, Beacon health and the clock | the test itself |
| "HIGHLIGHT REPLAY" over the "You win" chip | yes (`23_flood_end_replay_label_before_overlap.png`) | `replay/end_view.gd` (not my file, 6 lines): the label goes into the `score` slot of the screen (old fixed position kept when there is no screen) and is freed with the view | picture `23_flood_end_replay_label_after.png`; not scripted |
| Gate marks clamped over other panels | read from the code | `ZUi.GateMarks.place()` (static): the clamp rectangle is now 25-75 % wide and 38-78 % high (under the announcement, over the hint line) | `pl2h_hold`: six points, in front and behind, all inside |

Other runs after these changes: `pl1m_layout` flood and barricade PASS, `p2_flood` PASS (52), `l5_barricade` PASS, `pl2h_hold` PASS on both modes, `p2_flood_net.sh` PASS, `z_barricade_round --case=win` PASS (117 s). Not run again: `pl1m1_rounds`, `pl1u_modes`, `z_net`.

Added lines in files not on my list: `replay/end_view.gd` (above). `ui/screen.gd` untouched (the test reads `_warns`).

Seen and not done: at the start of Barricade the goal diamond over the Beacon sits behind the banner when the player looks straight at the Beacon (`24_barricade_warmup_no_lone_card_after.png`): the spawn pitch is level, a slight downward look would free it (spawn code is `MapUtil.face`, shared).

## Gate items and the tests that answer them

| Item | Test | Printed |
|---|---|---|
| 75 announcements and panels never overlap | `pl1m_layout.gd --mode=barricade --map=town` and `--mode=flood --map=tidewater` (same command as `pl1m_layout.sh`, one mode) | `[pl1m] PASS layout barricade`, `PASS layout flood`; top stack 45 % at interface size 150 % (flood build) |
| 91, 92 start, end, win, lose | `pl1m1_rounds.sh <out> <port> <port> barricade:town` and `flood:tidewater` | `rounds barricade: pass`, `rounds flood: pass` (the end-of-building word is 'Here they come!') |
| 97 meaning not by colour alone | pictures only (gate marks, card marks, "LOW" word, "Gate 4  44 m"); no script | not scripted |
| spawns apart, tag fade, first-wave card, raft card, countdown ticks | `pl2h_hold.gd` (two runs, header of the file) | barricade: 5 players at least 3 m apart (4.0 m over 30 draws), tag 1.00 at 8 m and 0.00 at 0.4 m, wave 1 comes from the announced gates, low Beacon ticks; flood: crew mates 1.5 m, raft card in build and gone in play, three ticks before a rise |
| path from every gate | `l5_barricade.gd` | four lines "path", PASS |
| full match | `z_barricade_round.gd --case=win --map=town` (5 waves, 2 bots, rule scale 0.05) and `--case=loss --rule-scale=0.1` | both PASS; game time 26 to 28 min on Town against 19 on Meadow (zombies walk 40 m), so the test's wall-clock limits are 150 s and 170 s; at 0.05 the wave caps (330 s x 0.05) are shorter than the walk and the loss case cannot happen, hence 0.1 for it |
| flood | `p2_flood.gd` (52 checks), `pl2h_net.sh 34510` (remote client), `p2_flood_net.sh 34508`, `pl1u_modes.gd` (both modes), `z_barricade_rules.gd` cases store, gap, maze, downed, sealed, `z_net.sh` on port 34509 | all pass |

Not run: Last Stand tests (it shares `z_*.gd` names but not the code I changed: `ZUi` and `ZView` are used by `barricade.gd` only; `ZLs*` untouched), the full gate, depth_all, gaps_all.

## Every line changed in files that are not on my list
- `tests/p2_flood.gd`: clear `_air`, `_cold`, `_land` before the dry-land check; message prints stage, health, phase.
- `tests/z_barricade_round.gd`: limits 100 -> 170 s and 90 -> 150 s (Town is a real walk now).
- `ui/tag_cover.gd` is the name tag file (listed). `maps/town.gd` is listed.
- No shared file (gate rules, TODO, baseline, DESIGN) touched.

## What the integrator must watch
- **Town in Prop Hunt, Traitor, Hide and Seek, Brawl** use `points("beacon")`/`("gates")`? No: only Barricade reads them (grep: `modes/barricade.gd` and the maps that define them). Safe.
- The Town Beacon is no longer in the middle of the plaza; players who liked the pillar behind it get the pool in their back. Gates are the crossroads; if the owner wants them at the map edge move the four `Vector2` in `maps/town.gd` (path is checked by `l5_barricade`).
- `ZUi.GateMarks` draws in the layer of `ZUi` (11), over the Hud, clamped to the middle 50 % x 52 % of the screen; it is hidden while the store or roles are open (`ui_modal`). It reads `state.bar.gates` and `next`.
- Tag fade distance 2.2 m is in `TagCover.NEAR`; it applies to teammates too (they were the ones standing in the camera).
- `FloodHud` and `ZUi` now call `_scr.card(...)`/`warn(...)` every frame-cheap (cards only on change: `_card_sig`).
- A "HIGHLIGHT REPLAY" line (`replay/end_view.gd`) is drawn at the top of the screen over the "You win" chip in Flood's end picture (`deliver/hold/10_flood_end_after.png`): not my file, not changed.
- Seen and not done: the physgun fills a quarter of the Flood screen (wave 4); the doubled name tag of the fake player in Last Stand pictures was not looked at; pictures use fake players that stand still, so no fight is pictured with a second human; sound was not listened to (the ticks and the Beacon-low tick are `countdown`, an existing sound).
- Not tested: a round with real humans on a second machine (only the fake-player and network tests above); interface sizes 800x600 at 150 %; the compatibility renderer.
