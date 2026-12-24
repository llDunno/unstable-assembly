# Why the world feels dead, and the smallest cure

Written 2026-12-23 on branch `agent/plans` (beta 4 plus plans). Planning only: no game code was changed and nothing was run or measured.

Basis labels: **[code]** = I read it in the worktree for this version. **[checker]** = read or counted by a fact-finder or checker, not re-read by me. **[source]** = a page or PDF a fact-finder opened; I opened none and did no web search. **[guess]** = my judgement.

All paths are under `.tools/work/PLANS/`.

## 1. The answer in ten sentences

1. The playtest was almost certainly one session in the Yard and nothing else: the saves folder holds exactly one quick world, map `yard`, mode `sandbox`, named 17:27, last saved 17:34, 87 edits, 84 props [code: `q20261223_172753.quick` and `.props`]. An untouched visit elsewhere leaves no file, so a short look at another map cannot be ruled out.
2. In the Yard the player is the only living thing: no map spawns a person, creature or drone in a Sandbox world [code: `npcs.spawn` and `drones.spawn` are only called from round modes, the GM tool and a trailer take].
3. Nothing in the Yard moves or does anything until the player touches it: all five machines wait for a button [code: `game/maps/yard.gd`].
4. There is no background sound; `ambience.ogg` ships and nothing plays it [code: `game/audio/sfx.gd` MAP has no entry]. But the owner called the sound good, so this is support, not the cause.
5. The owner's words were "needs more people", so the cure is people, in the Yard, visible in the first two minutes. Everything else is judged by that test.
6. The smallest cure is a crew of four clearly-marked staff figures in the Yard, drawn by each client, costing the server nothing. This is new content and needs the owner's yes as an exception to the freeze.
7. It is built first as a throwaway trial of four standing figures and shown to the playtesters before anything else is built.
8. Second comes the same crew done properly: they react when shot at, aimed at or driven at, which is what stops them feeling like cardboard.
9. Third come two small supports: one or two machines that already run when you arrive, and the quiet ambience if the owner likes the file.
10. Real people remain the true cure; the friend offer already decided in `docs/finish/first_minutes.md` (once, after the third task) is the route to them. Round bots are out of this plan.

## 2. Causes, in order of weight

| # | Cause | Basis |
|---|---|---|
| 1 | Nobody is there: no figures of any kind in the Yard, Meadow or Town in Sandbox | code |
| 2 | Nothing runs unattended in the Yard: door, catapult, lamp counter, ramp car and range all wait for the player | code (`yard.gd` `initial_props`, `populate`) |
| 3 | Stillness: apart from the player's own doing, only clouds, nearby grass and water move | checker (`game/gfx/sky.gdshader`, `grass_detail.gd`, `water.gdshader`) |
| 4 | Silence between the player's own sounds | code; ranked low because the owner said sound is good |
| 5 | The one offer in those seven minutes led away from people: at 6:00 the guide built a board offering a solo Sky Stack run; the friend offer comes at 9:00, after they had left | code (`game/maps/yard_guide.gd` `TIP_SKYSTACK := 360`, `TIP_HOST := 540`); the save contains the board's small cube, so the 6:00 offer was shown [inference] |

Corrections to the earlier draft:
- "Wide empty floors" is struck as a cause. The toys stand 4 to 9 m in front of the spawn on purpose (a car, a ten-box stack, six skittles with a pumpkin, a wall of 24 boxes), and the next zone is the marked BUILD HERE pad, which is kept empty [code: `yard.gd` `TOYS_Z`, `PAD`]. This is a finished, tested layout.
- "Nothing runs by itself" is true for the Yard, Meadow and Town only. The Machine Zoo is a Sandbox map with machines that run unattended (blinker: "A timer pulses..."; traffic light: one chip, three lamps) [code: `game/zoo/zoo_machines.gd`]. It is the source for ready-made running things, not a cure: it has no people either.
- Which second world Play opens, the mode menu, Town and Slipstream were not part of this session and are not part of the cure.

## 3. The cure: three things, all in the Yard

### Step 1. Crew trial (throwaway, 1 to 2 days [guess])

Four standing figures, client-drawn, no reactions except: turn the head and wave once when a player comes within about 4 m. A tag over each. No setting, no polish. The only purpose is the playtesters' answer to "Does it still feel dead?" before real work is spent.

Spots, from the constants in `yard.gd` [code for the coordinates of what is there; the choice is a guess and must be checked in a screenshot from the spawn at (64, 62) looking north, and against `tests/pl1d_dress.gd`]:

