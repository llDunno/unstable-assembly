# Polish baseline: the game before polish, measured

Measured **2026-12-22** on the merged and reviewed game, commit `9fe5a51` (branch `agent/pol0_g` adds only the gate: `tools/polish_gate.sh`, `tools/polish_gate_rules.json`, `game/tests/gate/`; the game itself is untouched and nothing below was fixed). One full run of `tools/polish_gate.sh`, 702 s, on the development PC. That PC is shared: other programs were running during the measurement. The run used its own data folder (`APPDATA` pointing into `scratch/gate`); the newest file time of the real player folder was the same before and after (only file times were compared, nothing was opened).

This is the "before" number. Accuracy was preferred over a high score: an item counts as passed only when a script measured it.

## The number

- **Sure passes: 14 of 100. Range 14 to 77.** 23 items fail for certain, 35 need a person (pictures, listening, judgement), 28 have no script yet.
- **A items not passed: 28 of 33** (10 fail for certain: 3, 6, 10, 11, 15, 57, 64, 65, 83, 95; 18 undecided). The plan expected nine essential items open for certain (12, 43, 57, 64, 65, 73, 75, 83, 95); the gate confirms 57, 64, 65, 83 and 95 by measurement, cannot yet decide 12, 43, 73 and 75, and adds 3, 6, 10, 11 and 15 as failed.
- **Beta bar (every A item and 70 points): not met** (A items fail; even the top of the range needs every undecided item to pass).
- The plan's estimate was 38 to 67, "most likely near 50". The floor here is lower because the plan counted unmeasured items it thought were fine ("inferred yes") and this gate does not. The ceiling is higher than the plan's because 63 items are still undecided.

Where the measurement disagrees with the plan's appendix A:

| Item | Plan said | Measured |
|---|---|---|
| 1, 2 | inferred yes | pass by median: every tested primary and secondary action answers within 1 frame (0 for letting go); spawning a prop takes 2 (its sound comes from the server) |
| 40 | checked yes | pass by median (2 frames without delay, 8 with 100 ms); the worst trial is slower |
| 50 | inferred yes, "no longer zeroes it" | **fail**: `LocalController.set_noclip` sets `velocity = Vector3.ZERO` when flight starts (`player/local_controller.gd:118`); running at 8 m/s keeps 0 % |
| 37 | `rotate` is never played | `rotate` is played by the blueprint handler (`share_builds/blueprint_handler.gd:131`) and the arcade rules; rotating a prop with R is still silent |
| 64 | unused names, "at least `rotate`" | one orphan group left: the 24 `mat/*_step_*.wav` files (`MatSound` kind `step`) are never played; the four names the plan feared (`physgun_grab`, `physgun_release`, `punt`, `unfreeze`) are played through `props.fx(...)` and the client's generic `Sfx.play(d[0])` |
| 83 | no | confirmed: a flying prop moves in 42 % of the drawn frames at 144 frames per second (the 60 Hz physics rate) |

## After wave A (wave 0 and wave A merged, same gate, 2026-12-22)

Commit `a9bdd0b` plus the port change of the gate. Full report: `docs/polish/GATE_AFTER_WAVE_A.md`.

- **Sure passes: 19 of 100 (was 14). Range 19 to 82 (was 14 to 77).** 18 fail, 35 need a person, 28 not measured. A items not passed: 26 (was 28); 8 fail for certain (was 10).
- Newly passed: 57 shake is noise (lag-1 correlation 0.85, was about 0), 95 comfort settings, 98 Low drops effect lights (0 lights, particles 31 to 38 % of High), 100 node count back to the baseline (worst +4 to +6), and 66 master never clips (peak exactly 0 dB, was +0.2 dB; nothing in wave A aimed at it, so treat it as chance, Dummy audio driver). Nothing that passed before fails now.
- Still failing for certain: 3, 6, 10, 11, 15, 64, 65, 83 (reload, spawn a prop, the tool matrix, the sound table and mirrors: faults 1, 2, 6, 12 and 16 below). Not measured and wanted by wave 1: 12, 20 to 22, 34, 43, 49, 82, 89, 96; 97 and others need a person.
- Faults of the list below that are gone: 11 (noise shake), 15 (comfort settings), and the lights part of 17. Particles are still over the budget (High 674 to 828, Medium 498 to 608, Low 253 to 256 over two runs; before 736, 451, 181), decals 48 to 50.
- **Hitches** were the one thing that moved by chance: the first full run had 78.5 ms in minute 1 of run 1 (over the 75 ms budget) and 27.0 ms in run 2; the same two runs repeated alone gave 20.1 and 10.6, then 19.9 and 15.5 ms (about 420 frames per second, no frame over 75 ms). Treat the start-up hitch as unseparated from the load of the PC, as before.
- Response numbers did not change (reload 5 frames, spawn a prop 8 frames at 100 ms): no wave A work touched them.

## After polish wave 1 (the nine branches of the first big wave merged, same gate, 2026-12-23)

Branch `agent/pol1_int`. Full report: `docs/polish/GATE_AFTER_WAVE_1.md`. Two runs of the gate on the merged tree (a full one and one that measured resp0, rounds and cues again after two fixes of the integration); the report is the second.

- **Sure passes: 55 of 100 (was 19). Range 55 to 95 (was 19 to 82).** 5 fail, 21 need a person, 19 are not measured by any script. A items not passed: 17 (4 fail for certain: 6, 10, 11, 15; 13 undecided), was 26. B items failed for certain: 1 (100), was 8. No item passes less than after wave A.
- **36 items newly pass:** 3 (reload 0 to 4 frames, median 0), 7 (clicks in the last 0.15 s of a cooldown are kept), 12 (a reason for every refusal), 19 (aimed holds: the barrel along the view within 2 degrees), 24 (physgun hum), 37 (prop rotate has a sound), 41 (kill differs from hit), 45 (no identical shot sound twice), 49 and 50 (flight), 52 and 53 (landings), 56, 59, 62, 63, 64 and 65 (sound table, every action answers), 67, 68, 69, 70, 73 to 81 (the interface layer: panel transitions, buttons, announcements, hotbar, numbers, hint, contrast, tooltips, scale), 83 (mirrors at render rate: moved in 100 % of the frames, error 1.1 cm at the 95th percentile, was 11 cm), 90, 91, 92 (cues of the rounds: 10 modes in `rounds`, 21 in `cues`), 93.
- **Still failing for certain:** 6 (spawn a prop at 100 ms: 8 frames), 10 and 11 and 15 (the tool matrix: 26 silent cells, 6 different answers to a click at the sky, belt has no hand), 100 (node count +14 at High after the storm, limit 10; wave A had +4 to +6). Reload (3) passes at 0 to 4 frames, but at 100 ms it is 5.
- **Effects** (wave 4 is not in this merge): High 738 particles (budget 400), 3 lights, 50 decals (48); Medium 545 and 49; Low 206 particles, no lights. Same order as before wave 1.
- **Hitches:** minute 1 of run 1 had 71.7 ms (budget 75), run 2 27.3; minute 2 about 11.5 ms. The first-minute hitch is the one number that moves by chance on this shared PC (see wave A).
- Not measured here, needs the owner: the sound (every sound is judged by numbers, nobody listened), the look of the new light, the dressing, the bodies and the interface in play.

