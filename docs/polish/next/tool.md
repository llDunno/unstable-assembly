# Team tool, wave 4: holding, joining, spawning, and beams from the hand

Branch `agent/pol2_tool`, started from `3507985a`. Files: `game/tools_game/` (all), the tool in the hand, and a few tiny lines elsewhere (listed in section 5).
Everything below was run on this branch; "not tested" says where that is true. Pictures: `deliver/tool/` (gitignored, list at the end).

## 1. What was built, and how to use it

| Piece | File | What it does |
|---|---|---|
| Beam start for everybody | `tools_game/beam_fx.gd` | A beam starts at `Avatar.muzzle_global()` of the body that holds it (another player, the trailer puppet, the own body in third person) and calls `aim_at()` on that body every frame, so the body keeps the barrel on the beam and is updated every frame at any distance. First person: the tool model in the camera, as before. `BeamFx` runs at `process_priority = 100`, after the bodies and props of the frame (without that the start lags by up to 1.6 m at a run: measured). |
| Own body carries and steers | `tools_game/body_load.gd`, one line in `player/local_controller.gd` | `carry_load`, `steer_input`, `steer_bars` for the own third-person body, worked out like `RemotePlayer` does for the others. |
| Others see a tool click | `tools_game/tool_server.gd` (`FLASH`), `beam_fx.gd` (`flash()`) | Server message 684 `[session, peer, tool index, pos]` for weld, rope, axis, paint, remover, thruster clicks: a pulse from the tool in the actor's hand to the spot, and his body turns to it for 0.3 s. Token bucket 4 per second and player (burst 3), only to players within 70 m of the spot, never to the actor. The weld, rope and remove sparks at the spot were already broadcast (`PropNet.FX`). |
| Tool smaller and lower | `tools_game/tool_view.gd` | All tool models in the hand (physgun, gravity gun, tool gun) are scaled to 0.62 about their own grip and moved 3.5 cm right and 6 cm down. `gfx/gun_view.gd` is untouched. |
| Strain look | `tool_gun_anim.gd`, `beam_fx.gd`, `tool_feedback.gd` | `HoldSound.strain` (0..1, blocked or too heavy) now also drives: prongs tremble and the tool shivers (not under reduced motion), the core flickers, the tool and the own beam turn amber, and the beam shivers more and gets thinner (shape, not colour alone). |
| Punt cooldown | `tool_feedback.gd` (`cooldown_cue`), `tool_reticle.gd` (`set_cooldown`), `tool_gun_anim.gd` (`cooldown`) | A ring inside the crosshair ring that is open by the share of the 400 ms still to wait and closes again; a click inside it jolts the claws shut and gives a dry low tick (not the "nothing there" answer). |
| "Nothing there" | `tool_feedback.gd`, `tool_sound.gd` | One answer for every tool: hand reaction, crosshair pulse (grey), a short faint beam from the tool (0.12 s), and one generated falling breath (`ToolSound.none_stream`). The hum while a button is held at nothing starts only after 0.4 s, so a click is the same short answer for every tool. |
| Tool matrix | `tool_feedback.gd` (`foreign()`, `_follow_item()`), `hand_pulse.gd` | The bucket, fire starter, conveyor and seed bag are answered in the frame of the press, in the same three ways as the tools of this file: hand (their own model kicks; belt and seeds get a borrowed tool-gun in the hand; the bucket and fire starter also get a small glow at the hand), crosshair, sound. R at a tool that does not use it is "nothing there". |
| Spawn answer | `tools_game/spawn_answer.gd`, `prop_handler.gd` | In the frame of the click: an outline of the prop pops in where it will stand, the ghost lights up, a tick sounds, the crosshair pulses. The server's prop replaces the outline in the frame it arrives (same place: `PropManager.prop_added`, same def, mine, within 1.5 m), a refusal notice sends it away with a cross while the notice names the reason in words, silence fades it after 1.6 s. The request is sent after the outline exists (on a host the prop appears inside the request). |
| Prop ghost by shape | `prop_handler.gd` | A tick over a ghost that can be placed, the cross over one that cannot (out of reach), and a small cross in the air where the view points when there is nothing to put it on; the marks grow with distance (3 m to 15 m). R also lights the ghost and ticks the crosshair. |
| Physgun wheel | `tool_handler.gd` (`wheel`), `tool_feedback.gd` (`wheel_cue`), `tool_gun_anim.gd` (`wheel`) | The claws slide, a soft tick whose pitch is the held distance, a dull knock at the end of the range; answered in the frame of the wheel. |
| Hints in words | `tools_game/tool_keys.gd`, tool hints, one line in `ui/hud.gd` | `ToolKeys.words(text)` turns `LMB`, `RMB`, `MMB` and `{action}` into "Left click", "Right click", or the key the player really has ("F" when the main button is rebound to F, "Mouse 4"). The HUD hint line, the spawn menu tooltips, and every tool of this file use it. |
| Cue sounds | `tools_game/tool_sound.gd` | Every tool cue plays with a soft generated ring-out of 0.16 s (`ToolSound.tail_stream`, -13 dB under the cue). The files are 40 to 50 ms ticks: too short to be sure to be heard as a cue and, measured, missed by the gate's per-frame sampling in about 1 of 7 presses (see 3). |

