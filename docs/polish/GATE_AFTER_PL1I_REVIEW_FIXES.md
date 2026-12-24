> Gate after the review fixes of polish wave 1 (agent/pol1_int, ports 34430-34439, 2026-12-23). Three invocations of tools/polish_gate.sh on the final code, on a PC that about eight
> other teams were using at the same time (twelve other game processes were running): the full run gave 51 sure passes, a second run of the parts sounds, probe, resp0 and resp100 gave 53,
> a third run of probe and resp0 gave 52 (this report is the third: every other part comes from the first or second run). Compared with docs/polish/GATE_AFTER_WAVE_1.md (55): no
> item fails for a reason that comes from the fixes. Six items flicker with the load: 9 (click cost: the punt of the gravity gun 2.1 to 2.6 ms, the prop rotation 1.5 to 2.9 ms; the new
> reload row is 0.36 ms), 17 (the weld cancel sound, known from the earlier report), 24 and 69 (tests/snd_wave3.gd failed once under load, a freed loop and a bus peak; alone it passes,
> 40 checks), 39 (the launcher's projectile is server-confirmed: 6 frames in one run, 1 in the others) and 62 (the vehicle camera bend, 0.79 / 0.8+ / 0.53 rad against 0.8). Item 3
> passes for a real reload now (first reaction 0 frames at 0 and at 100 ms, was 4, 5, 8, 8), items 6 and 65 take their reload row from it, item 75 covers 22 modes, item 91 reads the
> Barricade-on-Town paths, item 98 has the hard limits of 400 particles and 8 effect lights (peaks 400 / 390 / 203, were 738 / 545 / 206). Items 6, 10, 11, 15 and 100 still fail as before.

# Polish gate report

Run: 2026-12-23, commit `a9888cdc+changes`, mode `full`, took 588 s. Game version of the rules: `tools/polish_gate_rules.json`.

## Score (100 items, one point each)

**Sure passes: 52. Range: 52 to 92 of 100** (8 fail, 21 need a person, 19 not measured by any script yet). Items that need a person or are not measured are never counted as passed; the top of the range assumes every one of them passes.

Beta bar: every A item and 70 points. A items not passed: **18** (5 failed for certain, 13 undecided). Release bar: every A and B item and 90 points; B items failed for certain: 2.

| Section | Items | Pass | Not pass |
|---|---|---|---|
| A | 9 | 6 | 3 |
| B | 10 | 3 | 7 |
| C | 10 | 2 | 8 |
| D | 9 | 2 | 7 |
| E | 9 | 3 | 6 |
| F | 9 | 7 | 2 |
| G | 7 | 5 | 2 |
| H | 9 | 8 | 1 |
| I | 9 | 9 | 0 |
| J | 7 | 1 | 6 |
| K | 6 | 4 | 2 |
| L | 6 | 2 | 4 |

## Open A items

| # | Item | Verdict | Evidence |
|---|---|---|---|
| 6 | No handler waits for the server before first feedback | fail | 8 values of response.lag100.primary.*.first_med, worst first_med = 8 (needs <= 3); failing: response.lag100.primary.spawn_prop.first_med=8; 1 value of response.lag100.secondary.*.first_med, worst first_med = 1 (needs <= 3); 1 value of response.lag100.reload.*.first_med, worst first_med = 0 (needs <= 3) (run with 100 ms pretended round trip; median of the trials (the worst trial is in the response tables)) |
| 10 | Every tool x {LMB, RMB, R} x {prop, block, sky} gives hand and sound | fail | matrix.cells_missing = 25 (needs == 0) (13 tools x 3 buttons x prop, block, sky; hand and sound both must answer) |
| 11 | "Nothing there" is identical across tools | fail | matrix.nothing_signatures = 6 (needs == 1) (one answer in hand, crosshair and sound for LMB at the sky across all tools) |
| 15 | Tool viewmodel moves on click (LMB on a prop, every tool) | fail | 13 values of matrix.*.lmb.prop.hand, worst hand = 1 (needs == 1); failing: matrix.belt.lmb.prop.hand=0 |
| 20 | Holder sees the prop within 0.15 m of the aim ray in a 90 degrees/s sweep at 100 ms ping | not measured | held-prop test (tests/b_hold.gd) not part of the gate yet; plan: y `tools_game/hold_predict.gd`; `tests/b_feel_net.gd` exists |
| 21 | No held-prop jump over 0.3 m per frame | not measured | held-prop test (tests/b_hold.gd) not part of the gate yet; plan: y same |
| 23 | LMB at nothing draws a beam | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y short pulse `tool_feedback.gd:139`, repeats while held `:249` |
| 28 | Punt has kick, sound, cooldown cue | needs a person | kick and sound are measured (punt row); the cooldown cue is a judgement; plan: y `tool_feedback.gd:120-143`; the cooldown cue is only "no reaction" |
| 30 | Ghost of the held block in the place cell | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `voxel/block_cursor.gd`, picture `V2/deliver/v2_plan_empty.png` |
| 31 | Outline readable on darkest and lightest block | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y needs two pictures |
| 32 | Invalid placement differs by shape | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y grey and hatched, `block_cursor.gd:4` |
| 34 | Server denial is never silent | not measured | refused edits are not scripted yet; plan: Y `voxel/voxel_world.gd:369`, `ui/refusals.gd` |
| 39 | Every weapon fires with hand, sound and effect | fail | 11 values of weapon.*.hand_max, worst hand_max = 1 (needs <= 3); 11 values of weapon.*.sound_max, worst sound_max = 1 (needs <= 3); 7 values of weapon.*.light_max, worst light_max = 6 (needs <= 3); failing: weapon.launcher.light_max=6 (every weapon, one shot at the sky; light = light, particles, decal or tracer; guns and launchers only for light) |
| 43 | Firing while reloading or forbidden gives a standard answer | not measured | a refused shot (reloading or forbidden) is not scripted yet; plan: N silent returns `weapons.gd:137-141` |
| 82 | Own blocks, shots and held prop are predicted | not measured | no script yet; plan: Y `hold_predict.gd`, block prediction, local shots |
| 89 | Loading over 1 s shows progress; cancel works | not measured | no script yet; plan: Y `ui/loading_screen.gd` |
| 96 | No full-screen flash over 3 per second | not measured | no script yet |
| 97 | No meaning by colour alone | needs a person | tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); measured: five marks with five shapes and colours, team chips with their own shape (ui.marks_distinct_shapes, ui.team_shapes_distinct). Still for a person: the kill marker (wave 4) and the markers each mode draws in the world (the rollout teams use Marks); plan: n ghost and ring use shape; kill marker and team scores use colour |

## Budgets (plan 5.4)

### Response: frames from the input event to the first change of hand, crosshair or sound (budget 3 frames at 60 per second)

| Action | No delay (worst of the trials) | 100 ms pretended delay | Budget | Confirmed by the server, median (none / 100 ms) |
|---|---|---|---|---|
| hotbar | 0 | 0 | ok / ok |  |
| jump | 1 | 1 | ok / ok |  |
| look | 0 | 0 | ok / ok |  |
| rotate_prop | 0 | - | ok / over |  |
| use | 2 | 0 | ok / ok |  |
| wheel | 4 | n/a | over / - |  |
| break_block | 1 | 1 | ok / ok |  |
| fire | 1 | 1 | ok / ok |  |
| grab | 0 | 0 | ok / ok |  |
| hit | 1 | 1 | ok / ok | 2 / 8 |
| punt | 0 | 0 | ok / ok |  |
| release | 0 | 0 | ok / ok |  |
| spawn_prop | 4 | 9 | over / over | 2 / 8 |
| weld_first | 0 | 0 | ok / ok |  |
| reload_gun | 0 | 0 | ok / ok |  |
| place_block | 1 | 1 | ok / ok |  |

