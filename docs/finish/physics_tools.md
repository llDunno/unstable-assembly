# Physics play: finished state

Physgun, gravity gun, weld, rope, axis, thruster, remover, paint, spawn menu, undo, props, contraptions.
Marks: **tried** (my own three short runs on this branch, 2026-12-23), **seen** (pictures), **read** (in code), **measured** (last quality report, or an earlier team), **guess**.

## 1. What it is for

This is the heart of the Sandbox: pick up anything, stick things together, make them move, laugh when it falls apart. A crate should be fun in ten seconds, a flying table possible in five minutes, a working machine in an evening. The first outside player named moving a house with the gun as one of three things he loved. Blocks, wiring, chips, vehicles and the Forge have their own areas; they appear here only where these tools touch them.

## 2. Honest state today

**The hand feel is close to finished.** Every tool answers every click with movement and sound in 117 of 117 cases, weight is felt (settling takes 0.49, 0.58 and 0.75 s for 5, 60 and 500 kg), beams start at the hand for everybody, a blocked prop strains visibly and audibly (measured). Copying a contraption works through the Blueprint tool, and physics lesson 1 teaches freeze, weld and thruster (read).

**The joining is not finished.** The tools answer beautifully and then do the wrong thing, or tell the player something untrue:

| Fault | Proof |
|---|---|
| **Two frozen props cannot be welded, and the game says "Limit reached: remove one first".** Hold in place, freeze, weld is the natural way to build here, so this meets nearly every builder. Welding a frozen prop to the ground gives the same false sentence. An existing test even expects the refusal | tried; `constraint_manager.gd` `add`, `b_tools.gd` |
| **One tap of R at empty air with the physgun thaws everything you own.** A build held up by freezing drops. The hint says only "R: thaw connected". Undo sets the frozen flags back, not the places. Garry's Mod asks for a double press for this [1] | tried; `tool_server.gd` `_physgun` |
| **Second click of rope, weld or axis at the sky makes a real joint.** The rope runs to the corner of the world (28 m long in my run); weld and axis pin the prop in mid air. The crosshair says "nothing there" meanwhile | tried |
| **A welded group of more than 24 props cannot be lifted.** 24 pallets rise, 26 stay on the floor: the gun silently pulls one prop only. No words | tried; `GROUP_MAX` |
| **The remover cannot be undone.** Z after it removes the *previous* thing as well | tried |
| **You cannot see what is joined or frozen.** Two welded pallets look exactly like two loose ones; a frozen crate in the air has no mark; a rope with 5 m of length between boxes 1.6 m apart is drawn as a stiff rod | seen |
| **The gravity gun contradicts itself.** Punting a 270 kg cube moves it at 3.6 m/s while crosshair and sound say "not allowed". 312 of 617 props are over its 60 kg limit | tried, counted |
| **All thrusters fire together, forward only, at one strength**, scaled to the mass of the whole machine: one lifts a 2.2 t cube 5.7 m in the first second. So how many you fit hardly matters for a newcomer, and steering is impossible without wiring | tried, read |
| **The spawn menu hides the useful parts.** Props opens on 653 tiles in catalogue order: cables, a road, eight buildings. "Search" looks only inside the open tab, so the wheel (under Logic) is not found from Props. Names such as Box A and Wall exist twice or more. Ramp Editor and Block port have no picture | seen, read |
| **No way to remove all your own things.** The request exists on the server, no button sends it; the chat command removes everybody's | read |

**Numbers still open:** a held prop trails the aim ray by 37 to 55 cm in a fast sweep at 100 ms delay (rule: 15). On a host with no delay it is 61 to 160 cm, so this is the chosen weight, not the network: the rule and the weight contradict each other. Release speed is 10 to 11 percent higher than just before (rule: within 10). Measured. The held prop that flew off kilometres away was fixed after that report (`5b74742e`); I did not find a full gate run since.

**In the round now being built, not counted as missing:** tool grips clear of the hotbar, beams obeying the Low setting (NX_minor_a); script panels and block coding (NX_ui, NX_blocks). None of the faults above is touched there as of today.

**Against the best of the kind**
- *Garry's Mod*: praised for physics gun and tool gun; the largest complaint is no guidance and tools that are poorly explained [2]. Same physgun language as ours: hold, wheel, right click freezes, turn with Shift for 45 degrees, R thaws [1]. Its rope, axis and weld have settings panels [3][4]. We should not copy the panels: that is the part beginners fail at.
- *Tears of the Kingdom*: the makers kept an exaggerated glue bulge because it is the clearest sign that two things are attached, one constant "attached" sound for the reward, and no skill needed [5]. We have the sound, not the sign.
- *s&box*: players of its early sandbox missed angle snapping and thawing with R [6, summary only]. We have both.

