# Two new modes: Slipstream (surf) and Uplink (competitive)


All numbers are starting guesses. Nothing here has been played.

## A. Slipstream (surf)

Slide along steep ramps, steer in the air, keep your speed, beat the clock. Owner P (`modes/slipstream.gd`, helpers `modes/p_surf_*`).

### A1. Movement model

A dedicated mover, used only in this mode, replaces `move_and_slide`. Fixed step: the 60 Hz physics tick. Hull: an upright box 0.7 x 1.8 x 0.7 m (a box, not a capsule, so edge contacts are predictable).

Per tick:
1. `wish` = unit direction from the strafe keys rotated by yaw; `wish_speed` = 6.5 m/s if any key is held, else 0.
2. **On ground** (contact normal y at least 0.7): friction, then ground acceleration, as in the normal controller.
3. **In air or on a ramp** (normal y below 0.7): no friction. Air acceleration:
   - `cap = min(wish_speed, air_cap)`
   - `add = cap - dot(velocity, wish)`; if `add <= 0`, nothing
   - `velocity += wish * min(air_accel * wish_speed * dt, add)`
4. Gravity: `velocity.y -= gravity * dt`.
5. Move by sweeping the box (`cast_motion`), up to four times. On each contact: `velocity -= normal * dot(velocity, normal)` (clip, no bounce), continue with the remaining time.
6. Quantise position and velocity to 1/1024 m, so every machine continues from identical numbers.

Turning the view while holding a strafe key bends velocity without losing it: that is the skill.

### A2. Ramps without seams

- A ramp is a **static ramp prop**: one convex prism, 2 to 16 m long, surface angle 35 to 60 degrees, with its surface plane stored in the prop data.
- When the mover hits a ramp prop it uses the **stored plane normal**, not the physics engine's contact normal. Ramps sharing a plane behave as one surface; internal edges cannot catch the player.
- Curved runs are chains of short ramps; each joint changes the normal by at most 6 degrees.

### A3. Fit with our networking

Movement stays owner-authoritative. In this mode:
- The live validator swaps its speed rule for a surf profile: horizontal speed up to 60 m/s, and total energy (`speed^2 / 2 + gravity * height`) may not rise by more than the air-acceleration bound per tick.
- **Records are verified by re-simulation.** The client records its inputs per tick (keys and yaw, 3 bytes; about 11 KB per minute). On finishing, it sends the log; the server replays it through the same mover on the same map and accepts the time only if the end position matches within 5 cm. Unverified runs set no records.

### A4. Maps, stages, timer

The world is only 48 m tall, so maps are **staged**: each stage drops about 35 m and ends in a gate that teleports to the next stage's start platform, keeping nothing but the clock.

| Map | Level | Stages | Notes |
|---|---|---|---|
| First Light | beginner | 4 | 6 m wide ramps, no gaps |
| Twin Spiral | intermediate | 6 | spirals, 4 m gaps, one ramp transfer per stage |
| Overpass | expert | 5 | 3 m ramps, long gaps, a drop-in start |

- Start zone: speed capped at 9 m/s; the timer starts on leaving it.
- Falling to the kill floor returns you to the stage start; the map timer keeps running, the stage timer resets.
- Keys: R restart stage, Shift+R restart map.
- Records: per map and per stage, personal and server, with ghosts (the verified input log replayed as a translucent player).
- A 10-minute session per map; players do not collide. Solo is identical.

### A5. Ramp editor (Sandbox)

`tool:ramp`: click points to lay a path, choose width, angle and bank; the tool creates the ramp chain. Gates are gadgets. A saved course runs in Slipstream as a cartridge.

### A6. Tuning

| Key | Value | Key | Value |
|---|---|---|---|
| gravity | 15.2 m/s2 | air_accel | 150 |
| air_cap | 0.76 m/s | wish_speed | 6.5 m/s |
| ground normal limit | 0.7 | start zone cap | 9 m/s |
| max speed (validator) | 60 m/s | joint angle limit | 6 degrees |

### A7. Tests (`tests/p_surf_*`)

1. `determinism`: one 3,000-tick input log gives bit-identical end state on Windows and Linux builds.
2. `seams`: slide across 50 ramp joints at 30 m/s; speed loss under 0.1%.
3. `energy`: on a straight ramp with no input, energy never rises.
4. `strafe`: a scripted perfect strafe gains speed; holding forward only does not.
5. `verify`: a forged log (edited end position) is rejected; a true one is accepted.
6. `stages`: gates, kill floor and timers on all three maps.

**Best moonshot:** *Kinetic courses* — ramps that move on wired motors and pistons, so a course is a machine with a rhythm. **Build first:** the mover and tests 1 to 3 on a single straight ramp.

## B. Uplink (competitive, round-based)

> **Dropped by the owner on 2026-12-21. Do not build.** Kept for reference only.


Two crews, **Runners** and **Wardens**. Runners must install a transmitter at one of two relay sites and keep it running; Wardens stop the install or cut the transmitter. Players hit are "tagged out" until the next round. 5v5, playable from 1v1. Owner P (`modes/uplink.gd`, helpers `modes/p_uplink_*`), weapon fields by owner N.

### B1. Match and round

| Item | Value |
|---|---|
| Win | first to 9 rounds; sides switch after round 8 |
| Overtime | at 8:8, sets of 4 rounds (switch after 2), first to 3 in a set; money reset to 10,000 |
| Buy time / round time | 15 s / 100 s |
| Install / transmitter timer | 3.5 s / 40 s |
| Cut | 7 s, or 4 s with a cutter kit |
| Warm-up | 60 s, free buying, respawn, moving aim targets at each spawn |
| Small teams | 1v1 and 2v2 use site A only; wired doors close the rest of the map |