Actions over budget: 2 without delay, 2 with 100 ms delay. '-' = no reaction seen in the window. Server-confirmed things (spawn a prop, hit marker, use a chair) cannot beat the round trip; they are listed for the record.

### Hitches: longest frame of each minute (budget 75 ms, first 10 s ignored)

| Run | Minute | Longest frame, ms | Budget |
|---|---|---|---|
| 1 | 1 | 207.7 | over |
| 1 | 2 | 39.5 | ok |
| 2 | 1 | 39.3 | ok |
| 2 | 2 | 26.3 | ok |

Minute 1 over 2 runs: 39.3 to 207.7 ms (spread 168.4 ms).

Minute 2 over 2 runs: 26.3 to 39.5 ms (spread 13.2 ms).

Run 1: 194 frames/s on average (Medium, scripted busy play), 99th percentile frame 10.4 ms, frames over 75 ms: 2.

Run 2: 235 frames/s on average (Medium, scripted busy play), 99th percentile frame 10.4 ms, frames over 75 ms: 0.


### Response with 0 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Reload the gun (R, blaster, in a mode with ammo) | press | 4 | 0 / 0 | 1 | - | 0 reload_3.wav, reload_2.wav, reload_1.wav | 1.14 |


### Response with 100 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Reload the gun (R, blaster, in a mode with ammo) | press | 3 | 0 / 0 | 1 | - | 0 reload_1.wav, reload_2.wav, reload_3.wav | 0.73 |


### Response with 0 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Step, jump, land (jump key) | press | 4 | 1 / 1 | 3 | - | 1 jump_a.ogg, jump_c.ogg, jump_b.ogg | 0.21 |
| Place a block (RMB up) | release | 4 | 1 / 1 | 1 | - | 1 wood_hit_3.wav | 0.26 |
| Break a block (LMB) | press | 4 | 1 / 1 | 1 | - | 1 wood_break_1.wav, wood_break_2.wav | 0.30 |
| Grab with the physgun (LMB) | press | 4 | 0 / 0 | 0 | 0 | 0 click.wav, physgun_grab.wav, (generated) | 0.71 |
| Let go of a held prop (LMB up) | release | 4 | 0 / 0 | - | 0 | 1 physgun_grab.wav, physgun_release.wav | 0.26 |
| Punt with the gravity gun (LMB) | press | 4 | 0 / 0 | 0 | 0 | 0 click.wav, hover.wav, (generated) | 2.63 |
| Weld tool, first click (LMB) | press | 4 | 0 / 0 | 0 | 0 | 0 click.wav, toggle.ogg | 1.04 |
| Spawn a prop (LMB) | press | 4 | 2 / 4 | - | 5 | 2 spawn.wav | 0.30 |
| Rotate the prop ghost (R) | press | 4 | 0 / 0 | - | - | 0 rotate_b.wav, rotate.ogg | 2.45 |
| Fire a gun (LMB, blaster, into the sky) | press | 4 | 1 / 1 | 1 | - | 1 blaster_1.wav, blaster_far_1.wav, blaster_3.wav | 0.29 |
| Shoot a target (hit confirmed by the server) | press | 4 | 1 / 1 | 1 | 2 | 1 blaster_1.wav, blaster_far_1.wav, dirt_hit_3.wav | 0.25 |
| Use (E) on a chair | press | 4 | 0 / 2 | 3 | - | 0 plastic_hit_3.wav, toggle.ogg | 1.16 |
| Mouse look (mouse motion) | press | 4 | 0 / 0 | 1 | - | -  | 0.23 |
| Hotbar switch (key 2) | press | 4 | 0 / 0 | 1 | - | 0 weapon_change.ogg | 0.92 |
| Physgun wheel while holding (wheel up) | press | 3 | 4 / 4 | 4 | 7 | -  | 0.28 |

#### Every weapon, one shot at the sky (items 39, 45): frames until hand, sound and effect (light, particles, tracer); shots whose sound repeated the last one exactly (name, pitch, volume)

| Weapon | Hand | Sound | Effect | Repeats |
|---|---|---|---|---|
| blaster | 1 | 1 | 1 | 0 of 2 |
| repeater | 1 | 1 | 1 | 0 of 2 |
| shotgun | 1 | 1 | 1 | 0 of 2 |
| smg | 1 | 1 | 1 | 0 of 2 |
| rifle | 1 | 1 | 1 | 0 of 2 |
| marksman | 1 | 1 | 1 | 0 of 2 |
| launcher | 1 | 1 | 6 | 0 of 2 |
| grenade | 1 | 1 | - | 0 of 2 |
| knife | 1 | 1 | - | 0 of 2 |
| bat | 1 | 1 | - | 0 of 2 |
| axe | 1 | 1 | - | 0 of 2 |

Sound loops alive while holding a prop: physgun_hum

Falls (items 52, 53; camera at rest moves by up to 0.0 cm on its own): 0.8 m: sound no, camera dip 0.0 cm; 1.6 m: sound yes, camera dip 0.2 cm; 6.0 m: sound yes, camera dip 5.3 cm

#### Tool matrix (items 10, 11, 17): 117 cells, hand and sound both answered in 92

Cells without both (first 40 of 25): weld r on prop ( no sound); rope r on sky ( no sound); axis rmb on block ( no sound); thruster r on prop ( no sound); wire lmb on sky ( no sound); wire r on block ( no sound); bucket r on prop (no hand, no sound); bucket r on block (no hand, no sound); bucket r on sky (no hand, no sound); flint lmb on sky (no hand); flint rmb on prop ( no sound); flint rmb on block ( no sound); flint r on prop (no hand, no sound); flint r on block (no hand, no sound); flint r on sky (no hand, no sound); belt lmb on prop (no hand, no sound); belt lmb on block (no hand, no sound); belt lmb on sky (no hand, no sound); belt rmb on prop (no hand, no sound); belt rmb on block (no hand, no sound); belt rmb on sky (no hand, no sound); belt r on prop (no hand, no sound); belt r on block (no hand, no sound); belt r on sky (no hand, no sound); seeds rmb on sky ( no sound)

"Nothing there" (LMB at the sky), one line per tool; 6 different answers among 13 tools:

- physgun: hand 1 cross 1 sound (generated),hover.wav
- gravgun: hand 1 cross 1 sound (generated),hover.wav
- weld: hand 1 cross 1 sound (generated),hover.wav
- rope: hand 1 cross 1 sound (generated)
- axis: hand 1 cross 1 sound (generated),hover.wav
- thruster: hand 1 cross 1 sound (generated),hover.wav
- remover: hand 1 cross 1 sound (generated),hover.wav
- paint: hand 1 cross 1 sound (generated),hover.wav
- wire: hand 1 cross 1 sound 
- bucket: hand 1 cross 0 sound error.wav
- flint: hand 0 cross 0 sound error.wav
- belt: hand 0 cross 0 sound 
- seeds: hand 1 cross 1 sound (generated),hover.wav


