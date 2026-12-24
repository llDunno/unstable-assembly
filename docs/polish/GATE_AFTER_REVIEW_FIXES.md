<!-- Gate report after the review fixes (agent/polish, ports 34110-34119), the second of two full runs on this branch. Same rules file as GATE_AFTER_WAVE_A.md
     except items 9, 57, 58, 66, 95 (measured by behaviour now, see game/docs/DESIGN.md "Review of wave A and wave 0: fixes") and a minimum count on wildcard
     conditions. Score 19 sure passes, range 19 to 82: the same as after wave A. The first run on the branch (commit a1eef83) gave 20 / 83: two items flicker from run
     to run and they traded places: item 17 (cancel has a sound: the weld cancel sound is missing in one run of two) and item 100 (node count after the storm,
     High level: 4, 12 and 16 in three runs; the limit is 10). Items 9, 57, 58, 66 and 95 pass as before, now for reasons that can fail: item 9 has medians of
     0.13 to 1.7 ms (the grab click, 1.7 ms, is close to the 2 ms limit; the first weld click costs 5.6 ms once), and a handler that waits 30 ms turned it red in a
     trial run; item 66 peaks at -1.5 dB on all three levels with the limiter on Master (its ceiling; before: -1.4, -0.8, 0.0 without one). -->
# Polish gate report

Run: 2026-12-23, commit `75a9c76+changes`, mode `full`, took 716 s. Game version of the rules: `tools/polish_gate_rules.json`.

## Score (100 items, one point each)

**Sure passes: 19. Range: 19 to 82 of 100** (18 fail, 35 need a person, 28 not measured by any script yet). Items that need a person or are not measured are never counted as passed; the top of the range assumes every one of them passes.

Beta bar: every A item and 70 points. A items not passed: **26** (8 failed for certain, 18 undecided). Release bar: every A and B item and 90 points; B items failed for certain: 9.

| Section | Items | Pass | Not pass |
|---|---|---|---|
| A | 9 | 5 | 4 |
| B | 10 | 1 | 9 |
| C | 10 | 1 | 9 |
| D | 9 | 1 | 8 |
| E | 9 | 2 | 7 |
| F | 9 | 2 | 7 |
| G | 7 | 3 | 4 |
| H | 9 | 2 | 7 |
| I | 9 | 0 | 9 |
| J | 7 | 0 | 7 |
| K | 6 | 0 | 6 |
| L | 6 | 2 | 4 |

## Open A items