## Faults found (listed, not fixed)

Each has its evidence in the tables below. Game code was not changed.

1. **Reload with the blaster (R)** shows no change for 5 frames (median, worst 10) and plays no sound (`combat/weapons.gd` `request_reload`). Over the 3-frame budget.
2. **Spawn a prop (LMB)**: first sound only after the server answers: 2 frames without delay (in one of four trials nothing within 24 frames), 8 frames with 100 ms of delay. The ghost is the only local answer.
3. **Use (E) on a chair**: 4 frames until anything changes, no sound.
4. **Rotate the prop ghost (R)**: no change of hand, crosshair or sound at all.
5. **Physgun hum**: no sound loop is alive while a prop is held (item 24). Physgun release: its sound arrives only after the server (11 frames with 100 ms delay).
6. **Tools do not answer alike**: 26 of 117 cases (13 tools x LMB, RMB, R x prop, block, sky) lack a hand reaction or a sound; "nothing there" gives 6 different answers among 13 tools; the conveyor-belt tool never reacts at all, the fire starter answers with the error sound and no hand motion, the water bucket with the error sound, and cancelling a weld (R after the first click) is silent.
7. **Gun shots repeat exactly**: for blaster, repeater, shotgun, smg, rifle, marksman, launcher and grenade the same sound file at the same pitch and volume plays every shot (only melee varies).
8. **Hit and kill are the same**: same sound, same marker shape (188 pixels), only the colour differs (`combat/hit_marker.gd`).
9. **Flight start zeroes the speed** (see the table above).
10. **Falls**: a 0.6 m and a 1.5 m fall are silent (the land sound needs 9 m/s, `player/local_controller.gd:303`); a 6 m fall sounds but the camera does not dip at all (0.0 cm).
11. **Camera shake is random per frame** (`player/local_controller.gd:443`, `randf_range`): lag-1 correlation -0.03 at 240 frames per second.
12. **Other players' props** are drawn only on physics ticks (item 83).
13. **Music never ducks** under a stinger, and the master bus peaked at +0.2 dB (above full scale) in the effect storm at High (measured with the Dummy audio driver).
14. **Clicks are not buffered**: a second blaster click 0.10 s before the gun is ready is lost.
15. **Comfort settings**: there is no bob setting and no reduced-motion setting (shake and flash exist).
16. **Sound table**: `Sfx.play("horn")` in `modes/v4_truck_view.gd:29` names a sound that is not in `Sfx.MAP` (silent); the 24 material step files are never played (footsteps use the code-made `Synth.step`); `ambience.ogg`, `break.ogg`, `enemy_attack.ogg`, `enemy_destroy.ogg`, `enemy_hurt.ogg`, `engine-motorcycle.ogg`, `fall.ogg` and `jump.ogg` in `assets/sounds` are mentioned nowhere; `physgun_hum.wav` exists but is not started while holding.
17. **Effect caps**: a storm of 10 explosions or impacts per second peaks at **736 live particles at High and 451 at Medium** (budget about 400), **49 decals** (budget 48), and still raises **3 effect lights at Low** (item 98: Low is meant to drop effect lights; `combat/fx.gd` `_flash` ignores the quality level).
18. **Hitches depend on how busy the PC is and on the first seconds**: in the final run the longest frame of every minute was 11 to 22 ms (about 400 frames per second); in an earlier full run, while the shared PC was busy (127 frames per second), minute 1 had frames of 178, 149 and 148 ms, all in the first 25 s (first blocks placed, first props thrown); with the shader cache emptied (`--cold-cache`) the longest was 60 ms. Table at the end of the next section.
19. **Held-prop handling** (items 20, 21, 22, 27) and `int_fly.gd` (item 49) already have tests in `game/tests/` but are not part of the gate yet.

## What the gate does and does not decide

- **Response**: a real client and a real dedicated server over loopback; each action is pressed with an input-map event on frame F and sampled after every drawn frame at a 60 frames per second cap. Hand = every transform and visibility under the camera; crosshair = the interface pixels 120 x 120 around the centre (the 3D world is switched off while measuring); sound = an audio player that starts. The pretended delay waits half of it in every server handler and half in every client handler (and is quantised by the frame timers: about 2 frames more). It measures what the game adds, not mouse, graphics driver or monitor.
- **Place a block** and **let go with the physgun** are counted from the button coming up (that is when the game answers).
- **Hitches**: a scripted player (walk and sprint, build and break, throw props with the physgun, shoot and explode) in 10 s rounds, graphics Medium, no VSync; the first 10 s ignored. Two runs of 130 s; the spread between runs is in the table. The machine ran 400 frames per second on average, so 75 ms is far above a normal frame. Hitches while aiming or jumping were not separated.
- **Not decided by a script yet** (35 need a person: pictures, listening, judgement; 28 not measured): see the last table; the reason is in each row.
- Choices a reader may want to change are in `tools/polish_gate_rules.json`: thresholds such as 3 frames, the camera dip of 3 cm (the design asks about 5 cm), the shake correlation of 0.5, the hit-marker budget (round trip plus 50 ms in frames, plus 3 frames of harness slack).

## Hitch runs made while building the gate (the spread)

The hitch measurement moved a lot between runs because the PC is shared. Same scripted run every time (10 s warm-up ignored, graphics Medium):

| Run | Frames per second on average | Longest frame, minute 1 | Longest frame, minute 2 | Frames over 75 ms |
|---|---|---|---|---|
| Full gate, earlier, PC busy, run 1 | 127 | 177.8 ms (toys, 22 s) | 39.8 ms | 4 |
| Full gate, earlier, PC busy, run 2 | 128 | 59.2 ms | 35.5 ms | 0 |
| Quick mode, earlier (40 s, one 30 s window) | 390 | 82.9 ms (build, 16 s) | none | 2 |
| **Final full gate, run 1 (the report below)** | 408 | 19.2 ms | 16.0 ms | 0 |
| **Final full gate, run 2 (the report below)** | 397 | 22.4 ms | 11.5 ms | 0 |
| `--cold-cache`, run 1 (shader cache emptied) | 415 | 59.8 ms (build, 16 s) | 11.9 ms | 0 |
| `--cold-cache`, run 2 | 388 | 22.0 ms | 21.7 ms | 0 |

Reading: the 75 ms budget holds in quiet warm runs and was broken twice, in a busy-PC run and in a short quick run, always in the first 25 s of the run (first blocks placed, props thrown). The cause (shader and pipeline caches, chunk meshing, or other programs) was not separated. A new player's first launch is the cold case.

---