| # | Where (x, z) | Pose (existing emote) | Why here |
|---|---|---|---|
| 1 | Shed's east corner, about (50.5, 50.5), beside the planter at (48, 50.6) | Fold arms | About 14 m from the spawn, ahead and left in the first view; 9 m from the puzzle door at x 41, 10 m from the lessons board at (49, 61) |
| 2 | North fence, inside, about (61, 36.8) | Lean on a rail, at the fence | Straight ahead, 25 m; west of the welcome sign (x 64.5 to 72.5) so the sign does not hide it |
| 3 | North fence, about (74, 36.8) and (75.2, 37) | Two figures, Talk | A pair reads as company; 12 m from the catapult button at (77, 52.5), north of its firing line (z 49 to 50, eastward) |
| later | West fence about (31.5, 62); outside the east hedge on the grass | Phone call; Sit on the ground | Spare spots for the full version |

Kept free: the BUILD HERE pad (x 54 to 70, z 70 to 82), the toy rectangle (x 54.5 to 74.5, z 52.5 to 59.5), the spawn ring, the shed door, the catapult line, the ramp and its landing (x 86 to 96, z 70 to 78), the range and everything south of its plate (bullets fly there), and the two benches at (56, 66) and (72, 66), which sit beside the middle of the plaza and at the edge of the pad.

Poses: only ones that exist [code: `game/humans/emotes.gd`]: Fold arms, Talk, Phone call, Lean on a rail, Wave, Sit on the ground (drops the body 0.43 m; there is no bench-sitting clip, so nobody sits on a bench). There is no site hut in the Yard; the earlier draft was wrong.

### Step 2. The crew done properly (4 to 6 days [guess])

Only if the trial answer was "better". Sandbox, Yard only, never in rounds.

**What they do when a child tests them** (all decided on the client from things every client already knows: positions of players and vehicles, and the sounds it plays; `Sfx.play` already reports every sound to `SoundTable.heard` on clients [checker: `game/docs/DESIGN.md:528`]):
- A shot or blast nearby: they duck, or jog a few metres to the fence, and return after some seconds.
- A weapon aimed at one from close by: raised hands and the "No / shrug" clip.
- A car coming at them: they step or jump aside. Fading out is the last resort only (a block, prop or parked car on the spot; then the figure uses a spare spot).
- A horn: they look. A player within 4 m: head turn and one wave.
- No damage, no death, no score, no drops, no speech, no chat. They cannot be grabbed, welded or pushed; players, bullets and props pass through them (no collision, so they never block building or physics).

**How they are marked as staff, not players:**
- One fixed uniform for all of them. Note: the hi-vis vest is a garment players can wear and "Site foreman" is one of the eight player looks [code: `garments.json` `out_hivis`, `presets.json`], so the vest alone is not enough. The uniform must be a combination no default look has, readable from 30 m; whether a player-proof piece exists is unknown.
- A tag "Yard crew" shown from the same distance as player name plates, in a clearly different style (a board, not a name).
- Never in the player list, scoreboard, chat or server count. They never run, jump or use tools.
- Fallback if anyone takes them for players: a robot crew.

**Weak PCs:**
- Two costs. Script (pose and animation): about 0.03 ms per figure on the development PC, from 0.45 ms for 16 characters [code: `game/docs/DESIGN.md` "Cost"; that test had 6 near, 6 mid, 4 far]. Drawing: **unmeasured**. A near body may have up to 20,000 triangles and several materials [code: `human_char.gd` `BUDGET := [20000, 5000, 1300]`], plus shadows; `docs/plans/WEAK_PCS.md` (A12, B7) already lists draw calls and near bodies as suspects.
- Building a body may hitch: 60 undead take about 2 s to create [checker: WEAK_PCS.md B7], so roughly 30 ms each (derived; a different builder).
- Rules for the first version: 4 figures; mid or far mesh beyond about 6 m; no shadow on Low; one figure built per frame during the loading screen; all share two or three looks.
- Low keeps 2 to 3 figures (far mesh, slow animation, no shadow). Safe start and the old-graphics renderer force level 0 [code: `game/gfx/quality.gd`], so "none on Low" would remove the cure for exactly the weak PCs. Zero is a separate setting, "Yard crew: on / off".
- Measure frame time with 0, 4 and 8 figures on Low before going above 4.

**With friends present:** same 4 up to three players, 2 from four players on [guess]. Counts change only when nobody is looking at the figure that leaves. No walkers in this version, so no shared clock is needed and every player sees figures at the same spots; reactions may differ slightly between players.