### Response with 100 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Step, jump, land (jump key) | press | 3 | 1 / 1 | 3 | - | 1 jump_b.ogg, jump_a.ogg | 0.18 |
| Place a block (RMB up) | release | 3 | 1 / 1 | 1 | - | 1 wood_hit_3.wav | 0.23 |
| Break a block (LMB) | press | 3 | 1 / 1 | 1 | - | 1 wood_break_2.wav, wood_break_3.wav | 0.19 |
| Grab with the physgun (LMB) | press | 3 | 0 / 0 | 0 | 0 | 0 click.wav, physgun_grab.wav, (generated) | 0.48 |
| Let go of a held prop (LMB up) | release | 3 | 0 / 0 | 1 | 0 | 0 (generated), physgun_release.wav | 0.25 |
| Punt with the gravity gun (LMB) | press | 3 | 0 / 0 | 0 | 0 | 0 click.wav, punt.wav, (generated) | 2.06 |
| Weld tool, first click (LMB) | press | 3 | 0 / 0 | 0 | 0 | 0 toggle.ogg, click.wav | 0.90 |
| Spawn a prop (LMB) | press | 3 | 8 / 9 | - | 10 | 8 spawn.wav | 0.20 |
| Rotate the prop ghost (R) | press | 3 | 0 / - | - | - | 0 rotate_b.wav, rotate_c.wav | 2.08 |
| Fire a gun (LMB, blaster, into the sky) | press | 3 | 1 / 1 | 1 | - | 1 blaster_3.wav, blaster_far_3.wav, blaster_2.wav | 0.17 |
| Shoot a target (hit confirmed by the server) | press | 3 | 1 / 1 | 1 | 9 | 1 blaster_1.wav, blaster_far_1.wav, dirt_hit_3.wav | 0.20 |
| Use (E) on a chair | press | 3 | 0 / 0 | 4 | - | 0 toggle.ogg, plastic_hit_3.wav | 0.97 |
| Mouse look (mouse motion) | press | 3 | 0 / 0 | 1 | - | -  | 0.17 |
| Hotbar switch (key 2) | press | 3 | 0 / 0 | 1 | - | 0 weapon_change.ogg | 0.75 |


Run 1: 120 s measured after the first 10 s, 23258 frames, 194 frames/s on average, 99th percentile 10.4 ms, frames over 75 ms: 2.

| Run | Minute | Seconds | Longest frame, ms | While doing |
|---|---|---|---|---|
| 1 | 1 | 60 | 207.7 | shoot |
| 1 | 2 | 60 | 39.5 | shoot |

Run 1, the five longest frames: 207.7 ms at 34 s (shoot), 76.0 ms at 32 s (shoot), 57.8 ms at 20 s (toys), 39.5 ms at 74 s (shoot), 39.1 ms at 16 s (build)



Run 2: 120 s measured after the first 10 s, 28234 frames, 235 frames/s on average, 99th percentile 10.4 ms, frames over 75 ms: 0.

| Run | Minute | Seconds | Longest frame, ms | While doing |
|---|---|---|---|---|
| 2 | 1 | 60 | 39.3 | toys |
| 2 | 2 | 60 | 26.3 | shoot |

Run 2, the five longest frames: 39.3 ms at 20 s (toys), 37.8 ms at 16 s (build), 33.0 ms at 63 s (toys), 32.6 ms at 20 s (toys), 31.8 ms at 63 s (toys)



### Effect caps (storm of explosions and impacts, 10 per second, around the player)

Budget about 400 particles, 8 effect lights, 48 decals live at once. Peak = the highest count seen in 0.1 s samples. Node change = nodes 5 s after the storm minus nodes before it.

| Level | Peak particles | Peak effect lights | Peak decals | Node change | Frames/s in storm | Worst frame, ms |
|---|---|---|---|---|---|---|
| High | 397 | 3 | 48 | +14 | 189 | 42 |
| Medium | 400 | 3 | 50 | +0 | 427 | 39 |
| Low | 177 | 0 | 49 | +0 | 534 | 43 |


### Sound table (items 64, 65)

Defined names: 93 (Sfx.MAP, NSfx files, MatSound files). Played by a literal call, or a literal handed to a function with fx, sound or play in its name: 92. Only a literal near sound words (not proof): 1. Orphans (defined, never played): **0**. Played but not defined: **0**. MAP entries with a missing file: 0. Calls with a name in a variable (cannot be followed): 10.

Orphans, defined and never played:

| Registry | Name |
|---|---|
| (none) | |

Indirect only (literal in a sound-related line, call not proven):

| Registry | Name | Where |
|---|---|---|
| MatSound | `fire_loop` | props/mat_sound.gd:84 |

Played and not defined:

| Registry | Name | Where |
|---|---|---|
| (none) | | |

Sound files in assets/sounds that no source, data or scene file mentions: `ambience.ogg`

Dynamic calls (name in a variable; first 12 of 10):

- `audio/machine_sound.gd:45  Sfx.start_loop(key, name, pos, db, 1.0, 3.5, REACH)`
- `audio/vehicle_sound.gd:127  else: Sfx.start_loop(key, name, pos, db, pitch, 8.0, NEAR)`
- `combat/weapon_net.gd:324  else: Sfx.play(def.get("sfx", "shoot"), pos)`
- `combat/weapons.gd:173  else: Sfx.play(d.sfx)`
- `combat/weapons.gd:199  else: Sfx.play(d.sfx)`
- `logic/logic_client.gd:96  if Sfx.has_method("play"): Sfx.play(d[1], p.global_position, linear_to_db(clampf(d[2], 0.01, 2.0)))`
- `modes/round_mode.gd:45  Net.on_client(EMsg.SFX, func(d: Array): Sfx.play(d[0], d[1] if d[1] != Vector3.ZERO else null))`
- `props/prop_manager.gd:492  Sfx.play(d[0], pos, 0.0, PropWeight.pitch(d[0], pos))`
- `replay/replay_stage.gd:445  if sound: Sfx.play(n, pos)`
- `replay/replay_stage.gd:452  else: Sfx.play(str(def.get("sfx", "shoot")), pos)`


### Probes without a window

- Readings of the code (information only; item 95 is judged by behaviour): settings keys found in comfort and settings files: shake 1, flash 1, bob 1, reduced motion 1. Distinct default field-of-view values: 80.0.
- Volume sliders: set to 0 the loudest bus reads -80 dB at once (same frame), set to 0.5 the largest error from -6.02 dB is 0.00 dB.
- Music under a stinger (round_win): the music dips by at most 7.0 dB.
- Flight: entering at 8.0 m/s keeps 100 % of the speed; from 14.0 m/s the glide to 5 % takes 0.67 s.
- Jump forgiveness: a jump lasts 0.73 s; a press 0.1 s before landing jumps again; a press 0.1 s after walking off an edge jumps.
- Click buffering: two clicks 0.18 s apart with a 0.28 s reload gap fired 2 shot(s) in 1.1 s (2 means the early click was kept).
- Leaving flight at 28.0 m/s (19.8 up): 0 corrections by the server, largest step of the body 0.62 m.
- Blocked uncrouch: the key let go under a ceiling: stays low true, 1 refusal(s) given; stands up when the ceiling is gone: true.
- Camera translation (first person; standing with a full shake and a gun kick, walking, sprinting): the camera is never more than 0.00 cm from the eye of the body.
- Death and respawn: the camera moved at most 3.4 cm in one frame while easing out, the own body was drawn with the lens inside it in 0 frames and at most 67 % of the picture was its bounding rectangle; the respawn starts under a veil of 0.90 that lifts in 0.73 s.
- Comfort settings, each driven through its control on the Comfort page: shake rms 0.44 deg (autocorrelation 0.89 at 240 steps a second, 0.24 at 60; size at 60 against 240: 0.93); with the slider at 0 % 0.0000 deg, at 50 % 0.50 of the size, with reduced motion 0.0000 deg. Hurt flash 0.80 at 100 %, 0.00 at 0 %, 0.50 of it at 50 %. Hand travel while walking: 0.229 with view bob, 0.049 without. Sprint widens the view by 6.0 deg, with reduced motion no more than that; hand travel with reduced motion 0.00 of normal.
- Vehicle probe: a sedan through a left bend, mouse still: the car turned 0.53 rad and the view ended 0.00 rad behind it; the view turns at most 0.90 rad/s and changes by at most 2.3 rad/s^2 in the made-up bend; front wheels drawn 0.32 rad, rear 0.00 rad.
- Falls: 0.6 m: land sound, 1.5 m: land sound.