**What we do better, and should show:** props and diggable blocks in one world, a gun that lifts a house, a reason in words for most refusals.

## 3. FINISHED MEANS

1. **Physgun: anything you can grab, you can move.** Props up to 3 t and welded groups up to 60 props rise and follow; past the limit a sentence says why. Test: groups of 12, 24, 40, 60. *Partly.*
2. **Physgun: it feels heavy, never late.** Settle times rise with weight; at 100 ms delay the trail is no longer than on a host; no jump over 30 cm in three net runs. Gate items 20 (rule rewritten so), 21, 22, 27. *Partly.*
3. **Freeze is safe.** R acts on what you aim at; thawing everything needs a double press and says how many. Frozen things show it while the physgun is in hand. Test and picture. *Not met.*
4. **Weld works in every order.** Frozen to frozen, frozen to loose, prop to ground: 6 of 6 combinations join; after thawing the group holds as one. Test. *Not met.*
5. **Rope and axis do what the preview shows.** A click on nothing never joins; a slack rope hangs in a curve, a tight one is straight; the axis piece shows the turning line. Test and picture. *Not met.*
6. **Joined is visible.** With any joining tool or the remover in hand, a stranger can point at every weld of a six-part cart in a picture. *Not met.*
7. **Thruster: predictable.** The arrow on the preview shows the push before the click; one thruster lifts a crate but not a house, two lift twice as much. Test on 5, 60, 500 and 2000 kg. *Not met.*
8. **Gravity gun: one rule.** What the crosshair says is what happens, for light, heavy and frozen props. Test over 5 props. *Partly.*
9. **Everything can be undone.** Z takes back spawn, weld, rope, axis, thruster, paint, freeze **and removal** (with its joints), in order. Test: 20 mixed actions, 20 undos, same world. *Partly: removal is missing.*
10. **Refusals tell the truth.** Each refusal of these tools has its own correct sentence; none falls back to "Limit reached". Test over every way `add` can say no. *Not met.*
11. **Spawn menu: found in ten seconds.** Search looks in all tabs; Props opens on a short page of building parts; every tile has a picture. Test: "wheel", "crate", "wall", "seat" from any tab. Person: 3 of 3 newcomers find a wheel within 10 s. *Not met.*
12. **A newcomer builds something that moves.** 2 of 3 new players make a rolling or flying thing within 10 minutes without help. *Unknown: nobody was watched.*

**Remover** and **paint** are finished apart from point 9: target outlined, spark, own sounds, 16 colours. **Turning, wheel distance, hum, strain, ghost and line-up of props** may be called finished.

## 4. The gap, in the order a player notices

| # | Work | Size | Impact | Files in `game/` |
|---|---|---|---|---|
| 1 | Weld frozen props: make the joint when both are frozen, wake it on thaw; correct the test | small to medium | high | `props/constraint_manager.gd`, `props/prop_manager.gd`, `tests/b_tools.gd` |
| 2 | Second click on nothing: keep the first point, answer "nothing there", create nothing (server side too) | small | high | `tools_game/tool_server.gd`, `tool_handler.gd` |
| 3 | R at the air: double press for all, with a count; hint text says so | small | high | `tools_game/tool_server.gd`, `tool_handler.gd` |
| 4 | Undo for the remover: keep the prop's saved state and its joints in the undo entry (the save format already holds both) | medium | high | `tools_game/tool_server.gd`, `props/prop_manager.gd` |
| 5 | Show joints and frozen state while a tool is in hand: small weld marks, frost edge on frozen props, one shared mesh, off in weapons | medium | high | `props/constraint_manager.gd`, `props/prop.gd`, `tools_game/tool_feedback.gd` |
| 6 | Search across all tabs; opening page with about 30 existing parts (plates, beams, crates, wheel, seat, barrel) from the existing lists | medium | high | `ui/spawn_menu.gd` |
| 7 | Larger groups: raise `GROUP_MAX` with a measured cost, "Too big to lift in one piece" above it | small, measuring needed | medium | `tools_game/tool_server.gd`, `ui/refusals.gd` |
| 8 | Rope drawn with its true length, few segments, straight when tight | small | medium | `props/constraint_manager.gd` |
| 9 | Refusal codes: frozen, already joined, thruster limit, joint limit | small | medium | `props/constraint_manager.gd`, `ui/refusals.gd` |
| 10 | Thruster push fixed in newtons instead of scaled to the machine; arrow on the preview. Old saves, the lesson and Zoo machines must be checked | medium | medium | `props/constraint_manager.gd`, `tools_game/tool_feedback.gd` |
| 11 | Gravity gun: heavy props give a short dull shove and the hand says so | small | medium | `tools_game/tool_feedback.gd` |
| 12 | "Remove my things" in the pause menu, with a question first | small | medium | `ui/pause_menu.gd` |
| 13 | Clear names for doubles (Cardboard box, Shipping box), two missing pictures | small | low | `data/props.json`, `data/thumbs/`, `assets/icons/` |
| 14 | Rewrite gate item 20, repeat items 20, 21, 27 and 84 on a quiet PC | small | low | `tests/gate/gate_hold.gd`, `tools/polish_gate_rules.json` |