| # | Item | Verdict | Evidence |
|---|---|---|---|
| 3 | Reload reacts locally within 3 frames | fail | 1 value of response.lag0.reload.*.first_med, worst first_med = 5 (needs <= 3); failing: response.lag0.reload.reload_gun.first_med=5 (tested: R with the blaster; median of the trials (the worst trial is in the response tables)) |
| 6 | No handler waits for the server before first feedback | fail | 8 values of response.lag100.primary.*.first_med, worst first_med = 8 (needs <= 3); failing: response.lag100.primary.spawn_prop.first_med=8; 1 value of response.lag100.secondary.*.first_med, worst first_med = 1 (needs <= 3); 1 value of response.lag100.reload.*.first_med, worst first_med = 5 (needs <= 3); failing: response.lag100.reload.reload_gun.first_med=5 (run with 100 ms pretended round trip; median of the trials (the worst trial is in the response tables)) |
| 10 | Every tool x {LMB, RMB, R} x {prop, block, sky} gives hand and sound | fail | matrix.cells_missing = 25 (needs == 0) (13 tools x 3 buttons x prop, block, sky; hand and sound both must answer) |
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
| 64 | Every sound name defined is played somewhere | fail | sounds.orphans_defined = 1 (needs == 0) (orphans are listed in the sound table below) |
| 65 | Every action has a sound, every sound played exists | fail | sounds.played_missing = 1 (needs == 0); response.lag0.other.jump.sound_med = 1 (needs < 999); response.lag0.secondary.place_block.sound_med = 1 (needs < 999); response.lag0.primary.break_block.sound_med = 1 (needs < 999); response.lag0.primary.grab.sound_med = 0 (needs < 999); response.lag0.primary.release.sound_med = 2 (needs < 999); response.lag0.primary.punt.sound_med = 0 (needs < 999); response.lag0.primary.weld_first.sound_med = 0 (needs < 999); response.lag0.primary.spawn_prop.sound_med = 2 (needs < 999); response.lag0.other.rotate_prop.sound_med = 999 (needs < 999); response.lag0.primary.fire.sound_med = 1 (needs < 999); response.lag0.reload.reload_gun.sound_med = 999 (needs < 999); response.lag0.primary.hit.sound_med = 1 (needs < 999); response.lag0.other.use.sound_med = 999 (needs < 999); response.lag0.other.hotbar.sound_med = 999 (needs < 999) (no name is played that does not exist, and each tested action makes a sound) |
| 73 | Every panel has a 60 to 200 ms transition | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N only toasts, notices and the announcement tween |
| 74 | Buttons show hover, press, disabled | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y theme styles and sounds (`ui/ui_kit.gd:32`); no press motion |
| 75 | Announcements never overlap | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N pictures: `.tools/z_sheet.png`, `V5/deliver/v5_heist_attack_hud.png`, `v5_telephone_build_hud.png`, `v5_timeloop_hud_bridges.png`, `V3/deliver/shot_v3_spot_study.png` |
| 82 | Own blocks, shots and held prop are predicted | not measured | no script yet; plan: Y `hold_predict.gd`, block prediction, local shots |
| 83 | Mirrors move at render rate | fail | probe.mirror_changed_share = 0.42 (needs >= 0.9) (share of drawn frames (over 90 per second) in which a flying prop moved) |
| 89 | Loading over 1 s shows progress; cancel works | not measured | no script yet; plan: Y `ui/loading_screen.gd` |
| 96 | No full-screen flash over 3 per second | not measured | no script yet |
| 97 | No meaning by colour alone | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n ghost and ring use shape; kill marker and team scores use colour |

## Budgets (plan 5.4)

### Response: frames from the input event to the first change of hand, crosshair or sound (budget 3 frames at 60 per second)

| Action | No delay (worst of the trials) | 100 ms pretended delay | Budget | Confirmed by the server, median (none / 100 ms) |
|---|---|---|---|---|
| hotbar | 1 | 1 | ok / ok |  |
| jump | 1 | 1 | ok / ok |  |
| look | 0 | 0 | ok / ok |  |
| rotate_prop | - | - | over / over |  |
| use | 3 | 4 | ok / over |  |
| wheel | 4 | n/a | over / - |  |
| break_block | 1 | 1 | ok / ok |  |
| fire | 1 | 1 | ok / ok |  |
| grab | 0 | 0 | ok / ok |  |
| hit | 1 | 1 | ok / ok | 2 / 8 |
| punt | 0 | 0 | ok / ok |  |
| release | 0 | 0 | ok / ok |  |
| spawn_prop | 2 | 8 | ok / over | 2 / 8 |
| weld_first | 0 | 0 | ok / ok |  |
| reload_gun | 6 | 5 | over / over |  |
| place_block | 1 | 1 | ok / ok |  |

Actions over budget: 3 without delay, 4 with 100 ms delay. '-' = no reaction seen in the window. Server-confirmed things (spawn a prop, hit marker, use a chair) cannot beat the round trip; they are listed for the record.

### Hitches: longest frame of each minute (budget 75 ms, first 10 s ignored)

| Run | Minute | Longest frame, ms | Budget |
|---|---|---|---|
| 1 | 1 | 43.5 | ok |
| 1 | 2 | 56.2 | ok |
| 2 | 1 | 52.4 | ok |
| 2 | 2 | 24.8 | ok |

Minute 1 over 2 runs: 43.5 to 52.4 ms (spread 8.9 ms).

Minute 2 over 2 runs: 24.8 to 56.2 ms (spread 31.4 ms).

Run 1: 179 frames/s on average (Medium, scripted busy play), 99th percentile frame 12.3 ms, frames over 75 ms: 0.

