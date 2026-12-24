# Finished state: vehicles, machine parts and the three races

Covers: the 13 vehicles, wheels / control seat / lever / thrusters, Contraption Circuit, Downhill Dash, Relay Rally. Feature freeze: no new vehicle, track, mode or part is asked for.
Paths are under `game/` unless they start with `docs/`. Marks: **seen** = in a picture, **read** = in the code, **measured** = by my script (3 headless runs, 2026-12-23) or by the person named, **guess** = my opinion. "In the round" = being built now.

## 1. What it is and what it is for

Cars are the first big toy: one stands in the Yard, E gets you in, friends ride along. Machine parts let a player put wheels and a seat on a sofa and drive it; nobody has to start from nothing, because 30 working machines can be spawned and changed. The three races give that a goal: build in your pit bay for up to 150 s, then race. Circuit is laps against others, Downhill is the best of many short runs, Relay is one lap per team member. All three also work alone against a par time. The job: *a car that simply feels good, and a silly car of your own that can win.*

## 2. Honest state today

**The systems are complete. The driving is not yet good, and one of the two tracks has earth pillars standing in the road.**

Works well:
- Build, ready key, grid, lights, gates in order, splits, laps, late joiners, leavers, records, result: covered by tests that passed (circuit 37, downhill 38, relay 36 checks; `docs/polish/next/slip.md`).
- Reset to moving again: 0.22 s on the server, 0.93 s for a real client on one PC (measured by the race team; target was 2 s).
- Wheels turn and steer for everyone, engine has gears and load, the view swings smoothly behind the car (gate item 62 passes). The build card says what to do and with which keys (seen).
- Wheels on anything, seat, lever, 30 machines: each machine has a scripted proof (`tests/v1_zoo.sh`). As parts these are close to finished.

Does not work well, worst first:
1. **Pillars of earth stand in the Downhill road.** Seen: a cart stopped dead against one, 5 s into the run (`P2slip/deliver/rev/down/racedownhill_drive2.png`). I rebuilt the track arithmetic outside the game: 18 columns rise more than 1 m through the asphalt, the highest 4.8 m, at 95 to 121 m and 213 to 233 m from the start. At 121 m the widest free lane is 5.2 of 12 m. Cause (read): `RaceRibbon.bed` walks across the road in 1 m steps, which misses some cells on a diagonal; a missed cell keeps the hillside's height. A second kind of fault: low grass edges poke through banked bends on both tracks (63 cells on Gravel Ring, 4 of them 0.18 to 0.72 m high; seen as green slabs on the asphalt).
2. **Cars get stuck on the barrier.** My simple driver (slows for bends, backs up when stopped) never finished a lap in 45 s with cart, hatchback or truck, and got stuck 7 to 14 times per try; on Downhill no chassis passed the first gate that counts. It is a poor driver and problem 1 is part of it, so this is a warning, not a verdict on people. The motorcycle did one full-throttle lap in 30.7 s; the par is 50 s. In the reviewers' pictures the cart also sits against the wall at 1 to 2 km/h.
3. **"The car felt weird" (first outside player).** Likely reasons, to be tested one at a time:
   - *Wrong seat:* E took the seat nearest the crosshair, so you often sat as a passenger. **In the round** (`NX_play`: the first one in drives, R moves you to an empty wheel).
   - *Late answer when you are not the host:* the own car is not predicted. Keys go out 30 times a second, the server moves the car, snapshots come 20 times a second and are drawn 0.1 s late. Calculated: about 0.15 s plus the full ping before the car visibly answers. The host does not have this. Not measured yet.
   - *Hard launch, then nothing:* 0 to 50 km/h in 1.2 to 1.5 s, then flat out at 60 (measured). The data says top speeds of 79 to 119 km/h, but a drag term of half the speed per second stops them at 49 to 66 (measured on the track and calculated). The steering lock and engine sound are scaled to the speed that is never reached: the last gear is hardly heard, steering is lighter than planned.
   - *View:* behind the car, but it waits 0.9 s after any mouse movement before it follows into a bend.
4. **The announced place can be wrong.** Penalty seconds are added after the place is given. Measured: I crossed first with +9 s, was told "1st" and got 10 points; the result panel said the other player won. In Relay the winner is the first team home even when its printed time is longer (read).
5. **Relay is unfair with uneven teams.** Each runner drives one lap and the smaller team simply drives fewer: 3 against 2 is 3 laps against 2 (read). With two players it is one lap each and no baton.
6. **Relay is mostly waiting.** Everyone but one runner per team sits frozen in the pit lane for a minute per lap (read). The standings do not say who is ahead within a lap: the distance is multiplied by zero in `RaceRelay.order` (read).
7. **Building is not worth it except for one thing.** Parts add weight and no speed. Up to three thrusters push at 22 m/s2 each per unit of power, with no fuel, up to 1.6 times the listed top speed (read; my measuring run for this failed). So "contraption" probably means "hold F".
8. **Falling off is cheaper than asking for a reset.** Reset key +3 s, stuck or upside down +1.5 s (shown as "+1 s"), falling off 0 s (read).
9. **The four race chassis hardly differ** (top 61 / 60 / 50 / 65 km/h), and all four trucks have the same numbers. The truck is the worst choice in every race.
10. Small: "E Get out" stays on screen all race and getting out only brings you back 3 s later; several cars sent back to the same gate land on the same spot (read); Downhill gives no scoreboard points (read); "Nobody got down" has an empty line below it (seen); the round names the par time nowhere, so split colours are a riddle before the first lap.

