# Fighting modes: finished state

Blaster Brawl, Gun Game, King of the Hill, Last Zone, Fort Wars. Written 2026-12-23 on `agent/finish` (beta 4 plus plans).
Labels: **[seen]** picture I looked at, **[measured]** my own run, **[code]** read, **[others]** measured by another team, **[guess]**.
My run: one headless process with real maps and pretended players, `scratch/fin_look/probe.gd` and `probe.log`. No match with real people was watched.

## 1. What it is for

Five short fights for 2 to 16 friends who are already in the game and want a round now. Brawl is the plain one, Gun Game the silly one, King of the Hill the
one about a place, Last Zone the one with nerves, Fort Wars the one only this game can really do: build, then wreck. The shared promise is that a newcomer
knows what to do in ten seconds, dies for a reason they can see, and is back in the fight at once. They are not the showcase and need not beat a real shooter.

## 2. Honest state today

**Good, leave alone.** Rules in one sentence, countdown, start word, last ten seconds, win and lose chip and result all have sight and sound, and nothing overlaps at
75 to 150 % [others: gate items 75, 91, 92]. Goals carry shapes, not only colours [seen]. The Arena is clean daylight now [seen]. Every gun answers in 1 frame, launcher and grenade effect in 2 [others].
Each mode has solo practice and full-round tests that pass [others]. Gun Game picks far spawns with protection.

**The faults are in the rules, not the screen.** The polish waves changed drawing and text and kept "rules, times, damage and scores exactly as they were" (docs/polish/next/arena.md).

| Mode | What a player meets |
|---|---|
| King of the Hill | **From 4 players you can shoot your own teammates**: a 25 hit took a teammate to 75 [measured]. **One holder wins in 50 s, the hill moves every 60 s** [measured], so a match can end before the hill ever moves. Winning on time 40 to 10 says "Held the hill to 100 points" [measured]. |
| Blaster Brawl | **Spawns are random**: with 3 enemies near spawn points on Arena the nearest was 1.6 m away at worst, 6.7 m in the worst tenth, and an enemy was in view in 83 % of respawns [measured; enemies were placed near spawn points, so this is a harsh case]. No protection [code]. Gun Game's picker in the same setting: worst 22.8 m, 47 % in view. **The repeater is kept after death for the whole round** [measured], so after a minute everyone has one and the pickups mean nothing. |
| Gun Game | The most finished. 10 rungs, one kill each, bat then knife last, lead mark, help for whoever is behind [code]. A knife kill needs 3 hits (45 damage) on a full-health player with a gun: the known sore spot of the genre. |
| Fort Wars | Best idea, weakest balance. 40 core health, 1 per blaster hit, at most 4 a second [code]: about 11 s of fire from one player. From **234 of 371 ground spots** around an unguarded Arena core you see it (Harbour 117 of 335) [measured]. One barrel 2.2 m away takes 11, so four end it [measured]; everyone may spawn barrels 12 m away during the fight [code]. The build phase is 3 min, with a hard teleport back at the middle line. A 2-player match ends when one leaves. |
| Last Zone | Complete and long: drop, loot, five stages, supply drops, one comeback each, about 6 to 7 min. "Basic is fine" was already decided. Loot lies as **flat black icon cards** [seen]. "[E] pick up" is drawn across the vote panel [seen]. Solo "raiders" are undead walkers [code]. An early death can still mean minutes of watching; no comeback from zone 3 on. One map. |
| All five | You are never told **who killed you and with what** except in a small corner line [code: no other text found]. No assists. Four of five have **no magazine and no reload** [code], so the reload work of the gun team is only met in Last Zone. After a round the vote puts the front-row modes first: after Last Zone it offered two racing or surf modes and the rematch, no other fight [seen, code]. |

In the round now being built: Last Zone HUD goes away at the end, spawn-menu tips no longer show where spawning is refused, hop speed as a host rule (off in these modes). None of it touches the faults above.

## 3. FINISHED MEANS

All five:
1. In no team mode can a player hurt a teammate. *Test: `can_damage` for two of one team in every team mode is false, then the real `combat.damage` leaves 100.*
2. In every respawn mode nobody reappears within 15 m of a living enemy when a farther free spot exists, and is safe for 1.5 s or until they fire. *Test: 300 respawns per map and mode with 2, 4 and 8 players; least distance, share in view under 50 %.*
3. When you die, one line says who and with what, until you respawn. *Picture per mode; test that the name is the attacker's.*
4. The result text is true for every way a round can end. *Test: table of endings per mode (target, time, draw, left, solo).*
5. A newcomer who sees only the screen says the goal within 10 s. *Person: one new player per mode.*