Run 2: 319 frames/s on average (Medium, scripted busy play), 99th percentile frame 8.5 ms, frames over 75 ms: 0.


### Response with 0 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Step, jump, land (jump key) | press | 4 | 1 / 1 | 3 | - | 1 jump_c.ogg, jump_b.ogg, jump_a.ogg | 0.21 |
| Place a block (RMB up) | release | 4 | 1 / 1 | 1 | - | 1 wood_hit_3.wav | 0.18 |
| Break a block (LMB) | press | 4 | 1 / 1 | 1 | - | 1 wood_break_3.wav, wood_break_1.wav, wood_break_2.wav | 0.18 |
| Grab with the physgun (LMB) | press | 4 | 0 / 0 | 0 | 0 | 0 click.wav, physgun_grab.wav, physgun_release.wav | 1.68 |
| Let go of a held prop (LMB up) | release | 4 | 0 / 0 | - | 0 | 2 physgun_release.wav | 0.19 |
| Punt with the gravity gun (LMB) | press | 4 | 0 / 0 | 0 | 0 | 0 punt.wav, (generated), wood_hit_4.wav | 0.47 |
| Weld tool, first click (LMB) | press | 4 | 0 / 0 | 0 | 0 | 0 toggle.ogg, click.wav | 0.94 |
| Spawn a prop (LMB) | press | 4 | 2 / 2 | - | - | 2 spawn.wav | 0.16 |
| Rotate the prop ghost (R) | press | 4 | - / - | - | - | -  | 0.18 |
| Fire a gun (LMB, blaster, into the sky) | press | 4 | 1 / 1 | 1 | - | 1 blaster.ogg | 0.24 |
| Reload the gun (R, blaster) | press | 4 | 5 / 6 | 5 | - | -  | 0.20 |
| Shoot a target (hit confirmed by the server) | press | 4 | 1 / 1 | 1 | 2 | 1 blaster.ogg, dirt_hit_4.wav, hit.wav | 0.18 |
| Use (E) on a chair | press | 4 | 3 / 3 | 3 | - | -  | 0.34 |
| Mouse look (mouse motion) | press | 4 | 0 / 0 | 1 | - | -  | 0.20 |
| Hotbar switch (key 2) | press | 4 | 1 / 1 | 1 | - | -  | 0.17 |
| Physgun wheel while holding (wheel up) | press | 3 | 4 / 4 | 4 | - | -  | 0.16 |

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

#### Tool matrix (items 10, 11, 17): 117 cells, hand and sound both answered in 92

Cells without both (first 40 of 25): gravgun r on prop ( no sound); weld r on prop ( no sound); rope r on sky ( no sound); axis rmb on block ( no sound); thruster r on block ( no sound); wire rmb on prop ( no sound); bucket r on prop (no hand, no sound); bucket r on block (no hand, no sound); bucket r on sky (no hand, no sound); flint lmb on sky (no hand); flint rmb on prop ( no sound); flint rmb on block ( no sound); flint r on prop ( no sound); flint r on block (no hand, no sound); flint r on sky ( no sound); belt lmb on prop (no hand, no sound); belt lmb on block (no hand, no sound); belt lmb on sky (no hand, no sound); belt rmb on prop (no hand, no sound); belt rmb on block (no hand, no sound); belt rmb on sky (no hand, no sound); belt r on prop (no hand, no sound); belt r on block (no hand, no sound); belt r on sky (no hand, no sound); seeds r on sky ( no sound)

"Nothing there" (LMB at the sky), one line per tool; 6 different answers among 13 tools:

