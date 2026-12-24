# Co-op survival: finished state

Last Stand, Barricade, Deadlands, Flood, and the undead they share.
Marks: **seen** (pictures of the beta 4 merge), **read** (in code), **run** (my own bot runs, 2026-12-23), **measured** (by earlier teams), **guess**. I did not play with a mouse, hear any sound, or see a round with several real people.

## 1. What it is for

Four modes in which friends hold out together. **Last Stand**: a bunker, round after round, how far do we get. **Barricade**: the one only we can do, a fort of loose props around a Beacon, with roles and a store. **Deadlands**: scavenge by day, hide by night, escape. **Flood**: build a raft before the sea comes, then sink the others (a contest between crews; alone, drones attack you). One person should get a full game out of each, two to four should tell a story afterwards, and nobody should need the rules explained. Barricade and Flood stand in the front row of the mode list, so they are what a newcomer judges us by.

## 2. Honest state today

**The shell is good.** Rule card, goal marks, gate marks, sea gauge, start, end and last-seconds cues exist and do not overlap in the layout test (measured). Five undead kinds with their own bodies, clips, wind-ups and three detail levels; they path round walls, chew through them, climb, and follow noise (read). **The rules under the shell have never been tuned by people**, and it shows in a few hard places.

| Mode | Works | Does not |
|---|---|---|
| **Last Stand** | opens fast (first zombies at 13 s), doors, wall guns, boosts, crate with its odds shown | **Health never comes back.** No regeneration, no bandage, no healing item; a round's end heals the dead to full but leaves the wounded as they are (read). In my run a bot ended round 4 with 4 health and began round 5 with 4: dying was the better choice. The red "POWER OFF" line stands on the screen from second 0, although the way there costs 1,500 points and you start with 500 (read, seen). The round 5 boss has 2,405 health however few you are: 96 body shots with the starting gun, which carries 60 rounds (read). |
| **Barricade** | gates announced while you build, equal pay for roles, repair, traps, boss, records | **Alone you mostly wait.** One bot at real speed: 135 s before wave 1, then waves of 26, 21, 26 and 28 s between breaks of 60 s. Of 416 s, 101 were fighting (24 %). There is no way to say "ready" (read). The first screen offers a role, a store of six tabs, a length vote, build points and a team pot at once (seen). Down and alone, you are told a teammate can revive you (read; Last Stand is already fixed). |
| **Deadlands** | the richest place, checklist says where parts are, noise draws the dead, three ways to win, day and night look good | 12 minutes of day in a 128 m valley. A group that knows the building types can leave before dusk and never meet the night, which is the mode (guess). Two clocks run on top of each other, for example "6:12" and "Night ends in 3:58" (seen; the test ran them at different speeds, a player sees 15:59 and 11:59). The night is very dark (seen) and the flashlight on K is not in the mode's hint line (read). Hunger and thirst were called chores at this scale by our own `MODES.md`. |
| **Flood** | the best looking of the four; sea gauge, amber line, words for cold, storm and drowning | Each crew sees 2:30 of building and up to 5:47 of flood. No crew bots, so one or two people never get the raft fight (read). Out early means watching for minutes. No picture shows a raft made by a player surviving a real round; the pictured round ends "Nobody afloat" with fake players who built nothing (seen). |
| **The undead** | readable wind-up before every hit, knock-back, stagger, horde of 200 allowed | Moans are tied to the frame rate: one per 240 frames, so every 2 s at 120 frames and every 8 s at 30, from a random zombie, near or far (read). Nothing tells you one is behind you. A crowd of 60 takes about 2 s to create (measured by the character team). |

**Is it balanced?** Not known. The balance test passes (four bots win 11 of 20, one bot 12 of 20, sixteen bots 9 of 20; run), but it is a calculation, not the game, and **every loss in it falls on wave 10**. In the real game my lone bot died in wave 4. That bot stands still and builds nothing, so it does not prove wave 4 is too hard; it proves that the calculation says nothing about waves 1 to 9. Two standing bots reached round 5 in Last Stand in 2:46.
**Is it fast enough on the server?** On this PC yes: 18 zombies cost 0.15 ms at the median and 0.76 ms at the 95th percentile per tick, with single spikes of 10 to 11 ms (run, a busy PC, tick rate raised). 64 and more were not measured in a real match.

**In the round now being built, not counted as missing:** "You lose" after a lost co-op game; Last Stand price tags clear of the HUD; Deadlands HUD gone after the end; players spread on the Rolling Fortress deck; no "Q spawn menu" tip where spawning is refused; cheaper night sky; hop speed.

