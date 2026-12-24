# Team block, wave 4: blocks and all effects (items 30 to 32, 34, 96, 98, 100 and the caps)

Branch `agent/pol2_block`, worktree `.tools/work/P2block`, started at 3507985a. Ports used: 34471 to 34483. No network message id was added (688 to 690 are free); `PropNet.FX` (56) carries an optional 4th element, see 1b. All numbers below were measured on the shared development PC while other teams ran, so timings are noisy; counts are not.

**Second pass (repair of the review findings, in this file marked "R2")**: fire inside the particle budget, refusal words by cause once per row, pooled emitter shape reset, splash first-use hitch, Low decal rule restored, a full budget no longer drops foam or dust, the two refusal causes that were not scripted are now, and the owner's beam addition is built (1b).

## 1. What was built, and how to use it

**`gfx/fx_pool.gd` (`FxPool`, new): the pool and the budget of every one-shot effect.**
- `FxPool.take(kind, n, life, pos)` returns a pooled `CPUParticles3D` for `n` particles or null when the budget has no room; `FxPool.start(p, parent, pos)` plays it and gives it back `life + 0.5` s later (`Fx._free_later` knows pooled nodes: a node that was taken again meanwhile is not given back by an old timer). A reused emitter keeps what the last burst of its *kind* set, so every kind sets the same properties each time.
- Budget (live particles = the `amount` of bursts still running): **High 400, Medium 300, Low 150** (`CAP_PARTICLES`). When a burst does not fit, bursts farther from the camera (older counts as farther) are evicted; if the new one is the far one it is made smaller or dropped (`FxPool.dropped` counts both). Decal ring: **48 / 32 / 16**. Effect lights: 8 on Medium and High, none on Low (`Fx.MAX_LIGHTS`, unchanged pool).
- `FxPool.acquire / seat / adopt / release` pool any other node: sprites, shockwave rings, tracers, decals and block pop shells now use them. Spare idle nodes above `KEEP` (8) per kind are freed 3 s later; the decal ring keeps its nodes.
- `Fx.warm(world)` (called deferred from `BlockCursor._enter_tree`): once the camera exists, draws one of every pooled effect 1 mm big 2.5 m in front of it, fills the pools to `KEEP` and the decal ring, and draws the ghost and outline shaders once. Test switch `--no-fx-warm`.
- Routed through the pool: everything in `combat/fx.gd` (puffs, sparks, debris, block debris, sprites, shockwave, tracer, decals) and, with a 3-line change each, `MatterFx._chips`, the splash (R2: ring too, as pooled kind "ring", droplets with one shared mesh), `PropFx.burst`, `SimFx.burst`.
- **R2, fire counts against the same cap.** `FxPool.set_ambient(who, n)`: a group of continuous emitters (only the fire slots do it) says how many particles it runs; `admit()` gives the bursts `cap - ambient`. `sim/fire_view.gd`: `SLOTS` is now `[0, 12, 16]` (was `[0, 28, 72]`), so at High the fire is at most 16 x 16 = 256 particles and bursts keep 144, at Medium 12 x 11 = 132 and 168. The cube layer (one draw call, glowing cracks and tongues on every burning cell) is unchanged, so a big fire still reads as fire everywhere; only the nearest 16 cells have billboard flames, embers and smoke (picture `deliver/block/15`). `_resize_pools` also sets the amounts of existing slots when the level changes (they kept the High amounts before: 192 instead of 132 at Medium). Burning avatars (14 + 3 particles each) are not counted.
- **R2, pooled emitters keep nothing from the last burst**: `SimFx.burst` sets the point emission shape when there is no box (it kept a 0.7 m box after a fire burst).
- **R2, a full budget drops only what does not fit**: `MatterFx.splash` keeps the foam, the ring and the sound when the droplets are refused, `PropFx.burst` keeps its dust.
- Decals in the compatibility renderer (where `Decal` does not exist) are flat quads of the same picture.