Per mode:
6. **Brawl:** a pickup is worth a detour in minute 4 as in minute 1: the repeater is lost on death. *Test.*
7. **King of the Hill:** no match can end on the first hill, and a held hill never moves away unearned in the last seconds without warning. *Test: one unbroken holder sees at least 2 hills; bot match length 3 to 5 min.*
8. **Gun Game:** the last rung is reached in most matches and does not drag. *Numbers from 5 real matches: won by knife in at least 3; time from rung 10 to the win under 60 s, median.*
9. **Fort Wars:** an unguarded core lasts at least 30 s against one attacker, no single trick (blaster from afar, barrels) ends it under 20 s, and at least 3 of 5 real matches end by core, not clock. *Test for the first two, count for the third.*
10. **Fort Wars:** a newcomer has something standing in front of the core when the fight starts. *Person, or count of own blocks near the core at 3:00.*
11. **Last Zone:** loot is recognisable as the thing itself at 8 m, and nothing is drawn over the vote panel. *Pictures.*
12. **Last Zone:** with 3 to 6 players nobody watches longer than 2 min on median. *Number from 5 real matches; feeling: person.*

Today: 1 no, 2 only Gun Game, King of the Hill close (far spawns, no protection), 3 no, 4 partly, 5 unknown, 6 no, 7 no, 8 unknown, 9 no, 10 unknown, 11 no, 12 unknown.

## 4. The gap, most noticed first

Size: S under half a day, M about a day, L several days of one worker.

| # | Work | Size | Files |
|---|---|---|---|
| 1 | King of the Hill: no harm to teammates (host option stays possible) | S | `game/modes/king_hill.gd` |
| 2 | One respawn rule for Brawl, King of the Hill and Gun Game: far spawn plus 1.5 s protection, moved from Gun Game to the shared base; Fort Wars keeps team spawns, gets the protection | M | `round_mode.gd`, `p_util.gd`, `brawl.gd`, `king_hill.gd`, `gun_game.gd`, `fort_wars.gd` |
| 3 | King of the Hill pacing. Proposal: 1 point a second and 100 to win, or a cap of 40 points per hill. Try both with bots, pick by number 7 | S | `king_hill.gd`, `game/data/mode_rules.json` |
| 4 | "Ada, Field Rifle" line on death, from what the kill feed already knows; hidden where the mode hides the killer | S | `game/ui/hud.gd`, `game/player/player_manager.gd` |
| 5 | Brawl: repeater lost on death | S | `brawl.gd` |
| 6 | Fort Wars balance: core health and hit rate as two numbers, blaster damage only inside about 25 m, barrel damage to the core capped per blast, no explosive props spawned in the fight. Then five played matches | M | `fort_wars.gd`, `rv_swap.gd` |
| 7 | True result texts (time win in King of the Hill; the other endings checked) | S | `king_hill.gd`, all five |
| 8 | Last Zone: world models instead of icon cards on the ground (the gun models exist); no use prompt after the end | M | `game/items/item_manager.gd`, `game/ui/use_prompt.gd` |
| 9 | Vote: one of the three offers is a mode of the same family | S | `game/ui/mode_rules.gd`, `round_mode.gd` |
| 10 | Last Zone length for small groups: with fewer than 8 players start at zone 2 and shorten the waits (existing table) | S | `last_zone.gd` |
| 11 | Gun Game: watch rung 9 and 10 in real matches; if they drag, one knife hit kills on rung 10 | S | `gun_game.gd` |
| 12 | Tests for statements 1, 2, 4, 6, 7, 9; the probe is a start | M | `game/tests/` |

Items 1, 3, 5 and 7 are a few lines each and remove most of what feels broken. Do them first, together.

## 5. Cut, hide or simplify (proposals, nothing removed without the owner's yes)

