# Gate report of the repair pass (team gate, 2026-12-23)

Not a full run. This is the report of `scratch/gate/` after the repair pass, built from several partial runs on a PC shared with ten teams, one test at a time:
the fast lane run serially (`GATE_SERIAL=1 tools/polish_gate.sh --quick --ports=34575`, 397 s: sound table, response at 0 and 100 ms, interface probe, world, real reload) at commit `349c59f3`;
`--only=sounds,world` again (with a retry of what failed); the net test (`--only=net`, 3 runs, worst counts; 20 runs in all during the pass, one of them with the held-prop glitch, see `next/gate.md` section 8);
everything else (hold, feel, shell, layout, probes, hitch, storm, rounds, cues, flight and comfort numbers) keeps the numbers of the first pass of this team (`docs/polish/GATE_WAVE8_GATE_RUN.md`, commit `183334d4` and earlier): "not measured" there stays "not measured" here, and the verdicts of those items are not from this pass.
The header and the "Changes" section below are those of the last of these partial runs (a re-render of the stored numbers), not of one run of the whole.
The game is the same as in `3507985a` (the gate does not change it); every difference to the first pass is a changed rule or test, or noise.

# Polish gate report

Run: 2026-12-23, commit `349c59f3+changes`, mode `quick`, took 203 s. Game version of the rules: `tools/polish_gate_rules.json`.

**Numbers of parts that this run did not make are kept from the run before: commit 349c59f3+changes, mode quick, 2026-12-23.** Their verdicts below are not from this commit's code unless the same.

Owner's data folder (never read or written by the gate): **newest file time not moved during the run (unchanged (newest file time 1798042967.2516040000 before and after))**

## Score (100 items, one point each)

**Sure passes: 52. Range: 52 to 90 of 100** (10 fail, 21 need a person, 1 partly measured, 16 not measured by any script yet). Items that need a person, are only partly measured or are not measured are never counted as passed; the top of the range assumes every one of them passes.

## Changes since the last report (`report.prev.json`)

- **Newly passes (3):** 9, 40, 69 (the verdict changed from fail or partly measured)
- **Newly fails (0):** none (was a pass or partly measured before)
- First measured on this tree, passes (1): 65; fails (0): none (earlier reports had no number for them: not a change of the game)
- Was a sure pass or fail, not measured this time (0) (this lane does not run all parts): none
- Newly measured by a script, only partly (0): none

Beta bar: every A item and 70 points. A items not passed: **19** (8 failed for certain, 11 undecided). Release bar: every A and B item and 90 points; B items failed for certain: 2.

| Section | Items | Pass | Not pass |
|---|---|---|---|
| A | 9 | 6 | 3 |
| B | 10 | 3 | 7 |
| C | 10 | 1 | 9 |
| D | 9 | 2 | 7 |
| E | 9 | 2 | 7 |
| F | 9 | 8 | 1 |
| G | 7 | 5 | 2 |
| H | 9 | 7 | 2 |
| I | 9 | 8 | 1 |
| J | 7 | 3 | 4 |
| K | 6 | 4 | 2 |
| L | 6 | 3 | 3 |

## Open A items

| # | Item | Verdict | Evidence |
|---|---|---|---|
| 3 | Reload reacts locally within 3 frames | fail | response.lag0.reload.reload_real.first_med = 1 (needs <= 3); response.lag100.reload.reload_real.first_med = 3 (needs <= 3); response.lag100.reload.reload_real.tilt_med = 8 (needs <= 3); response.lag100.reload.reload_real.rsound_med = 7 (needs <= 3); response.lag100.reload.reload_real.trials = 3 (needs >= 3) (tested: R with the blaster in Barricade, a mode with ammo (game/tests/gate/gate_response.gd --only=reload_real, step reload_real), at least 3 trials in every lane: the magazine is short by two shots, the server answers with the reload. A real reload has three parts and each is measured on its own (frames after the key): the ARMS (the body's reload motion, started by the key itself: local, the 'first reaction'), the GUN'S TILT and the RELOAD SOUND (both are set when the server's answer arrives: request_reload in combat/weapons.gd). Measured with no delay AND with 100 ms of pretended round trip: what is local does not depend on the delay, what waits for the server does. With the arms alone the verdict sits on a one-frame margin (2 to 4 frames, a coin flip: it said 4 in one run and 3 in the next); the tilt and the sound take 7 to 8 frames at 100 ms, which is what the rule must see. So the reload passes only when the arms move within 3 frames AND the gun and its sound answer within 3 frames at 100 ms as well. The first version measured this in Sandbox, where the blaster has no ammo and R only plays a check chime: that said nothing about a real reload) |
| 6 | No handler waits for the server before first feedback | fail | 8 values of response.lag100.primary.*.first_med, worst first_med = 8 (needs <= 3); failing: response.lag100.primary.spawn_prop.first_med=8; 1 value of response.lag100.secondary.*.first_med, worst first_med = 1 (needs <= 3); response.lag100.reload.reload_real.first_med = 3 (needs <= 3) (run with 100 ms pretended round trip; median of the trials (the worst trial is in the response tables). The reload is a real one in Barricade (see item 3)) |
| 10 | Every tool x {LMB, RMB, R} x {prop, block, sky} gives hand and sound | not measured | matrix.cells_missing missing (13 tools x 3 buttons x prop, block, sky; hand and sound both must answer) [missing measurement] |
| 11 | "Nothing there" is identical across tools | not measured | matrix.nothing_signatures missing (one answer in hand, crosshair and sound for LMB at the sky across all tools) [missing measurement] |
| 15 | Tool viewmodel moves on click (LMB on a prop, every tool) | not measured | matrix.*.lmb.prop.hand missing [missing measurement] |
| 20 | Holder sees the prop within 0.15 m of the aim ray in a 90 degrees/s sweep at 100 ms ping | fail | 3 values of hold.client.lag100.*.ray_max_cm, worst ray_max_cm = 59.4 (needs <= 15); failing: hold.client.lag100.5.ray_max_cm=40, hold.client.lag100.500.ray_max_cm=59.4, hold.client.lag100.60.ray_max_cm=36.4 (game/tests/gate/gate_hold.gd (step hold): a scripted mouse sweep of 90 degrees per second (peak) drives a held prop of 5, 60 and 500 kg; client of a server with 100 ms pretended round trip; the furthest the grab point was from the aim ray during the sweep (cm)) |
| 21 | No held-prop jump over 0.3 m per frame | fail | 3 values of hold.host.lag0.*.step_max_cm, worst step_max_cm = 104.5 (needs <= 30); failing: hold.host.lag0.500.step_max_cm=104.5; 3 values of hold.client.lag100.*.step_max_cm, worst step_max_cm = 17.3 (needs <= 30); net.walk.held_jump_max_cm = 14.5 (needs <= 30); net.runs = 3 (needs >= 3); net.walk.held_jump_runs_over = 0 (needs == 0) (game/tests/gate/gate_hold.gd: the longest move of the grab point between two drawn frames while the prop rests and sweeps (30 cm), on a listen server and as a client at 100 ms delay; and game/tests/gate/gate_net.gd: the held prop watched for 24 s while walking at 150 ms delay and 2 % loss: moves that no speed of 18 m/s explains (cm). The net run is made 3 times and the worst counts (a bad run in three is a fail: the held prop drawn kilometres away for a frame was seen in 3 of 6 runs); a position that is NaN or any distance counts, nothing is filtered out as absurd) |
| 23 | LMB at nothing draws a beam | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y short pulse `tool_feedback.gd:139`, repeats while held `:249`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 28 | Punt has kick, sound, cooldown cue | needs a person | kick and sound are measured (punt row); the cooldown cue is a judgement; plan: y `tool_feedback.gd:120-143`; the cooldown cue is only "no reaction"; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 30 | Ghost of the held block in the place cell | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `voxel/block_cursor.gd`, picture `V2/deliver/v2_plan_empty.png`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 31 | Outline readable on darkest and lightest block | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y needs two pictures; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 32 | Invalid placement differs by shape | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y grey and hatched, `block_cursor.gd:4`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 34 | Server denial is never silent | fail | denials.silent = 0 (needs == 0); denials.cases = 12 (needs >= 10); denials.edge_outside_world_silent = 1 (needs == 0) (game/tests/gate/gate_world.gd (step world): 12 refusals a player can run into are sent to the server as requests and the notice that comes back is read: block out of reach, taken, protected, in the way of a player; prop too far, own limit; tools on a prop of another player, held by another, frozen (gravity gun), punt too far, the same prop twice, out of range. A refusal with no words is silent. A spawn request for a point outside the world (a player at the edge of a map who aims out over it) is counted too (denials.edge_outside_world_silent == 0): it was left out before, which let the item pass while a silent refusal existed) |
| 39 | Every weapon fires with hand, sound and effect | not measured | weapon.*.hand_max missing; weapon.*.sound_max missing; weapon.*.light_max missing (every weapon, one shot at the sky; light = light, particles, decal or tracer; guns and launchers only for light) [missing measurement] |
| 43 | Firing while reloading or forbidden gives a standard answer | fail | feel.fire_reloading.first_frames = 999 (needs <= 3); feel.fire_forbidden.first_frames = 999 (needs <= 3); feel.fire_forbidden.mode_forbids = 1 (needs == 1) (game/tests/gate/gate_feel.gd, in Barricade (ammo): fire while the gun reloads (the hand always moves while it reloads, so only the picture of the crosshair and a sound count); in Robot League (the mode forbids guns): fire. A standard answer is a reaction within 3 frames: 999 = silent) |
| 75 | Announcements never overlap | fail | ui.queue_one_at_a_time = 1 (needs == 1); ui.queue_merges_same_text = 1 (needs == 1); ui.queue_drops_stale = 1 (needs == 1); ui.layout_overlaps_total = 0 (needs == 0); ui.one_voice = 1 (needs == 1); ui.frame_restored = 1 (needs == 1); layout.slipstream.overlaps = 0 (needs == 0); layout.racecircuit.overlaps = 0 (needs == 0); layout.racedownhill.overlaps = 0 (needs == 0); layout.racerelay.overlaps = 0 (needs == 0); layout.robots.overlaps = 0 (needs == 0); layout.millrace.overlaps = 0 (needs == 0); layout.telephone.overlaps = 0 (needs == 0); layout.heist.overlaps = 0 (needs == 0); layout.gungame.overlaps = 0 (needs == 0); layout.brawl.overlaps = 0 (needs == 0); layout.koth.overlaps = 0 (needs == 0); layout.skystack.overlaps = 0 (needs == 0); layout.slipstream.heads_clear = 1 (needs == 1); layout.sandbox.overlaps = 0 (needs == 0); layout.fortwars.overlaps = 0 (needs == 0); layout.prophunt.overlaps = 0 (needs == 0); layout.traitor.overlaps = 0 (needs == 0); layout.hideseek.overlaps = 0 (needs == 0); layout.deadlands.overlaps = 0 (needs == 0); layout.lastzone.overlaps = 0 (needs == 0); layout.barricade.overlaps = 8 (needs == 0); layout.laststand.overlaps = 0 (needs == 0); layout.flood.overlaps = 0 (needs == 0); layout.timeloop.overlaps = 2 (needs == 0) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); the announcement queue shows one message at a time (same text once, stale dropped); with every slot filled at 1280x720 and 1920x1080 and interface sizes 75, 100 and 150 % no two on-screen items overlap and none leaves the screen, also with the result panel up. Pictures of every mode are the integrator's check; one voice: the rule card yields to a mode's own card and the banner objective yields to a card that says the same; a stretched frame goes back to the screen size (the hotbar stayed below the screen in Flood); Barricade and Flood panels sit in slots (tests/pl1u_modes.gd, run by the ui step); in addition (game/tests/pl1m_layout.sh, step layout) the panels of the 12 modes of team m2 are measured in the real interface while the mode runs: at 1280x720 (75, 100 and 150 % interface size) and 1024x768 at 150 %, in the build phase and in play, with the rule card and the start words up, no two overlap and none is off the screen, never two cards stand under the banner at once (a step card replaces the rule card) and the banner, score and cards end above 45 % of the height (60 % at interface size 150 %; the count is part of the overlaps number). In Slipstream the runners that share the start pad are not drawn when their head is at the camera (heads_clear; the start picture was a head filling the view). The other 11 modes of Registry.MODES (sandbox fortwars prophunt traitor hideseek deadlands lastzone barricade laststand flood timeloop) are measured in the same way by game/tests/gate/gate_layout_rest.sh (step layout), so all 23 modes have been measured. Modes added later join this list (docs/polish/next/ names them); a mode that is not in the list is not measured) |
| 82 | Own blocks, shots and held prop are predicted | fail | net.pred.block_local_frames = 0 (needs <= 1); net.pred.block_kept = 1 (needs == 1); net.pred.deny_predicted = 1 (needs == 1); net.pred.deny_revert_ms = 183 (needs <= 500); response.lag100.primary.fire.first_med = 1 (needs <= 3); 3 values of hold.client.lag100.*.ray_max_cm, worst ray_max_cm = 59.4 (needs <= 15); failing: hold.client.lag100.5.ray_max_cm=40, hold.client.lag100.500.ray_max_cm=59.4, hold.client.lag100.60.ray_max_cm=36.4 (game/tests/gate/gate_net.gd (150 ms, 2 % loss): a block placed shows in the same frame and stays; a block the server refuses (inside the own body) shows at once and is put back when the answer comes; the shot answers locally (item 6, 100 ms: the fire row); the held prop is drawn within 15 cm of the aim ray at 100 ms (item 20)) |
| 83 | Mirrors move at render rate | not measured | probe.mirror_changed_share missing; probe.mirror_err_p95_cm missing (share of drawn frames (over 90 per second) in which a flying prop moved, and how far (95th percentile, cm) a drawn frame is from where the snapshots put the prop at the start of that frame) [missing measurement] |
| 97 | No meaning by colour alone | needs a person | tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); measured: five marks with five shapes and colours, team chips with their own shape (ui.marks_distinct_shapes, ui.team_shapes_distinct). Still for a person: the kill marker (wave 4) and the markers each mode draws in the world (the rollout teams use Marks); plan: n ghost and ring use shape; kill marker and team scores use colour; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |

## Pending rules for tests of other teams (not counted)

| Team | Item | Test | Rule | Now |
|---|---|---|---|---|
| gun | 43 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.refuse_cases >= 60 | pending: not on this tree |
| gun | 43 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.refuse_ok >= 60 | pending: not on this tree |
| gun | 43 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.refuse_silent == 0 | pending: not on this tree |
| gun | 43 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.refuse_shots == 0 | pending: not on this tree |
| gun | 43 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.refuse_repeat_lines == 1 | pending: not on this tree |
| gun | 43 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.refuse_again_after_gap == 1 | pending: not on this tree |
| gun | 41 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.confirm_missing == 0 | pending: not on this tree |
| gun | 41 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.confirm_head_strong == 1 | pending: not on this tree |
| gun | 41 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.confirm_kill == 1 | pending: not on this tree |
| gun | 41 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.marker_kinds_distinct == 3 | pending: not on this tree |
| gun | 44 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.cross_spread_shotgun_over_blaster == 1 | pending: not on this tree |
| gun | 44 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.cross_ads_closes == 1 | pending: not on this tree |
| gun | 42 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.cross_reload_progress_mid >= 0.3 | pending: not on this tree |
| gun | 42 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.cross_reload_progress_mid <= 0.7 | pending: not on this tree |
| gun | 42 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.cross_reload_done == 1 | pending: not on this tree |
| gun | 14 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.cross_cd_after_shot > 0.5 | pending: not on this tree |
| gun | 14 | tests/gate/gate_gun.gd (values.gun.json), from docs/polish/next/gun.md | gun.cross_cd_after_wait == 0 | pending: not on this tree |
| block | 34 | tests/pl2_block.gd (values.block.json), from docs/polish/next/block.md | block.refusal.silent == 0 | pending: not on this tree |
| block | 35 | tests/pl2_block.gd (values.block.json), from docs/polish/next/block.md | block.pop_ms >= 60 | pending: not on this tree |
| block | 35 | tests/pl2_block.gd (values.block.json), from docs/polish/next/block.md | block.pop_ms <= 120 | pending: not on this tree |
| block | 38 | tests/pl2_block.gd (values.block.json), from docs/polish/next/block.md | block.ghost.aside_hurt <= 0.3 | pending: not on this tree |
| block | 38 | tests/pl2_block.gd (values.block.json), from docs/polish/next/block.md | block.ghost.aside_sprint <= 0.3 | pending: not on this tree |
| block | 96 | tests/pl2_flash.gd (values.flash.json), windowed | flash.wcag_per_second_max <= 3 | pending: not on this tree |
| block | 98 | tests/pl2_fx.gd (values.fx.json), windowed | fx.storm.low_vs_high_particles <= 0.5 | pending: not on this tree |
| block | 100 | tests/pl2_fx.gd (values.fx.json), windowed | fx.storm.*.nodes_delta <= 10 | pending: not on this tree |
| tool | 29 | tests/pl2_beams.gd (values.tool_beams.json), docs/polish/next/tool.md | beam.cm.others_worst <= 2 | pending: not on this tree |
| tool | 29 | tests/pl2_beams.gd | beam.cm.own_third <= 2 | pending: not on this tree |
| tool | 29 | tests/pl2_beams.gd | beam.cm.trailer_puppet <= 2 | pending: not on this tree |
| tool | 19 | tests/pl2_beams.gd --part=bytes (values.tool_beams.json): COMPUTED from the size of one flash message and the rate cap, not measured with 6 players; the 2-client measurement is tests/pl2_flash_net.sh (prints only, no values file) | flash.worst_bytes_per_s_6_players <= 2500 | pending: not on this tree |
| block | 29 | tests/pl2_beam.gd (values.beam.json), from docs/polish/next/block.md section 1b | beam.start_to_muzzle_cm <= 2 | pending: not on this tree |
| block | 29 | tests/pl2_beam.gd (values.beam.json) | beam.lag_cm_walking <= 0.5 | pending: not on this tree |
| block | 19 | tests/pl2_beam.gd (values.beam.json) | beam.server_message_flashes >= 1 | pending: not on this tree |
| block | 34 | tests/pl2_block.gd (values.block.json) | block.row.far_notices == 1 | pending: not on this tree |
| block | 98 | tests/pl2_fx.gd (values.fx.json), windowed | fx.storm.highfire.particles_peak <= 400 | pending: not on this tree |
| block | 98 | tests/pl2_fx.gd (values.fx.json), windowed | fx.storm.mediumfire.particles_peak <= 300 | pending: not on this tree |
| block | 97 | tests/pl2_fx.gd (values.fx.json), windowed | fx.first_use_ms.worst <= 33 | pending: not on this tree |
| surv | - | tests/pl9s_play.sh (values.surv.<mode>.json), from docs/polish/next/surv.md | surv.* == 1 | pending: not on this tree |


## Budgets (plan 5.4)

### Response: frames from the input event to the first change of hand, crosshair or sound (budget 3 frames at 60 per second)

