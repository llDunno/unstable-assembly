# Team arena (wave 9): Gun Game, Blaster Brawl, King of the Hill, Sky Stack, Fort Wars, Prop Hunt, Hide and Seek

Branch `agent/pol2_arena`, from `3507985a`. Ports 34560-34574 used, no message id used (707-709 untouched), no new asset, no new rule number. Everything below is
client-side drawing, text, or one start-up change in `RoundMode`; the server rules, times, damage and scores are exactly as they were.

## What was built and how to use it

| Where | What | How it is used |
|---|---|---|
| `modes/round_mode.gd` | `RoundMode.mark3d(kind, text, px, range_m)`: a world marker in the Marks language (shape from `ui/marks.gd` as a billboard through walls, text under it; children `Shape` and `Text`) | `add_child(mark3d(Marks.Kind.GOAL, "HILL"))`; used by the hill, the Gun Game leader, the Fort Wars cores, the Brawl pickups and barrels |
| `modes/round_mode.gd` | `_warm_vote_scripts()`: the first call of `on_start()` per process asks `ResourceLoader.load_threaded_request` for every map and mode script | nothing to call; it is the fix of the "touching tags a hider" failure below |
| King of the Hill | the hill is a goal diamond with "HILL" (and "NEXT HILL" in the last ten seconds); the beam and the walls of the zone thin out when the camera is near (inside the ring the walls are 30 %), so holding the hill no longer puts an amber slab over a quarter of the screen; materials are made once and recoloured | automatic |
| Gun Game | the leader's tag is a goal diamond plus "LEADER name L6"; rule sentence fixed ("the first to kill with the knife wins") | automatic |
| Blaster Brawl | strip in the score slot: "Kills 4 of 15" (or "Drones" when alone) with a bar; pickups say HEALTH or REPEATER from 28 m (ring mark); explosive barrels carry a danger triangle from 26 m | automatic |
| Fort Wars | the Red / Blue chips (which showed core health as if it were a score) are replaced by a strip in the score slot: each team's shape, "Red core", a bar and the number (`state()["uses_teams"] = false`); a chevron "YOUR CORE" and a diamond "ENEMY CORE" over the two cores; when the fight starts the blaster (slot 9) is selected; "Your core is under attack!" as a warning line with a triangle when your core loses health; the objective is "Destroy the enemy core" (solo: "Defend your core from the drones") | automatic |
| Sky Stack | one panel in the score slot: "Your stack 2.4 m" and below it the par (alone: "Par 6.0 m", "Par 6.0 m: reached") or the best of the others ("Highest: Ada 3.4 m", "You lead"); hidden under One Shared Tower, which has its own panel. `state()` carries `solo` now | automatic |
| Prop Hunt | role panel in the left rail: HIDING with "Press E on a prop to turn into it. Seekers come in 12 s", then "You are a Barrel A. Stay still. E on another prop changes it" or "You are not hidden! ..."; SEEKING with "Shoot the prop that does not belong. A miss costs 5 HP" (the price of a miss was told nowhere). Keys come from `KeyNames.action("use")` | automatic |
| Hide and Seek | hider hint says the whistle is heard by the seekers and wraps in its rail; solo banner in the build phase said "Hide!" to the seeker, now "The decoys are hiding" | automatic |
| `tests/pl2a_shots.gd`, `tools/pl2a_pictures.sh` | pictures of the moments that matter in a staged round on a real listen host (hill held, contested, moving; leader; pickup, score; both cores, core hit; stack; hider disguised, seeker) | `tools/pl2a_pictures.sh <outdir> [koth gungame brawl fortwars skystack prophunt hideseek]`, one process at a time, 1920x1080 on the invisible desktop, APPDATA in `scratch/pl2a_appdata/<name>` |

## The failure "touching tags a hider" (tests/p_mode_round.gd --mode=hideseek)