**Block looks (`voxel/block_fx.gd`, `block_cursor.gd`, `gfx/block_view.gd`)**
- Place: the shell of the block (bright rim, block colour) settles from 1.26 to 1.0 in **120 ms** (`BlockFx.PLACE_POP`), pooled, no camera motion; with reduced motion it only fades.
- Break: cracks and a flash in the block's own hue at full brightness (`BlockFx.bright`: obsidian flashes violet, not grey), 160 ms, plus a soft additive sprite and **20 pieces** of the block's own tile (was 14, bigger cubes, faster) and 5 puffs. Calm (fast modes): 9 pieces, no shell.
- A held glass cube is no longer a white block: `BlockFx.hand_material` draws blended blocks with the ghost look at 90 %.
- Outline: lines are at least 2 and 3.5 screen pixels wide at any distance (dark outer, white inner), so one of them reads on obsidian and on snow.
- "Cannot" ghost: bold X with a dark core and white halo on every face, stronger stripes, and it keeps its strength close to the face. Shape differs from the valid ghost; no colour needed.
- The ghost steps aside: fades to 15 % while the player sprints and for 2 s after a hit (`BlockCursor.aside()`), outline stays; quiet ghost in fast modes as before.

**Refusals (item 34).** `voxel_world.gd _sv_block_req` now sends the words *and the cell* (`ping.notify(..., cell, NOTE_REFUSE)`: the notice view flashes the cell) and also answers the out-of-world request that used to return silently. `block_handler.gd`: a click on a block beyond reach used to do nothing and now says "Too far away"; a row cell that became blocked says "Something is in the way"; a request dropped by the client's own edit limit says "Slow down: too many edits at once" instead of playing a break that did not happen; "hidden" block ("cannot be placed by hand") had no words; every client-side refusal now carries its cell and, for placing, also makes the ghost show the cannot look.
- **R2:** a queued row cell that cannot be placed now says why (`_cell_problem`: edge of the world, something there, **Too far away**, someone standing there) and says it **once per row** (`_said`), not once per cell; the cells within reach are still placed. A row laid while walking away used to give 19 notices of "Something is in the way". `pl2_block.gd`: 21 cells, 7 within reach: exactly 1 notice, "Too far away", 7 placed.
- **R2, scripted now:** `server_mode_denies_building` ("does not allow building there", a stub mode that refuses every edit) and `server_dig_needs_hold` ("Hold the click to dig it", a stub mode with `dig_scale` 1). `block.refusal.<cause>.words|look|sound` is 1 for all **16** causes, `block.refusal.silent` 0. The client "Slow down" throttle is still only on a remote client and was not run.

**R2, Low decals.** The old rule is back: Low without shadows draws no marks (`Fx._decal`), Low with shadows draws up to 16. `pl2_fx.gd` checks both (`fx.low_decal_shadows_false` 0, `fx.low_decal_shadows_true` 1). The Low target machine is still not measured (item 99).

**Warm-up (no hitch at first use).** First use of each effect, worst frame in the 4 frames after it, same PC, warm-up on against `--no-fx-warm`: explosion 9.0 against **182.2 ms**, block place 8.0 against **190.0 ms**, block break 5.0 against **46.0 ms**, tracer 7.3 against 13.2; all others under 8 ms in both. Other runs with the warm-up on gave worst frames of 4.4, 10.4 and 16.1 ms (the "frame before" was 10 ms in that run: the PC was busy). "Warm-up off" is the new code without the call, not the old code; the old code compiled the same shaders on first use.

**R2, first use on a cold shader cache.** The review found the first splash still stopped the frame (the first numbers were taken with a warm disk cache, and `pl2_fx.gd` timed only the frames after the call, not the call). Both are fixed: the test now includes the call itself and covers splash, steam, burnout, ignite and a simulation burst. Fresh `APPDATA` (cold cache), same script: splash **330 ms with the old warm-up (324 ms with `--no-fx-warm`), 5 ms now**. Cause: the splash ring (culling off) and the lit see-through droplets are their own pipelines, and the old `Fx.warm` drew neither; it draws a 1 mm splash now (`MatterFx.splash` with `FxPool.quiet`: tiny, no sound). Worst first use of the whole list now 11.8 to 16.2 ms (the PC was busy), everything else 3 to 8 ms.

### 1b. The owner's beam addition (R2)