**Against the best of the kind**
- *Left 4 Dead* is still the co-op benchmark in our own review study (97 % of all reviews positive). Valve names "structured unpredictability" and pacing in build-up, peak and rest as goals. [1] We have the rest, but it is a fixed number, not an answer to how the team is doing.
- *Killing Floor 2*: about a minute of shopping between waves; praised for gun feel, varied enemies and scares; the main complaint is repetition from map to map. [2][3] Our Barricade break is as long, but alone the wave before it lasted 21 to 28 s.
- *Call of Duty Zombies*: about 20 s between rounds; an added 30 s for farmers divided players. [4] Complaint about late rounds: only special weapons still kill. [5] Last Stand's 14 s fits. Our zombie health grows 12 % a round to 9 times.
- *7 Days to Die*: players argue most about whether the horde finds and digs through any base. [6] Our answer is fair and should be kept: they take the cheapest way, and a sealed base is announced and answered with brutes.
- *Deluge*, the flood game on s&box, is rated "Mixed" by 59 reviews: too few and too tight maps, choppy water, hard for newcomers, and you could win by sitting in the water. [7] Our cold water and storm already close that last hole.

## 3. FINISHED MEANS

All four modes:
1. **One person has a full game.** From Play to the first danger at most 60 s in Last Stand and 180 s in the others, and nothing tells a lone player to wait for a teammate. *Check:* timed solo run of each; text search for "teammate" with one player.
2. **Newcomers get it.** Three people who never played can say after one round what to do and why they lost, without help. *Check:* named testers, one question each.
3. **A good team wins sometimes.** In 10 real games with 2 to 4 people on normal rules, Barricade (5 waves) and Deadlands are won 4 to 7 times. *Check:* results written to a log.
4. **You hear them first.** A zombie within 8 m behind you is heard at least every 3 s, at any frame rate. *Check:* count of sound calls at 30 and 120 frames; owner with headphones.
5. **A full horde stays smooth.** 60 undead in view: no frame over 50 ms while they arrive, server tick under 4 ms at the 95th percentile with 64. *Check:* `c2_perf`, `NpcManager.perf()` in a real wave.

Last Stand:
6. **Living is never worse than dying.** Nobody starts a round below the health a revived teammate gets. *Check:* rule test, health before and after a break.
7. **A lone player and four players have the same kind of evening:** median round reached within 3 of each other, usually round 8 to 12, 15 to 25 minutes. *Check:* the same log; bots for the trend.

Barricade:
8. **At least half of a match is fighting,** from wave 1 to the end, alone and with four. *Check:* seconds in "wave" divided by all seconds after the build time, printed by the match test.
9. **The fort matters.** The same bots with a simple fort hold at least 3 waves longer than without. *Check:* two real-engine runs.

Deadlands:
10. **Most games see the night.** At least 7 of 10 real games reach dusk, and every group meets the horde or chooses to outrun it. *Check:* log of the end time.
11. **You can see at night with what you are told about.** Flashlight named at dusk; the path ahead readable. *Check:* picture at night with the flashlight on, owner's judgement.

Flood:
12. **Any sensible first raft floats.** A newcomer's raft of wood and barrels carries him to the storm stage, and two real crews exchange fire before the end. *Check:* three first-time builders; two-player session recorded.

## 4. The gap, in the order a player notices

| # | Work | Size | Files |
|---|---|---|---|
| 1 | Last Stand: heal everybody at a round's end, as Barricade does, and slow regeneration after some seconds without a hit | small | `modes/last_stand.gd`, `data/barricade_laststand.json` |
| 2 | Barricade: the break ends when everybody presses ready (reuse the team vote), and shorter default breaks alone (60 to about 25 s); print the share of fighting | small | `modes/barricade.gd`, `modes/z_ui.gd`, `data/barricade_tuning.json` |
| 3 | A real balance pass: bots that build a small fort and move, 10 full matches per size, then the numbers, then people. Boss health follows the number of players in Last Stand. The calculation is kept only for money | large | `tests/z_bots.gd`, `modes/z_sim.gd`, both data files, `modes/last_stand.gd` |
| 4 | Undead sound: moans by time and distance, nearest first, more from behind; own rhythm per kind | medium | `npc/npc_manager.gd`, `combat/n_sfx.gd` |
| 5 | Barricade first minute: one job at a time. Role is already chosen for you, so say "Build walls towards gate 1 and 4" first; store opens on the tab that fits | medium | `modes/z_ui.gd`, `modes/z_store.gd` |
| 6 | Last Stand: the first job is "Open the Hall door, 500". "POWER OFF" appears when somebody stands at a machine or the way is open | small | `modes/z_ls_ui.gd` |
| 7 | Deadlands: one clock; "K flashlight" in the hint line at dusk; shorter day (question in 6) | small | `modes/deadlands.gd`, `modes/y_hud.gd`, `modes/y_day_night.gd` |
| 8 | Barricade alone: "You are down" without the teammate | small | `modes/barricade.gd` |
| 9 | Hordes arrive without a hitch: build the bodies during the countdown, a few per frame. `UndeadBuild.warm` exists | medium | `npc/undead_build.gd`, `npc/npc_manager.gd` |
| 10 | Flood: a recorded two-crew session, then raft strength, storm and time out of play from what it shows | medium | `flood/flood_mode.gd`, `flood/flood_crews.gd` |
| 11 | A log line per finished survival game (mode, players, wave, minutes, fighting share), on the host's own PC only | small | `modes/z_records.gd` |