# Gate report of this run

Run: 2026-12-22, commit `9fe5a51+changes`, mode `full`, took 702 s. Game version of the rules: `tools/polish_gate_rules.json`.

## Score (100 items, one point each)

**Sure passes: 14. Range: 14 to 77 of 100** (23 fail, 35 need a person, 28 not measured by any script yet). Items that need a person or are not measured are never counted as passed; the top of the range assumes every one of them passes.

Beta bar: every A item and 70 points. A items not passed: **28** (10 failed for certain, 18 undecided). Release bar: every A and B item and 90 points; B items failed for certain: 11.

| Section | Items | Pass | Not pass |
|---|---|---|---|
| A | 9 | 5 | 4 |
| B | 10 | 0 | 10 |
| C | 10 | 1 | 9 |
| D | 9 | 1 | 8 |
| E | 9 | 2 | 7 |
| F | 9 | 2 | 7 |
| G | 7 | 2 | 5 |
| H | 9 | 1 | 8 |
| I | 9 | 0 | 9 |
| J | 7 | 0 | 7 |
| K | 6 | 0 | 6 |
| L | 6 | 0 | 6 |

## Open A items

| # | Item | Verdict | Evidence |
|---|---|---|---|
| 3 | Reload reacts locally within 3 frames | fail | 1 value of response.lag0.reload.*.first_med, worst first_med = 5 (needs <= 3); failing: response.lag0.reload.reload_gun.first_med=5 (tested: R with the blaster; median of the trials (the worst trial is in the response tables)) |
| 6 | No handler waits for the server before first feedback | fail | 8 values of response.lag100.primary.*.first_med, worst first_med = 8 (needs <= 3); failing: response.lag100.primary.spawn_prop.first_med=8; 1 value of response.lag100.secondary.*.first_med, worst first_med = 1 (needs <= 3); 1 value of response.lag100.reload.*.first_med, worst first_med = 5 (needs <= 3); failing: response.lag100.reload.reload_gun.first_med=5 (run with 100 ms pretended round trip; median of the trials (the worst trial is in the response tables)) |
| 10 | Every tool x {LMB, RMB, R} x {prop, block, sky} gives hand and sound | fail | matrix.cells_missing = 26 (needs == 0) (13 tools x 3 buttons x prop, block, sky; hand and sound both must answer) |
| 11 | "Nothing there" is identical across tools | fail | matrix.nothing_signatures = 6 (needs == 1) (one answer in hand, crosshair and sound for LMB at the sky across all tools) |
| 12 | "Not allowed" shows a reason | not measured | needs a client with the interface to read the text shown after a refused click; plan: N tools: `tool_server.gd:439` gives ring and sound only. Blocks and props do show text (`ui/refusals.gd`) |
| 15 | Tool viewmodel moves on click (LMB on a prop, every tool) | fail | 13 values of matrix.*.lmb.prop.hand, worst hand = 1 (needs == 1); failing: matrix.belt.lmb.prop.hand=0 |
| 20 | Holder sees the prop within 0.15 m of the aim ray in a 90 degrees/s sweep at 100 ms ping | not measured | held-prop test (tests/b_hold.gd) not part of the gate yet; plan: y `tools_game/hold_predict.gd`; `tests/b_feel_net.gd` exists |
| 21 | No held-prop jump over 0.3 m per frame | not measured | held-prop test (tests/b_hold.gd) not part of the gate yet; plan: y same |
| 23 | LMB at nothing draws a beam | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y short pulse `tool_feedback.gd:139`, repeats while held `:249` |
| 28 | Punt has kick, sound, cooldown cue | needs a person | kick and sound are measured (punt row); the cooldown cue is a judgement; plan: y `tool_feedback.gd:120-143`; the cooldown cue is only "no reaction" |
| 30 | Ghost of the held block in the place cell | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `voxel/block_cursor.gd`, picture `V2/deliver/v2_plan_empty.png` |
| 31 | Outline readable on darkest and lightest block | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y needs two pictures |
| 32 | Invalid placement differs by shape | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y grey and hatched, `block_cursor.gd:4` |
| 34 | Server denial is never silent | not measured | refused edits are not scripted yet; plan: Y `voxel/voxel_world.gd:369`, `ui/refusals.gd` |
| 43 | Firing while reloading or forbidden gives a standard answer | not measured | a refused shot (reloading or forbidden) is not scripted yet; plan: N silent returns `weapons.gd:137-141` |
| 49 | Leaving flight at speed causes no correction | not measured | int_fly.gd runs windowed and is not part of the gate yet; plan: y TODO "FIXED" |
| 57 | Shake is noise-based (smooth in time) | fail | probe.shake_autocorr = -0.03 (needs >= 0.5) (lag-1 correlation of the camera tilt at 240 frames per second; random per frame is about 0) |
| 64 | Every sound name defined is played somewhere | fail | sounds.orphans_defined = 1 (needs == 0) (orphans are listed in the sound table below) |
| 65 | Every action has a sound, every sound played exists | fail | sounds.played_missing = 1 (needs == 0); response.lag0.other.jump.sound_med = 1 (needs < 999); response.lag0.secondary.place_block.sound_med = 1 (needs < 999); response.lag0.primary.break_block.sound_med = 1 (needs < 999); response.lag0.primary.grab.sound_med = 2 (needs < 999); response.lag0.primary.release.sound_med = 2 (needs < 999); response.lag0.primary.punt.sound_med = 1 (needs < 999); response.lag0.primary.weld_first.sound_med = 1 (needs < 999); response.lag0.primary.spawn_prop.sound_med = 2 (needs < 999); response.lag0.other.rotate_prop.sound_med = 999 (needs < 999); response.lag0.primary.fire.sound_med = 1 (needs < 999); response.lag0.reload.reload_gun.sound_med = 999 (needs < 999); response.lag0.primary.hit.sound_med = 1 (needs < 999); response.lag0.other.use.sound_med = 999 (needs < 999); response.lag0.other.hotbar.sound_med = 999 (needs < 999) (no name is played that does not exist, and each tested action makes a sound) |
| 73 | Every panel has a 60 to 200 ms transition | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N only toasts, notices and the announcement tween |
| 74 | Buttons show hover, press, disabled | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y theme styles and sounds (`ui/ui_kit.gd:32`); no press motion |
| 75 | Announcements never overlap | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N pictures: `.tools/z_sheet.png`, `V5/deliver/v5_heist_attack_hud.png`, `v5_telephone_build_hud.png`, `v5_timeloop_hud_bridges.png`, `V3/deliver/shot_v3_spot_study.png` |
| 82 | Own blocks, shots and held prop are predicted | not measured | no script yet; plan: Y `hold_predict.gd`, block prediction, local shots |
| 83 | Mirrors move at render rate | fail | probe.mirror_changed_share = 0.42 (needs >= 0.9) (share of drawn frames (over 90 per second) in which a flying prop moved) |
| 89 | Loading over 1 s shows progress; cancel works | not measured | no script yet; plan: Y `ui/loading_screen.gd` |
| 95 | Settings for shake, flash, bob, reduced motion | fail | static.comfort_shake = 1 (needs == 1); static.comfort_flash = 1 (needs == 1); static.comfort_bob = 0 (needs == 1); static.comfort_reduced_motion = 0 (needs == 1) (settings keys found in the comfort and settings code) |
| 96 | No full-screen flash over 3 per second | not measured | no script yet |
| 97 | No meaning by colour alone | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n ghost and ring use shape; kill marker and team scores use colour |