**Saved worlds:** the crew and the ambience are drawn by the client, so they also appear in the owner's existing saved Yard. This is a reason to do them first.

### Step 3. Things that run, and the ambience (1 to 2 days [guess])

- **Lamp counter counts by itself.** Add one timer gadget wired to a new "Tick" input of the existing counter chip; it counts every couple of seconds until someone presses Add or Reset, then it is theirs [code: `yard.gd` `COUNTER_CODE` has only Add and Reset today; `gadget_timer` exists in the zoo blinker]. Lamps and the pixel screen then change on arrival. Honest limit: the counter is at (46, 80), behind and to the left of a player who spawns facing north.
- **One ready zoo machine in the first view:** the traffic light (table, chip, three lamps) at about (52, 52), next to crew figure 1, who then looks like its minder [guess at the spot].
- **Cost:** about 6 props added (1 timer; table, chip, 3 lamps), all frozen, 0 awake bodies; a few lamp changes per second for the server [guess]. No sleep or reset logic.
- **New worlds only.** Props are saved with the world, while signs, fences and decor are rebuilt from `yard.gd` on every start [code: `yard_guide.gd` comment in `_build_board`, `connect/world_keep.gd` header, `yard.gd` `build_decor`; that Continue does not re-spawn map props is a checker's reading]. The owner's saved Yard will not get these machines: press New world for the test, not Continue. Check with an old save (`tests/p2y_continue.gd`) and that `tests/p2y_first10.gd` still passes.
- **Ambience,** following `docs/finish/look_sound_maps.md` (line 118): the owner listens to `game/assets/sounds/ambience.ogg` (one 63 s file); it is then played quietly outdoors through the existing effects slider, or deleted. No new slider, no new bus. One question: "Would you leave this on for an hour?" Other beds exist only as candidates: `docs/audio_catalogue.json` has 58 entries of kind `ambience_loop` [code], each needing a licence check and a download the owner must allow. Expect little effect on "dead" from this alone.

### Already decided elsewhere, and it helps here

From `docs/finish/first_minutes.md` (line 83) and `docs/finish/README.md` (line 289): drop the Sky Stack offer at minute 6; give the friend offer once, after the third task (or at about 5 minutes, whichever comes first [checker's addition]); New world keeps opening the Yard. Today both offers share one screen and one button, and the second overwrites the first [code: `yard_guide.gd` `_tips`, `_pressed`], so one offer only, and never change what a button within reach does.

## 4. Costs

| Item | Server work | Frame time | Effort [guess] | Files |
|---|---|---|---|---|
| 1 Crew trial | none | 4 bodies; drawing unmeasured | 1 to 2 days | one new client-only file beside `game/humans/human_char.gd`; a spot list |
| 2 Crew proper | none | script about 0.1 to 0.15 ms for 4 on the development PC [derived]; drawing unmeasured; about 30 ms build hitch each unless spread | 4 to 6 days | the same file; spot constants in `game/maps/yard.gd`; `game/gfx/quality.gd`; one line in settings |
| 3a Running machines | about 6 frozen props, a few lamp changes per second | negligible | 0.5 to 1 day | `game/maps/yard.gd` |
| 3b Ambience | none | one looping voice | 0.5 day after the owner listened | `game/audio/sfx.gd` |

World budget for comparison: the Yard starts with about 84 props of 400 [code: the save].

## 5. Order and the question after each step

1. **Crew trial.** Play a New world or Continue (both show it). Ask the playtesters: "Does it still feel dead?" If the answer is "no different", stop and rethink before step 2.
2. **Crew proper.** Ask: "What happened when you shot at one or drove at one?" and "Did they get in the way of building?" Then, with two or three real players present and before it ships for multiplayer: "Did you think any of them were real players?" That answer must be no.
3. **Running machines and ambience.** New world only. Ask: "What was moving when you arrived?" and, for the sound, "Would you leave this on for an hour?"

## 6. Only if it still feels dead (later, not now)

- **Town crew.** Standing figures only, no walkers, at spots checked against the placed props: Town already spawns up to about 226 loose props of the 400 limit, about 120 of them clutter on kerbs and pavements [checker's count from `town.gd`]. One car on the road nearest the spawn at (64, 64), not at the `vehicles` points on the outer roads about 50 m away. New worlds only.
- **Birds near the spawn** that sit on the shed or fence and fly up when approached. High flocks, chimney smoke and far-off sounds are dropped: a child will not notice them in seven minutes.
- **Town traffic lights cycling.** Client-side colour change.
- **Honest solo offers on the mode page** belong to the party and shooter finished states, not here.
- **Slipstream pace runner** is taken out. `s_auto.gd` is "for tests and demos" and `s_ghost.gd` replays recorded input logs as a translucent runner [code]; a shipped log per stage must be recorded, checked and re-recorded whenever movement or a course changes. Note it under Slipstream's finished state as a small new feature.
- **Round bots** are taken out and stay open in the to-do list. A lone Blaster Brawl player already gets drones [code: `brawl.gd` `supports_solo`], no round was played in this session, and weak bots would confirm "dead". The one finding to keep: bots must never be stored in `Game.players`, because the server announces that size as its player count (`game/connect/services.gd:299-301`) and refuses joins on it (`game/core/game.gd:172`) [code].

## 7. What not to do

- No bots or crew in the player list, server count or chat; no human-sounding names; nothing that passes for a real player.
- No server-run townsfolk: the existing NPC code is undead-only, and 200 walkers add about 5 KB/s per client [code: `docs/plans/NETWORKING.md` section 5].
- No shipping `tests/z_bots.gd`; it enters the real player list [checker].
- No moving the Yard's props or toys closer, and nothing placed in the middle of the plaza or on the pad.
- No Play-opens-Town; no second timed offer; no new volume slider. These contradict `docs/finish`.
- No free-roaming ghosts of past players in Sandbox, no timed rewards, streaks or "come back" messages.
- No crew with collision, none in firing lines, on the ramp landing or at the shed door.
- No crew that ignores being shot at.

## 8. Decisions for the owner

| # | Decision | My recommendation |
|---|---|---|
| 1 | Confirm in one line: was it the Yard the whole seven minutes? | The save file says yes. |
| 2 | Allow the Yard crew as an exception to the freeze: four client-drawn staff figures, one new client file, one on/off setting, no server work? | Yes. It is the only direct answer to "needs more people" short of real people. |
| 3 | Allow about six extra props in new Yards (a timer on the counter, one traffic-light table)? | Yes, small; it is new map content, so I name it. |
| 4 | Human staff or robot crew? | Human staff in one fixed uniform with a "Yard crew" tag; robots only if someone mistakes them for players. |
| 5 | Listen to `ambience.ogg`: keep or delete? | Your ears decide. Played on the effects slider if kept. |
| 6 | Round bots? | Not now. Left in the to-do list. |

## 9. Sources and unknowns

**Sources opened by the fact-finders, not re-opened by me:**
- Valve, AI systems of Left 4 Dead: https://cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf
- Bungie, The Illusion of Intelligence: https://www.jmeiners.com/shamans/papers/ai/the_illusion_of_intelligence.pdf
- Lambda Players thread (company praised, hostility disliked): https://steamcommunity.com/app/4000/discussions/5/4039228831367148690
- Roblox developer advice (bots as set dressing; empty servers lose visitors): https://devforum.roblox.com/t/worried-my-multiplayer-game-wont-have-enough-players-at-launch/4807146 and https://devforum.roblox.com/t/how-to-build-an-initial-fanbase-for-a-multiplayer-dependent-game-stuck-at-zero-players/4779143
- Kotaku on game crowds (reactions matter more than numbers): https://kotaku.com/the-problem-with-video-game-crowds-1741525315
- Search summaries only (weaker): https://www.pcgamer.com/games/fps/games-that-try-to-sneak-bots-into-multiplayer-matches-are-automatically-trash/ , https://docs.godotengine.org/en/latest/tutorials/performance/using_multimesh.html

This is anecdote and practitioner talk; no controlled study of small-group emptiness was found.

**Unknowns:**
- Whether four figures change the playtesters' verdict at all. That is what the trial is for.
- Whether he meant standing figures or people to play with; if the second, only real friends (the friend offer) answer it.
- Drawing cost and build hitch of the figures on a weak PC.
- Whether the chosen spots are visible from the spawn (the hedge, the welcome sign and the toys may hide them) and clear of decor; not checked in a picture.
- Whether a uniform piece exists that players cannot wear.
- The licence, sound and loop seam of `ambience.ogg`.
- Whether the chip can take a timer tick as described without disturbing `tests/p2y_first10.gd`; whether the zoo's table and lamps are frozen props (assumed).
- That Continue never re-spawns map props: read by a checker, not by me.
- The Town prop count (a checker's count).
- All effort figures and predicted effects are judgement until played.