- **Keep all five.** Each has a different reason to exist once the faults are gone.
- **Show them as one family** ("Fights") in the host list instead of five equal entries among 22. No rule changes.
- **Hide the variants until the base mode is right.** Rungs, Grows, Rearranges, Swap Sides and The Ground Leaves double what must be tuned. Offer them from the host options, not in the vote. Exception to consider: Swap Sides, the fairest form of Fort Wars.
- **Fewer twists in the vote for these modes** (9 to 12 each in Brawl, King of the Hill and Gun Game; one-hit plus random spawns is the worst pair until item 2 is done).
- **King of the Hill loadout:** seven items for a mode about standing somewhere. Drop two of the three block kinds and the Remover.
- **Solo:** call it practice and stop there. Rename "raiders" to what they are. No bots in this freeze.
- **Leave out on purpose:** magazines and reload in the four quick modes. Never running dry suits them and newcomers. Decide it once and write it down.

## 6. What only a person can judge

1. Owner and friends, 4 or more, King of the Hill after items 1 to 3: *"Did you fight over at least two hills, and did the end feel earned?"*
2. Same group, Fort Wars, three matches: *"Did your fort matter, or would the match have gone the same without it?"*
3. Same: *"Is three minutes of building too long, right or too short?"*
4. Gun Game: *"Were the bat and the knife the funny end or the annoying end?"*
5. Last Zone, 3 to 6 players: *"After you were out, did you want to watch, or did you want to leave?"*
6. A new player, any mode, after the first death: *"What killed you, and what will you do differently?"*
7. Owner: *"Should friendly fire be off everywhere, or a host switch that starts off?"* and *"May the variants leave the vote until the base modes are right?"*

## 7. Sources

Own: `game/modes/` (brawl, gun_game, king_hill, last_zone, fort_wars, round_mode, p_util, rv_*), `game/data/weapons.json`, docs/MODES.md, docs/polish/next/arena.md and surv.md, docs/polish/AFTER_BETA_4.md, the gate report of P3int.
Pictures: `P2arena/deliver/arena/best`, `P2surv/deliver/surv/a`, `NX_minor_b/scratch/surv_out` (all staged with pretended players, some older than beta 4).

Web (read through a page reader, not in the original layout):
- Halo Infinite, King of the Hill: a fixed timer robbed players who had just taken the hill; the hill now moves when it is won, no progress while contested. https://www.halowaypoint.com/news/season-2-modes-preview
- Gun Game in Black Ops Cold War: players call the weak melee end "unbearable" (two punches to kill, no surprise). https://www.charlieintel.com/black-ops-cold-war/cold-war-players-call-for-major-changes-to-unbearable-gun-game-mode-86819/
- Quake Live: its makers named strength at spawn, movement and item control as the walls for newcomers. https://www.pcgamer.com/uk/quake-live-makes-newbie-friendly-changes-in-latest-update-people-get-mad

Web (search summary only, page not read):
- Fortnite Reload: small map, return after 30 to 40 s while a squadmate lives; praised for pace, criticised as too hard for casual players. https://dexerto.com/fortnite/fortnite-players-are-loving-reload-mode-but-theres-a-catch-2792458
- Counter-Strike Arms Race: about two kills per gun, first golden knife kill wins; sources disagree on details. https://bo3.gg/articles/how-to-play-arms-race-in-cs2
- Fort Wars type modes: I found rules (build only on your side, no build tools in the war phase in Build2CTF) but no player reviews about pacing, so section 3 numbers for Fort Wars are my judgement. https://github.com/marcsello/b2ctf

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Missed fault, Fort Wars:** the core cannot be damaged by hand at all. The mode promises 2 health per hand break, but core blocks are marked hidden and the world refuses hidden blocks before it asks the mode. The attacker who reaches the core reads "That cannot be broken by hand". Either it works and is the best way, or the dead rule goes and the objective names the blaster.
- **King of the Hill is decided:** at most 40 points from one hill, 100 to win. Statement: no match ends before the third hill. "Try both" is dropped.
- **Fort Wars core, one statement:** no single player ends an unguarded core in under 30 s by any means. The 25 m blaster limit is out as an invisible rule. Core against clock is measured, not pass or fail.
- **Spawn rule lives here only** (struck from guns): far spawn first, then look again before adding protection.
- **Struck as new:** Last Zone starting at zone 2. The vote offering a mode of the same family goes to the round frame's owner as a request.
- **Tiers:** Gun Game and Blaster Brawl are front row, finished with people. King of the Hill and Last Zone are second row. Fort Wars is kept in the full list, out of votes; only the hand-damage fault is planned.
- "5 real matches" per mode is not a condition for finished.