- **Others see the beam leave the tool.** `BeamFx._muzzle(peer)` is now the avatar's `muzzle_global()` (the tip of the physgun or gravity gun model in the hand) for every other player, instead of a point 1.25 m above the feet. The player's own beam is the view model's muzzle in first person and the avatar's in third person (`LocalController.is_third()`). `BeamFx.process_priority = 60`: after the avatars, so the beam starts where this frame put the hand (without it: **8.55 cm** behind a walking player; now **0.0 cm**, `beam.lag_cm_walking`). The old start was up to **90.8 cm** from the tool (`beam.old_start_error_cm`, crouched aiming down). Pictures `10` to `13` (before/after, crouched and standing).
- **Others see the flash of a tool click.** No new message: `PropManager.fx(name, pos, color, peer, by)` appends the clicking player as an optional 4th element of `PropNet.FX` (4 bytes), `ToolServer` passes `peer` for weld, rope, remove, thruster (`tool`), paint (`click`), freeze, unfreeze and punt, `PropManager._cl_fx` passes it on (`ToolServer.on_fx(name, pos, by)`), and `ToolFeedback.success(fx, pos, by)` draws a 0.1 s `BeamFx.pulse` from his muzzle to the target (`_others_flash`): at most one per player every 100 ms, `BeamFx` keeps 6 pulses at most (older ones are dropped), no particles (the sparks at the target were already there for everybody and go through the budget), thicker with distance (2 to 6 times the base width: a 1 cm hairline is lost at 5 m). Not drawn for the player himself (he saw it at once). Picture `14` (two frames of it at a tenth of the speed; the line leaves the tip, the avatar is standing up from a crouch in it).
- Test: `./gd run -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --out=<dir> --test=res://tests/pl2_beam.gd` (headless, 6 s, writes `values.beam.json`: `beam.start_to_muzzle_cm` 0, `beam.lag_cm_walking` 0, `beam.old_start_error_cm`, `beam.flash_cap`, `beam.server_message_flashes`). It uses a made-up `RemotePlayer` holding a physgun on the listen host. **Not tested with a second real client**, with 6 players (bandwidth: the only change on the wire is the 4th element, nothing new is sent), at far detail (far avatars fall back to `muzzle_global()`'s chest-height point when the skeleton has no hand slot), with a gravity gun beam (same code path as the physgun, colour only), or in the replay and the trailer rig: **the replay recorder logs `pfx` without `by` (`replay/recorder.gd`), so replays do not show the flash**; replayed beams use `BeamFx` and so start at the tool. Film trailer shot A1 again after the merge.
- Not done: "Arms and upper body turn towards a held object" (wave 7, not mine).

## 2. Gate items, test, printed values

| Item | Test | Values (this run) |
|---|---|---|
| 30 ghost in the place cell | pictures `deliver/block/01`, `04`, `05`; `tests/pl2_block_shots.gd` | held glass is see-through; ghost glass, obsidian, snow looked at |
| 31 outline on darkest and lightest | `deliver/block/02` (obsidian), `03` (snow); same script | dark outer and white inner line, 2 and 3.5 px at least. Honest note: the old outline was already two-tone and readable on both; only its width changed (now pixels, not face fractions), so before and after look alike in the stills |
| 32 invalid placement by shape | `deliver/block/04`, `05` | X and stripes, readable on grass and on a wall |
| 34 server denial never silent | `tests/pl2_block.gd` | `block.refusal.<cause>.words|look|sound` = 1 for all 16 causes (R2: +mode, +dig), `block.refusal.silent` = **0**; `block.row.far_notices` 1 |
| 35 pop and debris | `deliver/block/06`, `07`, `08`; `pl2_block.gd` | `block.pop_ms` 120, `block.break_flash_ms` 160; 25 particles on a break (was 18) |
| 38 ghost fades when sprinting or hurt | `pl2_block.gd` | `block.ghost.aside_hurt` 0.15, `block.ghost.aside_sprint` 0.15, back to 1.0 after 2 s |
| 96 no full-screen flash over 3 a second | `tests/pl2_flash.gd` (night, 12 explosions, 12 impacts a metre from the camera, 10 block edits and 8 hits a second at once) | `flash.wcag_per_second_max` **3** with the gate on (2 in another run), 7 flashes in 6 s; with the gate off 1 (stacked blasts blend). Proxy "peaks of the mean luminance of 0.01 or more": 6 per second (gate on), 9 (off): see 4 |
| 98 Low halves particles, drops lights | `tests/gate/gate_storm.gd` (unchanged) and `pl2_fx.gd` | gate: low 124 against high 362 = 0.34, `storm.low.lights_peak` 0; mine: 0.39 |
| 100 nodes return to baseline | `gate_storm.gd` | `storm.*.nodes_delta` **0, 0, 0** (was +14, 0, 0); mine +4, 0, 0 |
| caps | `gate_storm.gd` | peak particles High **362** (was 738), Medium **260** (was 545), Low **124** (was 206); lights 3, 3, 0; decals 48 (nodes). R2 rerun: High 325, Low 125, nodes +0, +0 |
| caps with a big fire (R2) | `tests/pl2_fx.gd` (storm with 144 burning cells, `HighFire`, `MediumFire`) | peak High **399** of 400 (fire part `fx.storm.highfire.fire_particles` 256), Medium **300** of 300 (fire 132); before: 1152 and 448 for the fire alone, 1537 and 748 with the storm; nodes +0 |
| 29 / 4 remote beam from the tool (owner's addition, R2) | `tests/pl2_beam.gd`, pictures `deliver/block/10` to `14` | see 1b |

Commands (APPDATA must be a fresh folder inside `scratch/`; all three tests refuse to run otherwise):
- `./gd run -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --out=<dir> --test=res://tests/pl2_block.gd` (headless, 40 s, writes `values.block.json`)
- `./gd shot 270 -- --host --map=flatgrass --mode=sandbox --port=P --no-ui --no-save --no-first-run --no-vsync --out=<dir> [--quick] [--no-fx-warm] [--first-use-only] --test=res://tests/pl2_fx.gd` (2.5 min, writes `values.fx.json`, `md.fx.md` with the effect table, storm table and first-use table; fails when a cap, the node count or "nearest wins" fails)
- `./gd shot 90 -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --no-vsync --hour=22.5 [--gate=0] --out=<dir> --test=res://tests/pl2_flash.gd` (writes `values.flash.json`)
- pictures: `./gd shot 130 -- --host --port=P --no-save --map=meadow --mode=sandbox --no-ui --no-vsync --test=res://tests/pl2_block_shots.gd --out=<prefix>` (writes `deliver/<prefix>_*.png`; works on old code too)

Rules for the gate team (I did not edit `tools/polish_gate_rules.json`): item 34 `block.refusal.silent == 0` (values.block.json, 14 keys per cause above); item 96 `flash.wcag_per_second_max <= 3` (values.flash.json); items 98, 100 and the caps keep their existing `storm.*` keys; optionally `fx.storm.<level>.particles_peak <= 400 / 300 / 150`, `fx.first_use_ms.worst <= 33` and `fx.nearest.near_got >= 60` from `values.fx.json`.

## 3. The effects list (plan 5.3), measured

Classes: **try** (small), **hit** (medium), **finish** (large, the only one allowed to fill the view). Each row is one call at High (Low in brackets). Measured by `pl2_fx.gd` from the budget's own register; lights = effect lights started; "extra" = sprites, rings, shells, streaks (one draw each, no particles).

| Effect | Class | Particles High (Low) | Longest life | Light | Decal | Extra |
|---|---|---|---|---|---|---|
| Shot tracer, 80 ms streak | try | 0 | 0.08 s | 0 | 0 | 1 |
| Dust puff (landing, footstep, wheel, tool) | try | 5 (1) | 0.9 s | 0 | 0 | 0 |
| Block placed | try | 3 (1) | 0.9 s | 0 | 0 | shell 120 ms |
| Block placed, fast mode (calm) | try | 0 | - | 0 | 0 | 0 |
| Steam | try | 16 (6) | 1.4 s | 0 | 0 | 0 |
| Flame catches | try | 0 | 0.22 s | 1 (0) | 0 | flame sprite |
| Other player's tool click (R2) | try | 0 | 0.1 s | 0 | 0 | one ribbon, at most 1 per player per 100 ms and 6 at once |
| Bullet impact, generic | hit | 8 (4) | 0.5 s | 1 of 0.09 s (0) | 1 | 0 |
| Block broken | hit | 25 (9) | 1.0 s | 0 | 0 | shell 160 ms + sprite 140 ms |
| Block broken, fast mode (calm) | hit | 11 (5) | 1.0 s | 0 | 0 | 0 |
| Prop breaks, 0.8 m: wood 20, soft 13, metal 24, glass 28, stone 19, dirt 20, plastic 18, liquid 27 | hit | as listed (Low 4 to 13) | 0.9 s | 0 | 0 | 0 |
| Water splash, 40 kg m/s | hit | 37 (14) | 0.9 s | 0 | 0 | ring (pooled, R2) |
| Explosion, radius 3 | finish | 73 (22) | 2.4 s (Low 1.4) | 1 of 0.55 s, gated to 3 a second (0) | 1 scorch | sprite 160 ms, ring 0.5 s |
| Explosion, radius 1.5 (drone death) | finish | 38 (10) | 2.4 s | same | same | same |
| Burnt out prop | finish | 22 (8) | 2.2 s | 0 | 0 | 0 |

Read from the code, not measured by a script (continuous things that belong to something standing in the world; they are not part of the one-shot budget):
- Muzzle flash and light (`gfx/gun_view.gd`): try; light 2.2 x flash level, range 5, none on Low (the sprite stays). Not changed (gun team).
- Tool click sparks (`ToolFeedback.success`): try; about 10 sparks (5 on Low), weld/rope/tool add a light of 1.2 for 0.08 s. Routed through the pool (it calls `Fx._sparks` and `Fx._flash`).
- Physgun and gravity gun beam (`tools_game/beam_fx.gd`): continuous while held; light 1.2 to 2.0, range 5; 14 sparks of 0.35 s (one beam per held prop, a few at most). R2: only its start point changed (1b).
- Fire (`sim/fire_view.gd`): a pool of slots per level (R2: 0 / 12 / 16, was 0 / 28 / 72), each 10 flame + 3 ember + 3 smoke particles at High (7 + 2 + 2 below), lights 0 / 2 / 4. R2: counted against the budget (`FxPool.set_ambient`): 256 at High, 132 at Medium.
- Machines (`factory/machine_view.gd`): smoke 14 or 12 particles of 2.4 s, light 1.2 to 1.6, range 5 to 6, while working.
- Matter (`props/matter_view.gd`): embers 6, flames, steam and smoke of 3 to 90 particles scaled by level, lights up to 6 m.
- Electric floor (`sim/electric_view.gd`): arcs, lights 1.6 range 6, and one full-screen flash at most every 2 s that asks `Comfort.flash_gate`.
- Logic lamps, glow lights, headlights, flashlight, Heist and Last Stand lights: scene lights, not effects.
- Hurt vignette (`ui/hud.gd`): asks `Comfort.flash_gate("edge")`.

What was trimmed because it covered the result: the explosion was 114 particles (now 73, scaled by radius, 38 for a drone), its smoke 26 for 3.2 s (now 14 for 2.4 s); sparks near the camera fade out under 0.5 m instead of drawing as white planks over the view (`deliver/block/flash_storm_night.png`, 1 m from the face); a block break flash is a thin crack web, not a white shell. Explosion light and sprite were already gated by `Comfort.flash_gate`.

## 4. What the integrator must watch, and what is not done

- **Changed lines in files that are not on my list** (all small, none reformatted):
  - `voxel/block_handler.gd`: `_break` and `_begin_row` call `_far_notice()` when the aim is empty; `_break` and `_drain` call `_throttled(...)` after `request_block` and return when it was dropped; `_drain` says the cause once per row (R2: `_cell_ok` is now `_cell_problem(cell) == ""`, `_said`, `NOTICES` gained `"hidden"` and `"far"`); two `local_notice` calls pass `IMsg.NOTE_REFUSE` and the cell; `_begin_row` calls `cursor.refused(hit.place)`; helpers `_far_notice`, `_throttled`.
  - `gfx/block_view.gd`: one line, `hand_material` instead of `world_material`.
  - `props/matter_fx.gd`: `_chips` and `splash` (ring, droplets) use `FxPool` (R2: ring pooled, `_drop_mesh()`, sound skipped while `FxPool.quiet`). `props/prop_fx.gd` `burst` and `sim/sim_fx.gd` `burst`: the same (about 6 lines each; R2: point emission shape reset, dust kept).
  - R2 `sim/fire_view.gd`: `SLOTS` `[0, 12, 16]`, `FxPool.set_ambient("fire", n)` in `_assign` (0 in the early return and in `_exit_tree`), existing slots get the amounts of the level in `_resize_pools`. About 8 lines.
  - R2 `props/prop_manager.gd`: `fx()` has a 5th parameter `by` (appended to the message when not 0) and `_cl_fx` passes `d[3]` to `ToolServer.on_fx`. `tools_game/tool_server.gd`: eight `props.fx(...)` calls pass `Color.WHITE, 0, peer`; `_remover` names its `peer`; `on_fx(name, pos, by := 0)`. `tools_game/tool_feedback.gd`: `success(fx, pos, by := 0)`, `_others_flash`, `OTHERS_FX`, `_others_t`. These three are the tools team's files (wave 1/3 changed them); the edits are local and additive.
  - R2 `tools_game/beam_fx.gd` (on the wave 4 list): `_muzzle`, `pulse()` takes a node or a position, `process_priority`, `b.start`.
  - `tests/pl_comfort.gd` (Comfort team): `_particles_of` now counts emitting particles (pooled nodes are not new nodes), and the last node-count check ignores the idle decal ring. `tests/gate/gate_response.gd` (gate team): `_fx_count` counts only visible effect nodes (pooled nodes stay in the tree, hidden). Without that edit a reused effect node would not change the count and the "light" response would read as no reaction.
- **Merge with PL1i:** I did not touch `request_reload`, `vehicle_sound.gd` or the motion audit. `block_handler.gd` and `voxel_world.gd` are edited near `_break` / `_drain` / `_sv_block_req` only. If PL1i also changes `tool_server.gd` or `prop_manager.gd`, the `fx(...)` lines are the only overlap.
- **Fire is inside the budget now (R2)**, with the limits listed in 1. Not counted: burning avatars (17 particles each), machine smoke, matter flames, beams.
- **Flash limit is exactly met, not beaten**: 3 in a second in one run, 2 in another. `Comfort.flash_gate` still counts "screen" and "edge" separately; explosion, electric flash and vignette together could be 6 starts a second, the measurement counts luminance steps over a quarter of the screen, where the red vignette (border only) does not count. The mean-luminance proxy (any 1 % step of the frame mean) gives 6 to 9 a second from impacts and block flashes; those are local lights, not full-screen.
- **Not done / not tested:** the client edit throttle ("Slow down") exists only on a remote client and was not run (host edits skip it); the beam items marked "not tested" in 1b (second real client, 6 players, replay); decal quads in the compatibility renderer were looked at in one picture run (`deliver/block/09_compat_renderer.png`: ghost, outline, break and place draw, no shader errors; the first run found and I fixed a typed-array error in the decal ring); the effect storm on the real Low target machine (item 99) is not measured.
- Pooled emitters stay in the tree hidden. Anything that counts nodes to detect an effect must count visible ones (see `gate_response.gd`).
- `FxPool.clear_cache()` is called from `Fx.clear_cache()` (world freed). A world change keeps no stale node.
- Pictures (not committed; `deliver/block/`): 01 held glass cube, 02 outline on obsidian, 03 outline on snow, 04 cannot inside the player, 05 cannot hidden block, 06 place strip (12 frames at a tenth of speed), 07 break strip (obsidian), 08 break strip (snow), 09 compatibility renderer, `flash_storm_night.png`. Each pair has the old code on the left (made by running the same script on commit 3507985a), and every picture was looked at.

## 5. Commands for the R2 tests (all with a fresh `APPDATA` folder inside `scratch/`)

- `pl2_block.gd`: as above, now 16 refusal causes and the row case.
- `pl2_fx.gd`: as above (also `--first-use-only`, `--quick`); the storm table now has `HighFire` and `MediumFire` rows, the first-use table 12 effects, and it checks the Low decal rule.
- `pl2_beam.gd`: `./gd run -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --out=<dir> --test=res://tests/pl2_beam.gd`.
- Pictures: `./gd shot 100 -- --host --port=P --no-save --no-first-run --map=meadow --mode=sandbox --no-ui --no-vsync --test=res://tests/pl2_beam_shots.gd --out=<prefix>` (add `--old` when the files of 3507985a are checked out: it skips the flash) and `tests/pl2_fire_shots.gd` (same line). Pictures R2 in `deliver/block/`: 10 beam before (crouched), 11 beam after, 12 before (standing), 13 after, 14 the flash others see, 15 fire of 144 cells (left before: 1152 particles, right after: 256).
- Gate suggestions (still not edited by me): add `block.row.far_notices == 1` (values.block.json), `fx.storm.highfire.particles_peak <= 400` and `fx.storm.mediumfire.particles_peak <= 300` (values.fx.json), `beam.lag_cm_walking <= 0.5` (values.beam.json).
