# Guns and combat: finished state

Marks: **seen** (my run or a picture I looked at), **code** (read), **measured** (by another team's test), **guess**.
Two useful headless runs on 2026-12-23 (a third failed to open its port). Scripts: `scratch/fin_gun/t.gd`, `t2.gd` (not in git).

## 1. What it is and what it is for

Eleven weapons from one table (`game/data/weapons.json`): Blaster, Repeater, Scattergun, Bee SMG, Field Rifle, Longshot, Thumper, Grenade, Knife, Bat, Axe. They serve two jobs. In Sandbox they are toys for wrecking things: unlimited ammo, and other players are not hurt unless the host allows it. In the round modes they are the way to win, against players (Gun Game, Brawl, King of the Hill, Fort Wars, Last Zone, Turncoat) or undead (Barricade, Last Stand, Deadlands). The aim is Arsenal-like: anyone can pick up any gun and hit with it, nothing to study. It is not a competitive shooter; that mode was dropped by the owner.

## 2. Honest state today

**Finished or very near it. Leave alone.**
- Response: hand, sound and flash start 1 to 2 frames after the click for all 11 (measured, gate report). Reload starts at once, also at 100 ms delay (measured).
- The answer to a shot: hit, strong hit and kill have three different marks; all 11 weapons confirm a hit (measured), seen in pictures.
- The crosshair shows spread, pause, reload, empty and "not allowed"; 66 of 66 refused shots give one line and a sound (measured).
- Each gun has its own voice in three takes plus a far layer; pistol, SMG and rifle differ clearly in pitch and length (measured). **Nobody has listened.**
- The grenade and the holes it makes: the first outside player loved it.
- View kick never moves the aim (seen: 0.0 degrees). That suits this game; no recoil patterns are needed.
- Against players the server looks back in time by round trip plus 0.1 s (code).

**Not finished.**
1. **Crossing undead cannot be hit where they are drawn.** Runners are drawn 0.45 m behind the place the server tests (seen, on the host with no network delay). Aimed at the drawn chest from the side, **150 of 150 frames would miss** a runner; 0 of 150 miss a walker (drawn 0.19 m behind). Players are rewound, undead are not (code: `npc_manager.gd` `ray()` takes no time). Expected drift for a runner at 100 ms round trip: about 0.9 m; for a walker about 0.4 m, wider than its body (calculated). Barricade, Last Stand and Deadlands live on this. Running straight at you they are hit normally.
2. **Changing guns does not end a reload.** Reload the Thumper, switch to the Blaster: the Blaster shows the reload ring and says "Still reloading". Seen: the first shot left 1.57 s after R. It ends there only because a 1.5 s safety timer gives up; if the server's answer came before the switch, the lock can last the full reload (code). The sidearm is useless at the one moment it exists for.
3. **The stowed gun still gets loaded** (seen: Thumper went from 1 to 3 while put away), and the server refuses a second reload until the first is done (code).
4. **The automatic reload hits the wrong gun.** Fire the last Blaster round and switch: the SMG in the hand starts reloading, the Blaster stays at 0 (seen).
5. Scattergun: the client draws 4 tracers, the server rolls 8 other pellets (code). What you see is not what you hit. The tracer shape also differs from the server's (`_spread` against `_spread_dir`).
6. Grenades and shells appear only after the server answers, so at 100 ms the throw has a gap between hand and ball; they are a plain green and a plain orange ball (code). The grenade has no fuse cue and no bounce sound (code).
7. Ranges end without a word: Blaster, Repeater, Rifle 60 m, SMG 40 m, Scattergun 22 m. Beyond that a shot does nothing (code).
8. Right mouse aims only with the Rifle and Longshot; with the other four guns and the Thumper it does nothing and says nothing (code). The aimed Rifle has a tall grey rear block under the crosshair that hides the target's body (seen, `cross_rifle_ads.png`).
9. A blade that hits a wall or prop gives the swinger a spark or an impulse but no `melee_hit` sound; other players hear it (code).
10. No real fight between people has been watched. Every round test uses standing fake players.

**Balance (calculated, 100 health, body hits, no misses).** Time from first to last hit needed:

| Blaster | Repeater | Scattergun, all pellets | SMG | Rifle | Longshot | Thumper | Grenade | Knife | Bat | Axe |
|---|---|---|---|---|---|---|---|---|---|---|
| 4 hits 0.84 s | 9, 0.72 s | 2, 0.85 s | 10, 0.68 s | 5, 0.52 s | 2, 1.15 s; head 1 | 2, 1.3 s | 2 | 3, 0.84 s | 3, 1.10 s | 2, 0.95 s |

This is a sound spread. The Scattergun is the odd one: a full point-blank hit (72) never kills, though "one blast up close" is what people expect of it (guess).

**How others do it.** Arsenal is described as arcade: low recoil, generous hits, forgiving damage; the complaint is a low skill ceiling (search summary of comparison blogs, weak source). Garry's Mod rewinds players only; other things must be switched on by the maker, and the wiki's own example switches on NPCs (page read in part). Players complain widely when a reload blocks the sidearm (search summary of forum posts). Research already in `docs/research/pop_academic.md`: aiming suffers most from delay inside the player's own machine, glow that hides the hit makes a game worse, and a wider hit area helps weak players. I found no usable player reviews of the default TTT guns or of Call of Duty Zombies gunplay, so nothing is claimed about them.

## 3. FINISHED MEANS

1. **You hit what you see, undead.** A shot at the drawn chest of a crossing walker, runner, crawler, climber or brute hits in at least 95 of 100 frames, at 0, 100 and 150 ms round trip. Test: `t2.gd` made into a gate step.
2. **You hit what you see, players.** The same for a sprinting player at 0, 100 and 150 ms: at least 95 of 100. Nobody is hit more than 0.25 s after taking cover (the present cap stays).
3. **The other gun is ready.** After a switch during any reload the new gun fires within 0.3 s, shows no ring and no refusal line. The first gun keeps its old count. All 7 x 6 pairs of loading guns.
4. **A reload belongs to one gun.** The automatic reload never touches another gun; magazine shown = magazine on the server after 200 random fire, switch and reload actions at 100 ms.
5. **Every shot answers.** All 11: hand, sound, effect within 3 frames; hit, strong hit and kill told apart; refused shots never silent. (Existing gate items 39 to 45 stay green.)
6. **What is drawn is what happened.** Each Scattergun hole is where the server's pellet went; a bullet that ends at its range is not drawn as if it went on.
7. **Grenade and Thumper.** Ball visible within 3 frames of the click at 100 ms and never jumps more than 0.3 m when the server's takes over; a bounce is heard; a fuse cue is noticed by 4 of 5 people who are asked. The blast, the hole and the damage stay exactly as they are.
8. **Blades.** Every swing that touches something sounds like it to the swinger, with a different sound for body and for wall or prop; whiffs sound like air.
9. **Aiming.** Right mouse does something sensible or is explained on every gun; in the Rifle's aimed picture the target's head and chest at 20 m are uncovered.
10. **The guns can be told apart by ear.** The owner or a friend names at least 8 of 11 with closed eyes after hearing each once; none is called weak, toy-like or painful.
11. **Fair by mode.** Gun Game: no rung takes a median of more than twice the time of the others over 10 rounds with people. Brawl, Hill, Fort Wars: nobody dies within 1.5 s of appearing without having shot (Gun Game protects already). Barricade, Last Stand, Deadlands: statements 1 and 3 hold with 60 undead. Sandbox: guns move, break and dig as now, and the first try at hurting a friend says that players are not hurt here.
12. **People say so.** After one evening with 4 or more players, nobody says "I hit him" more than once in ten minutes, and the guns get 8 of 10 or better.

Met today: 5. Partly: 2, 6, 8, 9, 11. Not met: 1, 3, 4, 7. Unknown: 10, 12.

## 4. The gap, in the order a player notices

| # | Work | Size | Impact | Files |
|---|---|---|---|---|
| 1 | Keep a short position history per undead (as `server_player.gd` does), test shots and swings against it at round trip plus the drawn delay (measure it, about 0.1 s, not 0.1 by belief). Watch cost with 200 undead | medium | high | `npc/npc_manager.gd`, `npc/npc.gd`, `combat/hitscan.gd`, `combat/weapon_net.gd` |
| 2 | Switching cancels the reload on both sides; the automatic reload remembers its gun; a small message or the next shot tells the server | small | high | `combat/weapons.gd`, `combat/weapon_net.gd` |
| 3 | Own grenade and shell appear at the click and are handed over to the server's; bounce sound; blinking or ticking fuse from existing sounds; a grenade shape from the existing model | medium | high | `combat/weapon_net.gd`, `combat/weapons.gd` |
| 4 | Two-person listening test, then levels only | small | high | `data/sound_table.json`, `combat/n_sfx.gd` |
| 5 | One seed per Scattergun shot so both sides roll the same 8 pellets; draw all 8 (4 on Low) | small | medium | `combat/weapons.gd`, `combat/weapon_net.gd` |
| 6 | Hit sound for the swinger on walls and props | small | medium | `combat/weapon_net.gd`, `combat/combat.gd` |
| 7 | Rifle's aimed pose; right mouse on the other guns (see question 3) | small | medium | `gfx/gun_view.gd`, `data/weapons.json` |
| 8 | Spawn protection as in Gun Game for Brawl, Hill and Fort Wars, if watching shows spawn deaths | small | medium | `modes/brawl.gd`, `king_hill.gd`, `fort_wars.gd`, `round_mode.gd` |
| 9 | Log time per rung and per kill in a test evening, then change numbers in the table only | small | medium | `data/weapons.json`, `modes/gun_game.gd` |
| 10 | Range: cut the tracer at the end of range, or lengthen ranges to what the map shows | small | low | `data/weapons.json`, `combat/weapons.gd` |
| 11 | Sandbox: one line the first time you shoot another player while the host has damage off | small | low | `combat/weapon_net.gd` |

Items 1 and 2 are bugs and could go in before anything else. The round now being built touches guns only by loading their sounds at world start (`NX_minor_a`); it solves none of these.

## 5. Cut, hide, simplify

- No recoil patterns, no movement inaccuracy, no attachments, no new guns. Say so in the to-do list and close those lines.
- One spread function shared by client and server instead of two.
- Repeater and Bee SMG do nearly the same job (0.72 and 0.68 s, both automatic, both light ammo). Keep both (11 guns stay), but give each one clear sentence in the menu: Repeater for the middle distance, SMG up close.
- Remove the 1.5 s "server never answered" guess once a refusal is really sent.
- Remove old code-built blaster and repeater models in `gun_view.gd` if the GLB files are always shipped (check first).
- Do not build first-person hands. Guns float without hands today (seen); that is a style many arcade shooters live with, and hands for 11 guns are new content.

## 6. What only a person can judge

1. Owner or friend, eyes closed: "Which gun was that? Does any of them sound weak, like a toy, or hurt?"
2. After ten minutes against undead and ten against people: "Were there shots you were sure had hit and did not? With which gun, at whom?"
3. Owner: "Should right mouse aim with every gun (a small zoom), or stay with Rifle and Longshot only?"
4. Owner: "Should the Scattergun kill in one blast at arm's length? Today it leaves 28 health."
5. Newcomer in Barricade: "When your gun was empty and one came at you, what did you do, and did the game let you?"
6. Friend who loved the grenade: "Did you know when it would go off? Would a tick make it better or spoil it?"

## 7. Sources

- Own runs: launcher and blaster switch, last round, view kick (run 1); reload lock, undead drawn position (run 2). Flat map, host, no window, no network delay.
- Gate report `P3int/scratch/gate/report.md`; `docs/polish/next/gun.md`; `docs/SOUND_TABLE.md`; `docs/research/pop_academic.md`; pictures in `P3int/scratch/pl2gun` and `P2gun/deliver/gun`.
- https://wiki.facepunch.com/gmod/Entity:SetLagCompensated (page read in part)
- https://developer.valvesoftware.com/wiki/NPC_Lag_Compensation (search summary only, the page refused): Source rewinds players, not NPCs, by default.
- https://earnaldo.com/blog/arsenal-vs-phantom-forces and https://earnaldo.com/blog/arsenal-vs-rivals (search summary only, pages refused; promotional blogs)
- https://itch.io/post/8286560, https://feedback.bistudio.com/T121436 (search summary only): players on reloads that block switching. The search did not say which post said what.

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Undead hits and the tracer ship as one change, in wave 1.** Fixing the tracer alone would draw a hit on a runner that takes no damage. It is a fault shown in a run, so it needs no freeze exception. It is the same work as step C4 of the network plan: one team does it, and it reads the real drawn delay, not a fixed number. Confirm in a run that it needs no new message; measure the cost with 60 and 200 undead.
- **Missed fault, tracer:** the shooter's own tracer and impact pass through undead (the client draws with a ray that finds no undead). New check: on an undead hit the tracer ends on the body within 0.2 m and no mark appears on the wall behind.
- **Missed fault, grenade:** the server takes 25 percent off the sliding speed at each bounce and the client copy does not, so the drawn ball and the blast part ways (estimated 1 to 3 m). New check: the blast starts within 0.3 m of the drawn ball, also after three bounces, on flat ground, stairs and a wall. One shared bounce step comes first, before the ball at the click, the bounce sound and the fuse cue.
- **One seeded spread** for every weapon whose spread is rolled on the server: Scattergun and Thumper.
- **"Every shot answers" is partly, not met.** Gate items 39, 40, 41, 43 and 45 pass; 42 and 44 need a person. The answer must also name the true cause: after a switch the new gun refuses with another gun's reason.
- **The range item is struck.** Tracers already end at their range. Only the Longshot is off: range 120 m, drawn to 80 m. Replace with "Longshot draws to its full 120 m".
- **Moved to the fighting modes:** spawn protection and Gun Game rung times. Guns keep the test with 60 undead and the Sandbox line.
- **"I hit him" is counted from a log** of shots and confirms, not from what people say.
- Right mouse on the other guns: ask the owner once, then write one rule.

## Update 2026-12-23, branch agent/refine_hits (run, not read)

Done: undead are judged where the shooter saw them, the tracer ends on what was hit, changing guns ends the reload, the grenade blast and the drawn ball agree. Tests are `game/tests/rf_hits_*.gd`; all numbers are from headless runs on a busy PC (dedicated server + one shooter, 2 % loss on undead snapshots and player states, shots never dropped).

- **Undead, hits of 100 shots at the drawn chest or head of a crossing target, 10 m away** (before / after): at 0 ms walker body 98 / 99, head 93 / 99, runner body 13 / 100, head 4 / 98. At 100 ms walker body 40 / 100, head 5 / 100, runner body 0 / 99, head 0 / 96. At 150 ms walker body 6 / 100, head 1 / 100, runner body 0 / 100, head 0 / 99. The researcher's host measurement (150 frames from the side at the drawn chest): runner 148 missed before, 0 after; walker 0 both; the tracer ends on the drawn body in 150 of 150.
- **How:** the server keeps 12 positions per undead 0.04 s apart (0.43 s), and shots and swings look back by the shooter's round trip plus 0.1 s (what a view takes to catch up, measured 0.097 s), clamped to 0.1 to 0.25 s as for players. The client names no time. Walls and props are as they are now. Checked: a wall closed now stops a shot at the old place; a longer claim gets only the oldest kept place.
- **Cost, 200 undead:** step of the undead p50 5.2 ms before and after (5.24 and 5.19) (the PC's own noise is larger than the change); one ray against 200 undead 46 us before, 60 us after (about 0.1 ms more for a Scattergun shot); history costs one write per undead every 0.04 s.
- **Reload:** 0 of 42 pairs ok before (first shot 1.25 s after the switch, "Still reloading", the gun put away got loaded, the automatic reload loaded the gun in the hand); 42 of 42 and 3 of 3 after.
- **Grenade:** blast to drawn ball 1.2 m before (100 and 150 ms, flat ground), 0.15 m after (the 0.15 is the blast's own offset above the ball); host: 1.04 / 0.33 / 0.40 m before, 0.15 m in all three (flat, stairs, wall; 4 bounces each).
- **Message formats:** none changed, no new version number. `RELOAD` (schema unchanged) with weapon id 0 now means "stop my reload"; an older server ignores it. The limit on `RELOAD` is 6 a second instead of 3.
- **Not done / not measured:** crawler, climber and brute (same code, not in the matrix); the Thumper shell is still judged where undead are now; a real second PC and real ENet round trips (the lag is pretended with `--sim-rtt`); pictures of the tracer (the end point was checked as a number, the missing wall mark by reading the code); melee against undead uses the same look-back but has no test of its own; the blast is still judged against undead where they are now.

### Follow-up after the second review (branch agent/refine_hits)

- **Reload sound and body movement after a switch (run).** Before: after R and a switch 0.3 s later, the first gun's reload sound still played in 2 of 4 guns (the ones with a long take) and the own body's Reload one-shot was still active in 4 of 4 (`tests/rf_hits_reload_sound.gd`). After: 0 of 4 and 0 of 4; the control (no switch) still shows both. `NSfx.play` now returns its flat voices, `NSfx.stop` ends them, and `_cancel_reload` also fades the own avatar's Reload one-shot. Not changed: what other players see of the first gun's reload. Stopping it there needs a new meaning for the `ACT` message, which would be a format change; left open. In first person the own body is not armed, so the one-shot only matters in third person.
- **Aimed shots at undead are right up to about 150 ms ping. Above that players must lead.** The look-back is clamped to 0.25 s, as for players. One run at 250 ms (40 shots, 2 % loss, `rf_hits_net.sh 35782 250 40`): walker body 39 of 40, walker head 40 of 40, runner body 4 of 40, runner head 1 of 40. The server's scan of the look-back offset shows hits of the runner were still rising at +60 ms beyond the used look-back, so it needs more than the clamp gives. Raising the clamp for undead only is possible, but the same limit holds for players, so it is left as a decision for the owner.
- **Scattergun tracers.** The client draws 4 pellets with its own spread and the server rolls 8 with another formula. For this gun "the tracer ends on what was hit" does not hold; every other gun is covered. Open: derive the pellets on both sides from one seed or fixed pattern.
- **Not run.** A streamed world (`_snapshot_streamed` sends quantised positions per viewer; no test uses it), the crawler, climber and brute lanes, melee against undead. The 60 us per ray is the best of the cost runs; earlier runs showed up to 216 us.
