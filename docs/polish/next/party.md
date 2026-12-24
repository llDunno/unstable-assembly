# Team party, waves 8 and 9 (agent/pol2_party, worktree P2party, ports 34530-34544)

Heist by night and by day, Time Loop (Echo Works), Robot League, Arcade Plaza, and a look at Whisper Hall. Build Telephone itself was not touched.
Everything below was run on the development PC (shared, so frame times are noisy: differences under about 1 ms are not claimed). Pictures: `deliver/party/` (gitignored): `repair/` (the 13 to look at first: before | after of this repair round, and the seven night | day pairs), `best/`, `pairs/`, `before/`, `after/` (the first round), `f1/` (everything made in the repair round, with `light/` for the numbers and the measurement pictures, `round/` for the scripted rounds).

## 0. Repair round (what was found, what was done)

| Finding | Result |
|---|---|
| A Godot process ran without the APPDATA override today (logs at 07:12 and 07:22) | **Cannot be attributed.** The team's report does not say; the logs are the owner's own folder and were not read. One honest slip of this repair round: `./gd import` (the very first command, as the task said) was run without APPDATA at about 08:49. It wrote no new log file (the `logs` folder keeps its 07:22 time); the folder's own time moved to 08:50:13, which may be this import or another team's process. Every other Godot process of this round ran with `APPDATA=<worktree>/scratch/ad_*`. The `gd` wrapper does not set APPDATA for `import`; the integrator may want it to. |
| Robot League mark "E enter your robot" never goes away and names the nearest bay | **Fixed and tested.** The league state now carries `bays` (peer id to bay) and `owners` (peers with a robot in). `RobotHud` marks only the bay of the local player, says "E change your entry" once the robot is entered, and shows nothing to a watcher without a garage. `p3_net_robots.sh` (dedicated server, client, late joiner) checks both fields. Pictures `repair/robots_garage_mark.png`. |
| Top-row seats only a modest improvement | **Agreed, then improved.** The glass round the pit was a metal foot and two panes (3 m): from the top row the rim covered the near part of the platform. Now one pane (2 m); the test checks the sight line to the near edge clears the rim (2.5 m up over a 2 m rim). The whole platform is now in view; the robots are still small (about 50 px wide at 1080p): that is the distance of the seats. `repair/robots_play_rim.png`. |
| Night core column thin and faint from across the map | **Fixed.** By night the upper piece is a beam: 90 m high (before 46), radius 0.7 at the foot and 1.6 at the top (before 0.5), alpha 0.4, starting 9 m over the balcony so the defenders never have it in their sight (an open tube: a cap seen from the balcony was a flat disc, visible in `after/heist_end.png`). Day: unchanged (faint, 46 m). `repair/heist_night_plaza_beam.png`. |
| A challenge night can draw the day version; "Heist Night on Vault Row night" | **Fixed and tested.** `MxNight.random_maps(id)` (variants are only picked by a host or a vote). Titles: the night is "Vault Row", the day "Vault Row (day)", so the labels read "Heist Night on Vault Row" and "Heist Night on Vault Row (day)"; the record board reads `RECORDS - VAULT ROW (DAY)` (25 characters, as long as the old night title). |
| Stale duplicated comment above `_lamps` | Deleted. |