## Budgets (plan 5.4)

### Response: frames from the input event to the first change of hand, crosshair or sound (budget 3 frames at 60 per second)

| Action | No delay (worst of the trials) | 100 ms pretended delay | Budget | Confirmed by the server, median (none / 100 ms) |
|---|---|---|---|---|
| hotbar | 1 | 1 | ok / ok |  |
| jump | 1 | 1 | ok / ok |  |
| look | 1 | 1 | ok / ok |  |
| rotate_prop | - | - | over / over |  |
| use | 4 | 4 | over / over |  |
| wheel | 4 | n/a | over / - |  |
| break_block | 1 | 1 | ok / ok |  |
| fire | 1 | 1 | ok / ok |  |
| grab | 1 | 1 | ok / ok |  |
| hit | 1 | 1 | ok / ok | 2 / 8 |
| punt | 1 | 1 | ok / ok |  |
| release | 0 | 0 | ok / ok |  |
| spawn_prop | - | 10 | over / over | 2 / 8 |
| weld_first | 1 | 1 | ok / ok |  |
| reload_gun | 10 | 6 | over / over |  |
| place_block | 1 | 1 | ok / ok |  |

Actions over budget: 5 without delay, 4 with 100 ms delay. '-' = no reaction seen in the window. Server-confirmed things (spawn a prop, hit marker, use a chair) cannot beat the round trip; they are listed for the record.

### Hitches: longest frame of each minute (budget 75 ms, first 10 s ignored)

| Run | Minute | Longest frame, ms | Budget |
|---|---|---|---|
| 1 | 1 | 19.2 | ok |
| 1 | 2 | 16.0 | ok |
| 2 | 1 | 22.4 | ok |
| 2 | 2 | 11.5 | ok |

Minute 1 over 2 runs: 19.2 to 22.4 ms (spread 3.2 ms).

Minute 2 over 2 runs: 11.5 to 16.0 ms (spread 4.5 ms).

Run 1: 408 frames/s on average (Medium, scripted busy play), 99th percentile frame 3.6 ms, frames over 75 ms: 0.

Run 2: 397 frames/s on average (Medium, scripted busy play), 99th percentile frame 3.7 ms, frames over 75 ms: 0.


### Response with 0 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Step, jump, land (jump key) | press | 4 | 1 / 1 | 3 | - | 1 jump_a.ogg, jump_c.ogg, jump_b.ogg | 0.00 |
| Place a block (RMB up) | release | 4 | 1 / 1 | 1 | - | 1 wood_hit_2.wav, wood_hit_3.wav | 0.00 |
| Break a block (LMB) | press | 4 | 1 / 1 | 1 | - | 1 wood_break_2.wav, wood_break_3.wav, wood_break_1.wav | 0.00 |
| Grab with the physgun (LMB) | press | 4 | 1 / 1 | 1 | 1 | 2 physgun_grab.wav, physgun_release.wav, (generated) | 0.01 |
| Let go of a held prop (LMB up) | release | 4 | 0 / 0 | - | 0 | 2 physgun_release.wav | 0.00 |
| Punt with the gravity gun (LMB) | press | 4 | 1 / 1 | 1 | 1 | 1 click.wav, punt.wav, (generated) | 0.00 |
| Weld tool, first click (LMB) | press | 4 | 1 / 1 | 1 | 1 | 1 toggle.ogg, click.wav | 0.00 |
| Spawn a prop (LMB) | press | 4 | 2 / - | - | - | 2 spawn.wav | 0.00 |
| Rotate the prop ghost (R) | press | 4 | - / - | - | - | -  | 0.00 |
| Fire a gun (LMB, blaster, into the sky) | press | 4 | 1 / 1 | 1 | - | 1 blaster.ogg | 0.00 |
| Reload the gun (R, blaster) | press | 4 | 5 / 10 | 5 | - | -  | 0.00 |
| Shoot a target (hit confirmed by the server) | press | 4 | 1 / 1 | 1 | 2 | 1 blaster.ogg, dirt_hit_3.wav, hit.wav | 0.00 |
| Use (E) on a chair | press | 4 | 4 / 4 | 4 | - | -  | 0.00 |
| Mouse look (mouse motion) | press | 4 | 1 / 1 | 1 | - | -  | 0.00 |
| Hotbar switch (key 2) | press | 4 | 1 / 1 | 1 | - | -  | 0.00 |
| Physgun wheel while holding (wheel up) | press | 3 | 4 / 4 | 4 | - | -  | 0.00 |

#### Every weapon, one shot at the sky (items 39, 45): frames until hand, sound and effect (light, particles, tracer); shots whose sound repeated the last one exactly (name, pitch, volume)

| Weapon | Hand | Sound | Effect | Repeats |
|---|---|---|---|---|
| blaster | 1 | 1 | 1 | 2 of 2 |
| repeater | 1 | 1 | 1 | 2 of 2 |
| shotgun | 1 | 1 | 1 | 2 of 2 |
| smg | 1 | 1 | 1 | 2 of 2 |
| rifle | 1 | 1 | 1 | 2 of 2 |
| marksman | 1 | 1 | 1 | 2 of 2 |
| launcher | 1 | 1 | 2 | 2 of 2 |
| grenade | 1 | 1 | 1 | 2 of 2 |
| knife | 1 | 1 | - | 0 of 2 |
| bat | 1 | 1 | - | 0 of 2 |
| axe | 1 | 1 | - | 0 of 2 |

Sound loops alive while holding a prop: 

Falls (items 52, 53; camera at rest moves by up to 0.0 cm on its own): 0.8 m: sound no, camera dip 0.0 cm; 1.6 m: sound no, camera dip 0.0 cm; 6.0 m: sound yes, camera dip 0.0 cm

#### Tool matrix (items 10, 11, 17): 117 cells, hand and sound both answered in 91

Cells without both (first 40 of 26): physgun r on prop ( no sound); gravgun r on block ( no sound); weld r on block ( no sound); axis r on prop ( no sound); thruster r on sky ( no sound); remover rmb on block ( no sound); wire rmb on prop ( no sound); bucket r on prop (no hand, no sound); bucket r on block (no hand, no sound); bucket r on sky (no hand, no sound); flint lmb on sky (no hand); flint rmb on prop ( no sound); flint rmb on block ( no sound); flint r on prop (no hand, no sound); flint r on block (no hand, no sound); flint r on sky (no hand, no sound); belt lmb on prop (no hand, no sound); belt lmb on block (no hand, no sound); belt lmb on sky (no hand, no sound); belt rmb on prop (no hand, no sound); belt rmb on block (no hand, no sound); belt rmb on sky (no hand, no sound); belt r on prop (no hand, no sound); belt r on block (no hand, no sound); belt r on sky (no hand, no sound); seeds r on block ( no sound)