The game rule was right and the test was too strict about something real. The tag ended the two-player round at once, and `RoundMode._make_vote()` builds
every map (`Registry.maps_for` builds all 33 maps for every offered mode) and every mode to read their names: on a cold process this compiled all those scripts at the
moment the round ended. Measured on the shared PC, headless: **4.7 s** for the first round end of a process (1.8 s for the maps, 2.8 s for the modes), 47 ms for the next one.
The test waited 2 s for the tag. A real host would freeze for 2 to 5 s at the first round end after launching (the same stall exists in every round mode).
Fixed in the game (`_warm_vote_scripts`, threaded load while the round starts; with 6 s of lead the vote took 7 ms) and the test window is now 8 s, with a comment.
After the fix, with no lead at all, the first vote still took 1.9 s: the thread had barely begun. Not measured on a real round length with a real player.

## Repairs after the review of the merge (second round)

| Finding | Reproduced | Fix | Test |
|---|---|---|---|
| Fort Wars Tab list lost its team blocks | picture `deliver/arena/before4/fortwars_tab.png`: one flat list | `state()` carries `tab_groups` (`[[team, heading], ...]`, not in solo); `ui/scoreboard.gd` groups by team when `uses_teams` or `tab_groups` is set, takes the heading text from the mode and draws the team shape beside it. Fort Wars: "Red team   core 26". Prop Hunt ("Hiders", "Seekers") and Hide and Seek ("Hiders   2", "Seekers   1") had the same flat list since before this wave, they use the same key | `e_mode_round --mode=fortwars` prints `Tab groups by team without chips`; picture `after4/fortwars_tab.png`, `prophunt_seeker_tab.png` |
| Late joiner in a solo Fort Wars round told the core is the ENEMY CORE | `e_mode_round --mode=fortwars --solo` with the fix switched off: `FAIL a late joiner ... on team 1 (2)`: `joined()` balanced him onto empty team 2, where the first player's blaster could hit him and the only core read as enemy | server: in a solo round a joiner goes to team 1. Client: whoever is on no team (spectator) gets neutral words, "RED CORE" and "BLUE CORE" with the goal diamond, never "ENEMY"; the strip stays | same test (`a late joiner in a solo round is on team 1 (1)`); picture `after4/fortwars_spectator.png` |
| Prop Hunt hint "You are a Barrel A" | picture `07_prophunt_hider_disguised_after.png` | `PropHunt.look_name()` strips a trailing variant letter or number ("Barrel A" -> "Barrel", "Pan 006" -> "Pan"); the hint reads "You look like: Barrel. Stay still. E on another prop changes it" | `e_mode_round --mode=prophunt` prints `a disguise reads as the thing`; picture `after4/prophunt_hider_disguised.png` |

Rerun after the repairs: `e_mode_round --mode=fortwars` and `--solo`, `--mode=prophunt` PASS; `p_mode_round --mode=hideseek` and `--solo` PASS (touching tags a hider: ok);
`pl1m_layout.sh` fortwars and prophunt PASS; `v3_listen.sh` `[v3] PASS v3_server checks=189 fails=0`. Pictures of the repairs: `deliver/arena/best/11` to `14` (11 and 12 have a before).

Extra lines in a file that is not on the list: `game/ui/scoreboard.gd` (about 8 lines: `tab_groups` heading and the team shape in the heading; the integrator should watch that a mode which sets
neither `uses_teams` nor `tab_groups` still gets the flat list, as before). Seen, not touched: a player on no team (spectator) is listed in no block of a grouped Tab list.

## Gate items, tests, printed values

| Item | Test | Printed |
|---|---|---|
| 75 (nothing overlaps) | `game/tests/pl1m_layout.sh 34570 scratch/layout1 <mode>` (one mode at a time; fortwars, prophunt and hideseek added to its MAP table) | `[pl1m] PASS layout <mode>` for koth, gungame, brawl, skystack, fortwars, prophunt, hideseek; 4 sizes (1280x720 at 75, 100, 150 %, 1024x768 at 150 %), build and play |
| 91, 92 (start, end, win, lose, last ten seconds) | `game/tests/pl1m_cues.sh 34570 scratch/cues1 <mode>` | `[pl1m] PASS <mode>` for all seven |
| rounds | `p_mode_round --mode=hideseek|koth|gungame` with `--solo`, `--n=3`, `--n=4`; `e_mode_round --mode=fortwars|skystack|prophunt|brawl` with and without `--solo` | all PASS |
| round variants (swap sides, tower, spot, rearrange, hill, rungs, walls) | `tests/v3_listen.sh 34570` (host plus two clients, 3 processes) | `[v3] PASS v3_server checks=189 fails=0` |
| 97 (no meaning by colour alone), world markers | pictures only: hill diamond, leader diamond, core chevron and diamond, pickup ring, barrel triangle, team shape on the core strip | a person has to judge them; no script reads pictures |