- physgun: hand 1 cross 1 sound (generated),hover.wav
- gravgun: hand 1 cross 1 sound (generated),hover.wav
- weld: hand 1 cross 1 sound (generated),hover.wav
- rope: hand 1 cross 1 sound (generated)
- axis: hand 1 cross 1 sound (generated),hover.wav
- thruster: hand 1 cross 1 sound (generated),hover.wav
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
| Step, jump, land (jump key) | press | 3 | 1 / 1 | 3 | - | 1 jump_c.ogg, jump_a.ogg, jump_b.ogg | 0.20 |
| Place a block (RMB up) | release | 3 | 1 / 1 | 1 | - | 1 wood_hit_3.wav, wood_hit_4.wav | 0.17 |
| Break a block (LMB) | press | 3 | 1 / 1 | 1 | - | 1 wood_break_2.wav, wood_break_1.wav | 0.22 |
| Grab with the physgun (LMB) | press | 3 | 0 / 0 | 0 | 0 | 0 click.wav, physgun_grab.wav, physgun_release.wav | 2.06 |
| Let go of a held prop (LMB up) | release | 3 | 0 / 0 | 4 | 0 | -  | 0.14 |
| Punt with the gravity gun (LMB) | press | 3 | 0 / 0 | 0 | 0 | 0 hover.wav, (generated) | 0.32 |
| Weld tool, first click (LMB) | press | 3 | 0 / 0 | 0 | 0 | 0 hover.wav, (generated) | 0.35 |
| Spawn a prop (LMB) | press | 3 | 8 / 8 | - | - | 8 spawn.wav | 0.15 |
| Rotate the prop ghost (R) | press | 3 | - / - | - | - | -  | 0.18 |
| Fire a gun (LMB, blaster, into the sky) | press | 3 | 1 / 1 | 1 | - | 1 blaster.ogg | 0.19 |
| Reload the gun (R, blaster) | press | 3 | 5 / 5 | 5 | - | -  | 0.20 |
| Shoot a target (hit confirmed by the server) | press | 3 | 1 / 1 | 1 | 9 | 1 blaster.ogg, dirt_hit_4.wav, hit.wav | 0.22 |
| Use (E) on a chair | press | 3 | 4 / 4 | 4 | - | -  | 0.21 |
| Mouse look (mouse motion) | press | 3 | 0 / 0 | 1 | - | -  | 0.23 |
| Hotbar switch (key 2) | press | 3 | 1 / 1 | 1 | - | -  | 0.17 |


Run 1: 120 s measured after the first 10 s, 21499 frames, 179 frames/s on average, 99th percentile 12.3 ms, frames over 75 ms: 0.

| Run | Minute | Seconds | Longest frame, ms | While doing |
|---|---|---|---|---|
| 1 | 1 | 60 | 43.5 | toys |
| 1 | 2 | 60 | 56.2 | walk |

Run 1, the five longest frames: 56.2 ms at 124 s (walk), 43.5 ms at 20 s (toys), 38.6 ms at 32 s (shoot), 37.7 ms at 36 s (shoot), 34.6 ms at 16 s (build)



Run 2: 120 s measured after the first 10 s, 38310 frames, 319 frames/s on average, 99th percentile 8.5 ms, frames over 75 ms: 0.

| Run | Minute | Seconds | Longest frame, ms | While doing |
|---|---|---|---|---|
| 2 | 1 | 60 | 52.4 | toys |
| 2 | 2 | 60 | 24.8 | shoot |

Run 2, the five longest frames: 52.4 ms at 24 s (toys), 46.3 ms at 20 s (toys), 40.0 ms at 16 s (build), 32.4 ms at 32 s (shoot), 29.4 ms at 20 s (toys)



### Effect caps (storm of explosions and impacts, 10 per second, around the player)

Budget about 400 particles, 8 effect lights, 48 decals live at once. Peak = the highest count seen in 0.1 s samples. Node change = nodes 5 s after the storm minus nodes before it.

| Level | Peak particles | Peak effect lights | Peak decals | Node change | Frames/s in storm | Worst frame, ms |
|---|---|---|---|---|---|---|
| High | 832 | 2 | 48 | +16 | 282 | 20 |
| Medium | 615 | 2 | 49 | +0 | 418 | 17 |
| Low | 190 | 0 | 49 | +0 | 561 | 20 |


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
- `props/prop_manager.gd:468  Sfx.play(d[0], pos)`
- `replay/replay_stage.gd:445  if sound: Sfx.play(n, pos)`
- `replay/replay_stage.gd:452  else: Sfx.play(str(def.get("sfx", "shoot")), pos)`