Rows 1, 2, 6, 7 and 8 are small and remove most of what a first evening would complain about.

## 5. Cut, hide or simplify (proposals; no mode goes without the owner's yes)

- **Barricade store: six tabs to four.** Ammo joins Weapons, Power-ups join Team. Chip, ranger, timer and button move behind a "Parts" line: few build circuits in 45 s.
- **Barricade: 5 waves as the default,** 10 as the choice. Drop the length vote for a lone player; ask in the host dialog.
- **Deadlands: hide hunger and thirst in the one-day game** and keep them for runs of several days. Food then simply heals.
- **Flood: take it out of the front row when one person is alone,** as long as there is only drone practice. It stays in the list.
- **Keep The Lights On and Rolling Fortress:** keep as end-of-round votes, no more work until the base modes are finished.
- **Do not add** kinds, guns, maps or a fifth survival mode. Five kinds and eleven guns are enough.

## 6. What only a person can judge

1. Owner, Last Stand alone to your third death: **"Did you die because of a mistake you could name, and did you want one more go?"**
2. Owner and one friend, Barricade 5 waves: **"When did you last look at the clock instead of the zombies?"**
3. Same evening: **"Was there one thing you built that saved you?"**
4. Owner, Deadlands: **"May the day be 7 minutes instead of 12, and may hunger go from the one-day game?"** (12 and 4 are lead defaults you have not confirmed.)
5. Two people, Flood: **"Did your first raft do what you expected, and was the fight worth the building?"**
6. Owner with headphones, eyes closed, a zombie walking up: **"Where is it, and is it a big one?"**
7. The first outside player: **"Which of the four would you show a friend who owns Garry's Mod?"**

## 7. Sources

Ours: `modes/last_stand.gd`, `barricade.gd`, `deadlands.gd`, `z_*.gd`, `y_*.gd`, `flood/`, `npc/`, `data/barricade_*.json`; `docs/BARRICADE.md`, `MODES.md`, `TODO.md`, `polish/next/surv.md`, `polish/next/hold.md`, `polish/AFTER_BETA_4.md`, `research/pop_reviews.md`; pictures in `P3int/scratch/gate/data`, `P3int/scratch/me`, `P2hold/deliver/hold`, `C2/deliver`. My runs (three, headless; logs and probe in `scratch/surv/`): balance test "survive"; Last Stand on Bunker, 2 bots; Barricade on Town, 1 bot, 10 waves; real numbers, engine sped up 4 and 6 times.

Web, 2026-12-23. "Extract" means I read only a search summary.
1. Valve, AI systems of Left 4 Dead: https://cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf (extract)
2. PC Gamer, Killing Floor 2: https://pcgamer.com/killing-floor-2-review (read, the page was cut short)
3. Killing Floor 2 trader time: https://www.gamesradar.com/killing-floor-2-on-ps4-is-a-grand-old-co-op-zombie-bashing-time and other reviews (extract of several, not certain which one gives the minute)
4. Dexerto, delay between rounds: https://www.dexerto.com/call-of-duty/black-ops-6-zombies-players-furious-after-devs-nerf-directed-mode-camo-farming-3021502/ (read; players were divided)
5. High rounds and special weapons: search on Call of Duty Zombies complaints (extract, single article not identified, weak)
6. 7 Days to Die forum: https://community.thefunpimps.com/threads/why-fixing-exploits-aka-digging-and-now-looping-zombies-is-a-good-thing.10532/page-4 (extract)
7. Deluge reviews: https://sbox.game/apetavern/deluge/reviews (extract; the page itself did not open)

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Corrected fact:** Last Stand does have healing. The tonic sets health to its 150 maximum when bought and tops its owner up at each round start. True is: without the tonic, health never comes back.
- **Do the round-end heal first and alone.** Regeneration inside a round is struck (a new rule, and it takes away the reason to buy the tonic).
- **Barricade:** the ready key for everybody; the break length stays (60 s alone is deliberate in the data). "Half the time is fighting" is a number in the log, not a finish line. New statement: when everybody is ready the next wave starts within 5 s.
- **The balance pass is split.** Early and small: the Last Stand boss follows the number of players (2,405 health in round 5 whatever the team). The round log line is wave 0. Bots that build are not planned.
- **Undead sound:** the nearest unseen one within 8 m is heard every 3 s, at most 4 moans at once, at 30 and 120 frames.
- **Deadlands:** time one direct walk to the escape before touching the day length. Statement: in logged games somebody is still alive in the valley at dusk.
- **Tiers:** Barricade is front row and is finished with people. Last Stand and Deadlands are second row: broken rules fixed, then "works, not proven with people". Flood is kept in the full list, out of votes, with no work until someone asks.
- "10 real games won 4 to 7 times" is not a condition for finished. Results go to the log.