| Action | No delay (worst of the trials) | 100 ms pretended delay | Budget | Confirmed by the server, median (none / 100 ms) |
|---|---|---|---|---|
| hotbar | 0 | 0 | ok / ok |  |
| jump | 1 | 1 | ok / ok |  |
| look | 0 | 0 | ok / ok |  |
| rotate_prop | 0 | 0 | ok / ok |  |
| use | 0 | 0 | ok / ok |  |
| break_block | 1 | 1 | ok / ok |  |
| fire | 1 | 1 | ok / ok |  |
| grab | 0 | 0 | ok / ok |  |
| hit | 1 | 1 | ok / ok | 2 / 8 |
| punt | 0 | 0 | ok / ok |  |
| release | 0 | 0 | ok / ok |  |
| spawn_prop | 2 | 8 | ok / over | 2 / 8 |
| weld_first | 0 | 0 | ok / ok |  |
| reload_gun | 0 | 0 | ok / ok |  |
| reload_real | 1 | 3 | ok / ok |  |
| place_block | 1 | 1 | ok / ok |  |

Actions over budget: 0 without delay, 1 with 100 ms delay. '-' = no reaction seen in the window. Server-confirmed things (spawn a prop, hit marker, use a chair) cannot beat the round trip; they are listed for the record.

### Hitches: longest frame of each minute (budget 75 ms, first 10 s ignored)

| Run | Minute | Longest frame, ms | Budget |
|---|---|---|---|
| 1 | 1 | 97.9 | over |

Run 1: 307 frames/s on average (Medium, scripted busy play), 99th percentile frame 7.0 ms, frames over 75 ms: 2.


### Response with 0 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Step, jump, land (jump key) | press | 1 | 1 / 1 | 3 | - | 1 jump_c.ogg | 0.19 |
| Place a block (RMB up) | release | 1 | 1 / 1 | 1 | - | 1 wood_hit_3.wav | 0.13 |
| Break a block (LMB) | press | 1 | 1 / 1 | 1 | - | 1 wood_break_3.wav | 0.15 |
| Grab with the physgun (LMB) | press | 1 | 0 / 0 | 0 | 0 | 0 click.wav, physgun_grab.wav, (generated) | 1.76 |
| Let go of a held prop (LMB up) | release | 1 | 0 / 0 | - | 0 | 1 physgun_release.wav | 0.13 |
| Punt with the gravity gun (LMB) | press | 1 | 0 / 0 | 0 | 0 | 0 click.wav, punt.wav, (generated) | 0.35 |
| Weld tool, first click (LMB) | press | 1 | 0 / 0 | 0 | 0 | 0 toggle.ogg, click.wav | 0.83 |
| Spawn a prop (LMB) | press | 1 | 2 / 2 | - | 7 | 2 spawn.wav | 0.14 |
| Rotate the prop ghost (R) | press | 1 | 0 / 0 | - | - | 0 rotate_c.wav | 1.56 |
| Fire a gun (LMB, blaster, into the sky) | press | 1 | 1 / 1 | 1 | - | 1 blaster_3.wav, blaster_far_3.wav | 0.15 |
| Reload the gun (R, blaster) | press | 1 | 0 / 0 | 4 | - | 0 n_equip.wav | 0.21 |
| Shoot a target (hit confirmed by the server) | press | 1 | 1 / 1 | 1 | 2 | 1 blaster_2.wav, blaster_far_2.wav, dirt_hit_3.wav | 0.15 |
| Use (E) on a chair | press | 1 | 0 / 0 | 3 | - | 0 toggle.ogg, plastic_hit_3.wav | 0.77 |
| Mouse look (mouse motion) | press | 1 | 0 / 0 | 0 | - | -  | 0.15 |
| Hotbar switch (key 2) | press | 1 | 0 / 0 | 1 | - | 0 weapon_change.ogg | 0.63 |


### Response with 100 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Step, jump, land (jump key) | press | 1 | 1 / 1 | 3 | - | 1 jump_a.ogg | 0.19 |
| Place a block (RMB up) | release | 1 | 1 / 1 | 1 | - | 1 wood_hit_3.wav | 1.71 |
| Break a block (LMB) | press | 1 | 1 / 1 | 1 | - | 1 wood_break_1.wav | 0.15 |
| Grab with the physgun (LMB) | press | 1 | 0 / 0 | 0 | 0 | 0 click.wav, physgun_grab.wav, (generated) | 1.75 |
| Let go of a held prop (LMB up) | release | 1 | 0 / 0 | 1 | 0 | 0 (generated), physgun_release.wav | 3.72 |
| Punt with the gravity gun (LMB) | press | 1 | 0 / 0 | 0 | 0 | 0 click.wav, punt.wav, wood_hit_4.wav | 0.36 |
| Weld tool, first click (LMB) | press | 1 | 0 / 0 | 0 | 0 | 0 toggle.ogg, click.wav | 0.86 |
| Spawn a prop (LMB) | press | 1 | 8 / 8 | - | 13 | 8 spawn.wav | 0.18 |
| Rotate the prop ghost (R) | press | 1 | 0 / 0 | - | - | 0 rotate_c.wav | 1.69 |
| Fire a gun (LMB, blaster, into the sky) | press | 1 | 1 / 1 | 1 | - | 1 blaster_3.wav, blaster_far_3.wav | 0.16 |
| Reload the gun (R, blaster) | press | 1 | 0 / 0 | 4 | - | 0 n_equip.wav | 0.21 |
| Shoot a target (hit confirmed by the server) | press | 1 | 1 / 1 | 1 | 9 | 1 blaster_2.wav, blaster_far_2.wav, dirt_hit_3.wav | 0.14 |
| Use (E) on a chair | press | 1 | 0 / 0 | 4 | - | 0 toggle.ogg, plastic_hit_3.wav | 0.83 |
| Mouse look (mouse motion) | press | 1 | 0 / 0 | 1 | - | -  | 0.15 |
| Hotbar switch (key 2) | press | 1 | 0 / 0 | 1 | - | 0 weapon_change.ogg | 0.69 |


### Response with 0 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Reload the gun with ammo (R, blaster, barricade) | press | 3 | 1 / 1 | 2 | - | 1 reload_1.wav, countdown.wav, reload_3.wav | 0.20 |

Real reload, frames after the key: arms 2, gun tilt 2, reload sound 1 (median / worst of 3 trials; the budget of item 3 is 3 frames for each)



### Response with 100 ms of pretended round trip (frames at 60 per second; budget 3)

| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |
|---|---|---|---|---|---|---|---|
| Reload the gun with ammo (R, blaster, barricade) | press | 3 | 3 / 3 | 3 | - | 7 reload_3.wav, reload_1.wav, reload_2.wav | 0.22 |

Real reload, frames after the key: arms 3, gun tilt 8, reload sound 7 (median / worst of 3 trials; the budget of item 3 is 3 frames for each)



Run 1: 15 s measured after the first 10 s, 4610 frames, 307 frames/s on average, 99th percentile 7.0 ms, frames over 75 ms: 2.

| Run | Minute | Seconds | Longest frame, ms | While doing |
|---|---|---|---|---|
| 1 | 1 | 15 | 97.9 | toys |

Run 1, the five longest frames: 97.9 ms at 20 s (toys), 86.8 ms at 16 s (build), 48.4 ms at 22 s (toys), 39.4 ms at 11 s (build), 34.4 ms at 20 s (toys)



### Effect caps (storm of explosions and impacts, 10 per second, around the player)