Open points of the team, one by one:
- **Balcony view 11 % near-black on High and in compatibility**: the dark band was the rail (a row of `black` blocks along the open side). The rail is now `orange` like the deck's border (it is the same block in both versions: the test still finds 0 differing chunks). Now 0.1 % on High, 0.0 to 0.2 % on every level. `repair/heist_balcony_look_down.png`.
- **Frame time of the extra lights**: measured in one process, the same view with and without the spot lights (`--ab=1`, 30 frames each, seven views): High +0.36 ms (6.3 against 6.0), Medium +0.27 ms (2.4 against 2.1), Low +0.60 ms (3.7 against 3.1), compatibility +0.1 ms (noise: it already draws none, see below). A shared PC: the High and Medium numbers are inside the noise, the Low one is the largest. **Decision: the floodlights are skipped on Low and in the compatibility renderer** (`Quality.level() == 0`, one line in `_floods`), because without them the walls read the same: near-black 0.0 to 0.3 % on Low without them (against 0.0 to 0.3 % with), `f1/light/low_vault_row_inside.png` against `lownospots_vault_row_inside.png`. A test checks it.
- **Records**: the report said old records were set "by day". Wrong: at commit 3507985a (before this team) Vault Row was already `clear_day` (the light team's wave 6; the night with 36 % black was the version before). Records set since belong to a bright map and now sit on the night board of the same id; nothing to migrate for a map whose rules did not change. The owner's own data folder has no Heist record file (names only were looked at). Nothing written.
- **No test with a real second player, a dedicated server, a late joiner or a real vote**: now `tests/pl2p_net.sh` (see section "Files"): a dedicated server on `vault_row`, two real client processes that see the night (8 floodlights built from the id), the vote with the day as option 1, both vote for it over the network, the server switches to `vault_row_day`, and a third client joins late on the day map (day look, no floodlights, two core lights, a team): all pass. The clients also read the vote labels "Heist Night on Vault Row (day)". Not done: more than three processes, a human at a keyboard.
- **`pl1d_dress`, `pl1d_load`**: run (`--maps=echo_works,whisper_hall,vault_row`): dress PASS, load prints +13 % for Vault Row with the dressing (decor 3 ms with the lights). `pl1d_look` (pictures of the dressing, 1920x1080) was not run: it makes no pass or fail and the dressing did not change. The gate scripts were not run (not allowed to run the full gate).
- **Time Loop, other rooms**: pictured rooms 1, 4 (Three Doors) and 6 (Bridge Club) with the exit mark (`f1/tl_room*.png`): the mark sits over the far end even across the pit, with its distance. New: in the very first loop the plate gets a ring and "Plate 7 m" the same way until you stand on it (`repair/timeloop_first_loop_plate.png`): the hint says "the red plate" and the door is also red, and the plate was off the bottom right edge of the first picture.
- **Robot League bracket and result panels**: looked at (`f1/robots_start.png`, `robots_end.png`): the bracket board and the shared result panel read; not changed.
- **Whisper Hall, Echo Works**: looked at again (start, play, rooms): daylight, goal findable, nothing overlaps; `maps/echo_works.gd` is not on this team's list and nothing in it was wrong enough to touch. Build Telephone's own overlap of the faint "Build!" with its step card (the telephone team's) is still there at 0.4 s.
- Small extras found by looking: "Blue break into the red vault in 3" is now "Blue breaks into ..." (as the banner says), "0 thiefs inside" is now "0 thieves inside" (`party/heist_client.gd`).

**Fairness, measured again and corrected.** The first table compared each picture with ONE empty picture taken at the start; clouds and sky move between pictures, and the day's drift (610 pixels at 110 m) was counted as person. Now each picture with a person is compared with the empty picture taken just before it AND the one just after it; a pixel counts only when it differs from both (`pl2p_night.gd`, `--fair=1 --looks=5,11,23,37`: four different outfits, High). Pixels changed by more than 0.05 of luma, night / day:

| Distance m | 10 | 20 | 30 | 45 | 60 | 80 | 100 | 110 |
|---|---|---|---|---|---|---|---|---|
| outfit 5 | 1895 / 1833 | 525 / 498 | 261 / 245 | 163 / 150 | 120 / 109 | 62 / 67 | 46 / 52 | 46 / 42 |
| outfit 11 | 1825 / 1838 | 512 / 493 | 250 / 232 | 150 / 133 | 123 / 110 | 95 / 90 | 49 / 59 | 34 / 35 |
| outfit 23 (the darkest) | 1861 / 1742 | 455 / 442 | 212 / 195 | 92 / 86 | 82 / 70 | 36 / 38 | 36 / 35 | 10 / 7 |
| outfit 37 | 1926 / 1843 | 491 / 483 | 213 / 209 | 99 / 96 | 71 / 69 | 31 / 34 | 19 / 19 | 15 / 17 |

Night and day agree within about 10 % at every distance and outfit (night a little higher up close, because the dark ground makes the edge stronger). "Seen" (at least 12 pixels) out to 110 m in both versions for outfits 5, 11 and 37; for outfit 23 (dark clothes) to 100 m at night and 100 m by day in the final run (110 m by day in the one before: at 110 m it is 7 to 14 pixels, the edge of what 1280x720 can show). So a person is seen about as far by night as by day, and both teams have the same lamps. The earlier statement "night about 55 to 80 % of the day's" was the drift error; ignore it. Not tested: the compatibility renderer for this table.

## 1. Heist by night and by day

**One map, two ids.** `vault_row` is the night and the default; `vault_row_day` is the same file (`maps/vault_row.gd`, `is_day()` reads `id`) in the clear day. Registry has one new line. Same `generate()` (the test compares every chunk of the two worlds: 0 of 192 differ), same props, same rules, same layout; only the light differs (`sky()`, and the lights `build_decor` adds at night).
Why a map id and not a host option: the map id already travels everywhere (WELCOME, session change, the vote, `/map`, server.cfg `map=`, the host dialog list, `Registry.maps_for`). Nothing new on the wire (no message ids used, 700-703 are free).

- **Default is the night**: `Registry.maps_for("heist")` lists `vault_row` first, so "Play with others" (`preselect`), `_map_for_mode` and the host dialog take the night.
- **Host picks the day**: the map list of the host dialog and the pause menu shows "Vault Row" and "Vault Row (day)" for Heist; `/map vault_row_day`; server.cfg `map=vault_row_day`.
- **Players vote between rounds**: `RoundMode._make_vote` already offers the rematch on the same map and, as second option, "the same mode on another map of that mode", which is now the other light. Option 0 (nobody votes) stays the rematch, so the light never changes without a vote. Tested over a real network (section 0).
- **Another mode's vote and a challenge night never pick the day at random**: `MapDef.is_variant()` (default false; true for the day), used in one line of `_make_vote` and in `MxNight.random_maps`.
- **Records** are per map (`map|mode|cat`), so "Fastest break-in" has a night board and a day board.
- **Titles** are "Vault Row" (the night) and "Vault Row (day)"; the mode is "Heist Night".
- **Late joiners and a dedicated server** need nothing: they build the map from the id. The night adds only lights in `build_decor` (skipped on a dedicated server, tested; late joiner tested over the network).

**What the night is.** The `night` look (moon 44 degrees up, from the same side as the day's sun, so the gates are lit from the same side in both) plus fixtures that are real lights:

| Fixture | Where | Light |
|---|---|---|
| lamp blocks over each gate, a second and third pair of posts along the way out, a lamp on each rail post of the balcony, 4 floodlight posts on the corners of each wall top, 2 + 2 posts in the middle of the map | the shell and the yards, never in a cell a player may edit (tested) | the lamp blocks glow; `GlowLights` moves its pool lights to the ones nearest the camera (none on Low, as before) |
| floodlights: 4 spot lights per vault, no shadows, aimed at the middle of the vault, energy 2.0, warm | on the 4 floodlight posts, night only, **not on Low or in the compatibility renderer** | real light on Medium and High |
| core light (omni, team colour, range 18) and a two-piece column: in the vault up to the glass of the balcony, and by night a beam from 9 m over the balcony to 90 m (day: 4 m over it to 46 m, faint) | on each core, both versions (day: weaker) | the core is found from the yard and from across the map; the column never stands in the defenders' sight on the balcony |

Lamps are the same relative to each gate (the two vaults are translations of each other: tested), the four posts in the middle mirror about the centre of the world (tested). Nobody can switch a lamp off.

**One edit outside the party files that the night needed (`voxel/block_atlas.gd`, 1 line).** In the night look the shader skipped the bedrock lift together with the daylight cap, so the walls of Vault Row by night were black again (the old 36 % near-black: the light team's own eye view read 17.7 % black before this line). Now the bedrock lift (x4.4) applies at night as well; nothing else of the night art changes, and no other night map shows bedrock (Arcade Plaza's is underground). Please tell the light team.

**Measured (1280x720, same seed, `tests/pl2p_night.gd`, the same six places in both versions plus the light team's `eye0`; the light team's script `tests/pl1l_light.gd` unchanged and re-run: eye view 1.4 % night / 0 % day, high view 3.3 % / 0 %).**

Near-black share (luma < 0.08), night / day, in percent. High: final code. Medium: one revision earlier (the beam was a plain tube). Low: night is the final code (no floodlights), day from the run one revision earlier. Compatibility: final code (it is Low, so no floodlights).

| View | High | Medium | Low | Compatibility |
|---|---|---|---|---|
| yard (thieves' start) | 0.1 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.1 / 0.1 |
| gate | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.1 / 0.1 |
| inside (gate to core) | 0.5 / 1.0 | 0.0 / 0.1 | 0.0 / 0.1 | 0.1 / 0.1 |
| build (defender's spawn) | 0.2 / 0.6 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| balcony, looking down | **0.1** / 0.0 (was 11.4 / 0) | 0.0 / 0.0 | 0.0 / 0.0 | 0.2 / 0.0 (was 11 / 11) |
| plaza (far view) | 0.1 / 0.0 | 0.1 / 0.0 | 0.1 / 0.0 | 0.2 / 0.1 |
| first spawn, looking at the middle of the world (`eye0`) | 3.0 / 1.7 | 0.3 / 0.0 | 0.3 / 0.0 | 0.4 / 0.3 |

Nothing is over 10 % any more (the criterion: at most about 10 % at eye level; the worst is 3.0 %). Mean luma at night 0.34 to 0.57 on High (0.26 for the light team's high view), against 0.32 to 0.74 by day. The day's "inside" and "build" views moved between runs (0.45, 0.39, 0.32 mean): the global illumination settles differently from run to run; not from this change. Pictures: `repair/night_day_*.png` (night | day, the same seven places).

**Round by script** (`tests/pl2p_round.gd`, three bots and the local player, night and day, `f1/round/`): build, a wall in the vault, ready, break-in, the crack, the second break-in from the balcony: both versions pass, re-run on the final code. `v5_heist.gd` (54 checks) passes on `vault_row` and `vault_row_day`, re-run.

**Other Heist changes**
- The crack (a thief touches the core) is the finish of the first half: a shockwave ring, sparks and one short light at the core in the thieves' colour, from the pooled `Fx` helpers (caps and the Low form hold, the bright part passes `Comfort.flash_gate`). Seen by every client from the changed break-in time in the mode state, no new message; a late joiner does not replay an old crack. `f1/round/night_crack_a.png`.
- The thieves start facing the gate, every second one a step back (before: all faced the wall, the first slot looked at the pillar beside the gate; a teammate stood in the view). `HeistLayout.attacker_xf`.
- The thieves' card said "Break in / Touch the core before the time runs out" under a banner that says "touch the core" and an announcement "Break in!": the card is gone for the thieves (text taken away). Defenders keep "Your vault is under attack".
- The record board stood inside the first vault (middle of the team-0 spawns); `board_spot()` puts it in the open between the yards.
- A lone player in Heist sees the shared warm-up line "Waiting for players (1/2)": the mode needs two teams; no solo practice was added (not asked, and it would be a rule).

## 2. Time Loop (Echo Works)
- **Goal findable**: a goal mark (diamond, amber) over the middle of the exit with "Exit 28 m", at the screen edge when behind you, gone when you stand in it or the room is cleared (`party/tl_hud.gd`, drawn like the Heist core marker). **Repair round: in the first loop of room 1 the plate has its own mark (ring, "Plate 7 m") until you stand on it.**
- **The hint was wrong in the first loop**: room 1 said "Your last run is now a ghost" while the panel said "0 echoes". New `hint1` of room 1 for loop 1 names the plate and the bound skip key ("Stand on the red plate until the loop ends (X skips ahead). ..."); later loops keep the old hint.
- Not changed: the start and the cleared moment already had sound and cards; fall and skip text. The dedicated-server suite `tests/v5_net.sh timeloop` was not re-run (the HUD change is client drawing only).

## 3. Robot League
- **Spectators on the top row** of the seats (`maps/robot_arena.gd` `spawns`), **and, in the repair round, the glass rim one pane high** (see section 0). The platform is in view, the robots are small because the seats are far (the rim was a part of it, not all).
- **The garage screen is marked** while building: the usable ring, the bound key and "enter your robot" over the terminal of YOUR bay (from the state; "change your entry" once entered); behind you it sits low at the side it is on (`robots/robot_hud.gd`, `modes/robot_league.gd` `state()`). `repair/robots_garage_mark.png`.
- Not changed: bracket text, results panel, fight rules.

## 4. Arcade Plaza (Sandbox on `arcade_hall`)
- Spawns were a ring in the middle of the plaza that faced its own centre: half the players looked at the backs of the cabinets and at a sign. Now two rows north of the cabinets, everybody facing the screens (`maps/arcade_hall.gd`); the rule sign moved beside the way and names the real use key. `best/arcade_start_before_after.png`.
- The map stays the night (`night` look unchanged). Seen again (`f1/arcade_start.png`): the green "Chip running" label of the cabinet's chip floats over the cabinet's screen in the middle of the first view; it comes from `logic/gadget_view.gd`, not this team's file (see below).

## 5. Whisper Hall, Echo Works
Looked at twice (first round, repair round), not changed: both read in daylight, the goal is findable, nothing overlaps except the faint "Build!" behind the step card at 0.4 s (Build Telephone, the telephone team's).

## Files, tests, how to run
New: `tests/pl2p_unit.gd` (40 checks: both maps, the same blocks, titles and vote labels, the lamps, floodlights only by night and not on Low, the beam, the Time Loop plate, the Robot League rim, the small fixes), `tests/pl2p_night.gd` (the measurement above), `tests/pl2p_round.gd` (a round by script with pictures), `tests/pl2p_net.sh` with `pl2p_net_server.gd` and `pl2p_net_client.gd` (the vote over a network), `tests/pl2p_tl.gd` (Time Loop room pictures), `tests/pl2p_rb.gd` (the garage mark pictures). Changed tests: `tests/pl1l_unit.gd` (the lighting rule: one dusk, and **two nights: `arcade_hall` and `vault_row`**; 148 checks pass; run it on a clear-day map such as `--map=meadow`, as its header says), `tests/p3_net_robots.gd` (2 checks added: `bays`, `owners`).
```
APPDATA=<scratch> ./gd run -- --host --map=vault_row --mode=heist --port=34535 --no-ui --no-save --test=res://tests/pl2p_unit.gd
APPDATA=<scratch> ./gd run -- --host --map=vault_row_day --mode=heist --port=34531 --no-ui --no-save --test=res://tests/v5_heist.gd
APPDATA=<scratch> bash game/tests/pl2p_net.sh 34531          # dedicated server + 3 clients, the night/day vote and a late joiner
APPDATA=<scratch> bash game/tests/p3_net_robots.sh 34536     # Robot League over the network (about 100 s)
APPDATA=<scratch> ./gd shot 420 --resolution 1280x720 -- --host --map=vault_row --mode=sandbox --no-vsync --no-save --no-ui --port=34532 --seed=4242 --test=res://tests/pl2p_night.gd --out=<dir> --tag=high [--pl-quality=0|1|2] [--fair=1 --looks=5,11,23,37] [--ab=1] [--views=0] [--nospots=1]
```
Compatibility renderer: add `--rendering-method gl_compatibility` before the `--`.
`tests/v5_vote.gd` fails (heist, timeloop never offered after brawl): it fails the same way on commit 3507985a, so it is not from this branch (the shuffled vote after wave 1 rarely offers them).

## Text for `game/docs/DESIGN.md` (the integrator pastes it; this team may not edit the file)
In "One light": the night looks are now **two**: Arcade Plaza (sandbox, screens and neon) and **Vault Row by night** (Heist; `vault_row`, the default; `vault_row_day` is the same map in the clear day). The night look reads in Vault Row because of its fixtures (lamps, 8 floodlight spot lights on Medium and High, core lights and a beam over each core) and because the bedrock lift now also applies at night. Numbers: see sections 0 and 1 of `docs/polish/next/party.md`. Rule text of the test: one dusk, two nights, daylight everywhere else.

## Lines changed in files that are not on this team's list
- `core/registry.gd`: `"vault_row_day": "res://maps/vault_row.gd",` after `vault_row` (the order matters: the night is first).
- `core/map_def.gd`: `func is_variant() -> bool: return false`.
- `modes/round_mode.gd` `_make_vote`: the map drawn at random for ANOTHER mode skips variants (`.filter(... is_variant())`), one line.
- `modes/mx_night.gd` (repair round): new static `random_maps(id)` (3 lines) and `start` calls it instead of `Registry.maps_for(id)` (1 line).
- `voxel/block_atlas.gd`: the bedrock lift outside the `day_cap` condition (1 line moved, see above).
- `tests/pl1l_unit.gd`: the lighting rule test (above). `tests/p3_net_robots.gd`: 3 lines (2 checks and a comment). `gfx/light_look.gd`: comment only.
- Shared calls, not edits: `HeistClient` calls the underscore helpers `Fx._sparks`, `Fx._shockwave`, `Fx._sprite`, `Fx._flash` (no public wrapper exists).

## What the integrator must watch
- Merge order: `block_atlas.gd`, `round_mode.gd` and `mx_night.gd` are the files others may touch; the edits are one to three lines.
- The robot league state has two new keys (`bays`, `owners`) in `s["robots"]`; `RobotLeague.left()` now calls `push_state()` so a watcher who gets the free garage is told. Nothing is on the wire that was not already (the same mode-state message).
- Titles changed: `UIKit.map_title("vault_row")` is now "Vault Row" (it was "Vault Row night" in the first round, "Vault Row" before it). Anything that matched the title text should be checked (the unit test of this team does).
- `pl1d_look.gd` names `vault_row` and now sees the night (not re-run; `pl1d_dress` and `pl1d_load` were).
- The gate scripts (`tools/polish_gate*`) were not run.
- `./gd import` does not set APPDATA (see section 0).
- `logic/gadget_view.gd` (not this team's): the "Chip running" / "running" / "stopped" label of a chip floats over cabinets and robots (pictured in Arcade Plaza and Robot League); it covers the screen of the cabinet at the first view. A fix there is the owner of that file's.

## Not done / not tested
- Nobody played a real round with people at keyboards: the network test and the rounds are scripted (bots, test clients).
- The Heist build phase was pictured with bots only; nobody built a real vault under the lamps.
- A person in the fairness table is one pose (standing); moving people were not compared. Not measured: the compatibility renderer for the fairness table; Medium and Low and compatibility for outfits other than the default.
- A lone player in Heist waits for a second player (by design); Time Loop and Robot League play alone.
- Telephone, Echo Works map and Whisper Hall: unchanged. `tests/v5_net.sh` (the older suites) and the gate were not run in the repair round.
