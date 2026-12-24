# POLISH: what "polished" means in Unstable Assembly and how to test it

Written 2026-12-21 after the owner's first beta session. Paths are under `game/`. **(g)** marks a guess to tune. Nothing was measured in a running build.

**Sources** (paraphrased):
S1 Swink: game feel as "real-time control of virtual objects in a simulated space" (as quoted in [arXiv 2011.09201](https://arxiv.org/pdf/2011.09201)); [Principles of Virtual Sensation](https://www.gamedeveloper.com/design/principles-of-virtual-sensation). The book's 100 ms figures were found only in secondary summaries.
S2 Nielsen, 0.1 s / 1 s / 10 s: [nngroup](https://www.nngroup.com/articles/powers-of-10-time-scales-in-ux/).
S3 Jonasson and Purho, [Juice it or lose it](https://gdcvault.com/play/1016789/Juice-It-or-Lose).
S4 Eiserloh, trauma shake: [GDC Vault](https://gdcvault.com/play/1023146/Math-for-Game-Programmers-Juicing); exponent 2 to 3 per [KidsCanCode](https://kidscancode.org/godot_recipes/3.x/2d/screen_shake/) (secondary).
S5 Valve, [Source Multiplayer Networking](https://developer.valvesoftware.com/wiki/Source_Multiplayer_Networking).
S6 Gambetta, [prediction](https://gabrielgambetta.com/client-side-prediction-server-reconciliation.html), [interpolation](https://gabrielgambetta.com/entity-interpolation.html).
S7 Springs: [Juckett](https://www.ryanjuckett.com/damped-springs/), [Spring-It-On](https://theorangeduck.com/page/spring-roll-call).
S8 Thorson, [Celeste and Forgiveness](https://maddymakesgames.com/articles/celeste_and_forgiveness/).
S9 Xbox Accessibility Guidelines [117 motion](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117), [118 photosensitivity](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/118).
S10 Game Accessibility Guidelines, [not by colour alone](https://gameaccessibilityguidelines.com/ensure-no-essential-information-is-conveyed-by-a-fixed-colour-alone/).
S11 Variation: [Unity random container](https://docs.unity3d.com/Manual/AudioRandomContainer.html).
S12 Godot, [physics interpolation](https://docs.godotengine.org/en/4.8/tutorials/physics/interpolation/using_physics_interpolation.html).
S13 [Garry's Mod wiki, physgun](https://wiki.facepunch.com/gmod/Using_your_Physgun).
S14 [Atlassian motion](https://atlassian.design/foundations/motion/applying-motion).

## 1. Polish in testable terms

**Response.** Every press gives sight and sound locally, before the server answers (S5, S6). Target: first reaction within 3 rendered frames at 60 fps, 50 ms **(g, inside S2's 0.1 s)**; confirmed result within round trip + 50 ms. Measure: script sets `LocalController.bot.primary` on frame N, records the first frame the viewmodel, an `AudioStreamPlayer` or the crosshair changes.

**Clarity.** The player knows what a click will do before it, and why it failed after. Target: outline or ghost within one physics tick of aiming; every refusal shows a reason for 1.5 s. Measure: pictures aiming at prop and at sky differ at the crosshair; grep `_deny` reasons for texts.

**Continuity.** Nothing teleports, pops or cuts. Target: no held prop or camera moves over 0.3 m in one frame; no panel appears without a transition. Measure: per-frame deltas; picture sequence of a menu opening.

**Weight.** Heavy things answer slower and sound lower. Target: physgun settle time 0.15 s at 10 kg to 0.5 s at 1000 kg **(g)**. Measure: step the aim 3 m, time arrival within 5 cm, three masses.

**Consistency.** The same input gets the same class of answer in every tool and mode. Target: one standard answer for each of the four "nothing happened" cases (section 2). Measure: gate area B.

**Forgiveness.** The game takes intent, not the exact frame (S8). Coyote 0.12 s and jump buffer 0.12 s exist. Add: clicks within 0.15 s before a cooldown ends are buffered; prop grab accepts 1.5 degrees off target **(g)**. Measure: scripted late and early presses.

**Surprise.** Small unrequested answers, such as dust in the block's colour (exists). Target: one per tool, each under 0.2 ms. Measure: human check, name three.

**Restraint.** Effects stop when they stop informing. Target: no effect longer than 0.6 s on an action done more than once a second **(g)**. Measure: count live particle and light nodes in 10 s of held fire.

## 2. Feedback matrix

Channels: **V** viewmodel, **S** sound, **L** light or particles, **X** crosshair, **I** text, **W** world, **O** other players. Rows list what exists, then what is missing, verified in the files named.

### The four standard answers

| Case | V | S | X | I |
|---|---|---|---|---|
| Nothing there | dry kick, 30 % of fire, 60 ms | new `dry` click, -12 dB | pinch 2 px, 80 ms | none |
| Not allowed | sideways shake, 120 ms | `error` (exists) | barred circle, 250 ms | reason, 1.5 s |
| Too far | dry kick | `dry` | range brackets, 250 ms | "Too far" |
| Not ready | empty click or none | `n_empty` for guns; silent under 0.5 s cooldowns | cooldown arc | none |

No buzzer on cooldown. The server already sends reasons (`tool_server.gd:84`); the client discards them and plays only `error` (`:42`).

### Tools (`tools_game/tool_handler.gd`, `tool_server.gd`)

All tools: V is missing on every click (`GunView.fire` is called only by weapons; `GunView.energy` is never written); X never changes (`hud.gd:215`); others see empty hands (`_held_kind` sends only blaster and repeater, `local_controller.gd:280`).

| Input | Exists | Missing |
|---|---|---|
| Physgun LMB on prop | S grab, L beam, W, O | V, X |
| Physgun LMB on nothing | nothing; no message sent (`tool_handler.gd:73`) | everything |
| Physgun holding | L beam | hum (`physgun_hum` is never started), strain cue |
| Physgun wheel | W distance | S or V |
| Physgun RMB freeze | S, W | V, L on the prop |
| Physgun RMB on nothing or frozen prop | silent return (`tool_server.gd:146`) | standard answer |
| Physgun R, nothing frozen | silent (`:160`) | standard answer |
| Gravgun LMB punt | S, W | V, X cooldown |
| Gravgun LMB: nothing, over 8 m, 400 ms cooldown, frozen | silent (`:192-195`) | standard answers |
| Gravgun RMB pick up / too heavy / over 20 m | S + beam / `error` / silent (`:205`) | V, reason text |
| Weld, rope, axis first click / on nothing | S + highlight / silent (`:214`) | V, preview of second click |
| Same, second click / R cancel | S, W / highlight clears | V / S |
| Thruster on prop / elsewhere | S / silent (`:244`) | V, ghost |
| Remover hit / miss | S / silent (`:253`) | V, L, target outline |
| Paint hit / same colour / miss | S / silent (`:264`) / silent | V, target outline |
| Wire tool | not audited | |

### Weapons (`combat/weapons.gd`, `gfx/gun_view.gd`, `combat/combat.gd`)

| Input | Exists | Missing |
|---|---|---|
| Fire | V kick, S, L flash/tracer/impact/decal, I ammo, O | X bloom |
| Hit / kill | X marker (kill = red only), S `hit` for both | kill sound, shape cue |
| Empty | S | V |
| Fire while reloading / mode forbids | silent (`weapons.gd:136`, `:130`) | standard answers |
| Reload / when full | V dip, S / silent | X progress |
| Select | weapons: V equip, S | S for tools and blocks |

### Blocks and props (`voxel/block_handler.gd`, `tools_game/prop_handler.gd`)

| Input | Exists | Missing |
|---|---|---|
| Aim at block | dark wire box | ghost of block to place; block viewmodel |
| Break | S (4 variants), L debris/dust, W predicted | V |
| Break protected | `error` | reason |
| Click with no block in reach | silent (`:62`, `:74`) | standard answer |
| Place / invalid | S, W predicted / `error` | pop-in, V / reason |
| Server denies edit | silent revert (`voxel_world.gd:240`) | "not allowed" |
| Edit limit reached | dropped (`voxel_world.gd:210`) | "not ready" |
| Prop aim | ghost green/red (colour only) | shape cue |
| Prop spawn / invalid | S, W / `error` | V |
| Prop R rotate | ghost turns | S (`rotate` exists, unused) |

### Player, vehicles, interface

| Area | Exists | Missing |
|---|---|---|
| Jump, land over 9 m/s, step | S, dust, gun dip, sprint FOV | camera dip; soft landings; one step sample (`sfx.gd:10`); `Sfx.play` has no pitch; surfaces; others' steps (`remote_player.gd` plays nothing) |
| Flight | glide on release (`local_controller.gd:241`, edited after the beta-2 package) | S, wind; entering zeroes velocity (`:97`) |
| Hurt | S, edge flash, arrow, shake | flash and shake settings |
| Vehicle | engine one-shots, skid, wheel dust | enter/exit S, pitched engine loop, speed FOV |
| Buttons | hover and click S (`ui_kit.gd:32`) | press motion; panel transitions (only `menu_scene.gd:81` dims) |
| Round | countdown, announce tween, win/lose S | announcements overlap (TODO.md), music duck |

## 3. Recipes

### 3.1 Physgun and gravity gun

The server sets `linear_velocity = (target - grab) * 12`, capped at 30 m/s (`tool_server.gd:282`). Mass is ignored, rotation only damped, aim sent at 30 Hz. The holder sees their prop through the same 20 Hz snapshots and 100 ms delay as everyone (`prop.gd:10`), so it trails the crosshair by 100 ms plus round trip. Mirrors move in the physics step without render interpolation (`prop.gd:157`).

**Server spring, critically damped (S7).** Per tick, x = target - grab point, v = prop velocity:
- f = clamp(4.0 * pow(50 / mass, 0.25), 1.2, 5.0) Hz **(g)**; w = 2 * pi * f
- a = w*w*x - 2*w*v, clamped to 150 m/s^2; `linear_velocity += (a + g_up) * dt`; speed cap 30 m/s
- w*dt stays under 0.53 at 60 Hz, so the explicit step is stable.

**Target smoothing.** Send `TOOL_AIM` every tick (raise the server limit from 45 to 70 per second). Server filters the target with time constant 0.03 s; wheel distance with 0.08 s.

**Prediction on the holder's client.** Draw the held prop from a local copy of the same spring, aimed at the local unfiltered target, every rendered frame; ignore snapshots for drawing it. Track e = server pose minus the predicted pose one round trip ago. Under 0.3 m: nothing. Over 0.3 m for 150 ms: the prop is blocked, so blend to the server pose over 120 ms and show **strain**. On release blend back to snapshots over 150 ms.

**Mirrors.** Move `_mirror_step` to `_process`, or use Godot's physics interpolation (S12).

**Rotation.** At grab, store the basis relative to player yaw; hold it with an angular spring (w = 20 rad/s, critically damped). Hold Use while grabbing: mouse turns the prop, camera stops, Shift snaps to 45 degrees. (Garry's Mod convention from memory; S13 confirms only beam, R unfreeze, a rotation setting.)

**Throw.** Release keeps velocity. Punt keeps `min(mass, 60) * 18` and adds viewmodel kick 1.0, FOV +1.5 degrees for 80 ms, trauma +0.25, pitch 0.9 to 1.1 by mass.

**Gravity gun pull.** Beyond 3 m accelerate at 40 m/s^2, cap 25 m/s; inside 3 m spring at 6 Hz. Hold point 2.6 m ahead and 0.25 m below the crosshair.

**Beam.** LMB with no prop: beam to the hit point (or 60 m) at 40 % alpha while held, plus the "nothing there" answer. On grab: width 1.0 to 1.6 and back in 80 ms, `energy` to 1 in 100 ms, start the hum; hum pitch 1.0 + 0.4 * speed / 30. Strain: bend and flicker scale with |e| / 2 m, core whitens, pitch +20 %. Never auto-release on strain. Remote beams start at the hand, not chest height (`beam_fx.gd:50`).

### 3.2 Flight

Code now glides: time constant 0.11 s speeding up, 0.22 s stopping. Remaining:
- Entering noclip keeps velocity (`local_controller.gd:97` zeroes it).
- Leaving keeps velocity; the server grants a bonus (`player_manager.gd:263`). Add a test that no `CORRECT` follows leaving at 28 m/s; a correction there would be the "stopped in mid air" the owner saw. Not reproduced.
- Wind loop by speed.

### 3.3 Block ghost and break outline

- **Break target:** two-tone wire box, dark 3 px under white 1 px.
- **Place ghost:** the held block's textured cube in `hit.place`, 45 % alpha, scale 0.98, white edge. Snaps between cells; 50 ms pop from 0.9.
- **Both at once:** always both. While LMB is held the outline thickens and the ghost drops to 20 %; RMB the reverse.
- **Invalid** (occupied, out of bounds, inside the player): vermillion `#D55E00`, a diagonal cross on each face, scale 0.9. Valid: sky blue `#56B4E9` edge. Shape carries the meaning (S10). Hex from memory (Okabe-Ito); check in a simulator.
- **Out of reach:** no ghost, crosshair at 50 %.
- **Fights:** ghost only while a block item is selected; 20 % while sprinting and for 0.5 s after damage. No pulsing.
- **After the click:** placed block pops 0.85 to 1.0 in 80 ms; a denial plays "not allowed" with a puff.
- Prop ghost (`prop_handler.gd:65`): same colours and cross.

### 3.4 Click feedback

One function `GunView.click(kind)`: `fire` (exists), `use` (kick 0.5, glow parts 2x for 120 ms, accent light 0.8 for 70 ms), `dry`, `deny`. `ToolHandler.primary/secondary/reload` call it at press time. Blocks get a held cube viewmodel (0.18 m) that jabs 4 cm in 70 ms. Crosshair states: idle, target in reach (dot 2 to 3 px), deny, cooldown arc.

### 3.5 Hit confirmation

Add a lower kill sound and a ring around the X; headshot +3 semitones **(g)**; marker pops 1.3 to 1.0 in 60 ms; keep the 250 ms fade.

### 3.6 Landing and footsteps

- Any fall over 0.4 m plays `land` at -12 to 0 dB by speed; camera dips 0.08 * clamp(v / 18) m on a 5 Hz critically damped spring.
- Steps: 4+ samples per surface (grass, dirt, stone, wood, metal; CC0 packs), no immediate repeat, pitch +/-5 %, volume +/-2 dB (S11). Others' steps: 3D, -6 dB, within 25 m, silent crouched.

### 3.7 Camera

Replace per-frame random rotation (`local_controller.gd:343`, about 4 degrees at shake 1.8) with trauma (S4): decay 1.2/s, shake = trauma^2, rotation = noise(t * 25) * shake * 1.5 degrees **(g)**, times a setting. FOV default is 80 in code and 90 in settings (`local_controller.gd:62`, `settings_panel.gd:86`): pick one.

### 3.8 Interface motion and transitions

Button press scale 0.97 in 60 ms, back in 100 ms. Panels open in 120 ms (fade, 8 px rise), close in 80 ms; held-key spawn menu 60 ms. Hotbar slot grows over 80 ms with a tick. Numbers ease over 200 ms. Nothing frequent exceeds 200 ms (S14; cap is a guess). Announcements queue. Loading: 150 ms fade in, a tip after 1 s (S2), 300 ms fade into the world.

### 3.9 Sound

At most three layers per action: body, detail, tail. Levels **(g)**: own gun 0 dB, tool action -6, hit marker -6, own steps -14, others' steps -8, interface -10, ambience -24, music -18, ducked 6 dB for 1.5 s under stingers. Anything heard twice in 2 s varies.

## 4. The "is it polished?" gate

100 yes/no points. Severity **A** blocks beta, **B** blocks release, **C** score only. Proof: **T** headless bot script, **P** picture sequence (`./gd shot`), **W** stopwatch or human check, **G** grep.

**Running it.** `tools/polish_gate.sh` (about 13 minutes; `--quick` about 3) scores all 100 items and writes `scratch/gate/report.md` and `report.json`. Each item has one of four verdicts: pass, fail, needs a person (only a human can judge it), not measured (no script yet). People-only and unmeasured items never count as passed, so the score is a range. The per-item rules are data in `tools/polish_gate_rules.json`; the measurements come from `game/tests/gate/` (response frames for the ten most used actions with and without 100 ms of pretended delay, the longest frame of each minute of a busy run, the sound table, an effect storm, probes for flight, jump forgiveness, volume and shake). The first measured run is `docs/POLISH_BASELINE.md`.

**Beta: every A and 70 points. Release: every A and B and 90 points.**

**A. Input response**
1. A Primary reacts locally within 3 frames for every item type. T
2. A Same for secondary. T
3. A Same for reload. T
4. B Mouse look applies in the same rendered frame. T
5. B Hotbar switch shows the new viewmodel within 100 ms. T
6. A No handler waits for the server before first feedback. G
7. B Clicks within 0.15 s of cooldown end are buffered. T
8. C Physgun wheel gives sight or sound. T
9. B No click adds over 2 ms to a frame. T

**B. Tools**
10. A Every tool x {LMB, RMB, R} x {prop, block, sky} gives V and S. T
11. A "Nothing there" is identical across tools. T
12. A "Not allowed" shows a reason. T
13. B "Too far" differs from "not allowed". T
14. B Cooldown shows on the crosshair. P
15. A Tool viewmodel moves on click. P
16. B Two-click tools preview the second click. P
17. C Cancel has a sound. T
18. B Remover and paint outline their target. P
19. B Others see which tool I hold. P

**C. Physgun and gravity gun**
20. A Holder sees the prop within 0.15 m of the aim ray in a 90 degrees/s sweep at 100 ms ping. T
21. A No jump over 0.3 m per frame while holding. T
22. B Settle time rises with mass. T
23. A LMB at nothing draws a beam. P
24. B Hum plays while holding, stops on release. T
25. B Held prop can be rotated. T
26. B Blocked prop shows strain, not jitter. P
27. B Release keeps velocity within 10 %. T
28. A Punt has kick, sound, cooldown cue. T
29. C Remote beam starts at the hand. P

**D. Blocks and props**
30. A Ghost of the held block in the place cell. P
31. A Outline readable on darkest and lightest block. P
32. A Invalid placement differs by shape. P
33. B Ghost and outline distinguishable together. P
34. A Server denial is never silent. T
35. B Placed block pops; broken block has debris. P
36. B Block viewmodel moves on click. P
37. C Prop rotate has a sound. T
38. B Ghost fades when sprinting or hurt. P

**E. Weapons and hits**
39. A Every weapon fires with V, S, L. T
40. A Hit marker within round trip + 50 ms. T
41. B Kill differs by sound and shape. T
42. B Reload shows progress. P
43. A Firing while reloading or forbidden gives a standard answer. T
44. B Crosshair reflects spread or aim. P
45. B No identical shot sound twice running. T
46. C Starter gun has one extra detail (shell, smoke). P
47. B Victim gets direction, sound, flash. T

**F. Movement and flight**
48. A Flight glides 0.3 to 0.8 s to rest. T
49. A Leaving flight at speed causes no correction. T
50. B Entering flight keeps velocity. T
51. B Coyote and buffer pass at 0.1 s. T
52. B Every fall over 0.4 m has a sound. T
53. B Camera dips on hard landing. T
54. B Steps vary and follow surface. T
55. B Others' steps audible. T
56. C Blocked uncrouch gives feedback. T

**G. Camera**
57. A Shake is noise-based, frame-rate independent. G
58. A Shake setting 0 removes all shake. T
59. B No first-person camera translation except landing. G
60. B FOV eases; one default. T
61. B Third-person boom never clips walls. P
62. C Vehicle camera follows yaw smoothly. P
63. B Death and respawn transition, not cut. P

**H. Audio**
64. A Every `Sfx.MAP` name is played somewhere or removed. G
65. A Every matrix action has a sound. T
66. B Master never clips in 60 s of chaos. T
67. B Repeated sounds vary. G
68. B Loops have no seam. W
69. B World sounds attenuate; own sounds flat. G
70. B Music ducks under stingers. T
71. C Prop impacts differ by material. W
72. B Volume sliders act at once; 0 is silent. T

**I. Interface**
73. A Every panel has a 60 to 200 ms transition. P
74. A Buttons show hover, press, disabled. P
75. A Announcements never overlap. P
76. B Hotbar selection animates and ticks. P
77. B Numbers ease; health shows recent loss. P
78. B Hint updates within 0.2 s. T
79. B Text contrast 4.5:1 on bright sky. P
80. C Tooltips on spawn-menu items. W
81. B UI scale 75 to 150 %. P

**J. Hiding the network**
82. A Own blocks, shots and held prop are predicted. G
83. A Mirrors move at render rate. T
84. B At 150 ms and 2 % loss nothing teleports over 1 m. T
85. B Corrections under 3 m ease over 100 ms. T
86. B Lost connection shows within 2 s. T
87. C Overlay shows ping. P
88. B Late joiners see beams and frozen states. T

**K. Rounds, loading**
89. A Loading over 1 s shows progress; cancel works. T
90. B World fades in. P
91. B Start, end, win, lose each have sight and sound. T
92. B Last-10-seconds cue. T
93. C Loading tips. P
94. B Return to menu freezes under 250 ms. T

**L. Accessibility, performance**
95. A Settings for shake, flash, bob, reduced motion. G
96. A No full-screen flash over 3 per second. T
97. A No meaning by colour alone. P
98. B Low quality halves particles, drops effect lights. T
99. B Worst effect storm holds 60 fps on the Low target machine. T
100. B Node count returns to baseline 5 s after the storm. T

### The 15 that move the impression most for the least work

1. `GunView.click()` on every tool and block press.
2. The four standard answers on every silent `return` and `DENY` reason.
3. Beam on LMB at nothing; set `energy`; start `physgun_hum`.
4. Block ghost and two-tone outline.
5. Holder draws the held prop from a local spring.
6. Server spring with mass; 60 Hz filtered aim.
7. Mirrors at render rate.
8. Flight: keep velocity on enter; test no correction on exit.
9. `Sfx.play` pitch variation; step samples.
10. Crosshair states.
11. Trauma shake; shake, flash, bob settings.
12. Hotbar tween and tick; button press; panel fades.
13. Landing dip; soft-landing sound.
14. Kill sound and marker ring; cross on invalid ghost.
15. Announcement queue.

## 5. Over-polish, deliberate roughness, limits

**Over-polish here:** shake on block placement; hit-stop or slow motion (unfair in multiplayer); a light on every tool click with 16 builders; pulsing ghosts; reason texts stacking in a fight; menu animation over 200 ms on a held key; particles that outlive the action.

**Leave rough on purpose:** blocks snap, never slide; props keep hard pops and silly collisions (the comedy is the product); low-poly code-built effects; instant respawn in Sandbox; chat without animation.

**Limits for every effect**
- **Weak PCs:** each effect has a Low form: half particles (`Quality.dust_scale` exists), no `OmniLight3D`, no decals. Budget **(g)**: 400 live particles, 8 effect lights, 48 decals (exists). Pool tracers and impacts; no `new()` in paths fired over 5 times a second.
- **Reduced motion:** one switch sets shake, bob and FOV kicks to 0, panels to an 80 ms fade, pops off (S9, 117).
- **Flash:** an intensity slider scales hurt vignette, muzzle and explosion lights; at most 3 full-screen flashes a second (the WCAG 2.3.1 threshold, from memory, unchecked; S9, 118).
- **Shake:** slider 0 to 100 %; rotation only; cap 1.5 degrees.
- **Volume:** master limiter; nothing louder than the own gun; add an interface slider to master, effects, music.
- **Colour:** shape or motion always doubles colour (S10).
- **Network:** cosmetic messages are unreliable and droppable; gameplay never waits on an effect.