### Compared with others

| | They | Us |
|---|---|---|
| Garry's Mod | On a high-ping server the wheel answers late; players blame ping first [1]. A popular newer vehicle base (Glide) is praised for a camera that is "actually good" and easy handling [2] | Same weakness for joiners. Everything runs without add-ons, which is our advantage |
| Trailmakers | Building and swapping parts is praised as nearly effortless. Physics "always feel just a bit off", too loose; racing is simple fun but basic [3] | Same risk exactly: the build side is ahead of the driving side |
| Trackmania | The restart button is called its biggest strength, driving is easy to pick up, default multiplayer has no collisions [4]. Badly placed checkpoints anger people [5] | Restart is as good. Our obstacle in the road is worse than a bad checkpoint |

## 3. FINISHED MEANS

| # | Statement | How checked | Today |
|---|---|---|---|
| 1 | **Tracks:** no terrain above the road surface anywhere on either track (tolerance 0.05 m) | New test: rays down on a 0.5 m grid of the road; pictures of every bend | not met: 18 cells over 1 m on Downhill, 4 over 0.15 m on the Ring |
| 2 | **Tracks:** a scripted careful driver finishes 10 of 10 laps and runs with each of the 4 chassis, never stuck longer than 2 s | New test, reports lap time and stuck time | not met: 1 finish in 12 tries, not all with the same driver |
| 3 | **All cars, joined player:** at 60 ms ping the own car visibly answers a key within 0.1 s; corrections under 0.3 m on open road | Net test like `np_car.sh`, key to first drawn movement | not met: about 0.21 s calculated |
| 4 | **All cars:** the listed top speed is reached within 10 %; 0 to 50 km/h takes 2 to 4 s for cars; braking from 54 km/h under 15 m | `tests/e_vehicle_physics.gd` extended, all 13 | partly: braking 7.5 to 13.3 m is fine, the rest not |
| 5 | **All cars:** E on an empty car always gives the wheel, from every side | `NX_play` `np_car.sh` | in the round now being built |
| 6 | **All cars:** 4 of 5 people drive a loop in the Yard without help and none calls it weird; the owner says yes | Watching test, question 1 below | unknown |
| 7 | **All races:** place, points, result panel and record always agree, penalties included | Unit test: first across with +9 s, both modes | not met (measured) |
| 8 | **All races:** the par lap is one a new player can reach on try 3; a good player beats it by 10 to 25 % | Times of 3 people per track | unknown; one scripted lap was 39 % under |
| 9 | **Circuit:** the best car without thrusters and the best with them are within 15 % per lap, and no chassis is slowest on both tracks | The driver of statement 2, 8 builds | unknown for builds; truck slowest today |
| 10 | **Downhill:** finish to next start in under 2 s, at least 5 runs in one round for a new player | `p2_race.gd` plus one person | partly: restart yes, run count blocked by the pillars |
| 11 | **Relay:** both teams drive the same number of laps with 2 to 12 players; the board shows who is ahead during a lap | `p2_relay.gd` with 3 against 2 and 1 against 1 | not met |
| 12 | **Machine parts:** all 30 machines pass on the released game, and a newcomer changes a wheel or seat and drives within 5 minutes | `v1_zoo.sh`, `w5_newcomer.sh`, one person | partly: scripts pass, no person yet |

## 4. The gap, in the order a player notices

| Work | Size | Files |
|---|---|---|
| A. Clear the road: fill every cell under the ribbon (half-metre steps or a distance test) and take the lowest corner of the slab in each cell; add the test of statement 1 | small | `race/race_ribbon.gd`, `race/race_map.gd`, `tests/` |
| B. Driving numbers: softer launch, real top speed, steering and gears scaled to it, a slide along barriers instead of a stop (less wall friction) | medium | `vehicles/vehicle_sim.gd`, `data/vehicles.json` (and `gen_vehicles.gd`), `race/race_ribbon.gd` |
| C. Own car answers at once for joined players. First step, small: measure it and shorten the 0.1 s for the own car only. Full step: run the same car model on the client and correct it | large | `vehicles/vehicle_manager.gd`, `vehicle_sim.gd`, `props/prop.gd` |
| D. View: follow sooner while steering (0.9 s to about 0.3 s), still yield to the mouse | small | `vehicles/vehicle_cam.gd` |
| E. Places from the time with penalties; one penalty rule: every return to the track costs the same, shown correctly | small | `race/race_mode.gd`, `race_relay.gd` |
| F. Relay: the smaller team's first runners drive again until laps are equal; live order within a lap | small | `race/race_relay.gd` |
| G. Worth of building: tune thrusters (short burst, then a pause, with the existing key), chassis numbers and part costs against the scripted driver | medium | `props/constraint_manager.gd` or a race rule, `data/vehicles.json`, `race/race_mode.gd` |
| H. Set par times from people; name the par on the grid ("Par 0:35") | small | `maps/race_ring.gd`, `maps/race_switchback.gd`, `race/race_client.gd` |
| I. Return to the track beside another car, not into it; hide "Get out" in a race; give Downhill its points; text for an empty result | small | `race/race_mode.gd`, `race_downhill.gd`, `ui/use_prompt.gd` |