### Probes without a window

- Readings of the code (information only; item 95 is judged by behaviour): settings keys found in comfort and settings files: shake 1, flash 1, bob 1, reduced motion 1. Distinct default field-of-view values: 80.0.
- Volume sliders: set to 0 the loudest bus reads -80 dB at once (same frame), set to 0.5 the largest error from -6.02 dB is 0.00 dB.
- Music under a stinger (round_win): the music dips by at most 0.0 dB.
- Flight: entering at 8.0 m/s keeps 0 % of the speed; from 14.0 m/s the glide to 5 % takes 0.67 s.
- Jump forgiveness: a jump lasts 0.73 s; a press 0.1 s before landing jumps again; a press 0.1 s after walking off an edge jumps.
- Click buffering: two clicks 0.18 s apart with a 0.28 s reload gap fired 1 shot(s) in 1.1 s (2 means the early click was kept).
- Comfort settings, each driven through its control on the Comfort page: shake rms 0.44 deg (autocorrelation 0.89 at 240 steps a second, 0.24 at 60; size at 60 against 240: 0.93); with the slider at 0 % 0.0000 deg, at 50 % 0.50 of the size, with reduced motion 0.0000 deg. Hurt flash 0.80 at 100 %, 0.00 at 0 %, 0.50 of it at 50 %. Hand travel while walking: 0.226 with view bob, 0.049 without. Sprint widens the view by 6.0 deg, with reduced motion no more than that; hand travel with reduced motion 0.00 of normal.
- Falls: 0.6 m: silent, 1.5 m: silent.


## All 100 items

