# Finished state: blocks and destruction

Written 2026-12-23 on branch agent/finish (beta 4). Feature freeze: everything below is about what already exists.
Words: **measured here** = my own run on this tree; **seen** = I looked at a picture; **read** = from the code;
**reported** = another team's number; **guess** = nobody has checked. Paths are under `game/` unless they start with `docs/`.

## 1. What it is and what it is for

A block world you build in like Minecraft and can blow apart: place and break one block or drag a row, copy a box as a
blueprint, and grenades, launchers, TNT and fire remove blocks. What is cut off from the ground falls as a real body and turns
back into blocks. Sand falls, water flows, fire spreads, metal and water carry current. It is the clearest answer we have to "how is this different from
Garry's Mod or s&box": the ground and the buildings themselves are part of the physics. The first outside player named it
first (destructible terrain, the grenade). It serves Sandbox most, then Fort Wars, Deadlands and Flood.

## 2. Honest state today

**Good, leave alone**
- Placing and breaking answers in 1 frame, also at 100 ms ping; ghost, two-tone outline, pop (120 ms) and chips exist;
  14 of 14 refusal causes give words, look and sound (reported, gate report of 2026-12-23; pictures j33 and j35 seen).
- Craters differ by material: dirt opens wide, stone less, concrete and obsidian mostly stand (seen, older picture from team G1).
- Cost on the server is low. 128 TNT at once: longest physics gap 51 ms, 95 % under 21 ms, the same as idle (measured here, no picture drawn,
  one player, a PC busy with other agents).
- When a medium building does fall after grenades, the wreck looks right: broken storeys, a leaning wall, a crater (seen, my own pictures on this tree).
- Sand, electricity and the simulation limits are complete as systems and have tests (read).

**What a player runs into**
1. **Buildings do not come down the way they expect.** Sandbox runs the falling rule on `contained`. Measured here:
   - A hollow brick tower of 1,496 blocks with its lowest three floors removed **stays in the air**. It only creaks (search limit 1,024 blocks).
   - One of 817 blocks does come down, but in slices of at most 192 blocks: the lowest slice first, the rest "sags" after it.
   - A small tower whose foot is dug away by hand floats: 81 of 81 blocks. That is on purpose, for builders, but nothing says so.
   - A Town house has 1,057 blocks above its floor by my count from the map code (not blown up in a test): right at the limit.