"Nothing there" (LMB at the sky), one line per tool; 6 different answers among 13 tools:

- physgun: hand 1 cross 1 sound (generated),hover.wav
- gravgun: hand 1 cross 1 sound (generated),hover.wav
- weld: hand 1 cross 1 sound (generated),hover.wav
- rope: hand 1 cross 1 sound (generated)
- axis: hand 1 cross 1 sound (generated),hover.wav
- thruster: hand 1 cross 1 sound (generated)
- remover: hand 1 cross 1 sound (generated),hover.wav
- paint: hand 1 cross 1 sound (generated),hover.wav
- wire: hand 1 cross 1 sound hover.wav
- bucket: hand 1 cross 0 sound error.wav
- flint: hand 0 cross 0 sound error.wav
- belt: hand 0 cross 0 sound 
- seeds: hand 1 cross 1 sound (generated),hover.wav


### Response with 100 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Step, jump, land (jump key) | press | 3 | 1 / 1 | 3 | - | 1 jump_b.ogg, jump_a.ogg | 0.00 |
| Place a block (RMB up) | release | 3 | 1 / 1 | 1 | - | 1 wood_hit_2.wav, wood_hit_3.wav | 0.00 |
| Break a block (LMB) | press | 3 | 1 / 1 | 1 | - | 1 plastic_break_1.wav, wood_break_1.wav, wood_break_2.wav | 0.00 |
| Grab with the physgun (LMB) | press | 3 | 1 / 1 | 1 | 1 | 1 click.wav, physgun_grab.wav, physgun_release.wav | 0.01 |
| Let go of a held prop (LMB up) | release | 3 | 0 / 0 | - | 0 | 11 physgun_release.wav | 0.00 |
| Punt with the gravity gun (LMB) | press | 3 | 1 / 1 | 1 | 1 | 1 click.wav, punt.wav, (generated) | 0.00 |
| Weld tool, first click (LMB) | press | 3 | 1 / 1 | 1 | 1 | 1 toggle.ogg, click.wav | 0.00 |
| Spawn a prop (LMB) | press | 3 | 8 / 10 | - | - | 8 spawn.wav, wood_hit_4.wav | 0.00 |
| Rotate the prop ghost (R) | press | 3 | - / - | - | - | -  | 0.01 |
| Fire a gun (LMB, blaster, into the sky) | press | 3 | 1 / 1 | 1 | - | 1 blaster.ogg | 0.00 |
| Reload the gun (R, blaster) | press | 3 | 5 / 6 | 5 | - | -  | 0.00 |
| Shoot a target (hit confirmed by the server) | press | 3 | 1 / 1 | 1 | 9 | 1 blaster.ogg, dirt_hit_2.wav, hit.wav | 0.00 |
| Use (E) on a chair | press | 3 | 4 / 4 | 4 | - | -  | 0.00 |
| Mouse look (mouse motion) | press | 3 | 1 / 1 | 1 | - | -  | 0.00 |
| Hotbar switch (key 2) | press | 3 | 1 / 1 | 1 | - | -  | 0.00 |


Run 1: 120 s measured after the first 10 s, 48981 frames, 408 frames/s on average, 99th percentile 3.6 ms, frames over 75 ms: 0.

| Run | Minute | Seconds | Longest frame, ms | While doing |
|---|---|---|---|---|
| 1 | 1 | 60 | 19.2 | toys |
| 1 | 2 | 60 | 16.0 | shoot |

Run 1, the five longest frames: 19.2 ms at 20 s (toys), 17.2 ms at 20 s (toys), 16.9 ms at 32 s (shoot), 16.0 ms at 72 s (shoot), 13.9 ms at 100 s (toys)



Run 2: 120 s measured after the first 10 s, 47672 frames, 397 frames/s on average, 99th percentile 3.7 ms, frames over 75 ms: 0.

| Run | Minute | Seconds | Longest frame, ms | While doing |
|---|---|---|---|---|
| 2 | 1 | 60 | 22.4 | toys |
| 2 | 2 | 60 | 11.5 | shoot |

Run 2, the five longest frames: 22.4 ms at 20 s (toys), 15.6 ms at 20 s (toys), 14.4 ms at 32 s (shoot), 12.9 ms at 16 s (build), 12.1 ms at 22 s (toys)



### Effect caps (storm of explosions and impacts, 10 per second, around the player)

Budget about 400 particles, 8 effect lights, 48 decals live at once. Peak = the highest count seen in 0.1 s samples. Node change = nodes 5 s after the storm minus nodes before it.

| Level | Peak particles | Peak effect lights | Peak decals | Node change | Frames/s in storm | Worst frame, ms |
|---|---|---|---|---|---|---|
| High | 736 | 4 | 48 | +12 | 298 | 38 |
| Medium | 451 | 3 | 49 | +0 | 443 | 39 |
| Low | 181 | 3 | 49 | +0 | 599 | 38 |


### Sound table (items 64, 65)

Defined names: 65 (Sfx.MAP, NSfx files, MatSound files). Played by a literal call, or a literal handed to a function with fx, sound or play in its name: 63. Only a literal near sound words (not proof): 1. Orphans (defined, never played): **1**. Played but not defined: **1**. MAP entries with a missing file: 0. Calls with a name in a variable (cannot be followed): 8.

Orphans, defined and never played:

| Registry | Name |
|---|---|
| MatSound kind | `step` |

Indirect only (literal in a sound-related line, call not proven):

| Registry | Name | Where |
|---|---|---|
| MatSound | `fire_loop` | props/mat_sound.gd:68 |

Played and not defined:

| Registry | Name | Where |
|---|---|---|
| Sfx | `horn` | modes/v4_truck_view.gd:29 |

Sound files in assets/sounds that no source, data or scene file mentions: `ambience.ogg`, `break.ogg`, `enemy_attack.ogg`, `enemy_destroy.ogg`, `enemy_hurt.ogg`, `engine-motorcycle.ogg`, `fall.ogg`, `jump.ogg`

Dynamic calls (name in a variable; first 12 of 8):

- `combat/weapon_net.gd:324  else: Sfx.play(def.get("sfx", "shoot"), pos)`
- `combat/weapons.gd:166  else: Sfx.play(d.sfx)`
- `combat/weapons.gd:192  else: Sfx.play(d.sfx)`
- `logic/logic_client.gd:96  if Sfx.has_method("play"): Sfx.play(d[1], p.global_position, linear_to_db(clampf(d[2], 0.01, 2.0)))`
- `modes/round_mode.gd:35  Net.on_client(EMsg.SFX, func(d: Array): Sfx.play(d[0], d[1] if d[1] != Vector3.ZERO else null))`
- `props/prop_manager.gd:464  Sfx.play(d[0], pos)`
- `replay/replay_stage.gd:445  if sound: Sfx.play(n, pos)`
- `replay/replay_stage.gd:452  else: Sfx.play(str(def.get("sfx", "shoot")), pos)`