Items 1 to 4 and 9 come first: small, and they are what makes a builder think the game is broken.

## 5. Cut, hide, simplify

- **Do not add settings panels.** One good default per tool; force limits, friction and rope length stay out.
- **Tools tab in two rows:** the eight physics tools first; Wire, Blueprint, Belt, Bucket, Fire Starter, Seed Bag and Ramp Editor under "More". Nothing is removed.
- **Props without "All" as the opening page.** 203 dungeon and 144 kitchen pieces stay, behind their own chip.
- **One place for wheel and seat.** They are listed under Logic; show them on the building page as well.
- **Rename "Axis" to "Hinge"** in the interface: the game's own hint already explains it as a hinge.
- **Remover right click** ("removes its welds and ropes") could move behind the visible weld marks of item 5; keep it until then.

## 6. Only a person can judge

1. Owner, holding a crate, a car and a house: "Does the heavy one feel heavy, or does it feel slow?" (decides gate item 20)
2. Owner: "One thruster lifts anything today. Should a big machine need more of them?" (changes old builds)
3. Owner: "May Axis be called Hinge, and may seven tools move under More?"
4. A new player, watched in silence for 10 minutes: "Make something that moves." Where does he stop?
5. Anyone, shown one picture of a cart: "Which parts are joined?"
6. The first outside player: "What did you try to build, and what stopped you?"

## 7. Sources

Read (through a page reader, long wiki pages only in part): [1] https://wiki.facepunch.com/gmod/Using_your_Physgun · [2] https://vaporlens.app/app/4000/garrys_mod (a third-party summary of Steam reviews) · [3] https://wiki.facepunch.com/gmod/Using_Tools · [4] https://wiki.facepunch.com/gmod/Tools/Axis · [5] https://www.nintendo.com/sg/interview/totk/04.html
Search summary only, page did not open: [6] https://sbox.game/f/gendev/885/2
Not confirmed by a source: that Garry's Mod welds two frozen props without complaint (my knowledge).

Own: `NX_finish/scratch/probe_tools.gd` with `pt.log`, `probe_shot.gd` with `physics_shots/`; `P3int/scratch/gate/report.md` and `values.json`; `P3int/scratch/rev_newcomer/f10b/`; `docs/polish/next/tool.md`.
Limits of my runs: a listen host with no delay, one player, other programs busy; the group test was one flat raft of small pallets, so 24 is proven as the limit in code, but the weight at which a group feels too slow is not. The props in the pictures were placed by script.

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **First the four that lose work or tell lies:** joint on empty air, thaw-all on one key, undo, false "Limit reached". Then frozen welding and search. Everything else is wave 4.
- **Undo, missed fault:** undo of a thaw only sets the frozen flag again and keeps no positions. After one R at the sky a build collapses, and Z freezes the rubble where it fell. Thaw entries must keep positions. Check: freeze a 10-part build in the air, thaw all, wait 3 s, undo, compare.
- **Thruster:** the force stays as it is (it follows the mass of the machine by design; saves, the Zoo, lesson 1 and Flood kits depend on it). Finished means: the arrow shows direction and place, one press always gives the same movement, too many thrusters get their own sentence.
- **"Groups up to 60 props" was a guess.** Measure 24, 40 and 60 as a raft and as a tower, on a host and on a client at 100 ms, then write the number. The sentence for a too-large group can be done at once.
- **Gate item 34 belongs here as a whole:** the silent refusal at the world edge, plus Bucket and Fire Starter in the same test.
- **Gate item 20 is not rewritten.** Only the owner's answer to "heavy or slow" may change the rule. Until then items 20 and 82 count as failed. Items 21, 27 and 84 are re-run after the runaway fix before anything is called met.
- **Weld and frozen marks** only on the aimed prop and its group, with a check on Low.
- **Spawn menu:** search across all tabs stays. The opening page of building parts is a new page and is struck.
- **Added statements:** (1) prop materials: a stranger drops a wooden crate, a metal barrel and a glass prop into water and fire and predicts at least 5 of 6 results; existing rules only. (2) Impact: a car at full speed and a dropped building each break a brick wall, a crate does not, and a carried prop does not chew up the ground while being placed.