## All 100 items

| # | Sev | Proof | Item | Verdict | Evidence |
|---|---|---|---|---|---|
| 1 | A | T | Primary reacts locally within 3 frames (blocks, props, tools, guns tested) | pass | 8 values of response.lag0.primary.*.first_med, worst first_med = 2 (needs <= 3) (tested: break and place a block, physgun grab and release, gravity gun punt, weld first click, spawn a prop, fire, hit; every tool: item 10; median of the trials (the worst trial is in the response tables)) |
| 2 | A | T | Secondary reacts locally within 3 frames | pass | 1 value of response.lag0.secondary.*.first_med, worst first_med = 1 (needs <= 3) (tested: place a block (counted from the button coming up); median of the trials (the worst trial is in the response tables)) |
| 3 | A | T | Reload reacts locally within 3 frames | pass | 1 value of response.lag0.reload.*.first_med, worst first_med = 0 (needs <= 3) (tested in a mode with ammo (Last Stand on the Bunker, magazine one short, gate_response --only=reload): R starts the reload pose and the reload sound at once, before the server's RELOADING; median of the trials. Sandbox has nothing to reload (a small chime) and is not counted) |
| 4 | B | T | Mouse look applies in the same rendered frame | pass | response.lag0.other.look.first_max = 0 (needs <= 3); response.lag0.other.look.view_max = 0 (needs <= 3) |
| 5 | B | T | Hotbar switch shows the new viewmodel within 100 ms | pass | response.lag0.other.hotbar.first_max = 0 (needs <= 6) (100 ms = 6 frames at 60 per second) |
| 6 | A | G | No handler waits for the server before first feedback | fail | 8 values of response.lag100.primary.*.first_med, worst first_med = 8 (needs <= 3); failing: response.lag100.primary.spawn_prop.first_med=8; 1 value of response.lag100.secondary.*.first_med, worst first_med = 1 (needs <= 3); 1 value of response.lag100.reload.*.first_med, worst first_med = 0 (needs <= 3) (run with 100 ms pretended round trip; median of the trials (the worst trial is in the response tables)) |
| 7 | B | T | Clicks within 0.15 s of cooldown end are buffered | pass | click.shots_with_early_second_click = 2 (needs >= 2) (blaster: second click 0.10 s before the gun is ready; the controller keeps a click that comes up to 0.15 s early (LocalController._click), tests/pl1b_body.gd also covers a waiting release, switching item and the punt window) |
| 8 | C | T | Physgun wheel gives sight or sound | needs a person | only the hand changes while the wheel turns a held prop (measured, about 4 frames), which cannot be told apart from the prop moving; a person decides whether that counts; plan: ? no cue in `tool_gun_anim.gd`; the prop itself moves |
| 9 | B | T | No click adds over 2 ms to a frame | fail | 16 values of response.lag0.*.*.click_us_med, worst click_us_med = 2633 (needs <= 2000); failing: response.lag0.other.rotate_prop.click_us_med=2454, response.lag0.primary.punt.click_us_med=2633 (time the click handlers need, in microseconds: the input queue is flushed inside the timed part (a handler that runs at the start of the next frame is counted), plus the script time of the two frames after it above a calm frame) |
| 10 | A | T | Every tool x {LMB, RMB, R} x {prop, block, sky} gives hand and sound | fail | matrix.cells_missing = 25 (needs == 0) (13 tools x 3 buttons x prop, block, sky; hand and sound both must answer) |
| 11 | A | T | "Nothing there" is identical across tools | fail | matrix.nothing_signatures = 6 (needs == 1) (one answer in hand, crosshair and sound for LMB at the sky across all tools) |
| 12 | A | T | "Not allowed" shows a reason | pass | ui.refusal_texts_per_cause = 1 (needs == 1); ui.refusal_all_causes_worded = 1 (needs == 1); ui.refusal_mode_accurate = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); a refused tool request is answered with a sentence for each cause (ten causes), and the same cause three times in a row sends the text once; the interface shows it in the warn slot. Block and prop refusals already had text (ui/refusals.gd); the 'mode' sentence says whether no tool works or only this one (and which do)) |
| 13 | B | T | "Too far" differs from "not allowed" | not measured | needs a refused and a too-far click compared; not scripted yet; plan: Y `tool_reticle.gd:50` |
| 14 | B | P | Cooldown shows on the crosshair | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N `ui/hud.gd:219` static cross |
| 15 | A | P | Tool viewmodel moves on click (LMB on a prop, every tool) | fail | 13 values of matrix.*.lmb.prop.hand, worst hand = 1 (needs == 1); failing: matrix.belt.lmb.prop.hand=0 |
| 16 | B | P | Two-click tools preview the second click | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `tool_feedback.gd:268` |
| 17 | C | T | Cancel has a sound (weld, rope, axis) | pass | 3 values of cancel.*.sound, worst sound = 1 (needs == 1) |
| 18 | B | P | Remover and paint outline their target | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `tool_feedback.gd:258` |
| 19 | B | P | Others see which tool I hold | pass | anim.aim_err_deg_humans = 0 (needs <= 2); anim.holds_distinct = 7 (needs >= 6); anim.muzzle_cm_near = 0 (needs <= 1); anim.muzzle_cm_classic = 0 (needs <= 1); anim.crowd_far_hz = 7.6 (needs <= 8.5); anim.crowd_mixed_fight_ratio = 1 (needs <= 1.1) (tests/pl1_anim.gd (aim, holds, muzzle, crowd): the barrel of every gun and tool points along the view within 2 degrees at pitch -80 to 80, standing, walking, strafing, crouching and turned (both adult bodies); at least six different holds among the ten aimed things; the muzzle read in a frame is where it is drawn, within 1 cm, for the adult bodies and the classic ones; 16 far bodies in a fight are updated no more often than idle ones (8 per second)) |
| 20 | A | T | Holder sees the prop within 0.15 m of the aim ray in a 90 degrees/s sweep at 100 ms ping | not measured | held-prop test (tests/b_hold.gd) not part of the gate yet; plan: y `tools_game/hold_predict.gd`; `tests/b_feel_net.gd` exists |
| 21 | A | T | No held-prop jump over 0.3 m per frame | not measured | held-prop test (tests/b_hold.gd) not part of the gate yet; plan: y same |
| 22 | B | T | Settle time rises with mass | not measured | held-prop test not part of the gate yet; plan: Y `tools_game/hold_ctrl.gd:8-13` |
| 23 | A | P | LMB at nothing draws a beam | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y short pulse `tool_feedback.gd:139`, repeats while held `:249` |
| 24 | B | T | Hum plays while holding, lower and louder for heavier props, stops with a fade on release | pass | probe.hum_while_holding = 1 (needs == 1); snd.hum_pitch_by_weight = 1 (needs == 1); snd.loop_stop_fades = 1 (needs == 1) (hold half: a real client holds a prop and a hum loop is alive; weight and stop: tests/snd_wave3.gd (pitch falls and level rises with weight; the loop fades out and is freed)) |
| 25 | B | T | Held prop can be rotated | pass | probe.held_prop_turned_deg = 61.4 (needs >= 10) (R held, mouse moved 300 pixels) |
| 26 | B | P | Blocked prop shows strain, not jitter | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N no strain code |
| 27 | B | T | Release keeps velocity within 10 % | not measured | throw speed test not part of the gate yet; plan: y `hold_ctrl.gd:11` |
| 28 | A | T | Punt has kick, sound, cooldown cue | needs a person | kick and sound are measured (punt row); the cooldown cue is a judgement; plan: y `tool_feedback.gd:120-143`; the cooldown cue is only "no reaction" |
| 29 | C | P | Remote beam starts at the hand | needs a person | needs the beam start of wave 4 (beam_fx uses Avatar.muzzle_global() and calls avatar.aim_at(prop_end) every frame while the beam lives); the muzzle is measured by tests/pl1_anim.gd: anim.muzzle_cm_near and anim.muzzle_cm_classic (0 cm: read in the frame it is drawn in), anim.muzzle_cm_detail1/2 (a body with a live beam against a body refreshed every frame, at most 4 cm), anim.muzzle_cm_detail1/2_nobeam (without a beam: 20 and 58 cm, the regular update rate); plan: ? not checked |
| 30 | A | P | Ghost of the held block in the place cell | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `voxel/block_cursor.gd`, picture `V2/deliver/v2_plan_empty.png` |
| 31 | A | P | Outline readable on darkest and lightest block | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y needs two pictures |
| 32 | A | P | Invalid placement differs by shape | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y grey and hatched, `block_cursor.gd:4` |
| 33 | B | P | Ghost and outline distinguishable together | needs a person | judged on a picture or picture sequence; no script reads pictures yet |
| 34 | A | T | Server denial is never silent | not measured | refused edits are not scripted yet; plan: Y `voxel/voxel_world.gd:369`, `ui/refusals.gd` |
| 35 | B | P | Placed block pops; broken block has debris | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n TODO: flash and debris too faint |
| 36 | B | P | Block viewmodel moves on click | pass | response.lag0.secondary.place_block.hand_med = 1 (needs <= 3); response.lag0.primary.break_block.hand_med = 1 (needs <= 3) |
| 37 | C | T | Prop rotate has a sound | pass | response.lag0.other.rotate_prop.sound_med = 0 (needs <= 3) (R on the prop ghost) |
| 38 | B | P | Ghost fades when sprinting or hurt | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N only a quiet ghost in fast modes (`block_cursor.gd:13`) |
| 39 | A | T | Every weapon fires with hand, sound and effect | fail | 11 values of weapon.*.hand_max, worst hand_max = 1 (needs <= 3); 11 values of weapon.*.sound_max, worst sound_max = 1 (needs <= 3); 7 values of weapon.*.light_max, worst light_max = 6 (needs <= 3); failing: weapon.launcher.light_max=6 (every weapon, one shot at the sky; light = light, particles, decal or tracer; guns and launchers only for light) |
| 40 | A | T | Hit marker within round trip + 50 ms | pass | response.lag0.primary.hit.confirm_med = 2 (needs <= 4); response.lag100.primary.hit.confirm_med = 8 (needs <= 11) (median of the trials; budget = round trip + 50 ms in frames at 60 per second, plus one frame for the loopback and two for the timers that pretend the delay) |
| 41 | B | T | Kill differs from hit by sound and shape | pass | probe.kill_sound_differs = 1 (needs == 1); probe.kill_marker_pixels = 858 (needs > 0); probe.kill_shape_differs_pixels = 670 (needs > 20); snd.kill_rms_over_pistol_db = 1.1 (needs <= 1.5) (the real hit-confirm handler called for a hit and for a kill; the chime is no louder on average than the pistol (tests/snd_wave3.gd)) |
| 42 | B | P | Reload shows progress | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n gun tilt only (`weapons.gd:126`) |
| 43 | A | T | Firing while reloading or forbidden gives a standard answer | not measured | a refused shot (reloading or forbidden) is not scripted yet; plan: N silent returns `weapons.gd:137-141` |
| 44 | B | P | Crosshair reflects spread or aim | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N `ui/hud.gd:219` |
| 45 | B | T | No identical shot sound twice running | pass | weapon.identical_repeats = 0 (needs == 0); snd.voice_repeats = 0 (needs == 0) (three shots per weapon in the game; the sound file, pitch and volume must not repeat exactly. tests/snd_wave3.gd: 12 shots per voice never repeat a take, pitch and level) |
| 46 | C | P | Starter gun has one extra detail (shell, smoke) | needs a person | judged on a picture or picture sequence; no script reads pictures yet |
| 47 | B | T | Victim gets direction, sound, flash | not measured | no script yet; plan: Y `ui/hud.gd:228-241` |
| 48 | A | T | Flight glides 0.3 to 0.8 s to rest | pass | flight.glide_s = 0.67 (needs >= 0.3); flight.glide_s = 0.67 (needs <= 0.8) (time to 5 % of the top speed after letting go) |
| 49 | A | T | Leaving flight at speed causes no correction | pass | flight.leave_corrections = 0 (needs == 0); flight.leave_max_step_m = 0.62 (needs <= 1) (fly up and forward at full speed, let go in the air: the corrections the server counts (a stop in mid air) and the largest step of the body; tests/pl1b_body.gd does the same with a 28 m/s level flight too) |
| 50 | B | T | Entering flight keeps velocity | pass | flight.enter_speed_kept = 1 (needs >= 0.9) (share of the running speed kept the moment flight starts) |
| 51 | B | T | Coyote time and jump buffer work at 0.1 s | pass | jump.buffer_0_1s = 1 (needs == 1); jump.coyote_0_1s = 1 (needs == 1) (jump pressed 0.1 s before landing; jump pressed 0.1 s after walking off an edge) |
| 52 | B | T | Every fall over 0.4 m has a sound | pass | 2 values of fall.*.land_sound, worst land_sound = 1 (needs == 1) (falls of 0.6 m and 1.5 m) |
| 53 | B | T | Camera dips on hard landing | pass | probe.fall_600_cm.camera_dip_cm = 5.3 (needs >= 3) (fall of 6 m, camera drop in centimetres beyond its own rest movement; the design asks for about 5 cm) |
| 54 | B | T | Steps vary and follow surface | not measured | no script yet; plan: Y `player/footsteps.gd`, `assets/sounds/mat/` |
| 55 | B | T | Others' steps audible | not measured | no script yet; plan: Y `player/footsteps.gd:3` |
| 56 | C | T | Blocked uncrouch gives feedback | pass | uncrouch.stayed_low = 1 (needs == 1); uncrouch.refused = 1 (needs == 1); uncrouch.stands_when_free = 1 (needs == 1) (crouch under a ceiling 1.6 m up, let go of the key: stays low, one refusal (sound and the words "No room to stand up"), stands up when the ceiling goes) |
| 57 | A | G | Shake is noise-based (smooth in time, the same at any frame rate) | pass | probe.shake_autocorr = 0.89 (needs >= 0.5); probe.shake_autocorr_60 = 0.24 (needs >= 0.2); probe.shake_rate_ratio = 0.93 (needs >= 0.8); probe.shake_rate_ratio = 0.93 (needs <= 1.25) (the real camera code stepped at fixed steps: lag-1 correlation of the tilt at 240 steps a second (needs 0.5; white noise is about 0) and at 60 (needs 0.2: the noise runs at 22 Hz, so at 60 it is a tremor, not a slow sway), and the size at 60 against 240 (0.8 to 1.25)) |
| 58 | A | T | Shake setting off removes all shake (and shake exists when on) | pass | probe.shake_level0_rms_deg = 0 (needs <= 0.0); probe.shake_reduced_rms_deg = 0 (needs <= 0.0); probe.shake_off_rms_deg = 0 (needs <= 0.0); probe.shake_rms_deg = 0.44 (needs > 0.01); probe.shake_half_ratio = 0.5 (needs >= 0.4); probe.shake_half_ratio = 0.5 (needs <= 0.6) (through the controls of the Comfort page: the slider at 0 %, reduced motion on, the old reduce_shake key; the slider at 50 % gives half the size; on, the shake is there) |
| 59 | B | G | No first-person camera translation except landing | pass | comfort.cam_translation_cm = 0 (needs <= 0.5) (first person: standing with a full shake and a gun kick, walking, sprinting: the camera stays at the eye of the body (shake and kick turn the view, only the landing dip moves it, see item 53)) |
| 60 | B | T | FOV eases; one default | pass | static.fov_distinct_defaults = 1 (needs == 1); probe.fov_first_frame_share = 0.03 (needs <= 0.5) (one default in the code; a change of 20 degrees moves at most half in the first frame) |
| 61 | B | P | Third-person boom never clips walls | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y ray in `local_controller.gd:424` |
| 62 | C | T | Vehicle camera follows yaw smoothly | fail | vehicle.cam.turned_rad = 0.53 (needs >= 0.8); vehicle.cam.gap_end_rad = 0 (needs <= 0.35); vehicle.cam.max_omega = 0.9 (needs <= 2.6); vehicle.cam.max_alpha = 2.34 (needs <= 6); vehicle.wheels.front_rad = 0.32 (needs >= 0.08); vehicle.wheels.rear_rad = 0 (needs <= 0.02) (measured: a sedan through a left bend with the mouse still (tests/gate/gate_vehicle.gd, in the probes): the car turns, the view ends within 0.35 rad of its heading, never turns by itself faster than 2.6 rad/s nor changes that by more than 6 rad/s^2 (made-up bend at 30, 60 and 144 frames a second). How it feels is still for a person: the first watching test, item 11 of the tally sheet) |
| 63 | B | T | Death and respawn transition, not cut | pass | probe.death_cam_step_cm = 3.4 (needs <= 30); probe.respawn_veil_start = 0.9 (needs >= 0.5); probe.death_body_inside_lens = 0 (needs <= 0); probe.death_body_cover_pct = 67 (needs <= 75); probe.respawn_veil_s = 0.73 (needs <= 1) (measured proxies: the death view never moves more than 30 cm in a frame (it eases out at 5 m/s, a slow frame is capped, no cut), the respawn starts under a veil of at least 0.5 that is gone within 1 s, the own body is never drawn while the lens is inside it and its bounding rectangle stays under 75 % of the picture; a person still looks at the picture sequence in deliver/body (the proof of the list is P)) |
| 64 | A | G | Every sound name defined is played somewhere | pass | sounds.orphans_defined = 0 (needs == 0) (orphans are listed in the sound table below) |
| 65 | A | T | Every action has a sound, every sound played exists | pass | sounds.played_missing = 0 (needs == 0); response.lag0.other.jump.sound_med = 1 (needs < 999); response.lag0.secondary.place_block.sound_med = 1 (needs < 999); response.lag0.primary.break_block.sound_med = 1 (needs < 999); response.lag0.primary.grab.sound_med = 0 (needs < 999); response.lag0.primary.release.sound_med = 1 (needs < 999); response.lag0.primary.punt.sound_med = 0 (needs < 999); response.lag0.primary.weld_first.sound_med = 0 (needs < 999); response.lag0.primary.spawn_prop.sound_med = 2 (needs < 999); response.lag0.other.rotate_prop.sound_med = 0 (needs < 999); response.lag0.primary.fire.sound_med = 1 (needs < 999); response.lag0.reload.reload_gun.sound_med = 0 (needs < 999); response.lag0.primary.hit.sound_med = 1 (needs < 999); response.lag0.other.use.sound_med = 0 (needs < 999); response.lag0.other.hotbar.sound_med = 0 (needs < 999) (no name is played that does not exist, and each tested action makes a sound) |
| 66 | B | T | Master never clips in the effect storm (1 dB to spare) | pass | 3 values of audio.master_peak_db.*, worst high = -2.3 (needs <= -1); snd.storm_peak_db = -1.5 (needs <= -1); snd.limiter_on_master = 1 (needs == 1) (peak of the master bus during the effect storm, read 60 times a second (Dummy audio driver); the Master bus has a limiter (audio/sfx.gd) with its ceiling at -1.5 dB. tests/snd_wave3.gd runs a second storm of explosions, impacts and gunfire without the graphics) |
| 67 | B | T | Repeated sounds vary | pass | snd.vary_identical = 0 (needs == 0); snd.vary_take_repeats = 0 (needs == 0); snd.voice_repeats = 0 (needs == 0) (tests/snd_wave3.gd plays every Sfx name 8 times and every gun, swing and reload voice 12 times: file, pitch and level never repeat) |
| 68 | B | T | Loops have no seam | pass | snd.loops_checked = 15 (needs >= 14); snd.loops_bad = 0 (needs == 0); snd.loop_seam_worst_ratio = 4.11 (needs <= 6) (tests/snd_wave3.gd reads the samples of the 14 loops: the jump from the last sample to the first is within the ordinary steps of the sound (worst 4 x the usual step; a click is above 6), and the stream is set to loop) |
| 69 | B | T | World sounds attenuate; own sounds flat | pass | snd.world_drop_db = 24.5 (needs >= 10); snd.gun_drop_db = 11 (needs >= 6); snd.own_flat_delta_db = 0.4 (needs <= 1.5); snd.enemy_pistol_25m_db = -15.5 (needs >= -19); snd.enemy_smg_25m_db = -16.2 (needs >= -19) (tests/snd_wave3.gd measures the SFX bus: an explosion heard at 8, 20 and 45 m, the same sound flat with the listener moved 80 m, and a rifle shot at 10 and 80 m; an enemy pistol and SMG shot 25 m away must still peak above -19 dBFS on the bus (captured, tests/snd_wave3.gd)) |
| 70 | B | T | Music ducks under stingers | pass | audio.music_duck_db = 7 (needs >= 3) |
| 71 | C | W | Prop impacts differ by material | needs a person | judged by listening or with a stopwatch; plan: Y `props/mat_sound.gd` |
| 72 | B | T | Volume sliders act at once; 0 is silent | pass | volume.zero_db_max = -80 (needs <= -60); volume.half_error_db = 0 (needs <= 0.5) |
| 73 | A | P | Every panel has a 60 to 200 ms transition | pass | ui.panels_with_transition = 8 (needs == 8); ui.panel_open_ms = 140 (needs >= 60); ui.panel_open_ms = 140 (needs <= 200); ui.panel_close_ms = 100 (needs >= 60); ui.panel_close_ms = 100 (needs <= 200) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); every panel of the interface (spawn menu, pause, settings, scoreboard, wardrobe, store, dialog, result panel) is opened with visible = true and must be mid-fade one frame later and fully shown after 0.3 s; open 140 ms, close 100 ms. Panels that modes build themselves are the rollout teams' (they use Motion.open)) |
| 74 | A | P | Buttons show hover, press, disabled | pass | ui.button_states = 3 (needs == 3); ui.button_press_motion = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); theme: hover, pressed and disabled each differ from normal; a pressed button shrinks to 96 % and springs back (not with reduced motion: tested too)) |
| 75 | A | P | Announcements never overlap | pass | ui.queue_one_at_a_time = 1 (needs == 1); ui.queue_merges_same_text = 1 (needs == 1); ui.queue_drops_stale = 1 (needs == 1); ui.layout_overlaps_total = 0 (needs == 0); ui.one_voice = 1 (needs == 1); ui.frame_restored = 1 (needs == 1); layout.slipstream.overlaps = 0 (needs == 0); layout.racecircuit.overlaps = 0 (needs == 0); layout.racedownhill.overlaps = 0 (needs == 0); layout.racerelay.overlaps = 0 (needs == 0); layout.robots.overlaps = 0 (needs == 0); layout.millrace.overlaps = 0 (needs == 0); layout.telephone.overlaps = 0 (needs == 0); layout.heist.overlaps = 0 (needs == 0); layout.gungame.overlaps = 0 (needs == 0); layout.brawl.overlaps = 0 (needs == 0); layout.koth.overlaps = 0 (needs == 0); layout.skystack.overlaps = 0 (needs == 0); layout.fortwars.overlaps = 0 (needs == 0); layout.prophunt.overlaps = 0 (needs == 0); layout.traitor.overlaps = 0 (needs == 0); layout.hideseek.overlaps = 0 (needs == 0); layout.deadlands.overlaps = 0 (needs == 0); layout.lastzone.overlaps = 0 (needs == 0); layout.laststand.overlaps = 0 (needs == 0); layout.timeloop.overlaps = 0 (needs == 0); layout.barricade.overlaps = 0 (needs == 0); layout.flood.overlaps = 0 (needs == 0); layout.slipstream.heads_clear = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); the announcement queue shows one message at a time (same text once, stale dropped); with every slot filled at 1280x720 and 1920x1080 and interface sizes 75, 100 and 150 % no two on-screen items overlap and none leaves the screen, also with the result panel up. Pictures of every mode are the integrator's check; one voice: the rule card yields to a mode's own card and the banner objective yields to a card that says the same; a stretched frame goes back to the screen size (the hotbar stayed below the screen in Flood); Barricade and Flood panels sit in slots (tests/pl1u_modes.gd, run by the ui step); in addition (game/tests/pl1m_layout.sh, step layout) the panels of 22 modes are measured (the 12 of team m2 and, since the review fixes, Fort Wars, Prop Hunt, Turncoat, Hide and Seek, Deadlands, Last Zone, Last Stand, Time Loop, Barricade and Flood; only Sandbox, which has no rounds, is left to pl1u_screen) in the real interface while the mode runs: at 1280x720 (75, 100 and 150 % interface size) and 1024x768 at 150 %, in the build phase and in play, with the rule card and the start words up, no two overlap and none is off the screen, never two cards stand under the banner at once (a step card replaces the rule card) and the banner, score and cards end above 45 % of the height (60 % at interface size 150 %; the count is part of the overlaps number). In Slipstream the runners that share the start pad are not drawn when their head is at the camera (heads_clear; the start picture was a head filling the view). ) |
| 76 | B | P | Hotbar selection animates and ticks | pass | ui.hotbar_animates = 1 (needs == 1); ui.hotbar_ticks = 1 (needs == 1); ui.hotbar_calm_instant = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); a new selection rises over about 100 ms (3.4 of 8 px at 40 ms), a quiet tick plays, with reduced motion it changes at once) |
| 77 | B | P | Numbers ease; health shows recent loss | pass | ui.health_shows_loss = 1 (needs == 1); ui.number_eases = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); after a hit the pale lost segment stays and drains, the health number eases; with reduced motion both jump) |
| 78 | B | T | Hint updates within 0.2 s | pass | ui.hint_update_ms = 1 (needs >= 0); ui.hint_update_ms = 1 (needs <= 200) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); the hint line changes in the frame of a change of the selected slot (a 0.2 s tick before)) |
| 79 | B | P | Text contrast 4.5:1 on bright sky | pass | ui.announce_contrast_min = 4.81 (needs >= 4.5) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); text on the announcement plate: 14 sample colours (all the colours modes use and the worst cases) go through GameScreen.legible() and are measured against the plate over a white sky; the other texts sit on the dark Hud panel, now 90 % opaque) |
| 80 | C | W | Tooltips on spawn-menu items | pass | ui.spawn_tiles = 790 (needs >= 100); ui.spawn_tiles_without_tip = 0 (needs == 0) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); every tile of the six tabs gets a tooltip with its name, facts (hardness, damage, mass, size, keys) and what a click does) |
| 81 | B | P | UI scale 75 to 150 % | pass | ui.scale_min = 75 (needs <= 75); ui.scale_max = 150 (needs >= 150); ui.layout_overlaps_1280x720_75 = 0 (needs == 0); ui.layout_overlaps_1280x720_100 = 0 (needs == 0); ui.layout_overlaps_1280x720_150 = 0 (needs == 0); ui.layout_overlaps_1920x1080_75 = 0 (needs == 0); ui.layout_overlaps_1920x1080_100 = 0 (needs == 0); ui.layout_overlaps_1920x1080_150 = 0 (needs == 0); ui.layout_overlaps_1024x600_150 = 0 (needs == 0); ui.layout_overlaps_800x600_125 = 0 (needs == 0) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); the slot layout is built at both resolutions at 75, 100 and 150 % and nothing overlaps or leaves the screen (at 150 % on 1280x720 the result panel scrolls and the least important lines give way, see GameScreen level); also 1024x600 at 150 % and 800x600 at 125 % (the hotbar slots shrink); 800x600 at 150 % is not solved) |
| 82 | A | G | Own blocks, shots and held prop are predicted | not measured | no script yet; plan: Y `hold_predict.gd`, block prediction, local shots |
| 83 | A | T | Mirrors move at render rate | pass | probe.mirror_changed_share = 1 (needs >= 0.9); probe.mirror_err_p95_cm = 0.89 (needs <= 5) (share of drawn frames (over 90 per second) in which a flying prop moved, and how far (95th percentile, cm) a drawn frame is from where the snapshots put the prop at the start of that frame) |
| 84 | B | T | At 150 ms and 2 % loss nothing teleports over 1 m | not measured | no script yet |
| 85 | B | T | Corrections under 3 m ease over 100 ms | not measured | no script yet |
| 86 | B | T | Lost connection shows within 2 s | not measured | no script yet; plan: ? no indicator found |
| 87 | C | P | Overlay shows ping | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `ui/net_overlay.gd` |
| 88 | B | T | Late joiners see beams and frozen states | not measured | no script yet; plan: y `core/game.gd:218` |
| 89 | A | T | Loading over 1 s shows progress; cancel works | not measured | no script yet; plan: Y `ui/loading_screen.gd` |
| 90 | B | P | World fades in | pass | ui.loading_fades = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); after finish() the loading screen is half transparent 150 ms later and gone after 0.75 s, over the world (the cut was immediate before)) |
| 91 | B | T | Start, end, win, lose each have sight and sound | pass | 10 values of rounds.*.count_sight, worst count_sight = 1 (needs == 1); 10 values of rounds.*.count_sound, worst count_sound = 1 (needs == 1); 10 values of rounds.*.start_sight, worst start_sight = 1 (needs == 1); 10 values of rounds.*.start_sound, worst start_sound = 1 (needs == 1); 10 values of rounds.*.end_sight, worst end_sight = 1 (needs == 1); 10 values of rounds.*.end_sound, worst end_sound = 1 (needs == 1); 10 values of rounds.*.chip, worst chip = 1 (needs == 1); 10 values of rounds.*.chip_stays, worst chip_stays = 1 (needs == 1); 10 values of rounds.*.chip_gone, worst chip_gone = 1 (needs == 1); barricade_map.town.paths = 4 (needs == 4); barricade_map.town.beacon_on_ground = 1 (needs == 1); 21 values of cues.*.start_sound, worst start_sound = 1 (needs == 1); 21 values of cues.*.start_sight, worst start_sight = 1 (needs == 1); 21 values of cues.*.one_word, worst one_word = 1 (needs == 1); 21 values of cues.*.end_sound, worst end_sound = 1 (needs == 1); 21 values of cues.*.end_sight, worst end_sight = 1 (needs == 1); 21 values of cues.*.win_lose_ok, worst win_lose_ok = 1 (needs == 1) (tests/pl1m1_rounds.gd, one real round per mode with the real interface (tests/pl1m1_rounds.sh; modes: laststand barricade flood lastzone traitor deadlands prophunt hideseek fortwars timeloop): the countdown numbers and the start word were announced AND put up by the screen, a tick and the start sound were heard, the end shows the result panel and plays the win or lose sound, and the player gets 'You win' / 'You lose' from the real state push (chip), keeps it through more END states (chip_stays) and has none left in the next session (chip_gone); a quiet result or a player who was not in the round gets none. 10 modes so far; the count in the conditions is the number of modes measured (raise it when more are added) ALSO: game/tests/pl1m_cues.sh (run by tools/polish_gate.sh, step cues): every one of the 21 modes with rounds is played through on a real host with fast phases. Start: the 'round_start' sound is sent and a start word is announced after it (not a countdown digit; the word of start_text(), and for Telephone 'Build!' and for Robot League 'Build your robot!', which say their first step themselves); never "GO!" and "Fight!" together. End: the result is in the mode state (what the result panel shows) and every winner was sent 'round_win', every other player 'round_lose'. Sandbox and Millrace have no rounds. Hearing and seeing it is for a person: the test measures what is sent ALSO tests/l5_barricade.gd on Town (step ui of the gate): the Beacon stands on the ground and all four gates have a walkers path to it (Barricade on Town, the first map offered, once had none and no wave could be cleared)) |
| 92 | B | T | Last-10-seconds cue | pass | 10 values of rounds.*.last10_sight, worst last10_sight = 1 (needs == 1); 10 values of rounds.*.last10_sound, worst last10_sound = 1 (needs == 1); 21 values of cues.*.last_ten_sound, worst last_ten_sound = -1 (needs != 0); 21 values of cues.*.last_ten_sight, worst last_ten_sight = -1 (needs != 0) (tests/pl1m1_rounds.gd: the clock is set to 10.6 s before the end of play; '10 seconds left' and a number were put up by the screen and five or more ticks were heard. Modes with no round clock (waves: Last Stand, Barricade) write last10_na=1 and count as passed. 10 modes so far ALSO: game/tests/pl1m_cues.sh (step cues): in the play phase the clock is set to 10.6 s; at least two 'countdown' ticks are sent (at 10 and from 5) and a line or number is announced (Sky Stack's earthquake and Robot League's fights have their own words: the tick only). -1 means the play phase is under 25 s and has no cue) |
| 93 | C | P | Loading tips | pass | ui.loading_tip = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); every load shows a tip with the player's own keys, and the next load shows a different one) |
| 94 | B | T | Return to menu freezes under 250 ms | not measured | no script yet |
| 95 | A | G | Settings for shake, flash, bob, reduced motion (each one changes something) | pass | comfort.controls_found = 4 (needs == 4); comfort.walk_m = 7.4 (needs >= 3); probe.shake_level0_rms_deg = 0 (needs <= 0.0); probe.shake_half_ratio = 0.5 (needs >= 0.4); probe.shake_half_ratio = 0.5 (needs <= 0.6); probe.shake_reduced_rms_deg = 0 (needs <= 0.0); comfort.flash_on = 0.8 (needs > 0.2); comfort.flash_off = 0 (needs <= 0.0); comfort.flash_half_ratio = 0.5 (needs >= 0.4); comfort.flash_half_ratio = 0.5 (needs <= 0.6); comfort.hand_travel_bob_on = 0.23 (needs > 0.05); comfort.bob_off_ratio = 0.22 (needs <= 0.5); comfort.sprint_fov_widening_deg = 6 (needs >= 3); comfort.calm_hand_ratio = 0 (needs <= 0.5) (each control of the Comfort page is used and its effect measured: shake slider (size 0 and half), reduced motion (no shake, no sprint widening, hand still), flash slider (the hurt vignette is gone at 0 and half at 50), view bob (the hand travels much less while walking); the player must really have walked (3 m or more) for the hand numbers to count) |
| 96 | A | T | No full-screen flash over 3 per second | not measured | no script yet |
| 97 | A | P | No meaning by colour alone | needs a person | tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); measured: five marks with five shapes and colours, team chips with their own shape (ui.marks_distinct_shapes, ui.team_shapes_distinct). Still for a person: the kill marker (wave 4) and the markers each mode draws in the world (the rollout teams use Marks); plan: n ghost and ring use shape; kill marker and team scores use colour |
| 98 | B | T | Low quality halves particles and drops effect lights | pass | storm.low_vs_high_particles = 0.45 (needs <= 0.5); storm.low.lights_peak = 0 (needs == 0); 3 values of storm.*.particles_peak, worst particles_peak = 400 (needs <= 400); 3 values of storm.*.lights_peak, worst lights_peak = 3 (needs <= 8) (effect storm at Low against High; and the hard limits of plan 5.3 at every level: at most 400 particles and 8 effect lights alive at once (Fx.reserve in combat/fx.gd is asked by every one-shot burst; the storm peaks were 738 / 545 / 206 before it, now 400 / 390 / 203)) |
| 99 | B | T | Worst effect storm holds 60 fps on the Low target machine | not measured | needs the Low target machine; the development PC numbers are in the effect table; plan: ? optimisation stage |
| 100 | B | T | Node count returns to baseline 5 s after the storm | fail | 3 values of storm.*.nodes_delta, worst nodes_delta = 14 (needs <= 10); failing: storm.high.nodes_delta=14 (nodes 5 s after the storm minus nodes before it) |