### Probes without a window

- Readings of the code: settings keys found in comfort and settings files: shake 1, flash 1, bob 0, reduced motion 0. Distinct default field-of-view values: 80.0.
- Volume sliders: set to 0 the loudest bus reads -80 dB at once (same frame), set to 0.5 the largest error from -6.02 dB is 0.00 dB.
- Music under a stinger (round_win): the music dips by at most 0.0 dB.
- Flight: entering at 8.0 m/s keeps 0 % of the speed; from 14.0 m/s the glide to 5 % takes 0.67 s.
- Jump forgiveness: a jump lasts 0.73 s; a press 0.1 s before landing jumps again; a press 0.1 s after walking off an edge jumps.
- Click buffering: two clicks 0.18 s apart with a 0.28 s reload gap fired 1 shot(s) in 1.1 s (2 means the early click was kept).
- Falls: 0.6 m: silent, 1.5 m: silent.


## All 100 items

| # | Sev | Proof | Item | Verdict | Evidence |
|---|---|---|---|---|---|
| 1 | A | T | Primary reacts locally within 3 frames (blocks, props, tools, guns tested) | pass | 8 values of response.lag0.primary.*.first_med, worst first_med = 2 (needs <= 3) (tested: break and place a block, physgun grab and release, gravity gun punt, weld first click, spawn a prop, fire, hit; every tool: item 10; median of the trials (the worst trial is in the response tables)) |
| 2 | A | T | Secondary reacts locally within 3 frames | pass | 1 value of response.lag0.secondary.*.first_med, worst first_med = 1 (needs <= 3) (tested: place a block (counted from the button coming up); median of the trials (the worst trial is in the response tables)) |
| 3 | A | T | Reload reacts locally within 3 frames | fail | 1 value of response.lag0.reload.*.first_med, worst first_med = 5 (needs <= 3); failing: response.lag0.reload.reload_gun.first_med=5 (tested: R with the blaster; median of the trials (the worst trial is in the response tables)) |
| 4 | B | T | Mouse look applies in the same rendered frame | pass | response.lag0.other.look.first_max = 1 (needs <= 3); response.lag0.other.look.view_max = 1 (needs <= 3) |
| 5 | B | T | Hotbar switch shows the new viewmodel within 100 ms | pass | response.lag0.other.hotbar.first_max = 1 (needs <= 6) (100 ms = 6 frames at 60 per second) |
| 6 | A | G | No handler waits for the server before first feedback | fail | 8 values of response.lag100.primary.*.first_med, worst first_med = 8 (needs <= 3); failing: response.lag100.primary.spawn_prop.first_med=8; 1 value of response.lag100.secondary.*.first_med, worst first_med = 1 (needs <= 3); 1 value of response.lag100.reload.*.first_med, worst first_med = 5 (needs <= 3); failing: response.lag100.reload.reload_gun.first_med=5 (run with 100 ms pretended round trip; median of the trials (the worst trial is in the response tables)) |
| 7 | B | T | Clicks within 0.15 s of cooldown end are buffered | fail | click.shots_with_early_second_click = 1 (needs >= 2) (blaster: second click 0.10 s before the gun is ready) |
| 8 | C | T | Physgun wheel gives sight or sound | needs a person | only the hand changes while the wheel turns a held prop (measured, about 4 frames), which cannot be told apart from the prop moving; a person decides whether that counts; plan: ? no cue in `tool_gun_anim.gd`; the prop itself moves |
| 9 | B | T | No click adds over 2 ms to a frame | pass | 16 values of response.lag0.*.*.click_us_med, worst click_us_med = 6 (needs <= 2000) (script time of the click frames above a calm frame, in microseconds) |
| 10 | A | T | Every tool x {LMB, RMB, R} x {prop, block, sky} gives hand and sound | fail | matrix.cells_missing = 26 (needs == 0) (13 tools x 3 buttons x prop, block, sky; hand and sound both must answer) |
| 11 | A | T | "Nothing there" is identical across tools | fail | matrix.nothing_signatures = 6 (needs == 1) (one answer in hand, crosshair and sound for LMB at the sky across all tools) |
| 12 | A | T | "Not allowed" shows a reason | not measured | needs a client with the interface to read the text shown after a refused click; plan: N tools: `tool_server.gd:439` gives ring and sound only. Blocks and props do show text (`ui/refusals.gd`) |
| 13 | B | T | "Too far" differs from "not allowed" | not measured | needs a refused and a too-far click compared; not scripted yet; plan: Y `tool_reticle.gd:50` |
| 14 | B | P | Cooldown shows on the crosshair | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N `ui/hud.gd:219` static cross |
| 15 | A | P | Tool viewmodel moves on click (LMB on a prop, every tool) | fail | 13 values of matrix.*.lmb.prop.hand, worst hand = 1 (needs == 1); failing: matrix.belt.lmb.prop.hand=0 |
| 16 | B | P | Two-click tools preview the second click | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `tool_feedback.gd:268` |
| 17 | C | T | Cancel has a sound (weld, rope, axis) | fail | 3 values of cancel.*.sound, worst sound = 1 (needs == 1); failing: cancel.weld.sound=0 |
| 18 | B | P | Remover and paint outline their target | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `tool_feedback.gd:258` |
| 19 | B | P | Others see which tool I hold | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n `player/avatar.gd:197`: physgun, gravity gun, one pose for all other tools |
| 20 | A | T | Holder sees the prop within 0.15 m of the aim ray in a 90 degrees/s sweep at 100 ms ping | not measured | held-prop test (tests/b_hold.gd) not part of the gate yet; plan: y `tools_game/hold_predict.gd`; `tests/b_feel_net.gd` exists |
| 21 | A | T | No held-prop jump over 0.3 m per frame | not measured | held-prop test (tests/b_hold.gd) not part of the gate yet; plan: y same |
| 22 | B | T | Settle time rises with mass | not measured | held-prop test not part of the gate yet; plan: Y `tools_game/hold_ctrl.gd:8-13` |
| 23 | A | P | LMB at nothing draws a beam | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y short pulse `tool_feedback.gd:139`, repeats while held `:249` |
| 24 | B | T | Hum plays while holding, stops on release (the hold half is tested) | fail | probe.hum_while_holding = 0 (needs == 1) |
| 25 | B | T | Held prop can be rotated | pass | probe.held_prop_turned_deg = 61.4 (needs >= 10) (R held, mouse moved 300 pixels) |
| 26 | B | P | Blocked prop shows strain, not jitter | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N no strain code |
| 27 | B | T | Release keeps velocity within 10 % | not measured | throw speed test not part of the gate yet; plan: y `hold_ctrl.gd:11` |
| 28 | A | T | Punt has kick, sound, cooldown cue | needs a person | kick and sound are measured (punt row); the cooldown cue is a judgement; plan: y `tool_feedback.gd:120-143`; the cooldown cue is only "no reaction" |
| 29 | C | P | Remote beam starts at the hand | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: ? not checked |
| 30 | A | P | Ghost of the held block in the place cell | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `voxel/block_cursor.gd`, picture `V2/deliver/v2_plan_empty.png` |
| 31 | A | P | Outline readable on darkest and lightest block | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y needs two pictures |
| 32 | A | P | Invalid placement differs by shape | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y grey and hatched, `block_cursor.gd:4` |
| 33 | B | P | Ghost and outline distinguishable together | needs a person | judged on a picture or picture sequence; no script reads pictures yet |
| 34 | A | T | Server denial is never silent | not measured | refused edits are not scripted yet; plan: Y `voxel/voxel_world.gd:369`, `ui/refusals.gd` |
| 35 | B | P | Placed block pops; broken block has debris | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n TODO: flash and debris too faint |
| 36 | B | P | Block viewmodel moves on click | pass | response.lag0.secondary.place_block.hand_med = 1 (needs <= 3); response.lag0.primary.break_block.hand_med = 1 (needs <= 3) |
| 37 | C | T | Prop rotate has a sound | fail | response.lag0.other.rotate_prop.sound_med = 999 (needs <= 3) (R on the prop ghost) |
| 38 | B | P | Ghost fades when sprinting or hurt | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N only a quiet ghost in fast modes (`block_cursor.gd:13`) |
| 39 | A | T | Every weapon fires with hand, sound and effect | pass | 11 values of weapon.*.hand_max, worst hand_max = 1 (needs <= 3); 11 values of weapon.*.sound_max, worst sound_max = 1 (needs <= 3); 7 values of weapon.*.light_max, worst light_max = 2 (needs <= 3) (every weapon, one shot at the sky; light = light, particles, decal or tracer; guns and launchers only for light) |
| 40 | A | T | Hit marker within round trip + 50 ms | pass | response.lag0.primary.hit.confirm_med = 2 (needs <= 4); response.lag100.primary.hit.confirm_med = 8 (needs <= 11) (median of the trials; budget = round trip + 50 ms in frames at 60 per second, plus one frame for the loopback and two for the timers that pretend the delay) |
| 41 | B | T | Kill differs from hit by sound and shape | fail | probe.kill_sound_differs = 0 (needs == 1); probe.kill_marker_pixels = 188 (needs > 0); probe.kill_shape_differs_pixels = 0 (needs > 20) (the real hit-confirm handler called for a hit and for a kill) |
| 42 | B | P | Reload shows progress | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n gun tilt only (`weapons.gd:126`) |
| 43 | A | T | Firing while reloading or forbidden gives a standard answer | not measured | a refused shot (reloading or forbidden) is not scripted yet; plan: N silent returns `weapons.gd:137-141` |
| 44 | B | P | Crosshair reflects spread or aim | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N `ui/hud.gd:219` |
| 45 | B | T | No identical shot sound twice running | fail | weapon.identical_repeats = 16 (needs == 0) (three shots per weapon; the sound file, pitch and volume must not repeat exactly) |
| 46 | C | P | Starter gun has one extra detail (shell, smoke) | needs a person | judged on a picture or picture sequence; no script reads pictures yet |
| 47 | B | T | Victim gets direction, sound, flash | not measured | no script yet; plan: Y `ui/hud.gd:228-241` |
| 48 | A | T | Flight glides 0.3 to 0.8 s to rest | pass | flight.glide_s = 0.67 (needs >= 0.3); flight.glide_s = 0.67 (needs <= 0.8) (time to 5 % of the top speed after letting go) |
| 49 | A | T | Leaving flight at speed causes no correction | not measured | int_fly.gd runs windowed and is not part of the gate yet; plan: y TODO "FIXED" |
| 50 | B | T | Entering flight keeps velocity | fail | flight.enter_speed_kept = 0 (needs >= 0.9) (share of the running speed kept the moment flight starts) |
| 51 | B | T | Coyote time and jump buffer work at 0.1 s | pass | jump.buffer_0_1s = 1 (needs == 1); jump.coyote_0_1s = 1 (needs == 1) (jump pressed 0.1 s before landing; jump pressed 0.1 s after walking off an edge) |
| 52 | B | T | Every fall over 0.4 m has a sound | fail | 2 values of fall.*.land_sound, worst land_sound = 0 (needs == 1); failing: fall.150_cm.land_sound=0, fall.60_cm.land_sound=0 (falls of 0.6 m and 1.5 m) |
| 53 | B | T | Camera dips on hard landing | fail | probe.fall_600_cm.camera_dip_cm = 0 (needs >= 3) (fall of 6 m, camera drop in centimetres beyond its own rest movement; the design asks for about 5 cm) |
| 54 | B | T | Steps vary and follow surface | not measured | no script yet; plan: Y `player/footsteps.gd`, `assets/sounds/mat/` |
| 55 | B | T | Others' steps audible | not measured | no script yet; plan: Y `player/footsteps.gd:3` |
| 56 | C | T | Blocked uncrouch gives feedback | not measured | no script yet; plan: N `local_controller.gd:335` |
| 57 | A | G | Shake is noise-based (smooth in time) | fail | probe.shake_autocorr = -0.03 (needs >= 0.5) (lag-1 correlation of the camera tilt at 240 frames per second; random per frame is about 0) |
| 58 | A | T | Shake setting off removes all shake (and shake exists when on) | pass | probe.shake_off_rms_deg = 0 (needs <= 0.0); probe.shake_rms_deg = 2.32 (needs > 0.01) |
| 59 | B | G | No first-person camera translation except landing | not measured | no script yet |
| 60 | B | T | FOV eases; one default | pass | static.fov_distinct_defaults = 1 (needs == 1); probe.fov_first_frame_share = 0.03 (needs <= 0.5) (one default in the code; a change of 20 degrees moves at most half in the first frame) |
| 61 | B | P | Third-person boom never clips walls | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y ray in `local_controller.gd:424` |
| 62 | C | P | Vehicle camera follows yaw smoothly | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: ? play |
| 63 | B | P | Death and respawn transition, not cut | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: ? `comfort/spectate.gd` exists; no fade found |
| 64 | A | G | Every sound name defined is played somewhere | fail | sounds.orphans_defined = 1 (needs == 0) (orphans are listed in the sound table below) |
| 65 | A | T | Every action has a sound, every sound played exists | fail | sounds.played_missing = 1 (needs == 0); response.lag0.other.jump.sound_med = 1 (needs < 999); response.lag0.secondary.place_block.sound_med = 1 (needs < 999); response.lag0.primary.break_block.sound_med = 1 (needs < 999); response.lag0.primary.grab.sound_med = 2 (needs < 999); response.lag0.primary.release.sound_med = 2 (needs < 999); response.lag0.primary.punt.sound_med = 1 (needs < 999); response.lag0.primary.weld_first.sound_med = 1 (needs < 999); response.lag0.primary.spawn_prop.sound_med = 2 (needs < 999); response.lag0.other.rotate_prop.sound_med = 999 (needs < 999); response.lag0.primary.fire.sound_med = 1 (needs < 999); response.lag0.reload.reload_gun.sound_med = 999 (needs < 999); response.lag0.primary.hit.sound_med = 1 (needs < 999); response.lag0.other.use.sound_med = 999 (needs < 999); response.lag0.other.hotbar.sound_med = 999 (needs < 999) (no name is played that does not exist, and each tested action makes a sound) |
| 66 | B | T | Master never clips in the effect storm | fail | 3 values of audio.master_peak_db.*, worst high = 0.2 (needs <= 0); failing: audio.master_peak_db.high=0.2 (peak of the master bus during the effect storm (Dummy audio driver)) |
| 67 | B | G | Repeated sounds vary | not measured | no script yet; plan: n tools and steps vary; guns, UI, jumps partly |
| 68 | B | W | Loops have no seam | needs a person | judged by listening or with a stopwatch; plan: ? listening check |
| 69 | B | G | World sounds attenuate; own sounds flat | not measured | no script yet; plan: y `audio/sfx.gd`, `combat/n_sfx.gd:48` |
| 70 | B | T | Music ducks under stingers | fail | audio.music_duck_db = 0 (needs >= 3) |
| 71 | C | W | Prop impacts differ by material | needs a person | judged by listening or with a stopwatch; plan: Y `props/mat_sound.gd` |
| 72 | B | T | Volume sliders act at once; 0 is silent | pass | volume.zero_db_max = -80 (needs <= -60); volume.half_error_db = 0 (needs <= 0.5) |
| 73 | A | P | Every panel has a 60 to 200 ms transition | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N only toasts, notices and the announcement tween |
| 74 | A | P | Buttons show hover, press, disabled | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y theme styles and sounds (`ui/ui_kit.gd:32`); no press motion |
| 75 | A | P | Announcements never overlap | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N pictures: `.tools/z_sheet.png`, `V5/deliver/v5_heist_attack_hud.png`, `v5_telephone_build_hud.png`, `v5_timeloop_hud_bridges.png`, `V3/deliver/shot_v3_spot_study.png` |
| 76 | B | P | Hotbar selection animates and ticks | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N `ui/hotbar.gd:33` swaps a style |
| 77 | B | P | Numbers ease; health shows recent loss | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n not found |
| 78 | B | T | Hint updates within 0.2 s | not measured | no script yet; plan: y `ui/hud.gd:211` |
| 79 | B | P | Text contrast 4.5:1 on bright sky | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y dark panels behind text in all pictures; the big announcement has only an outline |
| 80 | C | W | Tooltips on spawn-menu items | needs a person | judged by listening or with a stopwatch; plan: N tooltips only in Forge and clip editor |
| 81 | B | P | UI scale 75 to 150 % | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n 80 to 150 (`comfort/comfort.gd:7`) |
| 82 | A | G | Own blocks, shots and held prop are predicted | not measured | no script yet; plan: Y `hold_predict.gd`, block prediction, local shots |
| 83 | A | T | Mirrors move at render rate | fail | probe.mirror_changed_share = 0.42 (needs >= 0.9) (share of drawn frames (over 90 per second) in which a flying prop moved) |
| 84 | B | T | At 150 ms and 2 % loss nothing teleports over 1 m | not measured | no script yet |
| 85 | B | T | Corrections under 3 m ease over 100 ms | not measured | no script yet |
| 86 | B | T | Lost connection shows within 2 s | not measured | no script yet; plan: ? no indicator found |
| 87 | C | P | Overlay shows ping | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `ui/net_overlay.gd` |
| 88 | B | T | Late joiners see beams and frozen states | not measured | no script yet; plan: y `core/game.gd:218` |
| 89 | A | T | Loading over 1 s shows progress; cancel works | not measured | no script yet; plan: Y `ui/loading_screen.gd` |
| 90 | B | P | World fades in | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: ? none found |
| 91 | B | T | Start, end, win, lose each have sight and sound | not measured | no script yet; plan: y sounds exist; per mode not checked |
| 92 | B | T | Last-10-seconds cue | not measured | no script yet; plan: n only in Sky Stack |
| 93 | C | P | Loading tips | needs a person | judged on a picture or picture sequence; no script reads pictures yet |
| 94 | B | T | Return to menu freezes under 250 ms | not measured | no script yet |
| 95 | A | G | Settings for shake, flash, bob, reduced motion | fail | static.comfort_shake = 1 (needs == 1); static.comfort_flash = 1 (needs == 1); static.comfort_bob = 0 (needs == 1); static.comfort_reduced_motion = 0 (needs == 1) (settings keys found in the comfort and settings code) |
| 96 | A | T | No full-screen flash over 3 per second | not measured | no script yet |
| 97 | A | P | No meaning by colour alone | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n ghost and ring use shape; kill marker and team scores use colour |
| 98 | B | T | Low quality halves particles and drops effect lights | fail | storm.low_vs_high_particles = 0.25 (needs <= 0.5); storm.low.lights_peak = 3 (needs == 0) (effect storm at Low against High) |
| 99 | B | T | Worst effect storm holds 60 fps on the Low target machine | not measured | needs the Low target machine; the development PC numbers are in the effect table; plan: ? optimisation stage |
| 100 | B | T | Node count returns to baseline 5 s after the storm | fail | 3 values of storm.*.nodes_delta, worst nodes_delta = 12 (needs <= 10); failing: storm.high.nodes_delta=12 (nodes 5 s after the storm minus nodes before it) |

## After the review fixes of wave 1 (agent/pol1_int, same gate, 2026-12-23)
Twenty review findings fixed (list and evidence in `game/docs/DESIGN.md`, "Review fixes of polish wave 1"). The gate, run three times on the final code on a busy shared PC, gave 51, 53 and 52 sure passes (was 55); the items that moved
are flickers of the load (9, 17, 24, 39, 62, 69: see the header of `docs/polish/GATE_AFTER_PL1I_REVIEW_FIXES.md`), none comes from a fix. What the fixes changed in the measurements: item 3 now measures a real reload in Last Stand
(0 frames, was 4 to 8 and silent), item 75 has `layout.*.overlaps` for 22 modes (two of the ten new ones, Time Loop and Barricade, failed it at interface size 150 % and were repaired), item 91 reads the paths of Barricade on Town,
item 98 limits the effect storm to 400 particles and 8 lights (peaks 400 / 390 / 203, were 738 / 545 / 206).