Round ends: all of one crew tagged out, time runs out (Wardens win), transmitter completes (Runners), transmitter cut (Wardens).

### B2. Guns

New fields in weapons.json (owner N): `price`, `reward`, `recoil` (list of pitch/yaw steps per shot), `spread_first`, `spread_move`, `falloff`, `armor_ratio`, `pen`.

- **Recoil is a fixed pattern per weapon**, the same every spray, plus a small random spread. View kick follows the pattern and recovers in 0.35 s after firing stops.
- **First shot** from a standing stop is exact to `spread_first` (rifle 0.08 degrees, marksman 0.02 scoped).
- **Movement inaccuracy:** added spread = `spread_move * (speed / max_speed)^2`; zero below 34% of top speed. Jumping adds 8 degrees. Crouching multiplies total spread by 0.6.
- **Counter-strafing:** ground deceleration is 60 m/s2 while the opposite key is pressed (full stop in under 0.1 s).
- **Being hit slows** the target to 60% speed for 0.4 s.
- **Falloff:** damage x `falloff ^ (distance / 12 m)`. Head multiplier from the existing `head` field.
- **Armour:** vest absorbs half of body damage scaled by `armor_ratio`; the helmet does the same for the head.
- **Penetration:** a shot passes one block of glass (breaks it), planks (damage x0.45) or brick (x0.25, rifles and marksman only). Concrete and metal stop everything.
- The server derives each shot's spread from the shot sequence number and a per-round seed, so a client cannot remove spread.

| Item | Price | Kill reward |
|---|---|---|
| blaster (sidearm) | free | 300 |
| smg | 1,500 | 600 |
| shotgun | 1,800 | 900 |
| rifle | 2,900 | 300 |
| marksman | 4,750 | 100 |
| knife | free | 1,500 |
| vest / vest + helmet | 650 / 1,000 | |
| cutter kit (Wardens) | 400 | |

The launcher is not sold in this mode.

### B3. Economy

Start 800; cap 16,000. Round win 3,250. Loss 1,400, plus 500 for each consecutive loss, up to 3,400. Install: 300 to the installer, and 800 to each Runner if the round is still lost. Cut: 300. Money and unspent gear carry over if you were not tagged out.

**Buy menu:** B during buy time, at spawn. One screen, four columns, number keys, large tiles for touch, "same as last round", "drop for teammate".

### B4. Utility (two of each kind at most, four in total)

| Item | Price | Effect, using our systems |
|---|---|---|
| Foam wall | 300 | grows a 3 x 3 wall of foam blocks where it lands, for 14 s; blocks sight and movement; each block has 60 HP |
| Dazzler | 200 | 1.8 s of glare for anyone looking at it within 12 m (a dimmed screen with a ring, not white strobing; halved if facing away) |
| Heat tile | 500 | a 4 x 4 m floor patch does 40 damage per second for 6 s; foam on top of it melts |
| Echo | 50 | a throwable speaker prop that plays footsteps and shots for 10 s; it can be shot or picked up |
| Frag (existing grenade) | 300 | as now |

### B5. Sound

Running footsteps carry 18 m and differ by block type; walking (Shift) and crouching are silent. Install and cut are audible within 15 m; the transmitter's hum rises in pitch in its last 10 s.

### B6. Netcode and fairness

- Player snapshots at 30 Hz in this mode; interpolation delay 50 ms.
- Lag compensation: the server rewinds targets by the shooter's delay, at most 200 ms.
- **Stricter movement checks** than elsewhere: speed tolerance 1.05 instead of 1.25, acceleration and air-control bounds, a 3 m step limit reduced to 1 m.
- Enemy positions are not sent to a client when no line of sight has existed for 1 s and the enemy is over 25 m away or silent (guess; needs tuning against pop-in).
- **Honest limit:** with owner-authoritative movement, aim assistance cannot be prevented. This is competitive play for people who know each other; anything more needs server-authoritative movement in this mode.

### B7. Map: Depot

One compact three-lane map, about 70 x 60 m: Runner yard, Warden office, sites A (open loading bay) and B (enclosed store room), a middle lane with a plank door that can be shot through, one connector from middle to each site. Timings from spawn at run speed: Runners reach either site in 10 s, Wardens in 6 s; site to site through the Warden side in 8 s.

### B8. Metas expected (guesses)

Save, half-buy and full-buy rounds; foam walls to cross middle or cut off a corner; Heat tiles to delay a rush; a marksman on the plank door; Echo fakes; retakes with a shared cutter kit.

### B9. Tests (`tests/p_uplink_*`)

1. `rounds`: a scripted match reaches every round ending, the side switch and overtime.
2. `economy`: loss bonus sequence, caps, carry-over.
3. `recoil`: 30 shots reproduce the pattern exactly with the seed; a client-sent direction outside the allowed cone is rejected.
4. `accuracy`: spread at rest, moving, crouched and jumping matches the table.
5. `pen`: damage through glass, planks, brick, concrete.
6. `foam`: wall appears, blocks rays, expires, melts on a Heat tile.
7. `lagcomp`: a bot with 150 ms delay hits a strafing bot at the rate of a 0 ms bot within 5%.
8. `validator`: speed-hack and teleport bots are corrected.
9. `small`: 1v1 closes site B.

**Best moonshot:** *Breach charges* — each crew gets one charge per half that removes a 2 x 2 hole in a brick or plank wall for the rest of the round, so the map has a new line every round and resets after. **Build first:** the weapon fields, recoil and server-seeded spread, in a firing range with test 3 and 4.