## 2. Gate items: which test, which values

Test files (all new, no existing test edited): `game/tests/pl2_beams.gd`, `pl2_flash_net.gd` + `.sh`, `pl2_tool_shots.gd`. The gate numbers come from `tests/gate/gate_response.gd`, run through server + client on the invisible desktop as `tools/polish_gate.sh` does it (my copy of the call: `scratch/run_resp.sh`, not committed), with and without `--lag=100`.

| Item | Before (docs/polish/GATE_AFTER_WAVE_1.md) | Now | Value printed |
|---|---|---|---|
| 6 No handler waits for the server | fail: spawn_prop 8 frames at 100 ms, reload 4 | spawn_prop 1, every other primary 0 or 1, reload 0 (that one is the weapon team's and was 0 in this run) | `response.lag100.primary.spawn_prop.first_med` = 1 (needs <= 3); worst of all `response.lag100.*.first_med` = 1 |
| 8 Physgun wheel gives sight or sound | needs a person (measured 4 frames, hand only) | wheel answers in frame 0, with sound and crosshair | `response.lag0.other.wheel.first_med` = 0; sound `snap_1.wav, (generated)`; hand 3 frames, crosshair 0 |
| 10 Every tool x button x target answers | fail: 26 cells | 117 of 117, in two runs of the matrix (and 117 of 117 in the full run) | `matrix.cells_missing` = 0 |
| 11 "Nothing there" is identical | fail: 6 signatures | 1 signature (hand 1, crosshair 1, sound `(generated)`) | `matrix.nothing_signatures` = 1 |
| 15 Tool model moves on click | fail: belt 0 | all 13 | `matrix.*.lmb.prop.hand` = 1 for all 13 tools |
| 14 Cooldown on the crosshair | needs a person | ring closes over 400 ms | picture `after_cool_punt_a.png` |
| 23 LMB at nothing draws a beam | needs a person | the short faint beam from the tool, 0.12 s, and the crosshair ring | picture `after_nothing_a.png` (the beam from the muzzle towards the sky) |
| 26 Blocked prop shows strain | needs a person | amber tool and beam, shiver, thinner beam | picture pair `before_strain_a.png` / `after_strain_a.png` |
| 28 Punt: kick, sound, cooldown cue | needs a person | cooldown cue added (ring and jolt and tick) | `after_cool_punt_a.png` |
| 29 Remote beam starts at the hand | needs a person | 0.00 cm | `beam.cm.others_worst` = 0.0 (section 3) |
| 35 (as the task names it: the prop ghost tells good from bad by shape) | n/a | tick / cross / air cross | `after_ghost_far.png`, `after_spawn_1.png` (note: in docs/POLISH.md item 35 is "Placed block pops", a block item that is not in these files; I did the prop ghost) |

Suggested rules for `tools/polish_gate_rules.json` (the gate team's file, not edited): from `values.tool_beams.json` written by `pl2_beams.gd --out=<dir>`: `beam.cm.others_worst <= 2`, `beam.cm.own_third <= 2`, `beam.cm.trailer_puppet <= 2`, `flash.worst_bytes_per_s_6_players <= 2500`.

## 3. Numbers

**Beam start (item 29 and the owner's beam items).** `./gd run -- --host --map=meadow --port=P --no-save --no-ui --test=res://tests/pl2_beams.gd [--out=dir]`. One listen host, fake players driven on the server like client state, drawn by the client from the 20 Hz snapshots. For every drawn frame the start of the beam (recorded in `BeamFx._beams[pid].start`, read in that frame) is compared with the marker at the tip of the drawn tool, read at the start of the next frame. Modes: stand, walk 2 m/s, run 6 m/s, crouch, turn 2.5 rad/s, walk and turn with the view sweeping, 150 frames each. Bodies: adult A, adult B, a classic body, a far body (45 m, detail 2, with a gravity gun), the own body in third person, and the trailer puppet walking while holding.

| Case | Error of the new start | Error of the old start (1.25 m above the feet) |
|---|---|---|
| adult A, adult B, classic, far (all six modes) | 0.00 cm | 60 to 125 cm (60 to 94 cm standing, up to 125 cm walking and turning) |
| own body, third person, turning and looking about | 0.00 cm | n/a (old: the hidden first-person model) |
| trailer puppet walking with a prop | 0.00 cm | n/a |
| first person, against the tool model in the camera | 0.00 cm | same |

0.00 is the exact result because the beam reads the same skeleton pose the marker is attached to; it is only true because of the process order. With `BeamFx` ahead of the bodies (priority -100, tried once to see if the test notices) the same test fails with 65 to 161 cm at a run and 1.5 cm standing, so the test does see a lag. Not tested: a 2 m/s walk of the far body with a real network jitter; real clients over a network (the snapshots here are the listen host's own).

**Replays and clips** draw no physgun beam at all today (`replay/replay_stage.gd` rebuilds props and bodies but no held state, `clips/` plays that), so there was no start to move. The trailer rig is a `RemotePlayer`, so it follows the same code: tested as above. **Trailer shot A1 was not filmed again** (`tools/trailer.sh` is heavy; not run).

**Others see the flash, with bandwidth** (`game/tests/pl2_flash_net.sh [port]`: a dedicated server with `--net-stats`, two headless clients "Actor" and "Watch" over loopback). Actor sent 72 paint requests in about 6 s; Watch saw 34 flash messages (about 3.4 per second, the cap is 4 per second plus a burst of 3), Actor saw 0. The server sent 34 messages of 48 bytes of payload each: 1632 bytes in a 24 s run in which everything it sent was 96640 bytes (1.7 %). Message 81 (the snapshots) was 46592 bytes in that run. With 6 players the worst case is five players clicking at the cap for each client: 5 x 4 x 48 = 960 bytes per second (7.7 kbit/s); one click per second each is 240 bytes per second. Measured with 2 clients, computed for 6 (the PC allows 3 processes): `pl2_beams.gd --part=bytes` prints the computed figures.

**The matrix** (`gate_response.gd --only=matrix` and the full run): 117 of 117 cells. Why it was flaky, found by pressing LMB at the sky 40 times with the weld tool and looking at the sound pool every drawn frame: in 6 of 40 presses the cue was started (`ToolSound.play` ran, `playing` was true right after `play()`) and was already finished at the first sample, because `hover.wav` is 40 ms long and the mixer runs ahead of the audible sound. All 13 tools were affected alike, a different handful of cells each run, which is why the list of empty cells changed from run to run. The files are untouched; the cue gets a soft generated ring-out and "nothing there" is a generated 0.13 s breath instead of the file. I cannot hear it: the levels are low (-9 dB for the breath, -13 dB under the other cues) and want a listen.

**Physgun on the screen.** 1920x1080 and 1280x720, field of view 60, 80 and 110 (`hold_physgun_fov*`): the muzzle ends at about (1430, 940) at 80 degrees (before: (1500, 840) with the barrel up to the crosshair's lower right); the crosshair, the held box and the centre of the view are free at every setting and the gun no longer reaches the hint box's middle. The beam glow at the prop is 0.16 m at 30 % (was 0.5 m at 80 %) and the beam light is 0.8 to 1.3 (was 1.2 to 2.0), at most 4 beam lights at once (`BeamFx.MAX_LIGHTS`). "The left hand really holds the gun where it is seen": on the other players' bodies (`after_others_stand.png`) the left hand is on the barrel; I changed nothing there. First person has no hands.

## 3b. Checks run

- `./gd run -- --host --map=meadow --port=P --no-save --no-ui --test=res://tests/pl2_beams.gd`: PASS (15 checks).
- `tests/pl2_flash_net.sh 34460`: as above.
- `tests/b_tools.gd` (68 checks) and `tests/b_hold_unit.gd` (29 checks): PASS.
- `tests/pl0a_ui.gd`: all hint checks ok.
- `gate_response.gd` lag 0 (full, with extras and matrix) and lag 100 (full): run, numbers above.
- `tests/b_feel.gd` does not run to the end on this branch and did not before it: its slot loop writes slots 0..14 for the 15 tools of `Registry.TOOLS` into a 9-slot hotbar ("Invalid assignment of index '9'"). The seven cases it printed show frame +1 answers. Not mine.
- Not run: `tools/polish_gate.sh` (as asked), `tests/pl1u_screen.gd` (it checks the hint texts; `pl0a_ui` does the same check for the physgun and passes), a real 6-player session, a listen, the real hearing of the new sounds.

## 4. What the integrator must watch

1. `BeamFx` has `process_priority = 100` on purpose. Anything that moves bodies or held props after it will put the beam start off again.
2. `ToolSound` now has 12 players (was 8): each cue uses two, the cue and its ring-out. "(generated)" now shows in the sound lists of the response tables for every tool; the matrix signature depends on `ToolSound.none_stream` being one name. If the gate team compares names, `(generated)` is the "nothing there" answer.
3. `foreign()` answers the tools of other systems from `ToolFeedback._input`, while their own handlers do their own things: for the bucket and the fire starter both a local click-level sound and later the server's. Their server "did nothing" error (`CellSim.WFX_DENY`) is held back for 0.7 s after a "nothing there" answer (3 lines in `sim/sim_fx.gd`, section 5), otherwise `error.wav` shows up in the "nothing there" signature.
4. Belt and seeds now have a tool-gun in the hand (`ToolFeedback._borrowed`, a `ToolView` of the tool's colour). If the factory team makes their own models, remove the `"model": true` of that tool in `ToolFeedback.FOREIGN`.
5. The HUD hint line uses `ToolKeys.words` (one line in `ui/hud.gd`). The first-run toasts (`ui/ui_root.gd`) and the wire tool's own hint label (`logic/wire_tool.gd`) call it too since the review repair (section 8). The weapon hint (`combat/weapons.gd`) still has LMB in its source text but reaches the screen only through the HUD line, which turns it into words (`tests/pl2_hints.gd` checks every handler's hint). Words, not icons: no mouse glyph exists in `Marks`.
6. `ToolView` is scaled: tests or tools that read `view.gun` positions in camera space (not world space) will see 0.62 times the distances to the grip. `view.muzzle.global_position` is right.
7. A new message id: 684 (`ToolServer.FLASH`). 685 to 687 are unused. `ToolServer.FLASH_TOOLS` is the list; paint carries no colour (the flash is the tool's colour).
8. The listen host shows other players' flashes too (the cosmetic handler does not start with the listen-server return of the state handlers).
9. The 100 ms chair row: fixed in the review repair (section 8). The cause was not the empty prompt but the 8 ms `toggle.ogg`, which the per-frame sampling misses.
10. `Rotate the prop ghost` had one trial with no reaction at lag 100 in one run; it now also ticks the crosshair and lights the ghost. Re-run after the change (ids run at lag 100): 0 / 0, crosshair 0.
11. Picture scripts: `tests/pl2_tool_shots.gd` works on the build before the change too (only public behaviour), which is how the "before" pictures were made.

## 5. Every line changed in a file that is not on my list

| File | Change |
|---|---|
| `game/player/local_controller.gd` | One line after `avatar.set_held(_held_kind())` (about line 570): `avatar.carry_load = BodyLoad.carry(pm.world, flags); avatar.steer_input = BodyLoad.steer(pm.world, avatar, flags)` |
| `game/ui/hud.gd` | `_update_hint()`: `YardPrompts.keys(h.hint(item))` became `ToolKeys.words(h.hint(item))` (one line, about 252) |
| `game/sim/sim_fx.gd` | `CellSim.WFX_DENY` branch: 3 lines instead of 1: plays `error` unless `world.tools.feedback.quiet_deny()` |

New files outside `tools_game/`: `game/tests/pl2_beams.gd`, `pl2_flash_net.gd`, `pl2_flash_net.sh`, `pl2_tool_shots.gd` (and their `.uid` files). No assets, no credits.

## 6. Not done, seen outside the task

- Others' strain is not shown (the aim of another player is not known on this client): only the own hold shivers and turns amber.
- The tool gun's `ramp` (Slipstream lab piece, a preview that hangs at the end of the course) and `blueprint` tools (own `ToolView` and own sounds) are other teams', not in the gate matrix (`MATRIX_TOOLS`), and not given the first answer; the ramp tool's hint is 150 characters long (the HUD drops hints at very short windows; `pl2_hints` excludes it from the length check).
- Reload at the weapon (`combat/weapons.gd`) answers at 4 frames "hand" in the lag 100 table (sound at 0); the review run is fixing the real reload. Not touched.
- `Game.hotbar` has 9 slots and `Registry.TOOLS` 15 tools (see the `b_feel` note): a player who wants all tools needs the spawn menu; not a change for me.
- A held prop's spark particles at the grab point are 14 per beam, as before, with a speed that rises with strain; the 400-particle cap is not at risk (six beams: 84).
- The "(generated)" physgun hum while a button is held at nothing is unchanged, only later.

## 7. Pictures (`deliver/tool/`, 1920x1080 unless named 720)

Before / after pairs: `hold_physgun_fov80`, `hold_physgun_fov60`, `hold_gravgun_fov80` (the tool smaller and lower, prop and crosshair free), `others_stand` and `others_walk` (two bodies holding boxes: the beams leave the tool tips; the old start is chest height), `strain_a` (a box pressed against a low wall with the goal 10 m behind it: amber, shivering beam), `cool_punt_a` (the ring open by the share of the cooldown), `ghost_far` (the cross at 13.5 m), `spawn_1` (the outline in the frame after the click).
After only: `after_foreign_belt_click` (a tool-gun in the hand for the conveyor tool, mid kick), `after_nothing_a` (LMB at the sky: the ring and the short faint beam), `after720_hold_physgun_fov110` (1280x720, field of view 110).
Not looked at in detail: `after_third_hold` and `after_third_turned` (third person from behind: the tool is hidden by the body; the numbers above are the evidence, not the picture).

## 8. Review repairs (second run, branch `agent/pol2_tool`)

Findings of the review of the merge, each reproduced first, then fixed or explained. Run from the worktree with `APPDATA` set to a folder in `scratch/`.

| Finding | What I saw | Repair | Test and values |
|---|---|---|---|
| Item 7: LMB/RMB still on the first screen | The first-run toast read "LMB break / RMB place" over the hint box that already said "Left click grab". The wire tool's own label said "LMB select", "RMB cancel". The weapon hint in `weapons.gd` only reaches the screen through the HUD line (already words). | `ui/ui_root.gd` and `logic/wire_tool.gd` call `ToolKeys.words`; the toast is two short lines ("Left click break" over "Right click place") so it does not wrap with an orphan word. `weapons.gd` not edited (it never reaches a label by itself). | `tests/pl2_hints.gd`: 27 hints of every handler (tools, props, blocks, all weapons) carry no LMB/RMB/MMB/brace after `ToolKeys.words`; none over 140 characters but the lab ramp tool; PASS. Picture `rev_after_hold_physgun_fov80.png`: the toast and the hint box say the same words. `pl1u_screen.gd` PASS. |
| Chair at 100 ms not reliably in 3 frames | My first run (lag 0): first trial sound at frame 3, the next two at 0; the review saw 1 failing run of 2 at lag 100. Whether the prompt had a verb in the failing trial was not recorded. The cause I could show: `toggle.ogg` is 7.9 ms long (measured), shorter than a drawn frame, so the gate (which samples the sound pool once per drawn frame) sometimes sees it and sometimes not, the same effect as the matrix flake of wave 4. | `audio/use_sound.gd`: the tick goes through `ToolFeedback.sound` (`ToolSound`, with the 0.16 s soft ring-out of every tool cue); and if the prompt has no verb at the press, the same ray (7 m, `UseVerbs.verb_for`) is asked once now (the prompt reads it only in the physics frame). | `gate_response.gd --ids=use`: lag 100, 3 runs x 3 trials = first reaction 0 in 9 of 9 (sound 0, hand 4, as before); lag 0, 2 runs x 4 trials = 0 in 8 of 8. Before: a miss in one of my first two runs and in one of the reviewer's two. |
| Spawn outlines of a series | `SpawnAnswer._on_added` freed every outline of the same kind within 1.5 m when one prop arrived; any refusal in 1.2 s made a cross. | Outlines keep a list (oldest first): an arriving prop takes the oldest outline that fits, a refusal crosses the oldest unanswered one only, and only if its words are a spawn refusal (the five fixed sentences of `Refusals.spawn`, or any refusal when this client already sees that the mode forbids the prop). Another tool's refusal crosses none. | `tests/pl2_spawn_answer.gd` (listen host): 3 outlines -> 2 -> 1 -> 0 as 3 props arrive; "That prop is gone" and "Someone else is holding that" cross none; "Too far away to place that" crosses the oldest of two only; an unanswered outline fades by itself; PASS (8 checks). Not run: a real round trip with 100 ms for a series of three (the listen host answers inside the request); the logic is order-based and does not depend on timing. |
| Spawn click sound | Found on the way: `gate_response --ids=spawn_prop` lag 100: sound [8, 1, 8] (the 20 ms `click.wav` was missed in two of three presses; the crosshair pulse at frame 1 carried the row). | The spawn tick uses the same `ToolSound` cue as the tools. | lag 100: sound [1, 1, 1], cross [1, 1, 1]. |
| Held-prop glow and the air cross | Strain pictures: a milky white bloom over the top face of the box. The beam light sat 10 cm above the grab point, i.e. on the face it lights; the core is HDR white. The red X in the air sat on the crosshair. | `beam_fx.gd`: the light stands 0.4 of the way back along the beam (at most 0.7 m) and 0.2 m up; under strain light, core and glow are dimmed (x0.6, x0.55, x0.65). `prop_handler.gd`: the air cross is projected to 45 % of the screen height (about 54 px above the crosshair at 1080p), at the same distance. | Pictures `rev_after_strain_a.png` against `before_strain_a.png`/`after_strain_a.png` (the box face is readable, its edges and the label show, the amber tool and shivering beam remain); `rev_after_ghost_none.png` (the cross clear of the crosshair). Judged by eye, not measured. |
| Strain shiver vs Comfort | By reading: shiver, phase speed and flicker speed ignored Comfort. | With `Comfort.reduced_motion()` the shiver, the faster flicker and the faster sparks are off (`sm` = 0); the thinner beam and the amber tint stay (they are still). | By reading and a run of `pl2_beams.gd` (PASS, 15 checks; it runs with normal motion). Not tested: a picture with reduced motion on. |
| New cue sounds unheard | Could not listen. | Not changed, with numbers: the finding compared the raw files, but the breath plays at -9 dB (peak 0.44 x 0.35 = 0.16 of full scale) against the click at -7.6 dB (peak 1.0 x 0.42); the ring-out is 13 dB under its cue. So "nothing there" is the quietest tool answer, not the loudest. A person should still listen to a held-weld spam and 20 clicks at the sky. | Computed from the generated streams and the file levels (the click's ADPCM energy could not be read by script). |
| "hold , to line up" | The snap key is the comma. | `ToolKeys.words` names a punctuation key as a word inside a sentence ("hold Comma to line up", "Period"); key caps elsewhere keep the sign (`KeyNames` untouched). | `pl2_hints.gd`: default, rebound to B ("hold B to line up"), reload rebound to the period key ("Period rotate"); picture `rev_after_ghost_none.png` shows the hint line. |

Foreign lines changed in this run (all small, for the integrator to see when merging the review fixes):

| File | Change |
|---|---|
| `game/ui/ui_root.gd` | `_hints()`: `YardPrompts.keys("LMB break  /  RMB place")` became `ToolKeys.words("LMB break\nRMB place")` (one line) |
| `game/logic/wire_tool.gd` | the two `_hint.text = "..."` lines in the port list: wrapped in `ToolKeys.words(...)` (2 lines) |
| `game/audio/use_sound.gd` | `_input`: ask the E ray when the prompt has no verb, and play the tick through `ToolFeedback.sound` when there is a feedback node (6 lines) |

Not changed, with the reason: the real reload waits for the server, the vehicle engine caption and the motion audit of `pl_comfort` (all named as fixed elsewhere); the trailer shot A1 (`tools/trailer.sh` is heavy and was not run); another player's strain (needs the held distance of a remote player, which is not replicated; a new message was not allowed here); a real 6-player flash measurement (the PC allows 3 processes); the new cue sounds, listened to by no one.

Other runs on this branch: `b_tools.gd` 68 checks PASS, `pl0a_ui.gd` PASS, `pl2_beams.gd` PASS (15), `b_hold_unit.gd` PASS (29) on two runs after one failed run ("rests above the floor", drift 0.52 m, while the PC was busy; it passed twice after that, and my changes do not touch the hold physics). `./gd import` was run twice without a fresh `APPDATA` (it starts no game code); every game run used one in `scratch/`.

Pictures added to `deliver/tool/`: `rev_after_hold_physgun_fov80.png` (before: `before_hold_physgun_fov80.png`), `rev_after_strain_a.png` (before: `before_strain_a.png`), `rev_after_ghost_none.png`, `rev_after_ghost_far.png` (before: `before_ghost_far.png`).
