# Moving and the body: finished state

Written 2026-12-23 on branch `agent/finish` (beta 4). Marks: **seen** (my own headless runs or a picture I looked at), **code** (read), **measured** (another team's test or the gate report), **guess**.
My three runs: `scratch/mv/probe.gd`, `probe2.gd`, `probe3.gd` (not in git; listen host, empty map, no network delay). I looked at pictures, not at a film, and nobody has *felt* anything here except the first outside player.

## 1. What it is and what it is for

The body is how a player is in the world: walk 5 m/s, sprint 8, crouch 2.5, jump 1.36 m high, fly 14 (28 fast), swim, climb ladders and ropes, pull up onto ledges, sit, lie, ride, 15 emotes, first and third person, being hurt, dying and coming back. It must be learned in ten seconds by somebody from Roblox or Minecraft and then never be thought about again. In the Sandbox it carries you across piles of things you made; in the rounds it must be exact; for friends it is the figure they look at.

## 2. Honest state today

**Finished or very near it. Leave alone.**
- Walking, sprinting and stopping on flat ground; early and late jump presses count (0.1 s each way, measured). The first outside player: "fine".
- First-person camera: never moves by itself except a small dip on hard landings, and that has a switch (measured, 0.00 cm).
- Shake, view kick, reduced motion, hold or toggle for crouch and sprint (measured, code).
- Entering and leaving flight, with speed kept and a short glide (measured, 0 corrections).
- Other people's bodies: held things point where they aim, feet hardly slide, starts and hits show in 1 to 2 frames (measured). Walk, strafe, jump, hit, swim and fly look good on the picture strips (seen).
- Steps by ground for everybody, silent crouch, landing sounds (measured).
- "No room to stand up" is said once and the body rises by itself later (measured).

**Not finished.**
1. **Anything between 13 and 50 cm high stops you dead.** I walked and sprinted against boards: up to 12 cm you pass, from 15 cm you stop (seen). There is no step-up in the code. 179 of the 750 props are 13 to 50 cm high (seen, counted by height: planks, stools, pillows, floor tiles, road pieces, low tables). In a game about debris and loose things this is the most frequent small annoyance. Source games step up about 18 units, roughly 45 cm [1]; Minecraft 0.6 of a block [2].
2. **Holding jump up a stair of blocks makes the server pull you back.** Eight one-block steps with jump held: 3 of 6 climbs were corrected ("fly: 1.88 m above the ground contact, allowed 1.80"), with no network delay (seen). It cost about 0.4 s each time. Cause (code, very likely): the state goes out every second tick, a landing with an instant new jump lasts one tick, so the server misses the landing and adds two jumps together. Hop speed (in the round now being built) teaches everybody to hold jump, and its network test does not climb.
3. **In third person your own head is on the crosshair.** The camera sits exactly behind the eyes (code: no sideways offset). Pictures `rev_third_hold.png` and `ann2_41_rejoined_third_person.png`: the crosshair is on the neck or head, and a prop held with the physgun is half hidden behind it (seen). So third person is for looking at yourself, not for playing, while many Roblox players will expect to play in it (guess).
4. **Pulling yourself up works on blocks only.** Jump held in front of a 2-block wall lifts you (seen, 0.2 s at the wall, 0.9 s from a run). The same key in front of a dumpster of 1.6 m gives only a jump; a plain solid of 1.6 or 2.0 m the same (seen). 74 props are 1.3 to 2.2 m high. A tap instead of a hold does nothing, and there is no catch in the air (seen). The player cannot know any of these rules.
5. **Others see you die standing in the air.** Killed at the top of a jump, my own body fell to the ground, while the position given to the others stayed at 1.35 m until the respawn (seen in numbers; not in a picture). Killed on a bridge or while falling it would hang where you were hit.
6. **Death is the same for a knife and a grenade.** One clip, turned by chance to one of four sides and played a little faster or slower (code). A blast that throws crates 20 m lets the victim sit down where he stood (picture `death_1.0s_after.png`, seen). In a physics game this is the flattest moment.
7. **A correction by the server is a hard cut.** 2 m in one frame, wanted: spread over at least 0.09 s (measured, gate 85, fails). Rare on a good line, unpleasant on a bad one.
8. Single-frame jumps of moving things by 0.5 to 1.1 m at 100 ms delay and 2 % loss are known and not understood (docs/TODO.md).
9. **Crouching does not hold you at an edge** (seen: fell). Minecraft builders rely on that [2]. A 1.4 m crouch also fits under little that 1.8 m does not, as blocks are 1 m (code).
10. The third-person camera feels for walls with one thin ray (code), so corners can cut into the picture (guess; gate 61 waits for a person). The way back out is smooth.
11. Ropes: you hang and slide up and down, no swinging, and letting go drops all speed (code). The climb looks like the ladder one.
12. Ladder: hands reach the rungs, but at the top the body stands on the last rungs with arms in the air for a moment (`seq_climb_ladder_side.png`, seen).
13. Emotes: they work, end when you move, and others see them. 15 plus "Stop" in a grid on the full-stop key; nothing on the screen names the key outside the settings (code: only there). "Phone call", "Chop wood", "Lean on a rail" and "Cast a spell" need a thing that is not there.
14. The old small characters have one set of arm emotes, no real climb, no carrying strain (code). They are the second standard of the game.

In the round now being built (NX_play), not listed as missing: hop speed with a host rule, E in a car gives the wheel, passengers take the wheel with R, E uses the view of the moment, bigger Sky Stack pads, hats and "Try on".

**Compared.** *Garry's Mod*: steps over low things, and bodies become ragdolls; posing and changing ragdolls is a whole branch of its workshop [3]. *Minecraft*: 0.6 step, sneaking holds at edges, jump held climbs any stair; auto-jump exists beside it, and mods that replace it are popular enough to come up at once [4]. *Roblox*: a zoomable third person with a mouse-lock option, slope and jump as settings of the game maker [5]. *s&box*: a 2024 thread calls its movement slow and stiff beside the old engine [6]; I found no recent word on it. So nobody praises walking; they notice when it stops them. That is the measure here.

## 3. Finished means

| # | Statement | How checked | Today |
|---|---|---|---|
| F1 | Walking or sprinting passes everything up to 0.45 m without jumping and without a visible jerk of the camera; over 0.45 m it stops you | test: boards of 5 to 60 cm, frozen prop and block; camera rise at most 4 cm a frame | not met: 12 cm |
| F2 | A player who only plays normally is never corrected: 20 climbs of 8 steps with jump held (walk, sprint, hop on), plus ladders, ropes, ledges, lifts, truck beds, at 0 and at 150 ms with 2 % loss: 0 corrections | test | not met: 3 of 6 climbs, no delay |
| F3 | When a correction does come, it is spread over 0.1 to 0.4 s under 3 m | gate item 85 | not met |
| F4 | In third person nothing of the own body is within 3 % of the picture height of the crosshair, standing, crouching, looking 60 degrees up and down; a held crate of 1 m is at least 80 % visible; shots and tools hit what the crosshair shows | test on screen rectangles, 6 pictures | not met |
| F5 | The third-person camera never shows the inside of a wall or a head: walk along walls, corners, low rooms, in a car park | 200 random places in Town and Vault Row by test; a person looks at 12 pictures | unknown |
| F6 | Jump held lifts you onto any standing edge of 1.05 to 2.2 m, block or prop that is frozen or heavier than 200 kg, from standing or from a run, in under 1 s | test with 10 props and blocks | partly: blocks only |
| F7 | Where a body dies is where everybody sees it: at most 0.3 m apart within 1 s, on the ground, and it goes the way the blow went | two-client test: killed in a jump, off a roof, by a grenade; 3 pictures | not met |
| F8 | Others can tell apart from 15 m: walk, sprint, crouch, jump, swim, climb, carry something heavy, hurt, dead | 9 stills, a person who does not know the game names them; 8 of 9 right | unknown; strips look good |
| F9 | Own actions show within 3 frames, a friend's within 0.25 s at 100 ms delay | gate values, two-client test | met / unknown |
| F10 | Swimming: in, across, dive, out onto a ledge one block high, without reading anything | 3 newcomers, stopwatch 60 s | unknown |
| F11 | Sitting, lying, driving: hands and seat touch, standing up leaves you free, beside the seat and with the view you had, for all seats | existing seat tests plus one picture per seat kind | partly (no wheel to hold in most cars) |
| F12 | A person who has played Roblox, Minecraft or Garry's Mod says nothing about moving in 30 minutes, and gives it 8 of 10 or better when asked | 5 players | unknown; one player: "fine" |

**By mode.** Sandbox and Yard: F1, F4 and F6 matter most, hop on. Round shooters: F2, F3, F7; hop off; nobody is ever stopped by a doorstep. Slipstream has its own movement and keeps it: F2 only, no step-up on ramps. Sky Stack and races on foot: jump height and length stay exactly as they are (1.36 m; 3.75 m walking, 6.0 m sprinting), because courses are built on them. Top Out: decide if pulling up is allowed (it skips jumps). Prop Hunt: body height follows the prop, no step-up above a quarter of that height.

## 4. The gap, in order of what a player notices

| # | Work | Size | Files (`game/`) |
|---|---|---|---|
| 1 | **Step up to 0.45 m**: when a wall stops the walk, try the move lifted, forward, down; ease the camera with the ride offset that exists. Off for Slipstream and in the air. Check that light loose props are still pushed or stepped on, not both | medium | `player/local_controller.gd` (`_walk`), `player/server_player.gd`, test |
| 2 | **No pull-back when holding jump**: carry "touched the ground since the last state" in the next state (a flag bit, or keep the ground flag for one extra send); the server then sets the height count there | small | `player/local_controller.gd` (`_send_state`), `player/server_player.gd`, `player/player_manager.gd`; add stairs to NX_play's `tests/np_hop.sh` |
| 3 | **Third person beside the head**: about 0.5 m to the right and 0.15 m up, pulled in when a wall is there, thick probe instead of a thin ray; centred in seats, dead and in emotes. The ray for aiming starts at the camera and is then checked from the eye | medium | `player/local_controller.gd` (`_compute_boom`, `aim`, `_process`), guns and tools that call `aim()` |
| 4 | **Dead bodies fall for everybody, and in the direction of the blow**: the server lets the dead position drop to the ground and slides it with the last push; the turn of the clip comes from the hit direction, which is already sent for hits. No ragdoll needed | medium | `player/player_manager.gd` (`_server_tick`, `kill`), `humans/human_motion.gd` (`_death_off`), `player/remote_player.gd` |
| 5 | **Pull up on props too**: a box test in front and above instead of the block lookup, only frozen or heavy ones; also while still in the air within reach when jump is held | medium | `player/climb.gd` (`find_ledge`, `assist`), `player/avatar.gd` (`_track_ledge`) |
| 6 | **Corrections glide**: keep the drawn offset and let it fade as `_ride_offset` does | small | `player/local_controller.gd` (`place`, `_process`), `player/player_manager.gd` (`_cl_correct`) |
| 7 | Find the 0.5 to 1.1 m single-frame jumps of moving props (belongs with networking) | medium | `props/`, `player/platform.gd` |
| 8 | Ladder top: go into the pull-up pose before the hands leave the last rung. Rope: keep the speed on letting go | small | `player/climb.gd`, `humans/human_motion.gd` |
| 9 | Emote list cut and the key named once (section 5) | small | `humans/emotes.gd`, `comfort/emote_wheel.gd`, `ui/` |
| 10 | Tests F1 to F4, F6, F7 added to the gate, so they stay | small | `tests/gate/` |

Items 1 to 4 make most of the difference. 2 should go in before or together with hop speed.

Order of risk: 3 touches every tool and gun; do it alone, with the aim tests, and leave first person untouched.

## 5. Cut, hide or simplify (proposals; the owner decides)

- **Emotes from 15 to 8**: Wave, Point, Yes, No, Cheer, Dance, Sit, Lie down. One number key each, no unnumbered rest. The other seven stay in the code and can still be played in old replays.
- **Small old characters**: keep them only where a map or an old save uses them, and take them out of the front of the wardrobe. One body standard to finish instead of two.
- **Wading, dust, breathing details, more clips for turning and crouching**: finished enough. No more clips.
- **No ragdolls, no lean, no slide key, no stamina, no double jump.** Say so in the to-do list. Falling the right way (item 4) gives most of what a ragdoll would, without the network cost.
- Crouch at an edge: either hold the player there while crouching in the Sandbox (a small change, no new key), or leave it and close the question. My vote: hold, in building modes only.
- docs/TODO.md: the lines about carry and steering of the own third-person body are done in the code; strike them.

## 6. Only a person can judge

1. *Owner, 5 minutes in the Yard, after item 1:* "Walk over the planks, the kerbs and your own rubble. Did anything stop you, and did the camera bump?"
2. *Owner and the first outside player, third person for ten minutes:* "Would you stay in this view while building? Is the body on the left right for you, or in the way?"
3. *First outside player:* "Hop speed: too slow, right, or silly? And what else about moving felt odd, if you have to name one thing?"
4. *Two friends, one throws a grenade at the other:* "Did the way he fell fit the bang?"
5. *Somebody who does not know the game, 9 stills:* "What is this person doing?"
6. *Owner:* "Which of the 15 emotes have you ever used?" and "May Top Out forbid pulling up?"
7. *Somebody who gets motion sick easily, 20 minutes:* "When did you want to look away?"

## 7. Sources

Project: `game/player/*.gd`, `game/humans/human_motion.gd`, `game/humans/emotes.gd`, `game/comfort/*.gd`, `game/docs/DESIGN.md` (waves 2 and 7), `docs/TODO.md`, `docs/POLISH_PLAN.md`, gate report `P3int/scratch/gate/report.md` (items 49 to 63, 84, 85), NX_play diff (read only). Pictures: `P3int/scratch/rev_handfeel/pic/`, `PL1a/deliver/anim/`, `PL1b/deliver/body/`, `C3/deliver/c3_7_emotes.png`, `GA/shot_gaps_emotes.png`, `H0/deliver/`, `NX_play/scratch/np_ward/`.

Web:
1. https://developer.valvesoftware.com/wiki/Dimensions_(Half-Life_2_and_Counter-Strike:_Source) (search summary only, page refused; it gives 18 in one table and 16 in another).
2. https://minecraft.wiki/w/Sneaking (page read through a summarising tool: 0.6 step, edge hold on the Java edition, 1.5 m high while sneaking).
3. https://steamcommunity.com/sharedfiles/filedetails/104575630 and neighbouring workshop pages (search summary only: ragdoll tools and death mods).
4. https://modrinth.com/mod/better-auto-jump, https://modrinth.com/mod/accessible-step (pages read; they give no reasons, so why players avoid auto-jump is not proven).
5. https://create.roblox.com/docs/reference/engine/classes/StarterPlayer (page read; lists the settings, not their default numbers).
6. https://steamcommunity.com/app/590830/discussions/0/4516631714060770290 (search summary only, July 2024, before release; the page did not load).
7. https://vaporlens.app/app/590830/s_box.md (page read: s&box reviews say next to nothing about movement).

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Order of work:** jump-hold correction, bodies on the ground, third-person camera, gliding corrections. Step-up is not in that list any more.
- **Step up to 0.45 m is a new movement rule,** so it is an open freeze exception that needs the owner's yes. If granted: only after hop speed is merged (in NX_play, a step that keeps under 60 percent of the speed ends the hop streak), with these added checks: hopping and sprinting over a 0.4 m kerb keeps the speed with no server correction, also at 150 ms; light loose props are still pushed, not climbed; no closed spot on round maps becomes reachable; Prop Hunt limits.
- **F7 is split.** First: the body drops to the ground at the same place for everyone. Second: the one existing death clip is turned to the blow. No new clips; if turning does not read well on a picture strip, stop there.
- **F12 is replaced:** in a session nobody names the same movement fault twice, and each named fault is fixed or answered in one line.
- **Pull-up onto props is out** (close to a new ability, opens routes in four modes). It stays for blocks, and holding jump at a prop says so.
- **Last and optional:** emotes from 15 to 8, rope release speed, ladder-top pose.
- F5, F8 and F10 may close as "works, not proven with people".