Order: A first (an hour of play is wasted on that track until then), then B and D together with one person driving, then E and F, then C, then G and H last, because every number before them moves the lap times.
C is the only big item. It is worth it only if friends really join over the internet; ask question 2 before starting the full step.

## 5. Cut, hide or simplify (proposals; no mode goes without the owner's yes)

- **Relay Rally:** offer it only from 4 players on, or make it a "Teams" switch of Contraption Circuit. It uses the same track, cars and laps. Recommended: the switch.
- **Vehicle tab:** four trucks with identical numbers become one entry with a colour choice, or stay with a plain note that they only differ in colour. Same for the police car, taxi and sedan if B leaves them equal.
- **Downhill build time:** 100 s for a 40 s run is long; the ready key exists, so start with a drivable cart and 45 s.
- **Race hotbar:** nine slots at the start of building. Keep all, but put the cart that already drives first and select it.
- **Twist "Barrel rain" and "Slippery" in races:** leave out of the vote until statement 2 holds.
- Leave alone: machine parts, zoo machines, seats, headlights, engine sound, retry, build card. They need no more work than statement 12.

## 6. What only a person can judge

1. Friends, one at a time, no help: "Drive once round the Yard and park. What felt odd?" Then the same car as host and as a joined player.
2. Owner: "Join a friend's game over the internet and drive for two minutes. Does the car lag behind your hands enough that you would stop?"
3. Owner, after B: "Three settings of the same car, A, B, C. Which one do you want to keep driving?"
4. Two or more friends, Circuit: "Did you build something, and did it help you win? Would you play a second race?"
5. Four or more friends, Relay: "Was waiting in the pit fun or dull?" This decides section 5, first line.
6. The first outside player: "When you said the car felt weird: was it the seat, the steering, the camera or the delay?"

## 7. Sources

Read as a page: [1] https://steamcommunity.com/app/4000/discussions/1/364039531223076110 (2016 thread, few people); [3] https://www.cubed3.com/games/reviews/xbox-one/trailmakers ; [4] https://www.gamewatcher.com/reviews/trackmania-turbo-review/12553 ; [5] https://wccftech.com/review/trackmania-review/ (this one also finds the handling hard to learn); background on local answer and correction: https://en.wikipedia.org/wiki/Client-side_prediction .
Only a search summary (the page refused): [2] https://steamcommunity.com/sharedfiles/filedetails/comments/3389728250 . Pages were read through a summarising tool, so treat wording as approximate.
In the project: `docs/polish/next/slip.md`, `docs/POLISH_PLAN.md`, `docs/TODO.md` (playtest), `docs/DESIGN.md` under `game/`, pictures in `P3int/scratch/rev_modes_b/race` and `P2slip/deliver/rev/down`.
Own measurements: three headless runs (Ring twice, Switchback once), one scripted driver, busy PC; the three-thruster cart failed to run. The terrain check was a separate copy of the track arithmetic; its lengths (372 and 435 m) match the game's (375 and 435 m) and the first group of pillars (95 to 121 m) fits the place in the picture.

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **The Downhill road is cleared in wave 0,** with its test. It is small and the mode is unplayable without it.
- **Car feel: no three settings yet.** The wrong-seat fix is in the round. The first outside player drives that version and says what is still weird. Tune only then.
- **The speed statement is rewritten** to what a driver notices: the engine sound reaches its last gear on the Yard loop, and the car stays controllable at top speed over a 1 m bump and in every track bend. The listed top speed is shown on no screen; the data is corrected to the chosen feel, not the other way round.
- **Own car as a guest:** release A (step A1, in the round) sends the own car first, so the 0.21 s calculation is out of date. Measure again after the merge. Client prediction is hard (client copies are frozen bodies) and is an open exception, default no. Finished means: the owner drives two minutes as a guest and the delay does not bother him.
- **Missed fault, Relay record:** the total time is submitted whatever the number of runners, so one person's single lap becomes a record no team can beat. Drop the total record, keep fastest lap.
- **Relay Rally is in the kept tier:** in the full list, out of votes until someone asks. The Teams switch and the extra-lap system are struck as new.
- **The scripted driver is cut down** to the road test plus "touching a barrier at 30 km/h never stops the car for over 1 s". The 15 percent thruster goal becomes: a cart with parts beats the bare cart, and no single part decides every race, seen in one evening.
- **Added to the watching:** the driver view and sitting pose of each vehicle type, existing models only.