Two test fixes found while running: `p_mode_round --mode=gungame --n=3` and `--n=4` failed "late joiner takes the lowest level" because the test compared with
players a and b only (the game gives the lowest of everybody: correct); and `--mode=hideseek --solo` raised a null error when one touch took two decoys that stood together.

## Pictures

In `deliver/arena/` (gitignored). `before/` is this branch's code before any change, made by the same script; `after3/` is the final code. The ten pairs are in `deliver/arena/best/`
(`NN_name_before.png`, `NN_name_after.png`, 1920x1080):
01 hill held (the beam no longer covers a quarter of the screen), 02 hill moves soon (diamond over the hill and over the next hill), 03 Fort Wars own core (strip with core health,
"YOUR CORE", blaster in hand), 04 enemy core before and core hit after ("Your core is under attack!"), 05 Brawl with kills and pickup labels, 06 Sky Stack stack height, 07 Prop Hunt
hider (before: nothing on screen; after: "You are a Barrel A. Stay still."), 08 Prop Hunt seeker ("A miss costs 5 HP"), 09 Gun Game leader mark, 10 Hide and Seek hider hint.
The pictures stage states with fake players that stand where the script puts them; they show the interface, not play.

## Lines changed in files that are not on the team list

- `game/data/mode_rules.json`: the Gun Game sentence ("the first to win with the knife wins the match" read as nonsense). One line. `tests` that check "one short sentence" still hold.
- `game/tests/p_mode_round.gd`: the tag window (2 s to 8 s), the late-joiner check, a null guard in the solo hide-and-seek loop.
- `game/ui/scoreboard.gd`: the Tab list takes a mode's `tab_groups` (see "Repairs" above).
- `game/tests/pl1m_layout.sh`: three entries in the MAP table (fortwars, prophunt, hideseek). The gate's `layout` step still runs its 12 modes; it can take these three when someone has time.
- New files: `game/tests/pl2a_shots.gd`, `tools/pl2a_pictures.sh`.

## What the integrator must watch

- `RoundMode.on_start()` now starts a threaded load of every map and mode script once per process. Check a server start in the real game for log lines from the loader; none were seen here.
- Fort Wars now reports `uses_teams = false` in its mode state (the old chips are gone on purpose). Anything that expects chips for Fort Wars (a picture script, `tests/d_shot.gd` stages its own state) is unaffected, but a gate rule that counts team chips would not see it.
- Fort Wars selects the blaster on the client when the hotbar first holds a weapon in the PLAY phase. Gun Game, Brawl and King of the Hill already have the weapon in slot 1.
- Sky Stack's panel reads `Game.players[...].score` (decimetres, as before) and `Game.mode_state.solo`/`par`.
- The Brawl barrel mark scans `world.props.props` every 0.7 s on each client; with a hundred props that is a hundred dictionary reads, not a measurable cost.

## Not done, not tested

- Nobody listened to anything; no sound was changed.
- Real players: not tried. All rounds are scripted with fake players (they stand where the script puts them), so combat feel, bot movement and a real hide-and-seek search were not seen. The pictures
  stage states (a hill held and contested, a leader, a core hit), they are not recordings of play.
- Hide and Seek and Prop Hunt hiding screens (seeker blind for 20 and 30 s) are unchanged; they are long for the seekers by design and the times are rules.
- Round variants: only the shared `v3_listen` test was run; their panels were not pictured.
- Maps: Arena, Stack Pads and Town were looked at in daylight in the pictures and left alone; no map file was changed.
- The first-launch Yard, the end-of-round result panel and the rematch vote are other teams' layers; the end panel was not re-examined.
- Compatibility renderer and Low quality were not looked at.