Budget about 400 particles, 8 effect lights, 48 decals live at once (plan 5.3: the budget of play). Peak = the highest count seen in 0.1 s samples. Node change = nodes 5 s after the storm minus nodes before it. A storm of 10 explosions or impacts a second is far above play on purpose: a peak over the budget here is information, not a failing condition. The conditions of the gate are item 98 (Low has at most half of High's particles and no effect light) and item 100 (nodes back to where they were).

| Level | Peak particles | Peak effect lights | Peak decals | Node change | Frames/s in storm | Worst frame, ms |
|---|---|---|---|---|---|---|
| High | 700 | 2 | 50 | +10 | 106 | 90 |
| Low | 194 | 0 | 49 | +1 | 146 | 113 |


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

- `audio/machine_sound.gd:42  Sfx.start_loop(key, name, pos, db, 1.0, 3.5, REACH)`
- `audio/vehicle_sound.gd:124  else: Sfx.start_loop(key, name, pos, db, pitch, 8.0, NEAR)`
- `combat/weapon_net.gd:324  else: Sfx.play(def.get("sfx", "shoot"), pos)`
- `combat/weapons.gd:168  else: Sfx.play(d.sfx)`
- `combat/weapons.gd:194  else: Sfx.play(d.sfx)`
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
- Death and respawn: the camera moved at most 3.4 cm in one frame while easing out, the own body was drawn with the lens inside it in 0 frames and at most 67 % of the picture was its bounding rectangle; the respawn starts under a veil of 0.90 that lifts in 0.72 s.
- Comfort settings, each driven through its control on the Comfort page: shake rms 0.44 deg (autocorrelation 0.89 at 240 steps a second, 0.24 at 60; size at 60 against 240: 0.93); with the slider at 0 % 0.0000 deg, at 50 % 0.50 of the size, with reduced motion 0.0000 deg. Hurt flash 0.80 at 100 %, 0.00 at 0 %, 0.50 of it at 50 %. Hand travel while walking: 0.222 with view bob, 0.049 without. Sprint widens the view by 6.0 deg, with reduced motion no more than that; hand travel with reduced motion 0.00 of normal.
- Vehicle probe: a sedan through a left bend, mouse still: the car turned 1.28 rad and the view ended 0.00 rad behind it; the view turns at most 0.90 rad/s and changes by at most 2.3 rad/s^2 in the made-up bend; front wheels drawn 0.25 rad, rear 0.00 rad.
- Falls: 0.6 m: land sound, 1.5 m: land sound.



#### Too far against not allowed (item 13), gravity gun

| Case | Outcome | Ring pixels | Sounds | Words |
|---|---|---|---|---|
| far | 3 | 312 | error.wav | Too far for the Gravity Gun: get closer |
| denied | 2 | 272 | deny_2.wav | That prop is frozen: thaw it with the Physgun first |

#### The victim of a hit (item 47)

Four directions: the arrow points the right way in 4 of 4 (worst error 0 degrees), the hurt sound plays in 4, the edge of the screen flashes in 4; slowest of the three: 0 frames.


#### Full-screen flashes (item 96): the most flashes in one second over 6 s of the worst the game does, and the largest swing of the mean brightness (0 to 1)

| Limiter | Stimulus | Flashes in the worst second | Largest swing |
|---|---|---|---|
| limiter on | explosions | 1 | 0.41 |
| limiter on | hits | 0 | 0.13 |
| limiter on | both | 0 | 0.10 |
| limiter on | gun | 0 | 0.06 |
| limiter off | explosions | 1 | 0.38 |
| limiter off | hits | 0 | 0.11 |
| limiter off | both | 0 | 0.15 |
| limiter off | gun | 0 | 0.03 |



#### Firing when it cannot fire (item 43): frames until the hand, the crosshair or a sound answers

| Case | First answer, frames | Sounds |
|---|---|---|
| Fire while the gun reloads (Barricade) | silent |  |
| Fire where the mode forbids guns (Robot League) | silent |  |


## All 100 items

| # | Sev | Proof | Item | Verdict | Evidence |
|---|---|---|---|---|---|
| 1 | A | T | Primary reacts locally within 3 frames (blocks, props, tools, guns tested) | pass | 8 values of response.lag0.primary.*.first_med, worst first_med = 2 (needs <= 3) (tested: break and place a block, physgun grab and release, gravity gun punt, weld first click, spawn a prop, fire, hit; every tool: item 10; median of the trials (the worst trial is in the response tables)) |
| 2 | A | T | Secondary reacts locally within 3 frames | pass | 1 value of response.lag0.secondary.*.first_med, worst first_med = 1 (needs <= 3) (tested: place a block (counted from the button coming up); median of the trials (the worst trial is in the response tables)) |
| 3 | A | T | Reload reacts locally within 3 frames | fail | response.lag0.reload.reload_real.first_med = 1 (needs <= 3); response.lag100.reload.reload_real.first_med = 3 (needs <= 3); response.lag100.reload.reload_real.tilt_med = 8 (needs <= 3); response.lag100.reload.reload_real.rsound_med = 7 (needs <= 3); response.lag100.reload.reload_real.trials = 3 (needs >= 3) (tested: R with the blaster in Barricade, a mode with ammo (game/tests/gate/gate_response.gd --only=reload_real, step reload_real), at least 3 trials in every lane: the magazine is short by two shots, the server answers with the reload. A real reload has three parts and each is measured on its own (frames after the key): the ARMS (the body's reload motion, started by the key itself: local, the 'first reaction'), the GUN'S TILT and the RELOAD SOUND (both are set when the server's answer arrives: request_reload in combat/weapons.gd). Measured with no delay AND with 100 ms of pretended round trip: what is local does not depend on the delay, what waits for the server does. With the arms alone the verdict sits on a one-frame margin (2 to 4 frames, a coin flip: it said 4 in one run and 3 in the next); the tilt and the sound take 7 to 8 frames at 100 ms, which is what the rule must see. So the reload passes only when the arms move within 3 frames AND the gun and its sound answer within 3 frames at 100 ms as well. The first version measured this in Sandbox, where the blaster has no ammo and R only plays a check chime: that said nothing about a real reload) |
| 4 | B | T | Mouse look applies in the same rendered frame | pass | response.lag0.other.look.first_max = 0 (needs <= 3); response.lag0.other.look.view_max = 0 (needs <= 3) |
| 5 | B | T | Hotbar switch shows the new viewmodel within 100 ms | pass | response.lag0.other.hotbar.first_max = 0 (needs <= 6) (100 ms = 6 frames at 60 per second) |
| 6 | A | G | No handler waits for the server before first feedback | fail | 8 values of response.lag100.primary.*.first_med, worst first_med = 8 (needs <= 3); failing: response.lag100.primary.spawn_prop.first_med=8; 1 value of response.lag100.secondary.*.first_med, worst first_med = 1 (needs <= 3); response.lag100.reload.reload_real.first_med = 3 (needs <= 3) (run with 100 ms pretended round trip; median of the trials (the worst trial is in the response tables). The reload is a real one in Barricade (see item 3)) |
| 7 | B | T | Clicks within 0.15 s of cooldown end are buffered | pass | click.shots_with_early_second_click = 2 (needs >= 2) (blaster: second click 0.10 s before the gun is ready; the controller keeps a click that comes up to 0.15 s early (LocalController._click), tests/pl1b_body.gd also covers a waiting release, switching item and the punt window) |
| 8 | C | T | Physgun wheel gives sight or sound | needs a person | only the hand changes while the wheel turns a held prop (measured, about 4 frames), which cannot be told apart from the prop moving; a person decides whether that counts; plan: ? no cue in `tool_gun_anim.gd`; the prop itself moves; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 9 | B | T | No click adds over 2 ms to a frame | pass | 16 values of response.lag0.*.*.click_us_med, worst click_us_med = 1759 (needs <= 2000) (time the click handlers need, in microseconds: the input queue is flushed inside the timed part (a handler that runs at the start of the next frame is counted), plus the script time of the two frames after it above a calm frame) |
| 10 | A | T | Every tool x {LMB, RMB, R} x {prop, block, sky} gives hand and sound | not measured | matrix.cells_missing missing (13 tools x 3 buttons x prop, block, sky; hand and sound both must answer) [missing measurement] |
| 11 | A | T | "Nothing there" is identical across tools | not measured | matrix.nothing_signatures missing (one answer in hand, crosshair and sound for LMB at the sky across all tools) [missing measurement] |
| 12 | A | T | "Not allowed" shows a reason | pass | ui.refusal_texts_per_cause = 1 (needs == 1); ui.refusal_all_causes_worded = 1 (needs == 1); ui.refusal_mode_accurate = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); a refused tool request is answered with a sentence for each cause (ten causes), and the same cause three times in a row sends the text once; the interface shows it in the warn slot. Block and prop refusals already had text (ui/refusals.gd); the 'mode' sentence says whether no tool works or only this one (and which do)) |
| 13 | B | T | "Too far" differs from "not allowed" | pass | feel.far_vs_denied.outcome_differs = 1 (needs == 1); feel.far_vs_denied.ring_differs_pixels = 392 (needs >= 60); feel.far_vs_denied.sound_differs = 1 (needs == 1); feel.far_vs_denied.text_differs = 1 (needs == 1) (game/tests/gate/gate_feel.gd (step feel, real interface, real input): the gravity gun clicked on a prop of your own that is 12 m away (the tool says too far) and on a frozen prop (the tool says not allowed): the outcome class, the ring round the crosshair (pixels that differ between the two rings), the sound and the words of the server must all differ) |
| 14 | B | P | Cooldown shows on the crosshair | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N `ui/hud.gd:219` static cross; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 15 | A | P | Tool viewmodel moves on click (LMB on a prop, every tool) | not measured | matrix.*.lmb.prop.hand missing [missing measurement] |
| 16 | B | P | Two-click tools preview the second click | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `tool_feedback.gd:268`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 17 | C | T | Cancel has a sound (weld, rope, axis) | not measured | cancel.*.sound missing [missing measurement] |
| 18 | B | P | Remover and paint outline their target | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `tool_feedback.gd:258`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 19 | B | P | Others see which tool I hold | pass | anim.aim_err_deg_humans = 0 (needs <= 2); anim.holds_distinct = 7 (needs >= 6); anim.muzzle_cm_near = 0 (needs <= 1); anim.muzzle_cm_classic = 0 (needs <= 1); anim.crowd_far_hz = 7.6 (needs <= 8.5); anim.crowd_mixed_fight_ratio = 1 (needs <= 1.1) (tests/pl1_anim.gd (aim, holds, muzzle, crowd): the barrel of every gun and tool points along the view within 2 degrees at pitch -80 to 80, standing, walking, strafing, crouching and turned (both adult bodies); at least six different holds among the ten aimed things; the muzzle read in a frame is where it is drawn, within 1 cm, for the adult bodies and the classic ones; 16 far bodies in a fight are updated no more often than idle ones (8 per second)) |
| 20 | A | T | Holder sees the prop within 0.15 m of the aim ray in a 90 degrees/s sweep at 100 ms ping | fail | 3 values of hold.client.lag100.*.ray_max_cm, worst ray_max_cm = 59.4 (needs <= 15); failing: hold.client.lag100.5.ray_max_cm=40, hold.client.lag100.500.ray_max_cm=59.4, hold.client.lag100.60.ray_max_cm=36.4 (game/tests/gate/gate_hold.gd (step hold): a scripted mouse sweep of 90 degrees per second (peak) drives a held prop of 5, 60 and 500 kg; client of a server with 100 ms pretended round trip; the furthest the grab point was from the aim ray during the sweep (cm)) |
| 21 | A | T | No held-prop jump over 0.3 m per frame | fail | 3 values of hold.host.lag0.*.step_max_cm, worst step_max_cm = 104.5 (needs <= 30); failing: hold.host.lag0.500.step_max_cm=104.5; 3 values of hold.client.lag100.*.step_max_cm, worst step_max_cm = 17.3 (needs <= 30); net.walk.held_jump_max_cm = 14.5 (needs <= 30); net.runs = 3 (needs >= 3); net.walk.held_jump_runs_over = 0 (needs == 0) (game/tests/gate/gate_hold.gd: the longest move of the grab point between two drawn frames while the prop rests and sweeps (30 cm), on a listen server and as a client at 100 ms delay; and game/tests/gate/gate_net.gd: the held prop watched for 24 s while walking at 150 ms delay and 2 % loss: moves that no speed of 18 m/s explains (cm). The net run is made 3 times and the worst counts (a bad run in three is a fail: the held prop drawn kilometres away for a frame was seen in 3 of 6 runs); a position that is NaN or any distance counts, nothing is filtered out as absurd) |
| 22 | B | T | Settle time rises with mass | pass | hold.host.lag0.settle_rise_ms_min = 75 (needs >= 17) (game/tests/gate/gate_hold.gd, no delay (listen server): seconds until the grab point stays within 5 cm after a 3 m step of the aim, for 5, 60 and 500 kg; the smaller of the two rises (5 to 60 kg, 60 to 500 kg) must be at least 17 ms (two samples)) |
| 23 | A | P | LMB at nothing draws a beam | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y short pulse `tool_feedback.gd:139`, repeats while held `:249`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 24 | B | T | Hum plays while holding, lower and louder for heavier props, stops with a fade on release | not measured | probe.hum_while_holding missing; snd.hum_pitch_by_weight = 1 (needs == 1); snd.loop_stop_fades = 1 (needs == 1) (hold half: a real client holds a prop and a hum loop is alive; weight and stop: tests/snd_wave3.gd (pitch falls and level rises with weight; the loop fades out and is freed)) [missing measurement] |
| 25 | B | T | Held prop can be rotated | not measured | probe.held_prop_turned_deg missing (R held, mouse moved 300 pixels) [missing measurement] |
| 26 | B | P | Blocked prop shows strain, not jitter | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N no strain code; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 27 | B | T | Release keeps velocity within 10 % | fail | 3 values of hold.host.lag0.*.release_keep, worst release_keep = 1.1 (needs >= 0.9); 3 values of hold.host.lag0.*.release_keep, worst release_keep = 1.12 (needs <= 1.1); failing: hold.host.lag0.5.release_keep=1.12, hold.host.lag0.500.release_keep=1.11, hold.host.lag0.60.release_keep=1.1 (game/tests/gate/gate_hold.gd, listen server: the prop's speed in the first drawn frame after the physgun let go divided by its speed in the frame before; 5, 60 and 500 kg, after a flick of the mouse) |
| 28 | A | T | Punt has kick, sound, cooldown cue | needs a person | kick and sound are measured (punt row); the cooldown cue is a judgement; plan: y `tool_feedback.gd:120-143`; the cooldown cue is only "no reaction"; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 29 | C | P | Remote beam starts at the hand | needs a person | needs the beam start of wave 4 (beam_fx uses Avatar.muzzle_global() and calls avatar.aim_at(prop_end) every frame while the beam lives); the muzzle is measured by tests/pl1_anim.gd: anim.muzzle_cm_near and anim.muzzle_cm_classic (0 cm: read in the frame it is drawn in), anim.muzzle_cm_detail1/2 (a body with a live beam against a body refreshed every frame, at most 4 cm), anim.muzzle_cm_detail1/2_nobeam (without a beam: 20 and 58 cm, the regular update rate); plan: ? not checked; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 30 | A | P | Ghost of the held block in the place cell | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `voxel/block_cursor.gd`, picture `V2/deliver/v2_plan_empty.png`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 31 | A | P | Outline readable on darkest and lightest block | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y needs two pictures; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 32 | A | P | Invalid placement differs by shape | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y grey and hatched, `block_cursor.gd:4`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 33 | B | P | Ghost and outline distinguishable together | needs a person | judged on a picture or picture sequence; no script reads pictures yet; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 34 | A | T | Server denial is never silent | fail | denials.silent = 0 (needs == 0); denials.cases = 12 (needs >= 10); denials.edge_outside_world_silent = 1 (needs == 0) (game/tests/gate/gate_world.gd (step world): 12 refusals a player can run into are sent to the server as requests and the notice that comes back is read: block out of reach, taken, protected, in the way of a player; prop too far, own limit; tools on a prop of another player, held by another, frozen (gravity gun), punt too far, the same prop twice, out of range. A refusal with no words is silent. A spawn request for a point outside the world (a player at the edge of a map who aims out over it) is counted too (denials.edge_outside_world_silent == 0): it was left out before, which let the item pass while a silent refusal existed) |
| 35 | B | P | Placed block pops; broken block has debris | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n TODO: flash and debris too faint; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 36 | B | P | Block viewmodel moves on click | pass | response.lag0.secondary.place_block.hand_med = 1 (needs <= 3); response.lag0.primary.break_block.hand_med = 1 (needs <= 3) |
| 37 | C | T | Prop rotate has a sound | pass | response.lag0.other.rotate_prop.sound_med = 0 (needs <= 3) (R on the prop ghost) |
| 38 | B | P | Ghost fades when sprinting or hurt | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N only a quiet ghost in fast modes (`block_cursor.gd:13`); the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 39 | A | T | Every weapon fires with hand, sound and effect | not measured | weapon.*.hand_max missing; weapon.*.sound_max missing; weapon.*.light_max missing (every weapon, one shot at the sky; light = light, particles, decal or tracer; guns and launchers only for light) [missing measurement] |
| 40 | A | T | Hit marker within round trip + 50 ms | pass | response.lag0.primary.hit.confirm_med = 2 (needs <= 4); response.lag100.primary.hit.confirm_med = 8 (needs <= 11) (median of the trials; budget = round trip + 50 ms in frames at 60 per second, plus one frame for the loopback and two for the timers that pretend the delay) |
| 41 | B | T | Kill differs from hit by sound and shape | not measured | probe.kill_sound_differs missing; probe.kill_marker_pixels missing; probe.kill_shape_differs_pixels missing; snd.kill_rms_over_pistol_db = 1.1 (needs <= 1.5) (the real hit-confirm handler called for a hit and for a kill; the chime is no louder on average than the pistol (tests/snd_wave3.gd)) [missing measurement] |
| 42 | B | P | Reload shows progress | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: n gun tilt only (`weapons.gd:126`); the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 43 | A | T | Firing while reloading or forbidden gives a standard answer | fail | feel.fire_reloading.first_frames = 999 (needs <= 3); feel.fire_forbidden.first_frames = 999 (needs <= 3); feel.fire_forbidden.mode_forbids = 1 (needs == 1) (game/tests/gate/gate_feel.gd, in Barricade (ammo): fire while the gun reloads (the hand always moves while it reloads, so only the picture of the crosshair and a sound count); in Robot League (the mode forbids guns): fire. A standard answer is a reaction within 3 frames: 999 = silent) |
| 44 | B | P | Crosshair reflects spread or aim | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: N `ui/hud.gd:219`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 45 | B | T | No identical shot sound twice running | not measured | weapon.identical_repeats missing; snd.voice_repeats = 0 (needs == 0) (three shots per weapon in the game; the sound file, pitch and volume must not repeat exactly. tests/snd_wave3.gd: 12 shots per voice never repeat a take, pitch and level) [missing measurement] |
| 46 | C | P | Starter gun has one extra detail (shell, smoke) | needs a person | judged on a picture or picture sequence; no script reads pictures yet; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 47 | B | T | Victim gets direction, sound, flash | pass | feel.victim.arrow_right_way = 4 (needs == 4); feel.victim.sound = 4 (needs == 4); feel.victim.edge_flash = 4 (needs == 4); feel.victim.all_three_within_frames = 0 (needs <= 3) (game/tests/gate/gate_feel.gd (real interface): a hit comes from the front, right, back and left (the message of the server to the victim, Combat._cl_damage): the arrow on the screen points that way (within 25 degrees), the hurt sound plays and the edge of the screen flashes, all within 3 frames of the message) |
| 48 | A | T | Flight glides 0.3 to 0.8 s to rest | pass | flight.glide_s = 0.67 (needs >= 0.3); flight.glide_s = 0.67 (needs <= 0.8) (time to 5 % of the top speed after letting go) |
| 49 | A | T | Leaving flight at speed causes no correction | pass | flight.leave_corrections = 0 (needs == 0); flight.leave_max_step_m = 0.62 (needs <= 1) (fly up and forward at full speed, let go in the air: the corrections the server counts (a stop in mid air) and the largest step of the body; tests/pl1b_body.gd does the same with a 28 m/s level flight too) |
| 50 | B | T | Entering flight keeps velocity | pass | flight.enter_speed_kept = 1 (needs >= 0.9) (share of the running speed kept the moment flight starts) |
| 51 | B | T | Coyote time and jump buffer work at 0.1 s | pass | jump.buffer_0_1s = 1 (needs == 1); jump.coyote_0_1s = 1 (needs == 1) (jump pressed 0.1 s before landing; jump pressed 0.1 s after walking off an edge) |
| 52 | B | T | Every fall over 0.4 m has a sound | pass | 2 values of fall.*.land_sound, worst land_sound = 1 (needs == 1) (falls of 0.6 m and 1.5 m) |
| 53 | B | T | Camera dips on hard landing | not measured | probe.fall_600_cm.camera_dip_cm missing (fall of 6 m, camera drop in centimetres beyond its own rest movement; the design asks for about 5 cm) [missing measurement] |
| 54 | B | T | Steps vary and follow surface | pass | steps.follow_ground = 5 (needs == 5); steps.families = 5 (needs >= 4); steps.identical_in_a_row = 0 (needs == 0); steps.files_used = 15 (needs >= 12); steps.pitch_spread_pct = 19.7 (needs >= 3) (game/tests/gate/gate_world.gd: steps on stone, planks, glass, grass and water: the sound family follows the ground and the file played is of that family; 16 steps in a row on each ground never repeat the same file, pitch and volume; the pitch varies by at least 3 %) |
| 55 | B | T | Others' steps audible | pass | steps.other.5m.steps = 4 (needs >= 3); steps.other.5m.level_db = -9.7 (needs >= -40); steps.other.20m.steps = 5 (needs >= 3); steps.other.20m.level_db = -21.9 (needs >= -40); steps.other.45m.steps = 0 (needs == 0); steps.other.crouched_steps = 0 (needs == 0) (game/tests/gate/gate_world.gd: a remote player walks at 4 m/s at 5, 20 and 45 m from the listener: a voice starts for the strides, its level at the listener (own level less the fall-off by distance) is at least -40 dB at 5 and 20 m, none beyond the reach of 32 m, none while the other crouches. The level is computed from the voice's own properties (its volume and the fall-off of its distance), it is not captured from the bus: the number says how loud the game asks the voice to be, not what reaches the speaker) |
| 56 | C | T | Blocked uncrouch gives feedback | pass | uncrouch.stayed_low = 1 (needs == 1); uncrouch.refused = 1 (needs == 1); uncrouch.stands_when_free = 1 (needs == 1) (crouch under a ceiling 1.6 m up, let go of the key: stays low, one refusal (sound and the words "No room to stand up"), stands up when the ceiling goes) |
| 57 | A | G | Shake is noise-based (smooth in time, the same at any frame rate) | pass | probe.shake_autocorr = 0.89 (needs >= 0.5); probe.shake_autocorr_60 = 0.24 (needs >= 0.2); probe.shake_rate_ratio = 0.93 (needs >= 0.8); probe.shake_rate_ratio = 0.93 (needs <= 1.25) (the real camera code stepped at fixed steps: lag-1 correlation of the tilt at 240 steps a second (needs 0.5; white noise is about 0) and at 60 (needs 0.2: the noise runs at 22 Hz, so at 60 it is a tremor, not a slow sway), and the size at 60 against 240 (0.8 to 1.25)) |
| 58 | A | T | Shake setting off removes all shake (and shake exists when on) | pass | probe.shake_level0_rms_deg = 0 (needs <= 0.0); probe.shake_reduced_rms_deg = 0 (needs <= 0.0); probe.shake_off_rms_deg = 0 (needs <= 0.0); probe.shake_rms_deg = 0.44 (needs > 0.01); probe.shake_half_ratio = 0.5 (needs >= 0.4); probe.shake_half_ratio = 0.5 (needs <= 0.6) (through the controls of the Comfort page: the slider at 0 %, reduced motion on, the old reduce_shake key; the slider at 50 % gives half the size; on, the shake is there) |
| 59 | B | G | No first-person camera translation except landing | pass | comfort.cam_translation_cm = 0 (needs <= 0.5) (first person: standing with a full shake and a gun kick, walking, sprinting: the camera stays at the eye of the body (shake and kick turn the view, only the landing dip moves it, see item 53)) |
| 60 | B | T | FOV eases; one default | not measured | static.fov_distinct_defaults = 1 (needs == 1); probe.fov_first_frame_share missing (one default in the code; a change of 20 degrees moves at most half in the first frame) [missing measurement] |
| 61 | B | P | Third-person boom never clips walls | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: y ray in `local_controller.gd:424`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 62 | C | T | Vehicle camera follows yaw smoothly | pass | vehicle.cam.turned_rad = 1.28 (needs >= 0.8); vehicle.cam.gap_end_rad = 0 (needs <= 0.35); vehicle.cam.max_omega = 0.9 (needs <= 2.6); vehicle.cam.max_alpha = 2.34 (needs <= 6); vehicle.wheels.front_rad = 0.25 (needs >= 0.08); vehicle.wheels.rear_rad = 0 (needs <= 0.02) (measured: a sedan through a left bend with the mouse still (tests/gate/gate_vehicle.gd, in the probes): the car turns, the view ends within 0.35 rad of its heading, never turns by itself faster than 2.6 rad/s nor changes that by more than 6 rad/s^2 (made-up bend at 30, 60 and 144 frames a second). How it feels is still for a person: the first watching test, item 11 of the tally sheet) |
| 63 | B | T | Death and respawn transition, not cut | pass | probe.death_cam_step_cm = 3.4 (needs <= 30); probe.respawn_veil_start = 0.9 (needs >= 0.5); probe.death_body_inside_lens = 0 (needs <= 0); probe.death_body_cover_pct = 67 (needs <= 75); probe.respawn_veil_s = 0.72 (needs <= 1) (measured proxies: the death view never moves more than 30 cm in a frame (it eases out at 5 m/s, a slow frame is capped, no cut), the respawn starts under a veil of at least 0.5 that is gone within 1 s, the own body is never drawn while the lens is inside it and its bounding rectangle stays under 75 % of the picture; a person still looks at the picture sequence in deliver/body (the proof of the list is P)) |
| 64 | A | G | Every sound name defined is played somewhere | pass | sounds.orphans_defined = 0 (needs == 0) (orphans are listed in the sound table below) |
| 65 | A | T | Every action has a sound, every sound played exists | pass | sounds.played_missing = 0 (needs == 0); response.lag0.other.jump.sound_med = 1 (needs < 999); response.lag0.secondary.place_block.sound_med = 1 (needs < 999); response.lag0.primary.break_block.sound_med = 1 (needs < 999); response.lag0.primary.grab.sound_med = 0 (needs < 999); response.lag0.primary.release.sound_med = 1 (needs < 999); response.lag0.primary.punt.sound_med = 0 (needs < 999); response.lag0.primary.weld_first.sound_med = 0 (needs < 999); response.lag0.primary.spawn_prop.sound_med = 2 (needs < 999); response.lag0.other.rotate_prop.sound_med = 0 (needs < 999); response.lag0.primary.fire.sound_med = 1 (needs < 999); response.lag0.reload.reload_gun.sound_med = 0 (needs < 999); response.lag0.primary.hit.sound_med = 1 (needs < 999); response.lag0.other.use.sound_med = 0 (needs < 999); response.lag0.other.hotbar.sound_med = 0 (needs < 999) (no name is played that does not exist, and each tested action makes a sound) |
| 66 | B | T | Master never clips in the effect storm (1 dB to spare) | not measured | only 2 of the 3 values of audio.master_peak_db.* were measured, the rest are missing; snd.storm_peak_db = -1.5 (needs <= -1); snd.limiter_on_master = 1 (needs == 1) (peak of the master bus during the effect storm, read 60 times a second (Dummy audio driver); the Master bus has a limiter (audio/sfx.gd) with its ceiling at -1.5 dB. tests/snd_wave3.gd runs a second storm of explosions, impacts and gunfire without the graphics) [missing measurement] |
| 67 | B | T | Repeated sounds vary | pass | snd.vary_identical = 0 (needs == 0); snd.vary_take_repeats = 0 (needs == 0); snd.voice_repeats = 0 (needs == 0) (tests/snd_wave3.gd plays every Sfx name 8 times and every gun, swing and reload voice 12 times: file, pitch and level never repeat) |
| 68 | B | T | Loops have no seam | pass | snd.loops_checked = 15 (needs >= 14); snd.loops_bad = 0 (needs == 0); snd.loop_seam_worst_ratio = 4.11 (needs <= 6) (tests/snd_wave3.gd reads the samples of the 14 loops: the jump from the last sample to the first is within the ordinary steps of the sound (worst 4 x the usual step; a click is above 6), and the stream is set to loop) |
| 69 | B | T | World sounds attenuate; own sounds flat | pass | snd.world_drop_db = 22.9 (needs >= 10); snd.gun_drop_db = 14.2 (needs >= 6); snd.own_flat_delta_db = 0.6 (needs <= 1.5); snd.enemy_pistol_25m_db = -15.5 (needs >= -19); snd.enemy_smg_25m_db = -16 (needs >= -19) (tests/snd_wave3.gd measures the SFX bus: an explosion heard at 8, 20 and 45 m, the same sound flat with the listener moved 80 m, and a rifle shot at 10 and 80 m; an enemy pistol and SMG shot 25 m away must still peak above -19 dBFS on the bus (captured, tests/snd_wave3.gd)) |
| 70 | B | T | Music ducks under stingers | pass | audio.music_duck_db = 7 (needs >= 3) |
| 71 | C | W | Prop impacts differ by material | needs a person | judged by listening or with a stopwatch; plan: Y `props/mat_sound.gd`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 72 | B | T | Volume sliders act at once; 0 is silent | pass | volume.zero_db_max = -80 (needs <= -60); volume.half_error_db = 0 (needs <= 0.5) |
| 73 | A | P | Every panel has a 60 to 200 ms transition | pass | ui.panels_with_transition = 8 (needs == 8); ui.panel_open_ms = 140 (needs >= 60); ui.panel_open_ms = 140 (needs <= 200); ui.panel_close_ms = 100 (needs >= 60); ui.panel_close_ms = 100 (needs <= 200) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); every panel of the interface (spawn menu, pause, settings, scoreboard, wardrobe, store, dialog, result panel) is opened with visible = true and must be mid-fade one frame later and fully shown after 0.3 s; open 140 ms, close 100 ms. Panels that modes build themselves are the rollout teams' (they use Motion.open)) |
| 74 | A | P | Buttons show hover, press, disabled | pass | ui.button_states = 3 (needs == 3); ui.button_press_motion = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); theme: hover, pressed and disabled each differ from normal; a pressed button shrinks to 96 % and springs back (not with reduced motion: tested too)) |
| 75 | A | P | Announcements never overlap | fail | ui.queue_one_at_a_time = 1 (needs == 1); ui.queue_merges_same_text = 1 (needs == 1); ui.queue_drops_stale = 1 (needs == 1); ui.layout_overlaps_total = 0 (needs == 0); ui.one_voice = 1 (needs == 1); ui.frame_restored = 1 (needs == 1); layout.slipstream.overlaps = 0 (needs == 0); layout.racecircuit.overlaps = 0 (needs == 0); layout.racedownhill.overlaps = 0 (needs == 0); layout.racerelay.overlaps = 0 (needs == 0); layout.robots.overlaps = 0 (needs == 0); layout.millrace.overlaps = 0 (needs == 0); layout.telephone.overlaps = 0 (needs == 0); layout.heist.overlaps = 0 (needs == 0); layout.gungame.overlaps = 0 (needs == 0); layout.brawl.overlaps = 0 (needs == 0); layout.koth.overlaps = 0 (needs == 0); layout.skystack.overlaps = 0 (needs == 0); layout.slipstream.heads_clear = 1 (needs == 1); layout.sandbox.overlaps = 0 (needs == 0); layout.fortwars.overlaps = 0 (needs == 0); layout.prophunt.overlaps = 0 (needs == 0); layout.traitor.overlaps = 0 (needs == 0); layout.hideseek.overlaps = 0 (needs == 0); layout.deadlands.overlaps = 0 (needs == 0); layout.lastzone.overlaps = 0 (needs == 0); layout.barricade.overlaps = 8 (needs == 0); layout.laststand.overlaps = 0 (needs == 0); layout.flood.overlaps = 0 (needs == 0); layout.timeloop.overlaps = 2 (needs == 0) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); the announcement queue shows one message at a time (same text once, stale dropped); with every slot filled at 1280x720 and 1920x1080 and interface sizes 75, 100 and 150 % no two on-screen items overlap and none leaves the screen, also with the result panel up. Pictures of every mode are the integrator's check; one voice: the rule card yields to a mode's own card and the banner objective yields to a card that says the same; a stretched frame goes back to the screen size (the hotbar stayed below the screen in Flood); Barricade and Flood panels sit in slots (tests/pl1u_modes.gd, run by the ui step); in addition (game/tests/pl1m_layout.sh, step layout) the panels of the 12 modes of team m2 are measured in the real interface while the mode runs: at 1280x720 (75, 100 and 150 % interface size) and 1024x768 at 150 %, in the build phase and in play, with the rule card and the start words up, no two overlap and none is off the screen, never two cards stand under the banner at once (a step card replaces the rule card) and the banner, score and cards end above 45 % of the height (60 % at interface size 150 %; the count is part of the overlaps number). In Slipstream the runners that share the start pad are not drawn when their head is at the camera (heads_clear; the start picture was a head filling the view). The other 11 modes of Registry.MODES (sandbox fortwars prophunt traitor hideseek deadlands lastzone barricade laststand flood timeloop) are measured in the same way by game/tests/gate/gate_layout_rest.sh (step layout), so all 23 modes have been measured. Modes added later join this list (docs/polish/next/ names them); a mode that is not in the list is not measured) |
| 76 | B | P | Hotbar selection animates and ticks | pass | ui.hotbar_animates = 1 (needs == 1); ui.hotbar_ticks = 1 (needs == 1); ui.hotbar_calm_instant = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); a new selection rises over about 100 ms (3.4 of 8 px at 40 ms), a quiet tick plays, with reduced motion it changes at once) |
| 77 | B | P | Numbers ease; health shows recent loss | pass | ui.health_shows_loss = 1 (needs == 1); ui.number_eases = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); after a hit the pale lost segment stays and drains, the health number eases; with reduced motion both jump) |
| 78 | B | T | Hint updates within 0.2 s | pass | ui.hint_update_ms = 1 (needs >= 0); ui.hint_update_ms = 1 (needs <= 200) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); the hint line changes in the frame of a change of the selected slot (a 0.2 s tick before)) |
| 79 | B | P | Text contrast 4.5:1 on bright sky | pass | ui.announce_contrast_min = 4.81 (needs >= 4.5) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); text on the announcement plate: 14 sample colours (all the colours modes use and the worst cases) go through GameScreen.legible() and are measured against the plate over a white sky; the other texts sit on the dark Hud panel, now 90 % opaque) |
| 80 | C | W | Tooltips on spawn-menu items | pass | ui.spawn_tiles = 790 (needs >= 100); ui.spawn_tiles_without_tip = 0 (needs == 0) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); every tile of the six tabs gets a tooltip with its name, facts (hardness, damage, mass, size, keys) and what a click does) |
| 81 | B | P | UI scale 75 to 150 % | pass | ui.scale_min = 75 (needs <= 75); ui.scale_max = 150 (needs >= 150); ui.layout_overlaps_1280x720_75 = 0 (needs == 0); ui.layout_overlaps_1280x720_100 = 0 (needs == 0); ui.layout_overlaps_1280x720_150 = 0 (needs == 0); ui.layout_overlaps_1920x1080_75 = 0 (needs == 0); ui.layout_overlaps_1920x1080_100 = 0 (needs == 0); ui.layout_overlaps_1920x1080_150 = 0 (needs == 0); ui.layout_overlaps_1024x600_150 = 0 (needs == 0); ui.layout_overlaps_800x600_125 = 0 (needs == 0) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); the slot layout is built at both resolutions at 75, 100 and 150 % and nothing overlaps or leaves the screen (at 150 % on 1280x720 the result panel scrolls and the least important lines give way, see GameScreen level); also 1024x600 at 150 % and 800x600 at 125 % (the hotbar slots shrink); 800x600 at 150 % is not solved) |
| 82 | A | G | Own blocks, shots and held prop are predicted | fail | net.pred.block_local_frames = 0 (needs <= 1); net.pred.block_kept = 1 (needs == 1); net.pred.deny_predicted = 1 (needs == 1); net.pred.deny_revert_ms = 183 (needs <= 500); response.lag100.primary.fire.first_med = 1 (needs <= 3); 3 values of hold.client.lag100.*.ray_max_cm, worst ray_max_cm = 59.4 (needs <= 15); failing: hold.client.lag100.5.ray_max_cm=40, hold.client.lag100.500.ray_max_cm=59.4, hold.client.lag100.60.ray_max_cm=36.4 (game/tests/gate/gate_net.gd (150 ms, 2 % loss): a block placed shows in the same frame and stays; a block the server refuses (inside the own body) shows at once and is put back when the answer comes; the shot answers locally (item 6, 100 ms: the fire row); the held prop is drawn within 15 cm of the aim ray at 100 ms (item 20)) |
| 83 | A | T | Mirrors move at render rate | not measured | probe.mirror_changed_share missing; probe.mirror_err_p95_cm missing (share of drawn frames (over 90 per second) in which a flying prop moved, and how far (95th percentile, cm) a drawn frame is from where the snapshots put the prop at the start of that frame) [missing measurement] |
| 84 | B | T | At 150 ms and 2 % loss nothing teleports over 1 m | pass | net.lag_ms = 150 (needs == 150); net.loss_pct = 2 (needs == 2); net.walk.own_jump_max_cm = 12.5 (needs <= 100); net.walk.held_jump_max_cm = 14.5 (needs <= 100); net.late.remote_jump_max_cm = 0.9 (needs <= 100); net.late.prop_jump_max_cm = 15.1 (needs <= 100); net.runs = 3 (needs >= 3); net.walk.held_jump_runs_over = 0 (needs == 0) (game/tests/gate/gate_net.gd (step net): a server, a walker and a late joiner; every handler waits 75 ms each way (150 ms) and 2 % of the snapshots and inputs are dropped; the walker holds a prop and walks a square for 24 s; nothing may move by more than 100 cm in a drawn frame beyond what 12 m/s (bodies) or 18 m/s (props) explains: the own camera, the held prop as the holder sees it, the other body and the prop as the late joiner sees them. The run is made 3 times and the worst of each number counts (net.runs, net.walk.held_jump_runs_over: runs in which the held prop jumped over 1 m); a position that is NaN or any distance counts, nothing is filtered out as absurd) |
| 85 | B | T | Corrections under 3 m ease over 100 ms | fail | net.corr.distance_cm = 200 (needs < 300); net.corr.ease_ms = 0 (needs >= 90); net.corr.ease_ms = 0 (needs <= 400); net.corr.first_frame_share = 11.34 (needs <= 0.6) (game/tests/gate/gate_net.gd: the server moves the standing walker by 2 m and sends the correction; the camera is followed for 1.5 s: the correction must be spread over 90 to 400 ms (not a cut) and the first drawn frame may show at most 60 % of it) |
| 86 | B | T | Lost connection shows within 2 s | pass | net.link.max_silence_s = 3.5 (needs >= 3); net.link.banner_shown = 1 (needs == 1); net.link.frames_over_2s_without_banner = 0 (needs == 0); net.link.cleared_after = 1 (needs == 1); shell.loading.banner_in_interface = 1 (needs == 1); net.link.banner_is_real = 1 (needs == 1) (game/tests/gate/gate_net.gd: the server stops answering for 3.5 s (the process is held still); every drawn frame of the client where nothing came for 2 s or more must show the banner of ui/link_banner.gd (the banner of the real interface: the walker runs without --no-ui and reads ui.link of the UiRoot it plays in; net.link.banner_is_real says so) and it must go away after) |
| 87 | C | P | Overlay shows ping | needs a person | judged on a picture or picture sequence; no script reads pictures yet; plan: Y `ui/net_overlay.gd`; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 88 | B | T | Late joiners see beams and frozen states | pass | net.late.sees_frozen = 1 (needs == 1); net.late.sees_held = 1 (needs == 1); net.late.sees_beam = 1 (needs == 1) (game/tests/gate/gate_net.gd: the late joiner comes 22 s after a walker who holds a prop with the physgun and a frozen prop: 3 s after the world is synced it sees the frozen prop frozen, the held prop held by that walker and the beam) |
| 89 | A | T | Loading over 1 s shows progress; cancel works | pass | shell.loading.seconds = 7.2 (needs >= 1); shell.loading.progress_values = 101 (needs >= 4); shell.loading.progress_never_back = 1 (needs == 1); shell.loading.visible_all_along = 1 (needs == 1); shell.loading.words_with_percent = 1 (needs == 1); shell.loading.bar_range = 0.93 (needs >= 0.5); shell.cancel.was_loading_after_1s = 1 (needs == 1); shell.cancel.ms_to_menu = 29 (needs <= 1000); shell.cancel.stays_in_menu = 1 (needs == 1); shell.cancel.rejoin_works = 1 (needs == 1) (game/tests/gate/gate_shell.gd (step shell, real interface, headless): the chunks of the world are let through one every 35 ms so that the load takes over a second: the loading screen is up all along, its bar and its words follow the chunks that arrived (more than 4 values, never back, a percentage in the words); Cancel pressed one second into a second load: the menu is back within a second, the connection is closed, no world is left, it stays that way and one more join works) |
| 90 | B | P | World fades in | pass | ui.loading_fades = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); after finish() the loading screen is half transparent 150 ms later and gone after 0.75 s, over the world (the cut was immediate before)) |
| 91 | B | T | Start, end, win, lose each have sight and sound | not measured | rounds.*.count_sight missing; rounds.*.count_sound missing; rounds.*.start_sight missing; rounds.*.start_sound missing; rounds.*.end_sight missing; rounds.*.end_sound missing; rounds.*.chip missing; rounds.*.chip_stays missing; rounds.*.chip_gone missing; only 4 of the 21 values of cues.*.start_sound were measured, the rest are missing; only 4 of the 21 values of cues.*.start_sight were measured, the rest are missing; only 4 of the 21 values of cues.*.one_word were measured, the rest are missing; only 4 of the 21 values of cues.*.end_sound were measured, the rest are missing; only 4 of the 21 values of cues.*.end_sight were measured, the rest are missing; only 4 of the 21 values of cues.*.win_lose_ok were measured, the rest are missing (tests/pl1m1_rounds.gd, one real round per mode with the real interface (tests/pl1m1_rounds.sh; modes: laststand barricade flood lastzone traitor deadlands prophunt hideseek fortwars timeloop): the countdown numbers and the start word were announced AND put up by the screen, a tick and the start sound were heard, the end shows the result panel and plays the win or lose sound, and the player gets 'You win' / 'You lose' from the real state push (chip), keeps it through more END states (chip_stays) and has none left in the next session (chip_gone); a quiet result or a player who was not in the round gets none. 10 modes so far; the count in the conditions is the number of modes measured (raise it when more are added) ALSO: game/tests/pl1m_cues.sh (run by tools/polish_gate.sh, step cues): every one of the 21 modes with rounds is played through on a real host with fast phases. Start: the 'round_start' sound is sent and a start word is announced after it (not a countdown digit; the word of start_text(), and for Telephone 'Build!' and for Robot League 'Build your robot!', which say their first step themselves); never "GO!" and "Fight!" together. End: the result is in the mode state (what the result panel shows) and every winner was sent 'round_win', every other player 'round_lose'. Sandbox and Millrace have no rounds. Hearing and seeing it is for a person: the test measures what is sent) [missing measurement] |
| 92 | B | T | Last-10-seconds cue | not measured | rounds.*.last10_sight missing; rounds.*.last10_sound missing; only 4 of the 21 values of cues.*.last_ten_sound were measured, the rest are missing; only 4 of the 21 values of cues.*.last_ten_sight were measured, the rest are missing (tests/pl1m1_rounds.gd: the clock is set to 10.6 s before the end of play; '10 seconds left' and a number were put up by the screen and five or more ticks were heard. Modes with no round clock (waves: Last Stand, Barricade) write last10_na=1 and count as passed. 10 modes so far ALSO: game/tests/pl1m_cues.sh (step cues): in the play phase the clock is set to 10.6 s; at least two 'countdown' ticks are sent (at 10 and from 5) and a line or number is announced (Sky Stack's earthquake and Robot League's fights have their own words: the tick only). -1 means the play phase is under 25 s and has no cue) [missing measurement] |
| 93 | C | P | Loading tips | pass | ui.loading_tip = 1 (needs == 1) (tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); every load shows a tip with the player's own keys, and the next load shows a different one) |
| 94 | B | T | Return to menu freezes under 250 ms | pass | shell.leave.client_ms = 39 (needs <= 250); shell.leave.host_ms = 158 (needs <= 250); shell.leave.host_props = 210 (needs >= 150) (game/tests/gate/gate_shell.gd: the call the pause menu's button makes (Game.leave and the menu) plus the frames after it, timed: a client leaving a loaded world (headless) and a host leaving a world with 200 props and 400 blocks in a window of the invisible desktop) |
| 95 | A | G | Settings for shake, flash, bob, reduced motion (each one changes something) | pass | comfort.controls_found = 4 (needs == 4); comfort.walk_m = 7.4 (needs >= 3); probe.shake_level0_rms_deg = 0 (needs <= 0.0); probe.shake_half_ratio = 0.5 (needs >= 0.4); probe.shake_half_ratio = 0.5 (needs <= 0.6); probe.shake_reduced_rms_deg = 0 (needs <= 0.0); comfort.flash_on = 0.8 (needs > 0.2); comfort.flash_off = 0 (needs <= 0.0); comfort.flash_half_ratio = 0.5 (needs >= 0.4); comfort.flash_half_ratio = 0.5 (needs <= 0.6); comfort.hand_travel_bob_on = 0.22 (needs > 0.05); comfort.bob_off_ratio = 0.22 (needs <= 0.5); comfort.sprint_fov_widening_deg = 6 (needs >= 3); comfort.calm_hand_ratio = 0 (needs <= 0.5) (each control of the Comfort page is used and its effect measured: shake slider (size 0 and half), reduced motion (no shake, no sprint widening, hand still), flash slider (the hurt vignette is gone at 0 and half at 50), view bob (the hand travels much less while walking); the player must really have walked (3 m or more) for the hand numbers to count) |
| 96 | A | T | No full-screen flash over 3 per second | pass | flash.worst_per_second = 1 (needs <= 3); flash.largest_swing = 0.41 (needs >= 0.1) (game/tests/gate/gate_feel.gd (step feel, a window of the invisible desktop): the worst the game does to the whole screen for 6 s each (explosions at 10 per second close to the lens, hits at 10 per second, both, a rapid gun); the mean brightness of every drawn frame is read and the pairs of opposing changes of 10 % or more are counted in every second (WCAG 2.3.1: at most 3). The same with the limiter of Comfort off is in the table. The largest swing must reach 10 % or the test did not provoke anything) |
| 97 | A | P | No meaning by colour alone | needs a person | tests/pl1u_screen.gd (run by tools/polish_gate.sh, step ui, in the real interface); measured: five marks with five shapes and colours, team chips with their own shape (ui.marks_distinct_shapes, ui.team_shapes_distinct). Still for a person: the kill marker (wave 4) and the markers each mode draws in the world (the rollout teams use Marks); plan: n ghost and ring use shape; kill marker and team scores use colour; the picture strip and the question are in docs/polish/JUDGE_SHEET.md |
| 98 | B | T | Low quality halves particles and drops effect lights | pass | storm.low_vs_high_particles = 0.28 (needs <= 0.5); storm.low.lights_peak = 0 (needs == 0) (effect storm at Low against High (10 explosions or impacts a second, on purpose). The peak of particles at High is shown in the table of effect caps against the budget of about 400: more than that in a storm is information, not a failing condition; the conditions are the two below (Low has at most half of High's particles and no effect light) and item 100) |
| 99 | B | T | Worst effect storm holds 60 fps on the Low target machine | partly measured | storm.low.fps = 145.9 (needs >= 240); storm.low.worst_ms = 112.8 (needs <= 50) (the storm of item 98 at Low: this PC is not the Low target machine. Frame rate in the storm (at least 240 per second: a machine four times slower still holds 60) and the worst frame (50 ms) are measured here and are a proxy; this item is never 'pass' and never 'fail': 'partly measured' with the numbers, until somebody runs the storm on the target machine (tools/polish_gate.sh --only=storm there)) [PROXY BELOW ITS LIMIT, the target machine decides: not run on the Low target machine; this is the development PC] |
| 100 | B | T | Node count returns to baseline 5 s after the storm | not measured | only 2 of the 3 values of storm.*.nodes_delta were measured, the rest are missing (nodes 5 s after the storm minus nodes before it) [missing measurement] |