2. **It hangs in the air first.** After five grenades round its foot, a 14-block-high tower with nothing under it still hung there about 2 s after the
   blasts (seen; it was down in the picture at 10 s). Likely cause (read, not proven): small crumbs fill the limit of 12 falling
   bodies, and the big piece waits a second per try. After a clean cut a piece lands as a shorter, undamaged tower (seen, team P4's pictures).
3. **Undo of a placed TNT block sets it off.** Measured here: Z removed the TNT, and 39 more blocks were gone 2.5 s later. Any removal lights it
   (`voxel/voxel_world.gd` `_changed`), so TNT can never be taken back.
4. **Lit TNT is invisible.** The block vanishes and 1.5 s later the blast comes from empty air (seen in my pictures; a bare timer in `_ignite`).
5. **No way back for a normal player.** Undo covers the last 64 edits by hand, not blasts, fire or falls. The full repair exists
   (`comfort/edit_log.gd`, 30 minutes) but only as the chat command `/rollback <player|sim> <minutes>` for admins.
6. **Undo of a dragged row takes one press per block**, so up to 20 presses (read, `ui/edit_history.gd`).
7. **Bucket and Fire Starter refuse with only an error sound**, no words (read, `sim/sim_tools.gd` `_deny`). The gate does not test them.
8. **Fire stops growing at 192 burning blocks** without a sign (measured here: a 700-block plank cube sat at 192; wood burns 20 s per block).
   On a wall it looks like glowing wallpaper more than flames: no smoke, hardly any tongues (seen, default graphics; my taste, ask a person).
9. **The large world is a second-class place**: no replay, no spectating, no world copy for guests, one map (Frontier). Reported server times
   above 1,024 were taken on an overloaded PC and its own document calls them not trustworthy.
10. **Clips lose falling pieces**: blocks vanish and reappear (docs/TODO.md:141). Falling pieces do not hurt the undead (DESIGN.md).
11. **The Yard, the first map, shows none of this**: its three goals are catapult, door wiring and welding (read, `maps/yard_guide.gd`).

**In the round now being built**: weak-PC work (NX_perf: cheaper sky, loading threads, MSAA by level). None of the items
above is in it, by the changed files of its nine branches. NX_blocks is block *coding*, not this area.

## 3. How others do it

- **Teardown.** Players praise the destruction above all; the same summary lists "buildings do not collapse realistically" and
  slowdowns in large explosions among the complaints [1]. A forum thread asks why cut buildings stay up; players there explain it by a limit on how much may fall [2].
  Its author sends destruction as small ordered commands and closes late joining when the list gets too long [3]. We send block edits and allow late joiners: keep that.
- **Red Faction against Bad Company.** Collapse that follows from what holds what up reads as fair; a fixed threshold feels arbitrary [4]. Our 1,024-block limit is such a threshold.
- **Minecraft.** Builders turn to add-ons for selection, replace and fast material swaps [5]. A current version replaced the plain fire switch
  by a spread distance around players [6], which is close to our `contained`. Our box copy, row drag and rollback already cover the basics; they are just hard to find.

## 4. FINISHED MEANS

| # | Statement | How it is checked | Today |
|---|---|---|---|
| 1 | **Blast.** In Sandbox, any building up to 4,000 blocks that loses its last support to a blast or fire starts to fall within 1 s; none stays in the air | Script: hollow towers of 800, 1,500 and 4,000 blocks and all four Town houses, foot removed; 0 blocks left above the cut after 15 s | not met |
| 2 | **Fall.** A falling building is one event: all of it is loose within 1 s of the first piece, and what lies there afterwards looks broken, not re-stacked | Same script, time from first to last piece; picture strip at 0, 1, 2, 5, 10 s, judged by the owner | not met |
| 3 | **By hand.** A build cut by hand in Sandbox stays up, and the player is told once why; in Fort Wars it falls | `tests/p4_modes.gd` plus a check on the notice | partly |
| 4 | **TNT.** Undo or a normal break by its owner removes it with no blast; once lit it is visible, blinks and hisses for the full 1.5 s | Script: place, undo, 0 other blocks change in 3 s; picture at 0.8 s | not met |
| 5 | **Undo.** One press takes back one action: a click, a whole row, a pasted blueprint | Script: a row of 20, one press, 20 blocks gone | partly |
| 6 | **Repair.** A Sandbox host can put back the last blast, fire or fall from the pause menu in at most 3 clicks, no typing | Script on the button; a newcomer finds it without help | not met |
| 7 | **Every tool says why not.** Bucket and Fire Starter give words, a look and a sound for each refusal | Add both to the gate's refusal test (item 34), 0 without words | not met |
| 8 | **Blocks in the hand.** First answer within 3 frames at 100 ms; ghost, outline and pop judged clear | Gate items 1, 30 to 33, 35 | partly (numbers met, person missing) |
| 9 | **Fire and water** act the same in every mode that allows them, stop at a visible or stated limit, and can be put out | `s_fire`, `s_water`, `s_rights` pass; a notice at the fire limit | partly |
| 10 | **Electricity.** A newcomer lights a lamp from a Spark over metal blocks, and a tripped line says why | `p1_electric`, `p1_net` pass; one person tries it | partly (works, never tried by a person) |
| 11 | **Speed.** 128 TNT, one 4,000-block collapse and a full fire at once: server p95 under 16.6 ms, no frame over 75 ms on this PC, none over 100 ms on the weak target PC | A new scene for the gate's storm step, on a quiet PC with 4 clients | unknown |
| 12 | **Large world.** On every size offered, 8 players apart keep server p95 under 16.6 ms; edits, props and falls survive leave, return and restart | `tests/w_large.sh walk 8`, `edit1/2`, `contr`, `p4_stream` on a quiet PC; sizes that fail are not offered | unknown |

**Where modes differ (read, `core/rules.gd`).** Statements 1 and 2 count for Sandbox, Fort Wars, Deadlands and every other mode with falling on.
In Barricade, Last Stand, Gun Game, Blaster Brawl, Prop Hunt, Heist, Turncoat, Sky Stack, Telephone, Time Loop and Slipstream falling is off on purpose: there,
finished means that a blast never leaves a hole or a floating block the mode did not plan for. Nobody has checked that per mode; one gate step can.

## 5. The gap, in the order a player notices

| Order | Work | Size | Files |
|---|---|---|---|
| 1 | TNT: undo and owner's break remove it without lighting; lit TNT stays visible (reuse the falling-cube view and the fuse sound) until it goes | small | `voxel/voxel_world.gd`, `ui/edit_history.gd`, `sim/fall_view.gd`, `voxel/block_fx.gd` |
| 2 | Buildings fall whole: separate the search limit from the body limit, use the `on` limits for blasts and fire in Sandbox, let all slices of one piece loose together, let big pieces go before crumbs (crumbs become shards when the body limit is near), spread the work over ticks | medium | `debris/debris_sim.gd`, `debris/debris_cut.gd`, `core/rules.gd`, `tests/p4_big.gd`, `p4_limits.gd` |
| 3 | Only if pictures after order 2 still show re-stacked towers: a hard landing sends part of the piece through the existing `_crumble` path | small | `debris/debris_sim.gd` |
| 4 | A row undoes as one action | small | `ui/edit_history.gd`, `voxel/block_handler.gd`, `voxel/voxel_world.gd` |
| 5 | "Put back" in the host's pause menu, on top of the existing rollback: last 1, 5, 15 minutes; asks once | small | `ui/pause_menu.gd`, `comfort/edit_log.gd`, `comfort/g2_commands.gd` |
| 6 | Words for bucket and Fire Starter refusals (too far, wet, does not burn, rule off, limit reached); one quiet line at the fire limit | small | `sim/sim_tools.gd`, `sim/sim_fx.gd`, `sim/sim_fire.gd`, `ui/refusals.gd`, `tests/gate/gate_world.gd` |
| 7 | One line the first time a hand cut leaves something floating in Sandbox | small | `debris/debris_sim.gd`, `ui/ping.gd` |
| 8 | Measure 11 and 12 on a quiet PC and on a weak one, then set the limits of 2 from the numbers | medium | `tests/gate/`, `tests/w_large.sh`, `tests/s_load.gd` |
| 9 | Fire on walls: flames and smoke that read as fire at default graphics, inside today's particle budget | small | `sim/fire_view.gd` |
| 10 | Falling pieces in clips and replays | medium | `replay/`, `clips/`, `debris/debris_sim.gd` |
| 11 | Falling pieces hurt the undead as they hurt players | small | `debris/debris_sim.gd`, `npc/npc_manager.gd` |

Order 2 raises cost for weak hosts. Do 8 straight after it and lower the limit if the numbers ask for it.

## 6. Cut, hide or simplify

- **Do not widen the block editor.** Click, row, box copy and paste, undo are enough. No brushes, no symmetry.
- **Group the 43 blocks** in the spawn menu (Ground, Building, Colours, Light, Signal). Today they are one flat list. Move the three ores and Charcoal to the end.
- **Offer only tested world sizes.** Hide "giant" (2,048) in the host dialog, and "huge" (1,024) too if it fails statement 12. The command line keeps them.
- **Merge two words into one.** Hosts see off / contained / on for five elements. Show one Sandbox choice, "Destruction: calm / normal / wild", and keep the single rules in server.cfg.
- **Leave out for good** (say so in the docs): stress and weight physics, replays of large worlds, water that conserves volume.
- **Finished, stop working on it:** sand and gravel, craters by material, ice, the electric net rules.

## 7. What only a person can judge

1. Owner: "You blow the foot off a tower in Sandbox. Should all of it come down, even if a careless guest can then ruin a build? (Put back would be in the pause menu.)"
2. Owner: "Should a tower you dig out *by hand* in Sandbox keep floating, as in Minecraft, or fall?" My advice: keep floating.
3. Owner: "May one of the Yard's three goals become 'Bring down the wall'? It would replace a goal, not add one." It is the shortest answer to the Garry's Mod question.
4. Owner: "May 'giant' disappear from the host dialog?"
5. The friend who liked the grenade, after orders 1 and 2 are built: "Blow up a house. Did it fall the way you expected? What was missing?"
6. Three newcomers, gate pictures j30 to j35: "Where will the block go? Which block would you break?"
7. Owner, with picture `scratch/bds_09_fire2.png` (it can be made again): "Does this wall look on fire?"
8. Anyone with sound on: "Can you tell with eyes shut whether wood, stone or glass broke?"

## 8. Sources

1. https://vaporlens.app/app/1167630/teardown (page read through a summariser; the site itself is an automatic summary of player reviews, so weak evidence)
2. https://steamcommunity.com/app/1167630/discussions/0/2998794978531231987 (page read through a summariser; players' opinions, not the developer's)
3. https://blog.voxagon.se/2026/03/13/teardown-multiplayer.html (developer's own post, read through a summariser)
4. https://gmtk.substack.com/p/how-games-do-destruction (read through a summariser)
5. https://modrinth.com/mod/axiom (feature page, read through a summariser)
6. https://nodecraft.com/support/games/minecraft/general/minecraft-update-1-21-11-gamerule-changes (page gives the new name; the meaning of the values only from a search summary)

Own: probe `scratch/bd_probe.gd`, log `scratch/bd_probe.log` (not committed; headless, listen host, Flatgrass, Sandbox, default rules). 
Pictures: `scratch/bd_shot.gd`, `scratch/bds_*.png` (same map and mode, default graphics, no picture shows the interface). Two runs in all.

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Statements 1 and 2 cannot be met with either set of existing limits.** The widest level allows a search of 4,096, 96 cells per body, 32 bodies and 1,600 loose cells; one piece may hold 1,024 cells. A 1,496-block tower falls in slices there too; 4,000 blocks need at least 42 bodies. (I confirmed the limit table in `debris/debris_sim.gd`.)
- **New statement:** every building on our own maps, and towers up to N blocks, come down as one event. N comes from a measurement made first, not after: falls of 1,100, 1,500 and 4,000 blocks, host plus one client, server step under 16.6 ms at the 95th percentile, with the processor limited as a stand-in for a weak host. "Low" is a graphics level and says nothing about this. Above N the lowest storeys may go first, but nothing stays in the air.
- **This item has a time limit.** If 1,500 blocks fail, the finished state is an honest creak and one sentence, and the feature is closed.
- **Limits and the hand rule become two values.** The wide level also turns hand cuts on, which would break statement 3. Check: a hand cut and a blast on the same tower in the same Sandbox.
- **Put back, stated exactly:** blocks return, props do not, later building by others is kept, loose pieces are settled first. The confirm text says this in one line. Check: blast, a second player builds in the crater, put back.
- **TNT:** only undo becomes safe (39 blocks lost today). Breaking it still fires it; that is how it is used. Added statement: a newcomer lights a TNT on purpose within 30 s of placing it.
- **The "Destruction: calm / normal / wild" choice is struck** (a new setting).
- **Moved behind everything else:** falling pieces in clips (wave 4). Falling pieces hurting the undead is left out.
- Gate items: 30 to 33 and 35 wait for the owner's judge sheet in wave 0.
- The Yard uses the blast as it is today; it does not wait for this work.
