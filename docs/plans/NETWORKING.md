# Networking plan: fast first, chaos second, fair always

Status: design only. No game code is changed by this document.

How to read the labels: **measured** (by the net fact team with `tests/net_storm.gd`, or by the two check teams in small benchmarks; always on a shared, busy PC, loopback only), **code** (read in the code), **source** (an outside page read by a fact or check team), **derived** (arithmetic on those), **proposed** (a target of this plan), **guess**.

What the author of this document did personally: read the code in worktree `.tools/work/PLANS` (branch `agent/plans`, HEAD `96c91a83` when written) and, read only, `NX_ui` and `NX_net`. No measuring and no web reading of my own. Every measurement and every outside page is somebody else's and is labelled so.

---

## 1. The answer in ten sentences

1. Keep the server in charge of everything and keep the current way of sending the world; nothing needs replacing.
2. Whatever you do yourself (walk, shoot, build, grab, carry, throw, drive) is shown on your own screen at once and the server corrects it quietly afterwards.
3. Today walking, building and shooting already do this; grabbing, hand carrying, throwing, spawning and above all driving still wait for the server, and those get fixed.
4. Everything else is shown slightly in the past; things far away are updated less often, things near you are not allowed to drift from where the server has them.
5. When it gets busy, far loose junk gets rough first, then far zombies, then effects, then other people's machines; your own body, held object, car and shots never give way.
6. The real limit today is not the internet line but the server's own work: deciding what to send to whom, plus a few scripts that do their work in bursts. Both are cheap to fix and come first.
7. Each player gets a fair share of two things: places in the world (a count) and server effort (a cost, where a spinning machine costs much more than a sleeping crate).
8. A player who spams pays alone, and at once: his new spawns stop first, then his own slow, untouched junk is put to rest, wherever it lies.
9. The existing watchdog stays as the last safety net. It already picks the biggest cause, not everybody, but it needs about nine seconds; a quicker guard in front of it reacts in about half a second.
10. A short first release changes nothing in the message format; then eight people play and we measure, before any larger work is decided.

---

## 2. What gives way first

**Always instant (never traded away):** own movement and camera; own shot (tracer, sound, recoil, impact); own block edits; own held or carried object including the start of the grab and the throw; own driven vehicle (after the trial in stage 3); reliable delivery of your own actions to the server.

**May lag a little (shown about 0.1 s in the past, always at full rate):** other players within about 30 m; the one object another player holds; hit confirmation and damage numbers; NPCs within about 25 m; every prop within about 30 m (rate may drop, but its drawn position stays close to the server's).

**May be faked or dropped:** chips, shards and gibs (client only, never sent); far shot effects; the exact path of tumbling props beyond about 30 m (shown later and smoother, not freezing and jumping); far NPC animation detail.

**Order of giving way under load (first to go at the top):**
1. Cosmetic debris and far effects: made locally or not sent.
2. Update rate of far loose props (already so; measured 0.8 Hz at 400 awake).
3. Update rate of far NPCs (only once clients can smooth it, see step B3).
4. Networked debris bodies and far vehicles of other players.
5. Update rate of near loose props that nobody touches. Their drawn delay is **not** lengthened; they are carried forward with their last speed between updates.
6. Parts of other players' large held or welded things beyond the first few (a per-owner limit on how much of another viewer's snapshot one player's things may take).
7. Other players' machines far from you (later: one entry per rigid machine).
8. The over-share player's new spawns: refused at once with a clear message.
9. The over-share player's own slow, untouched loose props are put to rest, at any distance; fast or airborne ones are damped first.
10. A limit on how many of the over-share player's props may be awake at once.
11. The over-share player's machines without a rider are held (today's watchdog step 3).
12. Physics time for everybody. Last resort only; see decision D4.

**Correction to the earlier draft.** It said that today "all props sleep, for everyone". That was wrong. Code: `watchdog/tick_watchdog.gd` `_awake_groups()` groups loose props per owner (`props:<owner>`) and eases one cause per step. The storm test only looked like "everyone" because it spawned all props with owner 0 (`net_storm.gd` lines 171 and 184; the log says "loose props that belong to the map"). What is true: the watchdog is slow (3 s of slowness, then a report only, then 6 s per step, so about 9 s before anything eases; code), it blames props for sending cost, and it picks by who spawned the props, not who knocked them over. No existing test has one spammer among other players.

---

## 3. Approach per kind of thing

### The choice for physics objects

| | A. Server decides, smarter sending, local stand-in for what you hold or drive | B. Lend authority to the player touching it | C. Full rollback / lockstep |
|---|---|---|---|
| Own touch feels instant | Yes for held and (after trial) driven; pushing by walking stays about a round trip late | Yes, including pushing | Yes |
| Server load | Unchanged physics; sending gets cheaper | Lower | Client load explodes (source: Roblox reports about 6.25 times physics load at 100 ms) |
| Piles with several players | No conflicts, one truth | Conflicts and handovers, exactly in our normal case (source: Fiedler, Roblox docs) | Diverges or stalls |
| Fits welds, damage, wires, chips, never-delete rule | Yes, all stay on the server | Every rule needs handover code | No |
| Possible in stock Godot 4.8 + Jolt | Yes | Yes | No: no manual physics step or state save (fact team, from the 4.8 method list; two engine pull requests still open) |
| One player slowing others | Controlled by budget | A slow or dishonest client degrades what it owns for everyone | One slow player holds all |