| # | Sev | Proof | Item | Verdict | Evidence |
|---|---|---|---|---|---|
| 1 | A | T | Primary reacts locally within 3 frames (blocks, props, tools, guns tested) | pass | 8 values of response.lag0.primary.*.first_med, worst first_med = 2 (needs <= 3) (tested: break and place a block, physgun grab and release, gravity gun punt, weld first click, spawn a prop, fire, hit; every tool: item 10; median of the trials (the worst trial is in the response tables)) |
| 2 | A | T | Secondary reacts locally within 3 frames | pass | 1 value of response.lag0.secondary.*.first_med, worst first_med = 1 (needs <= 3) (tested: place a block (counted from the button coming up); median of the trials (the worst trial is in the response tables)) |
| 3 | A | T | Reload reacts locally within 3 frames | fail | 1 value of response.lag0.reload.*.first_med, worst first_med = 5 (needs <= 3); failing: response.lag0.reload.reload_gun.first_med=5 (tested: R with the blaster; median of the trials (the worst trial is in the response tables)) |
| 4 | B | T | Mouse look applies in the same rendered frame | pass | response.lag0.other.look.first_max = 0 (needs <= 3); response.lag0.other.look.view_max = 0 (needs <= 3) |
| 5 | B | T | Hotbar switch shows the new viewmodel within 100 ms | pass | response.lag0.other.hotbar.first_max = 1 (needs <= 6) (100 ms = 6 frames at 60 per second) |
| 6 | A | G | No handler waits for the server before first feedback | fail | 8 values of response.lag100.primary.*.first_med, worst first_med = 8 (needs <= 3); failing: response.lag100.primary.spawn_prop.first_med=8; 1 value of response.lag100.secondary.*.first_med, worst first_med = 1 (needs <= 3); 1 value of response.lag100.reload.*.first_med, worst first_med = 5 (needs <= 3); failing: response.lag100.reload.reload_gun.first_med=5 (run with 100 ms pretended round trip; median of the trials (the worst trial is in the response tables)) |
| 7 | B | T | Clicks within 0.15 s of cooldown end are buffered | fail | click.shots_with_early_second_click = 1 (needs >= 2) (blaster: second click 0.10 s before the gun is ready) |
| 8 | C | T | Physgun wheel gives sight or sound | needs a person | only the hand changes while the wheel turns a held prop (measured, about 4 frames), which cannot be told apart from the prop moving; a person decides whether that counts; plan: ? no cue in `tool_gun_anim.gd`; the prop itself moves |
| 9 | B | T | No click adds over 2 ms to a frame | pass | 16 values of response.lag0.*.*.click_us_med, worst click_us_med = 1681 (needs <= 2000) (time the click handlers need, in microseconds: the input queue is flushed inside the timed part (a handler that runs at the start of the next frame is counted), plus the script time of the two frames after it above a calm frame) |
| 10 | A | T | Every tool x {LMB, RMB, R} x {prop, block, sky} gives hand and sound | fail | matrix.cells_missing = 25 (needs == 0) (13 tools x 3 buttons x prop, block, sky; hand and sound both must answer) |
| 11 | A | T | "Nothing there" is identical across tools | fail | matrix.nothing_signatures = 6 (needs == 1) (one answer in hand, crosshair and sound for LMB at the sky across all tools) |
| 12 | A | T | "Not allowed" shows a reason | not measured | needs a client with the interface to read the text shown after a refused click; plan: N tools: `tool_server.gd:439` gives ring and sound only. Blocks and props do show text (`ui/refusals.gd`) |
| 13 | B | T | "Too far" differs from "not allowed" | not measured | needs a refused and a too-far click compared; not scripted yet; plan: Y `tool_reticle.gd:50` |
| 14 | B | P | Cooldown shows on the crosshair | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N `ui/hud.gd:219` static cross |
| 15 | A | P | Tool viewmodel moves on click (LMB on a prop, every tool) | fail | 13 values of matrix.*.lmb.prop.hand, worst hand = 1 (needs == 1); failing: matrix.belt.lmb.prop.hand=0 |
| 16 | B | P | Two-click tools preview the second click | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `tool_feedback.gd:268` |
| 17 | C | T | Cancel has a sound (weld, rope, axis) | pass | 3 values of cancel.*.sound, worst sound = 1 (needs == 1) |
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
| 41 | B | T | Kill differs from hit by sound and shape | fail | probe.kill_sound_differs = 0 (needs == 1); probe.kill_marker_pixels = 858 (needs > 0); probe.kill_shape_differs_pixels = 670 (needs > 20) (the real hit-confirm handler called for a hit and for a kill) |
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
| 57 | A | G | Shake is noise-based (smooth in time, the same at any frame rate) | pass | probe.shake_autocorr = 0.89 (needs >= 0.5); probe.shake_autocorr_60 = 0.24 (needs >= 0.2); probe.shake_rate_ratio = 0.93 (needs >= 0.8); probe.shake_rate_ratio = 0.93 (needs <= 1.25) (the real camera code stepped at fixed steps: lag-1 correlation of the tilt at 240 steps a second (needs 0.5; white noise is about 0) and at 60 (needs 0.2: the noise runs at 22 Hz, so at 60 it is a tremor, not a slow sway), and the size at 60 against 240 (0.8 to 1.25)) |
| 58 | A | T | Shake setting off removes all shake (and shake exists when on) | pass | probe.shake_level0_rms_deg = 0 (needs <= 0.0); probe.shake_reduced_rms_deg = 0 (needs <= 0.0); probe.shake_off_rms_deg = 0 (needs <= 0.0); probe.shake_rms_deg = 0.44 (needs > 0.01); probe.shake_half_ratio = 0.5 (needs >= 0.4); probe.shake_half_ratio = 0.5 (needs <= 0.6) (through the controls of the Comfort page: the slider at 0 %, reduced motion on, the old reduce_shake key; the slider at 50 % gives half the size; on, the shake is there) |
| 59 | B | G | No first-person camera translation except landing | not measured | no script yet |
| 60 | B | T | FOV eases; one default | pass | static.fov_distinct_defaults = 1 (needs == 1); probe.fov_first_frame_share = 0.03 (needs <= 0.5) (one default in the code; a change of 20 degrees moves at most half in the first frame) |
| 61 | B | P | Third-person boom never clips walls | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y ray in `local_controller.gd:424` |
| 62 | C | P | Vehicle camera follows yaw smoothly | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: ? play |
| 63 | B | P | Death and respawn transition, not cut | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: ? `comfort/spectate.gd` exists; no fade found |
| 64 | A | G | Every sound name defined is played somewhere | fail | sounds.orphans_defined = 1 (needs == 0) (orphans are listed in the sound table below) |
| 65 | A | T | Every action has a sound, every sound played exists | fail | sounds.played_missing = 1 (needs == 0); response.lag0.other.jump.sound_med = 1 (needs < 999); response.lag0.secondary.place_block.sound_med = 1 (needs < 999); response.lag0.primary.break_block.sound_med = 1 (needs < 999); response.lag0.primary.grab.sound_med = 0 (needs < 999); response.lag0.primary.release.sound_med = 2 (needs < 999); response.lag0.primary.punt.sound_med = 0 (needs < 999); response.lag0.primary.weld_first.sound_med = 0 (needs < 999); response.lag0.primary.spawn_prop.sound_med = 2 (needs < 999); response.lag0.other.rotate_prop.sound_med = 999 (needs < 999); response.lag0.primary.fire.sound_med = 1 (needs < 999); response.lag0.reload.reload_gun.sound_med = 999 (needs < 999); response.lag0.primary.hit.sound_med = 1 (needs < 999); response.lag0.other.use.sound_med = 999 (needs < 999); response.lag0.other.hotbar.sound_med = 999 (needs < 999) (no name is played that does not exist, and each tested action makes a sound) |
| 66 | B | T | Master never clips in the effect storm (1 dB to spare) | pass | 3 values of audio.master_peak_db.*, worst high = -1.5 (needs <= -1) (peak of the master bus during the effect storm, read 60 times a second (Dummy audio driver); the Master bus has a limiter (audio/sfx.gd) with its ceiling at -1.5 dB) |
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
| 95 | A | G | Settings for shake, flash, bob, reduced motion (each one changes something) | pass | comfort.controls_found = 4 (needs == 4); comfort.walk_m = 7.4 (needs >= 3); probe.shake_level0_rms_deg = 0 (needs <= 0.0); probe.shake_half_ratio = 0.5 (needs >= 0.4); probe.shake_half_ratio = 0.5 (needs <= 0.6); probe.shake_reduced_rms_deg = 0 (needs <= 0.0); comfort.flash_on = 0.8 (needs > 0.2); comfort.flash_off = 0 (needs <= 0.0); comfort.flash_half_ratio = 0.5 (needs >= 0.4); comfort.flash_half_ratio = 0.5 (needs <= 0.6); comfort.hand_travel_bob_on = 0.23 (needs > 0.05); comfort.bob_off_ratio = 0.22 (needs <= 0.5); comfort.sprint_fov_widening_deg = 6 (needs >= 3); comfort.calm_hand_ratio = 0 (needs <= 0.5) (each control of the Comfort page is used and its effect measured: shake slider (size 0 and half), reduced motion (no shake, no sprint widening, hand still), flash slider (the hurt vignette is gone at 0 and half at 50), view bob (the hand travels much less while walking); the player must really have walked (3 m or more) for the hand numbers to count) |
| 96 | A | T | No full-screen flash over 3 per second | not measured | no script yet |
| 97 | A | P | No meaning by colour alone | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n ghost and ring use shape; kill marker and team scores use colour |
| 98 | B | T | Low quality halves particles and drops effect lights | pass | storm.low_vs_high_particles = 0.23 (needs <= 0.5); storm.low.lights_peak = 0 (needs == 0) (effect storm at Low against High) |
| 99 | B | T | Worst effect storm holds 60 fps on the Low target machine | not measured | needs the Low target machine; the development PC numbers are in the effect table; plan: ? optimisation stage |
| 100 | B | T | Node count returns to baseline 5 s after the storm | fail | 3 values of storm.*.nodes_delta, worst nodes_delta = 16 (needs <= 10); failing: storm.high.nodes_delta=16 (nodes 5 s after the storm minus nodes before it) |
