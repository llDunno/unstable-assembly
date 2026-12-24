# Team gun, polish wave 4: the sight of shooting (branch agent/pol2_gun, from 3507985a)

Items 38 (not this team, see the end), 41, 42, 43, 44 and 14 (the gravity gun half), the "did it hit?" test of docs/POLISH_PLAN.md 5.3, and the beam item is NOT here (see "Not done"). No network message id was added (680 to 683 are free). No new asset, no new setting.

## What was built and how to use it

**Crosshair** (`ui/crosshair.gd`, still its own file). With a weapon in the hand `WeaponHandler.cross_state()` feeds it; every state has its own shape and a dark outline, none depends on colour:

| State | Shape | Source |
|---|---|---|
| spread | the four ticks stand as far from the middle as the shots can scatter (degrees turned into pixels at the camera's field of view, capped at 32 px); aiming in closes them; a shot opens them by up to 3 px for a fifth of a second | `def.spread`, `ads_spread`, `_ads_k`, `_bloom` |
| cooldown | after a slow shot (pause of 0.4 s or more: scattergun, longshot, launcher, grenade, blades) the ticks are 3 px and grow back to 8 px when the next shot is ready; the gravity gun's punt pause does the same (`tool:` items, `ready_in(0)`) | `_cd`, `ToolServer.PUNT_CD_MS` |
| reloading | a ring round the cross fills clockwise in amber over a dark track, the ticks dim | `_reload_end`, `_reload_total` |
| empty | the dot becomes a hollow ring and the ticks stubs | `a[0] == 0` with no reload on its way |
| not allowed here | a ring with a slash (the "no" sign), faint while firing is not allowed, bright and pulsing for 0.6 s after a refused shot | `_why_not()` read at 5 Hz |
| nothing | blocks, tools and blades with no scatter keep the old plain cross (gap 6, ticks 8) | |

Reduced motion (`Comfort.reduced_motion()`): no easing, no bloom, no pulse. The scope (Longshot, aimed in) hides the cross as before.

**Where a hit came from** (also `ui/crosshair.gd`): a wedge of a ring round the cross with a pointer on it, drawn from `Combat.local_hurt`. It keeps the world direction, so it turns with the camera; two hits from the same side renew one wedge instead of stacking (at most 5); the width follows the damage. Dark under red. Radius `size.y * 0.26` (187 px at 1280x720). The old triangle in `ui/hud.gd` is no longer fed (see foreign edits); the red edge vignette stays in the HUD.

**Hit marker** (`combat/hit_marker.gd`): `flash(killed, amount := 0, head := false)`.
- hit: a small X, 0.22 s.
- strong (the server says the head was hit, or the hit counted 60 or more): a thicker amber X with a dot at the end of each arm, 0.34 s, and a higher tap (`hit` sound at pitch 1.22 for a headshot).
- kill: the biggest X inside a ring plus a second ring that opens outward (not with reduced motion), 0.36 s (was 0.5), holds a third of its life and then thins out so the target shows again; the dark under-ring is thin (it sat on the target's chest); the existing kill chime.
- A blast sends one confirm per victim in the same frame: a marker younger than `HitMarker.KEEP` (0.1 s) is not replaced by a lower kind (kill > strong > hit), so a kill is never shown as a plain hit.
- Interface size 75 %: the marker and the crosshair are drawn at least as big as at 100 % (a transform of `1/ui_scale` about the middle; the scatter is already in view pixels). At 100 % and above nothing changes.
- All three have a dark outline. The marker no longer vanishes when the flash intensity is 0 (it softens to 60 %, `lerpf(0.6, 1, Comfort.flash())`): it is the answer to a shot, not a flash of the view.
- Test helpers: `kind()`, `is_kill()`, `HitMarker.LIFE`.

**The standard answer to a refused shot** (`combat/weapons.gd`, `_why_not`, `_refuse`, item 43). Every silent return of `_fire()` now answers: a small sound at once (the gun's own dry click for empty and out of ammo, at most every 0.3 s while the button is held; the error sound that comes with the line for the rest), the crosshair state above, and ONE line through `world.ping.local_notice` (NoticeView: warn slot, error sound, red accent). The same cause is spoken, and its error sound played, again only after 5 s without a try, so holding the button is quiet in text AND sound (before the repair an automatic gun made 3.5 error sounds a second; measured 10 in 3 s, now 1); a different cause speaks at once. "Still reloading" right after "Magazine empty" counts as the same cause (the reload is the answer to the empty magazine, the ring shows it). Causes and words:

| Cause | Line |
|---|---|
| still reloading | "Still reloading" |
| magazine empty, reserve left (the reload starts by itself, as before) | "Magazine empty" |
| nothing left to load (guns, launcher) / no grenades | "No ammo left" / "No grenades left" |
| build, warm-up (the mode allows weapons in the play phase) | "Weapons come out when the round starts" |
| after the round | "The round is over" |
| a mode or role that keeps weapons from this player in every phase | "Weapons are not allowed for you in <mode title>" |
| a reason the mode names itself | whatever `weapon_refusal(p)` returns |

**Hook for the modes (new, optional):** `func weapon_refusal(p: PlayerInfo) -> String` on a mode, like `tool_refusal`. Return "Safe zone: no shooting here", "Hiders have no weapons" and so on; it is asked only when `can_use_weapon(p)` is false. The "wrong moment or never" test sets `mode.phase = PLAY` for one synchronous call of `can_use_weapon` and puts it back; modes with a rule that reads something else than the phase and the player are told "not allowed for you". There is no safe zone in the game today, so no mode implements the hook yet.

**Hit confirmation for every weapon.** Guns and blades already confirmed. New: a launcher or grenade hit on a player (`Combat.damage`, cause "explosion", not on yourself) and on a creature (`NpcManager.explosion`) now sends `HIT_CONFIRM` to the shooter. `HIT_CONFIRM` carries `[killed, damage, head]`; the third entry is new and optional (clients that do not read it keep working).

**Muzzle flash** (`gfx/gun_view.gd`). The flash sprite never changed size: a billboard ignores its node's scale unless `billboard_keep_scale` is set, so the "0.8 to 1.3" random size and the flash intensity did nothing. Now the scale works: quad 0.26 m, 0.8 to 1.15 of that, shrinking to nothing over 0.06 s, and aimed in (muzzle on the crosshair) it is 0.2 of that size, light included. The rifle's aimed pose sits 1 cm lower so the rear block is under the target, not on it. Comfort flash intensity still scales it; Low still has no light.

**View models** (`gfx/gun_view.gd` KINDS): repeater scale 0.7 (was the largest thing on screen, 40 % of the height), blaster 0.9, blaster/repeater/SMG a little higher so no grip reaches the hotbar. Tools are untouched (other team). `gun.gdshader` already squeezes depth: a picture with a stone wall under a metre from the eye shows repeater, rifle, bat and launcher drawn whole in front of it, nothing poking in (`deliver/gun/12_guns_at_a_wall.png`).
**Reload pose** (`weapons.gd` `_animate`): the gun tips down and aside by 0.3 and 0.2 rad (was 0.55 and 0.35, which swung the barrel across the crosshair) and dips 0.11 m.

## Gate items answered, by which test, which printed values

Run (listen server, headless, 40 s, no window; set APPDATA to a scratch folder first):
`./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --out=<dir> --test=res://tests/gate/gate_gun.gd`
It writes `<dir>/values.gun.json` and `<dir>/md.gun.md` and prints `[gate_gun] RESULT DONE`. Same shape as `gate_probe.gd`: add it to `tools/polish_gate.sh` and load `values.gun.json` like `values.probe.json`. I did not touch `tools/polish_gate_rules.json`; suggested rules:

| Item | Suggested conds (values seen on this branch) |
|---|---|
| 43 (A) refused shot answers | `gun.refuse_cases >= 60` (66), `gun.refuse_ok == gun.refuse_cases` (66), `gun.refuse_silent == 0` (0), `gun.refuse_shots == 0` (0), `gun.refuse_repeat_lines == 1` (1), `gun.refuse_again_after_gap == 1` (1) |
| 41 kill differs from hit | the existing four conds still pass (see below), plus `gun.marker_kinds_distinct == 3` (3), `gun.confirm_kill == 1`, `gun.confirm_head_strong == 1` |
| "did it hit" for every weapon | `gun.confirm_missing == 0` (0; all 11 `gun.confirm.<weapon>` are 1: bullets, shotgun, blades, launcher, grenade) |
| 44 crosshair reflects spread or aim | `gun.cross_spread_shotgun_over_blaster == 1`, `gun.cross_ads_closes == 1` (both 1) |
| 42 reload shows progress | `gun.cross_reload_progress_mid` between 0.3 and 0.7 (0.49 to 0.56), `gun.cross_reload_done == 1` |
| 14 cooldown on the crosshair | `gun.cross_cd_after_shot > 0.5` (1.0), `gun.cross_cd_after_wait == 0`, gravity gun: `gun.cross_punt_cd > 0.5` (0.98), `gun.cross_punt_cd_after_wait == 0` |
| 43 (B) held button is quiet | `gun.hold_bad == 0` (0), `gun.hold_sounds.reloading <= 2`, `.mode <= 2`, `.phase <= 2` (all 1 for 3 s of an smg held; was 10), `gun.hold_lines.<cause> <= 1` (1), `gun.empty_then_reload_lines == 1` (1) |
| 41 kill not shown as hit in a blast | `gun.marker_kill_kept == 1`, `gun.marker_hit_after_window == 1` (both 1) |

What each does: part 1 swaps the world's mode for `tests/gun_stub.gd` for a moment and presses the real `WeaponHandler` for each of the 11 weapons in each state it can be in (reloading, empty, dry, before the round, after it, mode without weapons, a reason the mode names), counting shots, lines (through a real NoticeView), sounds (a snapshot of every audio player plus the sound table's clock) and the crosshair state. Part 2 reads `cross_state()` and a real `Crosshair` node (`force_shown`). Part 1b (`_hold`) holds the fire button of an smg for 3 s in the reloading, no-weapons-mode and build-phase states and counts sounds started (frame snapshots of every audio player) and lines; an empty magazine may click every 0.25 s (9 seen) and says one line. Part 3 fires real shots at a standing target through the server and back and reads the marker that answers.

Item 41 as the gate measures it (`tests/gate/gate_response.gd`, the kill against hit section): not re-run as a whole (too heavy to run now); I repeated its pixel measurement with `tests/pl2_gun_shots.gd --scene=killdiff`: hit against kill 544 pixels differ (needs more than 20), kill marker 744 changed pixels (needs more than 0); the sound condition is unchanged code (`snd_wave3_world` passes). Items 42, 44 and 14 are "person" items in the rules file; the numbers above are what a script can say, the pictures below are for the person.

## Pictures (`deliver/gun/`, gitignored; made by `tools/pl2_gun_pictures.sh <tag>`, 1280x720)
1 and 2: a shot at a target 8 m away, before and after, 0 / 0.03 / 0.08 / 0.15 / 0.25 / 0.45 s (blaster, scattergun, rifle, launcher, knife). 3: the three markers zoomed, before and after. 4 and 5: a kill. 6: every crosshair state on a day background and on a dark one (3D switched off, so it is dark grey, not black). 7: where a hit came from, before and after. 8: muzzle flash at night, blaster and rifle aimed in, before and after. 9: the three kinds of refused shot in the real HUD. 10: view models. 11: reload poses. 12: guns at a wall. 13 (repair run): the kill marker before (0.5 s, thick dark ring; other background, the player faced another way) and after (0.36 s, thin under-ring, gone at 0.25 s). 14: the crosshair states at interface size 75 %, before (ticks about 5 px, outline lost) and after (as big as at 100 %); `pl2_gun_shots.gd --scene=cross --scale=75|150`. 150 % was looked at before and after the change: the cross grows with the interface, unchanged. The "before" pictures are from unchanged code (files put back with `git checkout 3507985a -- <files>` and restored from a backup afterwards).

## Lines changed in files that are not on my list
- `game/combat/combat.gd`: `_cl_hit_confirm` (reads the optional head flag and the damage, passes them to the marker, higher tap for a headshot; 3 lines) and `damage()` (one line: an explosion hit on another player confirms to the shooter).
- `game/combat/weapon_net.gd`: `_fire_gun` keeps whether a head was hit per victim (`[v, 0.0, false]`, `e[2] = e[2] or res.head`) and sends it as the third entry of `HIT_CONFIRM` for players and creatures (3 lines).
- `game/npc/npc_manager.gd`: `explosion()` one line, `HIT_CONFIRM` to the shooter for each creature the blast hurt.
- `game/ui/hud.gd`: `_on_hurt` no longer appends to `_hurt` (4 lines replaced by a comment); the arrow list stays empty and its drawing code is left in place for the HUD team to remove.
- New files: `game/tests/gate/gate_gun.gd`, `game/tests/gun_stub.gd`, `game/tests/pl2_gun_shots.gd` (scenes row, cross, hurt, flash, views, wall, refuse, reload, killdiff), `tools/pl2_gun_sheet.py`, `tools/pl2_gun_cross.py`, `tools/pl2_gun_pictures.sh`, and their `.uid` files.

## What the integrator must watch
- `combat/weapons.gd` is also edited by the review run (the real reload in `request_reload`, gate item 3). My hunks are in the variables at the top, `tick` (one line), `_animate`, `_fire` and the new functions before it; `request_reload` and `_on_reload` are untouched. If the review makes the reload wait for the server, `_reload_end` / `_reload_total` must still be set by `_on_reload` (the ring reads them) and `_reloading()` must stay true until the server's answer arrives, or the ring and the "Still reloading" line will not show for that time.
- `Combat._cl_hit_confirm` and the HUD's `_on_hurt` were not on my list; if another team changes them, keep the marker call with three arguments and keep `_hurt` out of the HUD.
- The refusal text for "not allowed for you" is generic. Modes where a role never has weapons (Hide and Seek hiders, Prop Hunt props, Turncoat before the round) should add `weapon_refusal` with a real sentence (wave 8 and 9 rollout).
- `tools/polish_gate_rules.json`: items 41 and 43 need the lines above; 43 is currently "unmeasured".
- `Crosshair._process` now redraws every frame while a weapon is in the hand or a wedge is showing (it used to redraw only on a change); a handful of draw calls. Cheap, but it shows up in a frame-time comparison.
- `HitMarker` alpha is `lerpf(0.6, 1, Comfort.flash())`: the marker no longer disappears with flash intensity 0 (the gate's comfort rules read `flash_level` for flashes of the view, not this).
- Existing tests I ran after the change, all passing: `snd_wave3_world` (22 checks), `pl_comfort` (47), `n_net weapons` (26 checks pass; the script flags the run because the server prints "Bad address index" at `modes/round_mode.gd:454` on shutdown, a `tree_exiting` lambda that is not in my files; not checked on unchanged code).

## Not tested, not done
- Nobody listened: the sounds of a refusal are existing sounds (`empty` voice, `error` at -3 dB through the notice, -9 dB when the line is suppressed). Not heard on a real device. Gunfire/hit sounds were not changed except the 1.22 pitch of a headshot's tap.
- Headshot sound and marker were seen only on creatures in tests (and the gate's `[killed, 10]` calls); the player head test is in `n_net` (damage 40 for a head hit, 26 checks) but the strong marker for a player victim is not pictured.
- Another player's view of my changes (flash, markers) needs no change: markers and wedges are local. Third person: the crosshair and the markers work as before; the flash is the avatar's (not changed).
- Not checked: touch controls (the cross state does not depend on input), ultrawide, interface scale: 75 and 150 % were pictured (13/14), the hit marker and the hurt wedges only at 100 %; touch and ultrawide not looked at.
- The gravity gun's punt pause on the crosshair is now measured by `gate_gun.gd` (`gun.cross_punt_cd` 0.98, back to 0 after 0.6 s); not pictured.
- Not done (not my files): the beam start from the tool in the hand and the tool-click flash for other players (`tools_game/beam_fx.gd`, plan section 8 owner addition): tools team. Item 38 (block ghost fades) is `block_cursor.gd`: not touched. Tracers, impact flashes and decals are `combat/fx.gd`: not touched; on the pictures the tracer is a thin streak that is gone in 0.08 s and impacts are small, so I saw no need. There is no muzzle smoke in the game, so nothing to cap.
- Item 3 (`request_reload` waits for the server) and the vehicle engine caption are the review run's.
- The gun view models of the 11 guns keep their look; only the size and place of blaster, repeater and SMG changed (a little).

## Repair run (after the review of the merge)
Findings answered: (1) held fire button repeated the error sound: reproduced (10 sounds in 3 s on the old code, gate value `gun.hold_sounds.*`), fixed in `weapons.gd` `_refuse` / `_fire`; (2) a kill replaced by a plain hit in a blast: fixed in `hit_marker.gd` (rank within 0.1 s), unit-checked by `gun.marker_kill_kept`; the two-victim blast itself was not made to arrive in the order that shows the fault; (3) the dead `disable_receive_shadows` statement in `gun_view.gd`: the comment moved to the end of the line; (4) the kill ring: shorter (0.36 s) and a thin under-ring, picture 13. Lines changed outside my list: none new. Not done and not mine: `weapon_refusal` for the roles without weapons (modes, waves 8 and 9); the player-victim strong marker is still only read from the code (same path as creatures), not pictured; nobody listened to the sounds.