**Chosen: A.** Jolt was cheap in every run (measured: 0.4 to 1.3 ms per step for up to 800 barrels; large, concave or vehicle bodies and tight heavy heaps were not tested). B's main benefit, saving server physics, buys nothing we need. B stays a later trial for one case only: a vehicle with a single driver.

### Per kind

| Kind | Approach | Change from today |
|---|---|---|
| **Own player** | Client simulates, server checks, reliable correction | Keep. Later: pack STATE from 72 to about 24 bytes; blend small corrections. |
| **Other players** | Full state every snapshot, 20 Hz, shown 0.1 s behind | Keep. A server tick in the message (format change, stage 2) so playback uses the server clock, not arrival time. |
| **Held and carried objects** | Client runs the same spring as the server (HoldPredict) | Start on the click, not on the server's reply. Only when the client can already see it is allowed (not held, own or shared, not too heavy). Ignore server poses until the grab is confirmed (otherwise the object is tugged back: check team's model gave 0.04 m at 100 ms, 0.18 m at 150 ms, 0.31 m at 200 ms); keep the running prediction when the confirmation arrives (code: `tool_server.gd _cl_held` restarts it today). On a lost race: let it slip out with a short cue. **Hand carry with E** has no prediction at all today (code: HoldPredict is created only for physgun and gravgun; `carry.gd` sends kind "hand"); it gets the same treatment. |
| **Loose props** | Server simulated; priority list per viewer; sleeping props cost nothing | Cheap selection (step A1). New weights: "my car", "I touched it recently", speed, on screen. For other viewers the +40 goes to the held prop itself and a few parts, not the whole chain, and one owner's things may take at most about a third of another viewer's entries (code today: every prop connected to a held one, ropes included, gets +40 for all viewers; a 41-part chain can starve near props: check team's model, 9.6 updates/s down to 2.5). Client: props beyond about 30 m get a longer playback delay that follows their update gap; props nearer stay at 0.1 s and are carried forward with their last speed. One delay per connected group, never per part. |
| **Welded machines** | Server simulated | One cached group per machine (stage 1). Later one entry per rigid group plus stored part offsets; a part gets its own entry only while it strays. Default limit is 40 joints per player (code), so a player's machine has at most 41 parts: 1 entry instead of up to 41. Roped and hinged parts still need their own entries. Each group needs an id and a version; offsets are sent reliably on change and to late joiners; a group pose with an unknown version is ignored. |
| **Vehicles** | Server simulated; later the driver's client runs a local copy | Trial first. Harder than "like HoldPredict": that predicts position only and shifts welded parts by the same offset (code), so a turning car with welded parts would come apart; client mirrors are frozen kinematic bodies, so the car model cannot run on them as is; the delay search stops at 0.30 s. Extra work: rotation, rigid movement of the welded group, a client-side body or simplified model, a longer delay search. **Only the driver's view is predicted.** Passengers keep the smooth delayed car (only the driver's PC knows the steering; code), but get the "my car" priority so it always arrives at 20 Hz. That part is cheap and goes in step A1. |
| **Shots** | Client effects at once; server decides hits; players rewound | Keep. Stage 1: distance filter for effects, health sent less often. Stage 2: one message per shot instead of per pellet, small health message, NPC position history so shots at zombies are rewound. |
| **Shooting and grabbing moving props** | Server tests the prop where it is now (code: `hitscan.gd` rewinds only players; `tool_server.gd _sv_req` refuses a grab more than radius + 1.5 m off) | New: a short server history of prop positions so a grab or shot is judged against what the player saw. Until that exists, near props must not be drawn later than today. |
| **Rockets, grenades** | Server simulated | Throw animation, sound and a local ghost projectile at once (source: Halo Reach). |
| **Explosions and debris** | Server | A chain queue: a few detonations per tick, the rest follow tick by tick. Chips and gibs client only. |
| **NPCs** | Server; 12.5 Hz | Stage 1: slow refresh of unchanged NPCs so a lost last packet heals (reproduce the stuck NPC first); client smoothing from arrival gaps. Distance tiers only after clients have that smoothing (code: `npc_view.gd` glides 0.1 s and then stands still; at 3 Hz that is 0.1 s of movement and about 0.23 s of standing, derived). Server tick in the message in stage 2. |
| **Future bots** | A bot is a server-side player | Player path and player priority. Cost from a server pool, never from a human's share. |
| **Blocks** | Predicted on the client, denied by the server | Keep. One "cut" command for big blasts only if measured cell lists turn out large. |
| **Script panels** | Server only | Already built on the script-UI branch (code: `NX_ui/game/scriptui/script_ui_hub.gd` sends only changed values ten times a second inside a byte budget per owner). Left to do: check which channel they use so a chatty panel cannot delay shots and grabs, and count their bytes against the client budget. |

### Transport rules

- Keep ENet.
- **Separate messages stay.** Players, props, NPCs and vehicles each keep their own message, each on its own unreliable channel, each under 1200 bytes (a second message rather than one large one; measured split limit 1392). Only the tiny effect and hit messages are joined into one per tick. The earlier draft also asked for "one packet per client per tick"; that contradicted the channel split (source: in Godot one packet has one channel and one mode) and one loss would have cost everything at once. It is dropped. The saving it promised was 27 to 34 bytes per message (measured), and bandwidth is not the limit.
- Reliable traffic is split into actions (fire, grab, spawn), state (health, scores, panels) and world data, and stays its own datagrams.
- **ENet's own random dropping** (throttle): first log it, with ping and loss, per player (step A6). Nobody knows how often it bites in real play. The loopback result (default delivery fell to 0 of 10 when the server was slowed on purpose; with it off everything arrived) is a reason to look, not yet a reason to switch it off. If real games show a problem: prefer making it fall more slowly over switching it off, by a server setting (source: one call on the server sets both ends, no format change), and only together with a per-client budget that goes down when that client's loss or ping rises and recovers slowly.
- **One upload budget for everything**, reliable traffic included: snapshots, world streaming, joins. World streaming is the urgent part: `stream_kbps=600` is used as 600 x 1024 bytes per second (code: `column_streamer.gd` lines 454 and 476), about 4.9 Mbit/s per loading client, more than this plan's whole target for 16 players. Fixed in step A2.
- Poll the network at the start of each physics tick, not once per drawn frame (source order read; saving not measured). Matters most for a player hosting from the game.

---

## 4. Fair shares

### Two shares, not one

**Places (a count).** The world limit of 400 and the per-player limit of 60 both stay for now. On top:
- Each present player has a reserved number of places: world limit divided by players present (25 at 16 players, 50 at 8; derived).
- A player may go above his reserve, up to 60, by borrowing places others are not using, but a small reserve per other player (proposed: 10) is never lent. So nobody can be locked out of spawning by somebody else's resting build.
- This fixes a hole in the earlier draft: with "sleeping is nearly free" and no count, one player could fill all 400 places with sleeping crates (20 points by the draft's own table) and one blast would wake them all.

**Effort (a cost).** Points per kind while awake, sleeping nearly free. The table below is a starting shape only. It must be calibrated **after** steps A1 and B1, because about half of today's 13 microseconds per awake prop is snapshot work that A1 removes (derived from the profile); after that an NPC is worth roughly 2.5 to 3 props, not 1.5.

| Thing | Points while active (uncalibrated) | Asleep or frozen |
|---|---|---|
| Loose prop | 1 | about 0.05 |
| Part of a rigid welded group | 0.5, plus 0.5 per joint | about 0.05 |
| Thruster firing | 2 | 0 |
| Vehicle | 4 | 0.2 |
| NPC spawned by a player or chip | 2.5 to 3 | - |
| Networked debris body | 1 | - |
| Explosion | 3 when it fires, from a bucket that refills | - |
| Chip (script) | its measured run time, converted | - |

- World effort budget proposed at 400 points to start, shared equally among present players with a floor; unused share is lent and taken back first.
- Known gap: 25 points per player at 16 players does not cover one moving 40-part machine (39.5 points, derived), and 16 players each riding one is 632 points. So ridden and held things are never refused by the effort share; they are charged, and the charge only blocks that player's **other** activity. Whether the server can carry 16 ridden machines at all is unmeasured.
- **Who pays.** Today a prop's `last_toucher` is set by grabbing, carrying, punting, driving, damage and a few matter effects (code); nothing passes it on when one prop hits another. "I throw a barrel into your pile and it wakes on my account" is therefore **new work**: pass the blame on contact, for a limited time and depth. Without it a player could get someone else calmed on purpose. Test: A wrecks B's build; B must not be the one slowed.
- Waking by contact happens inside Jolt and cannot be refused. Admission covers spawn, paste and chip actions only; waking is the guard's job.
- Trusted chips go through admission too (code: they bypass the per-player cap today).

### What people see

**The spammer:** a small meter near the spawn menu. Over his share: new spawns are refused at once with "the world is full of your moving things; let some settle". Still over: his slow props that touch something and were not touched in the last few seconds are put to rest, also right next to people (the default world is only 128 x 128 blocks, code, so "far from everyone" hardly exists). A whole touching pile is eased together. Fast or airborne props get extra damping first, because putting a moving body to sleep stops it in mid-air (check team, measured in Godot 4.8 with Jolt: a falling box set asleep at y = 19.49 was still there two seconds later) and a body touching an awake one wakes again on the next tick. Still over: a limit on how many of his props may be awake. Never deleted. Exempt: the one body he holds and the machine he rides, up to a cost limit.

**The others:** their own places, spawn rate and update rates are untouched.

### Three layers

1. **Admission** (new, instant): places and effort at spawn, paste and chip actions.
2. **Guard** (new, about 0.5 s): watches the **whole** tick per tick with the bookend method of the storm test (scripts, sending, physics separately), not the engine's one-second-maximum monitor, and on a listen host also the frame time. A separate answer for each: sending too dear, lower far tiers; scripts or physics too dear, ease the over-share player as above; host graphics too dear, lower the host's own effects and drawing. Never touches held or ridden things, never deletes.
3. **Watchdog** (existing rules): last resort. One fix: count snapshot and send time separately so it stops blaming props for sending.

---

## 5. Targets and measured limits

| Item | Number | Kind |
|---|---|---|
| Wire per client today | 15 KB/s props only (flat from 50 to 400 props), 20 with 200 walkers, 25 mixed; 2 KB/s up | measured, 1 and 4 clients, loopback |
| Prop updates per second today, near / far | 50 props 20/20; 100: 18/3.3; 200: 8.8/1.6; 400: 4.4/0.8; 800: 2.5/0.4 | measured |
| Snapshot build cost today | about 21 ms per snapshot tick at 16 viewers and 400 awake props; 10 ms at 200; a tick is 16.7 ms | measured with fake viewers, noisy |
| Selection cost per viewer at 400 props, old / new | about 620 to 715 microseconds old; 76 to 81 new with real weights (41 was distance only) | measured by the check teams, synthetic |
| Snapshot cost after step A1 | about 2.5 ms per snapshot tick at 16 viewers and 400 awake, sending included | proposed; derived from 1.55 ms build plus about 0.6 ms sending. Can be spread over the three ticks between snapshots. |
| Server scripts today, 4 clients, watchdog off | 400 props: 8.8 ms mean, p95 19.6, 8 % of ticks over 20 ms. 800 props: 13 ms mean, 42 % late | measured, spread 20 to 60 % between repeats |
| Where script time goes at 400 props, 4 clients | prop_manager 2.9 ms mean (about a third), prop_matter 1.3, prop 1.2, replay_server 0.2. Worst ticks: prop_matter up to 24 ms, replay_server up to 16 ms | measured |
| Jolt step | 0.4 to 1.3 ms mean for up to 800 barrels | measured; barrels only |
| Worst single ticks today | 25 to 340 ms | measured |
| Capacity today | about 200 awake props at 4 players, about 400 at 1 | measured, shared PC |
| Watchdog reaction today | 3 s to report, about 9 s to ease | code |
| Home host upload today, 8 players | 0.8 to 1.4 Mbit/s | derived (7 x 15 to 25 KB/s; fights and world streaming not included) |
| Home host upload today, 16 players | 1.8 to 3.1 Mbit/s | derived; never run above 4 clients |
| World streaming per loading client today | about 4.9 Mbit/s allowed | code |
| Full feel up to | 150 ms ping | derived (player rewind is full to about 150 ms in code) |
| Playable up to | 250 ms ping | proposed |
| Own action to own screen | under one frame for walk, shoot, build, grab, carry, throw; steering after the trial | proposed |
| Upload ceiling after the plan | 2 Mbit/s for 8 players, 4 Mbit/s for 16, all traffic, by host setting | proposed |
| Near prop rate (under 15 m) | at least 10 Hz at 200 awake, 6 Hz at 400 | proposed |
| Server tick at 16 players, 400 awake props, 100 NPCs | p95 under 12 ms, fewer than 1 % over 20 ms, worst under 50 ms | proposed and **unproven**. Step A1 alone does not reach it; it needs B2 as well and a real run. |
| First easing under overload | within 0.5 s | proposed |

---

## 6. Build steps

Size: S under about 100 lines, M 100 to 400, L more. Paths are under `game/`. Tests reuse the net team's `tests/net_storm.gd` (branch `agent/next_net`) and `tests/gate/gate_net.gd`.

Compatibility: old and new builds play together only when they have the same network version number (code: `core/game.gd _sv_hello` refuses any other version, and any other content hash, with a clear message; confirmed). Releases A and B do not change the number themselves.

### Release A: short, no format change, things the owner feels

| # | Step | Files | Size | Test | Undo | Clash |
|---|---|---|---|---|---|---|
| A1 | Cheap selection (packed-integer keys, built-in sort, flat encoding), plus "my car" (driver and passengers) and "touched recently" weights, +40 only for the held prop and a few parts, and a per-owner limit of about a third of another viewer's entries | `props/prop_manager.gd`, `core/proto.gd` (helper only) | M | snapbench at 200/400/800 with 16 fake viewers. Compare decoded poses and per-distance update rates with the old code, with a fixed tie-break in both; **not** byte for byte (equal priorities are common: the check team saw the 48th and 49th equal in 16 to 28 of 60 snapshots). New case: a 41-part held chain next to 100 loose props, near prop rate for a bystander. | one switch constant | none |
| A2 | `stream_kbps` means what it says, the streaming allowance is shared between everyone loading, join bursts are spread | `voxel/column_streamer.gd`, `packaging/server.cfg` | S | join during play on a streamed world; others' ping and the host's bytes out | revert | weak-PC team edits `column_streamer.gd` |
| A3 | Grab, hand carry and throw start on the click, with the rules in section 3 | `tools_game/tool_handler.gd`, `tools_game/hold_predict.gd`, `tools_game/tool_server.gd`, `player/carry.gd` | M | `b_feel` at 100, 150 and 200 ms; refused grab; two players clicking the same prop | switch (client only) | small-faults team edits `tools_game/tool_view.gd`, `beam_fx.gd` |
| A4 | Places per player with a reserve; an awake limit and instant spawn stop that slow only the spammer; simple version of the easing order (slow and touching first, damping for fast ones, whole pile together); `max_props_total` into `server.cfg` | `props/prop_manager.gd`, `zoo/machine_spawn.gd`, `logic/logic_game_api.gd`, `core/gamemode.gd`, `watchdog/tick_watchdog.gd`, one HUD line | M-L | storm with props owned by **different** players: one bot spams while standing among the others, and a tower collapse; measure the others' update rates, spawn success and tick | settings back to plain counts | maps teams edit `gamemode.gd`; script-UI team edits `ui/hud.gd` |
| A5 | Explosion chain queue | `combat/combat.gd`, `props/prop_manager.gd`, `voxel/voxel_world.gd` (TNT) | S-M | 60 barrels, worst tick before and after | switch | weak-PC team edits `voxel_world.gd` |
| A6 | Per-tick timing with scripts, sending and physics separate; watchdog stops blaming props for sending; log ping, loss and ENet throttle per player | `watchdog/tick_watchdog.gd`, `core/net.gd` | S | storm run; the report names "network" | revert | none |

**Then: eight people play, and we measure** (and run the missing 8 and 16 client test on a quiet PC). Everything below is decided with those numbers.

### Release B: still no format change

| # | Step | Files | Size | Test | Undo | Clash |
|---|---|---|---|---|---|---|
| B1 | Cached weld groups | `props/constraint_manager.gd` and its callers | M | weld, unweld, break; thruster profile | revert | none seen |
| B2 | Spread prop_matter's half-second burst and the replay capture over ticks | `props/prop_matter.gd`, `replay/replay_server.gd` | S-M | profile at 400 props: worst tick per script before and after | switch | none seen |
| B3 | NPC refresh of unchanged entries; client smoothing from arrival gaps. Far tiers switched on only after that | `npc/npc_manager.gd`, `npc/npc_view.gd` | S-M | reproduce the stuck NPC with `gate_net.gd --loss`, then show it heals | switch | none |
| B4 | Client: longer playback delay for props beyond about 30 m only, one delay per connected group (needs B1); near props carried forward with their last speed; held, ridden and driven groups exempt | `props/prop.gd`, `props/prop_manager.gd` (client part) | M | mirror test at 400 awake counting freezes and jumps; a moving welded machine; grabbing and shooting moving props at 150 ms before it is on by default | switch (client only) | none seen |
| B5 | Effort budget with calibrated points, blame passed on by contact, spammer meter | new `props/cost_budget.gd`, `props/prop.gd`, `props/prop_manager.gd`, `logic/logic_game_api.gd`, HUD | L | calibration run after A1 and B1; griefing case (A wrecks B's build) | setting back to A4's counts | block-coding team works next to `logic/`; script-UI team edits `ui/hud.gd` |
| B6 | Guard (0.5 s, whole tick, listen-host frame time, culprit only) | new `watchdog/governor.gd` | M | storm at 800 props: time to first easing, who is eased; eight-player listen host with a tower collapse | switch | none |
| B7 | Poll network at the start of the physics tick | `core/net.gd`, `core/game.gd` | S | input delay on a listen host at 30 fps; full gate suite | switch | weak-PC and play teams edit `game.gd` |
| B8 | Shot effects distance filter; health sent less often | `combat/weapon_net.gd`, `combat/combat.gd` | S | `--net-stats` bytes in a 16-bot fight | revert | none |
| B9 | Only if A6's logs show the throttle biting: server setting for a slower-falling throttle, with a per-client limit that follows that client's ping and loss | `core/net.gd`, `props/prop_manager.gd` | S-M | proxy at 100 ms and 3 %; a real limited line | setting off | none |

### Stage 2: one planned format change, everything at once

The number: the script-UI branch already sets `Proto.VERSION` to 6 (code: `NX_ui/game/core/proto.gd`); every other branch is at 5. So merging script-UI is itself a break, and stage 2 is **version 7** unless both ship in the same release. See decision D5.

| # | Step | Files | Size | Test |
|---|---|---|---|---|
| C1 | Channel split (players, props, NPCs, vehicles, joined effects; reliable actions, state, world); server tick in the player and NPC messages; one upload budget per client across all streams, fed by host setting and by that client's ping and loss | `core/net.gd`, `core/proto.gd`, the senders | L | storm matrix with proxy at 100 ms and 3 %; a real limited-upload test; bytes per client |
| C2 | Prop snapshot fills bytes instead of a fixed 48, weighted with a guaranteed minimum for near props (not strict "held first"); speed and on-screen weights | `props/prop_manager.gd`, `props/prop_net.gd` | M | update-rate table of the storm report |
| C3 | Rigid groups as one entry, with group id and version, reliable offsets, late-join sync, stray-part entries repeated until the part is back | `props/prop_manager.gd`, `props/prop.gd`, `props/constraint_manager.gd` | L | 41-part machine dragged and driven; a weld breaking under 3 % loss; a join while the machine moves |
| C4 | Packed player STATE, one message per shot, small health message, NPC rewind for shots, short prop history for grabs and shots | `player/*`, `combat/*`, `npc/npc_manager.gd`, `tools_game/tool_server.gd` | M-L | gate suite; horde hit test at 150 ms; grabbing a flying barrel at 150 ms |
| C5 | Script panels: check the channel, count their bytes in the client budget | `scriptui/*` after that team's merge | S | a chip updating a panel every tick must not delay FIRE |

### Stage 3: feel

| # | Step | Files | Size | Test |
|---|---|---|---|---|
| D1 | Trial, then build: driver prediction with the extra work listed in section 3 | `vehicles/vehicle_manager.gd`, new `vehicles/drive_predict.gd`, `props/prop.gd` | L | correction size on flat, ramp and pile-up at 50/100/150/250 ms; a car with welded parts; go or no-go after the trial |
| D2 | Ghost projectile and spawn ghost | `combat/weapon_net.gd`, `tools_game/prop_handler.gd` | M | feel test at 150 ms |

---

## 7. What not to do

- **Rollback or lockstep of the prop world.** Not possible in stock Godot 4.8 with Jolt, and worst when bodies are spawned, welded and broken all the time (source: Jolt notes).
- **Lending authority as the base.** Not for piles, machines or anything two players can touch.
- **A new transport.** None is faster; some need outside services, which conflicts with "relay stays off".
- **One big combined packet per client.** Contradicts channels, loses everything on one loss, saves little.
- **Delta compression with acknowledgements.** Big work, small gain when everything moves.
- **Switching off ENet's throttle on a loopback result alone**, or without a per-client limit that follows ping and loss.
- **Drawing near props later to make them look smooth.** You would aim right and miss.
- **A cost budget instead of a count.** It goes on top of the count.
- **Raising 400 props or 48 per snapshot before A1 and a re-measure.**
- **Slow motion for everybody as an early step.**
- **Adopting netfox or another add-on whole.** Reading only. No GPL code.
- **Jolt on a separate thread as default; a native packer now; Godot's built-in physics interpolation.**

---

## 8. Decisions for the owner

| # | Decision | Recommendation |
|---|---|---|
| D1 | Is the give-way order in section 2 right? | Yes as listed. |
| D2 | May the server refuse an over-share player's spawns at once and put his own slow, untouched loose props to rest without asking, also next to other players (never delete; the held body and the ridden machine exempt)? | Yes. This is what stops "one spammer slows everyone". |
| D3 | Keep the count (60 per player, 400 in the world) and add reserved places per player plus an effort budget on top, where sleeping things are nearly free in effort but still take a place? | Yes. A big resting build then costs places, not speed, and can never lock others out. |
| D4 | Very last resort: slow motion for all, or hold the culprit's things still? | Hold the culprit's things. No slow motion. |
| D5 | Network version breaks. Script-UI already brings version 6. Either hold script-UI back until stage 2 is ready (one break), or let it ship now and accept a second break (version 7) for stage 2. | Two breaks. Stage 2 is far off and unmeasured; holding a finished feature for it is the worse trade. |
| D6 | Driving prediction: start the trial? | Yes, after the play team's vehicle changes are merged; decide on the full build from the trial numbers. |
| D7 | Authority lending to players at all? | No. Revisit only if driving prediction fails the trial. |
| D8 | A host "upload speed" setting that sets the budget for all traffic (default suiting 4 Mbit/s)? | Yes, with a simple preset list. |
| D9 | For 16 players, recommend the separate server program over hosting inside the game? | Yes as a recommendation in the host screen, not a block. |
| D10 | Chain explosions ripple over a few ticks? | Yes. |
| D11 | Cosmetic chips and gibs differ per player (not sent)? | Yes, for anything that cannot be stood on, grabbed or hurt anyone. |
| D12 | Raise the 400 world limit? | Not yet. Re-measure after A1, A4 and B2. |
| D13 | Run the missing big measurement (8 and 16 real clients on a quiet PC, with fights, vehicles, props owned by different players, a listen host)? | Yes, right after release A. |
| D14 | Stop after release A, play with eight people, and only then decide on B, the format change, rigid groups and driving prediction? | Yes. |
| D15 | Players holding one end of a long chain no longer get every part at top priority on other people's screens (the far parts may move less smoothly for bystanders). | Yes. |

---

## 9. Risks and unknowns

- Nothing was ever run with more than 4 real clients; every 16-player number is multiplication or fake viewers.
- No load test covered held props, vehicles, guns, building, a listen host, or props owned by different players. Fight traffic on the reliable channel is unmeasured.
- Physics was cheap with barrels only. Collapsing welded towers, concave or heavy bodies and tight heaps are untested.
- How often ENet's throttle drops packets in real play is unknown.
- The 16-player tick target is unproven.
- Vehicle prediction may correct visibly in crashes and is much more work than first stated.
- Rigid-group sending can look wrong when welds flex or break under loss.
- Cost points are uncalibrated; wrong points make the budget feel unfair.
- Easing near players must never touch something a player is using; the exemptions and the "touched in the last few seconds" rule need playtesting.
- Blame passed on by contact is new code in a hot path; its cost is unknown.
- What clients see when the server drops below 60 ticks is untested.
- The NPC stuck-position bug is read from code, not reproduced.
- Whether adding ENet channels needs both ends to agree is assumed (guess); that is why the split sits in stage 2.
- Polling in the physics tick could break a handler that assumes frame timing.
- Godot does not raise socket buffers (open engine issue, source).
- Five teams are editing now; the play team (player, vehicles, `game.gd`) and the weak-PC team (`voxel_world.gd`, `column_streamer.gd`, `game.gd`) overlap most.

---

## 10. Sources

**Code read for this document (PLANS worktree unless marked):** `props/prop_manager.gd` (spawn limits lines 83 and 228, snapshot loop 300-381), `props/prop_net.gd:24-25`, `props/prop.gd` (INTERP), `props/prop_matter.gd` (SLOW), `props/constraint_manager.gd` (limit 40), `watchdog/tick_watchdog.gd` (constants, `_awake_groups`, `_set_bodies`), `core/proto.gd`, `core/net.gd`, `core/game.gd` (`_sv_hello`), `voxel/column_streamer.gd` (lines 84, 454, 476), `packaging/server.cfg`, `player/carry.gd`, `tools_game/tool_server.gd` (`_cl_held`), `tools_game/hold_predict.gd`, `combat/combat.gd`, `npc/npc_manager.gd`, `npc/npc_view.gd`, `player/player_manager.gd`; all places that set `last_toucher`; `NX_ui/game/core/proto.gd`, `NX_ui/game/scriptui/script_ui_hub.gd`, `NX_net/game/tests/net_storm.gd` (read only).

**Measurements (not mine):** storm test `game/tests/net_storm.gd` with about 75 logs in `.tools/work/NX_net/scratch/storm/out/` (branch `agent/next_net`, commit `b8574a6d`); the two check teams' small benchmarks (selection cost, equal priorities, sleep behaviour in Jolt, the grab tug-back model, the chain starvation model).

**Outside pages (read by the fact teams through a page-reading tool unless marked; none re-read by me):**
- State sync, priority accumulator: https://gafferongames.com/post/state_synchronization/
- Playback delay: https://gafferongames.com/post/snapshot_interpolation/
- Compression and delta: https://gafferongames.com/post/snapshot_compression/
- Authority lending: https://gafferongames.com/post/networked_physics_in_virtual_reality/
- Lockstep: https://gafferongames.com/post/deterministic_lockstep/
- Roblox ownership: https://create.roblox.com/docs/physics/network-ownership
- Roblox re-simulation cost: https://devforum.roblox.com/t/server-authority-tech-deep-dive-engineering-insights/4624565
- Rocket League: https://media.gdcvault.com/gdc2018/presentations/Cone_Jared_It_Is_Rocket.pdf (slide text)
- SnapNet: https://www.snapnet.dev/blog/netcode-architectures-part-2-rollback/ and https://www.snapnet.dev/blog/netcode-architectures-part-3-snapshot-interpolation/
- Halo Reach: https://slidetodoc.com/i-shot-you-first-gameplay-networking-in-halo/ (third-party copy)
- Teardown: https://blog.voxagon.se/2026/03/13/teardown-multiplayer.html
- Unreal: https://dev.epicgames.com/documentation/en-us/unreal-engine/networked-physics-overview
- Space Engineers: https://80.lv/articles/jan-hlousek-on-setting-up-in-game-physics-optimization/ and https://blog.marekrosa.org/2020/08/space-engineers-server-optimizations/
- EVE time dilation: https://www.eveonline.com/news/view/introducing-time-dilation-tidi
- Jolt: https://jrouwe.github.io/JoltPhysics/ and https://raw.githubusercontent.com/jrouwe/JoltPhysics/master/Docs/Architecture.md
- Godot Jolt page: https://docs.godotengine.org/en/4.8/tutorials/physics/using_jolt_physics.html
- ENet in Godot 4.8-stable (throttle, throttle configure reaching both ends, one channel and mode per packet, fragment limit): https://raw.githubusercontent.com/godotengine/godot/4.8-stable/thirdparty/enet/peer.c , .../thirdparty/enet/protocol.c , .../modules/enet/enet_multiplayer_peer.cpp , .../modules/enet/doc_classes/ENetPacketPeer.xml , .../thirdparty/enet/enet/protocol.h (read by the fact team and by a check team)
- Poll order: https://raw.githubusercontent.com/godotengine/godot/4.8-stable/scene/main/scene_tree.cpp
- No message joining: https://github.com/godotengine/godot/issues/78867
- Channel-count bug fixed in 4.8: https://github.com/godotengine/godot/issues/123963 , https://github.com/godotengine/godot/pull/124620
- Socket buffers: https://github.com/godotengine/godot/issues/126676
- Manual physics step still open: https://github.com/godotengine/godot/pull/76462 , https://github.com/godotengine/godot/pull/116230
- Thread safety: https://docs.godotengine.org/en/4.8/tutorials/performance/thread_safe_apis.html
- netfox (MIT): https://github.com/foxssake/netfox ; its rollback discussion https://github.com/foxssake/netfox/discussions/272 (search summary only)
- Rapier for Godot (MIT): https://github.com/appsinacup/godot-rapier-physics
- Other transports: https://docs.godotengine.org/en/4.8/tutorials/networking/webrtc.html , https://github.com/godotengine/webrtc-native/releases , https://codeberg.org/godotsteam/multiplayerpeer , https://github.com/tipragot/godot-iroh
- Search summaries only: https://developer.valvesoftware.com/wiki/Prop_physics_multiplayer ; https://docs.papermc.io/paper/reference/spigot-configuration ; https://docs.godotengine.org/en/latest/classes/class_enetpacketpeer.html ; https://github.com/godot-jolt/godot-jolt

No GPL source was used or copied.

---

## 11. What the check changed, and what stays open

Two check teams went through the first draft. I checked each finding against the code where code was the evidence. All were accepted; where the two teams disagreed I say which way I went.

| Finding | Verdict | What changed |
|---|---|---|
| "One packet per client per tick" contradicts the channel split | Accepted (source read by the check team; `net.gd` has fixed channels per send function) | The two teams proposed opposite cures. I took the simpler one: separate messages on their own channels, only tiny effect messages joined. Reason: bandwidth is measured not to be the limit, and one loss must not cost everything. |
| Tick clock for players and NPCs is a format change; far NPC tiers before client smoothing give stop-and-go | Accepted (code: neither message carries a tick; `npc_view.gd` stops after 0.1 s) | Tick moved to stage 2 (C1). Stage 1 has refresh and arrival-gap smoothing only; tiers after that (B3). |
| Per-prop playback delay tears welded machines apart | Accepted (code: one INTERP for all, props chosen one by one) | One delay per connected group; cached groups (B1) come before it (B4). |
| Longer delay makes near props wrong for shooting, grabbing, standing | Accepted (code: props are not rewound; grab tolerance radius + 1.5 m) | Longer delay only beyond about 30 m; near props stay at 0.1 s; a server prop history is added (C4); B4 is tested with grabs and shots before it is default. |
| Budget without a count lets one player fill the world with sleeping props | Accepted (code: both spawn paths refuse at `max_props_total`, first come first served) | Count stays; reserved places per player added (A4, D3). "Wake-up" removed from admission. |
| "All props sleep for everyone" is wrong | Accepted (code: `props:<owner>` groups; test spawns with owner 0) | Statement corrected in section 2. Tests must use props owned by different players. |
| Compatibility plan out of date: script-UI is already version 6 | Accepted (code: `NX_ui/game/core/proto.gd`) | Stage 2 is version 7 unless shipped together; D5 rewritten. |
| Tick targets not reached by the steps; step 1 is about a third of script time, not most | Accepted on the profile numbers; `prop_matter.gd` SLOW = 0.5 confirmed in code | New step B2; target marked unproven; "most of the cost" claim removed. |
| Step 1 target of 1.5 ms too tight | Accepted (check teams measured 76 to 81 microseconds per viewer with real weights) | Target is about 2.5 ms including sending. |
| Byte-for-byte test would fail on equal priorities | Accepted | Test compares poses and rates, with a fixed tie-break. |
| 60-part machine example impossible; group sending lacks ids, versions, late join | Accepted (code: limit 40) | 41 parts; C3 lists the missing pieces. |
| Sleeping a moving prop freezes it in mid-air; piles re-wake | Accepted (check team measured; watchdog uses the same call, confirmed in code) | Easing rule: slow and touching first, damping for fast ones, whole pile together. |
| Cost points based on a cost step 1 removes; floor does not cover one machine | Accepted | Calibrate after A1 and B1; exempt things are charged but not refused; gap stated. |
| Throttle call on the server sets both ends, can be tried earlier | Accepted as fact. The other team says: log first, do not switch off on a loopback test | I went with "log first" (A6), then if needed a milder setting with a ping-and-loss limit (B9). No format change needed. |
| Weak-line player unprotected if the throttle goes off | Accepted | Per-client budget follows that client's ping and loss. |
| Byte budget ignores reliable traffic; streaming allows about 4.9 Mbit/s per client | Accepted (code confirmed) | Streaming fix moved to release A (A2); one budget for all traffic. |
| Held chain takes everyone's updates | Accepted (code: +40 for every connected prop, ropes included) | Fixed in A1: +40 for few parts, per-owner limit; weighted budget order with a minimum for near props; D15 added. |
| Calming only "far from every player" does nothing in a small world | Accepted (code: world 128 x 128) | Easing at any distance, spawns stopped first, awake limit; tests with the spammer among the others. |
| Guard blind to physics and host graphics | Accepted | Guard watches the whole tick and listen-host frame time. |
| Blame does not pass from prop to prop | Accepted (I listed every place `last_toucher` is set; none is contact) | Stated as new work in B5 with a griefing test. |
| Grab on click tugs back and restarts; ties | Accepted (code: `_cl_held` always creates a new prediction) | Rules added; `tool_server.gd` added to the step. |
| Hand carry has no prediction | Accepted (code confirmed) | Added to A3. |
| Passengers cannot predict | Accepted (code: steering goes driver to server only) | Driver only; passengers get priority. |
| Driving prediction harder than stated | Accepted (code: position-only prediction, frozen mirrors) | Extra work listed; stays a trial. |
| Version refusal and script panels can be answered from code | Accepted (code confirmed) | Marked confirmed; panel step reduced to a check. |
| Too many steps before the owner feels anything | Accepted | Release A of six steps, then play and measure (D14). |

**Still open after the check**
- Any run with 8 or 16 real clients, with fights, vehicles, held props, a listen host, and props owned by different players.
- How often ENet's throttle drops in real play.
- Physics cost of collapsing welded towers and heavy or concave bodies.
- Whether the server can carry many ridden machines at once.
- The right cost points, the right "touched recently" time, the right per-owner share of a snapshot (a third is a first guess).
- Whether carrying near props forward with their last speed looks good at 4 Hz; needs a window.
- Cost of passing blame on contact.
- Whether more ENet channels need a version change (guess: yes).
- Correction size of predicted driving in crashes.
- The NPC stuck-position bug is not reproduced.
- The check teams' benchmarks used synthetic nodes; real cost after A1 must be re-measured in the game.
