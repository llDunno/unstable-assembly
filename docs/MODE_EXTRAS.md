# Mode extras (team L1)

Twists, rule ballot, Game Master seat, challenge night, contraption awards and the host options of the modes. Paths are under `game/modes/`.
Everything is server-authoritative; clients only receive the `mx` part of the mode state (`MxRules.state()`) and show it (`mx_client.gd`).

| File | What it is |
|---|---|
| `mutators.gd` | The 12 twists, which mode accepts which (`FOR_MODE`), the draw for the end-screen vote and the queue that carries a choice into the next world |
| `mx_rules.gd` | Per mode instance (`RoundMode.mx`): active twists, timed effects, the movement numbers, the rule filters `RoundMode` runs after its own `rule_*` hooks, barrels and swaps |
| `mx_ballot.gd` | Mid-round rule ballot: three twists and "keep" for 15 s, opens by itself at 40 percent of a round, `/ballot`, `/propose` |
| `mx_gm.gd` | Game Master seat: 14 actions, cooldowns, a gap between actions, warning rings, the fair-play badge |
| `mx_night.gd` | Challenge night: playlist, points 5/3/2/1, podium data, the plaque in the Sandbox |
| `mx_awards.gd` | Contraption awards and the best-build vote (Sandbox) |
| `mode_options.gd`, `mode_options_ui.gd` | The table of host options and the controls the host dialog and the pause menu draw from it |
| `mx_client.gd` | Client: chips, ballot, Game Master bar, awards vote, podium, fog, giant props, rings, spotlight, slow motion |
| `mx_commands.gd` | `/night /awards /gm /ballot /propose /mutator /option` |

## Twists

Rule: the next round of a finished round has one twist. The end screen offers three that every mode on the map/mode vote accepts; players vote; an
untouched vote is a tie, so chance decides. `/map`, `/mode` and `/restart` start without one. Hosts switch twists off with `mutators=false`.
A ballot can add up to three twists to one round.

Movement twists (low gravity, no jumping, double speed, slippery) travel as four numbers (`PMsg.set_mods`) in the mode state, so late joiners get them with
the state; the local controller and the server's movement check read the same numbers. Props follow low gravity through `Prop.gravity_scale`.
One-hit keeps every living player at 1 health. Giant props scale shapes and visuals around the body origin on both sides (`MxProps`).
Allowed per mode: see `Mutators.FOR_MODE` (Sky Stack gets tiny pads, Brawl and Gun Game get barrel people, physics-only twists only where props lie around).

## Game Master

`/gm <player>` (admin or host) or the pause menu. The Game Master flies, holds nothing, cannot hurt or be hurt, and is left out of `members()` so scores, teams and
win conditions ignore them. Actions use where they look: drones, zombies, explosion, meteors, moon gravity, ice floor, fog bank, swap places, supply drop,
announcement (type a line), slow motion, spotlight, adrenaline, barrel drop. Explosions show a ring one second ahead. Slow motion changes `Engine.time_scale` on
every peer for 5 real seconds. The badge with the Game Master's name, the number of actions and the last one is on every screen. Keys 1 to 0, - = [ ] (actions `gm_1` to `gm_14`).

## Challenge night

`/night` (host or admin): six rounds, a twist in each, 5/3/2/1 points per round, the end screen of a round names the next one. After the sixth round a podium
with the three best highlights (from `ReplayServer.sent`) is shown for 22 s, the server goes back to where it was and the Sandbox shows a plaque
(a Screen gadget with the result; stored in `plaques.json` next to the saves). `/night stop` ends it.

## Awards

In Sandbox the server tracks, per builder: tallest structure (resting props and placed blocks, above the spawn level), fastest vehicle with a rider, longest vehicle
airtime, most welds in one machine, biggest drop of a structure within 4 s. `/awards` announces the winners, writes server records (`award_*` in `connect/records.gd`) and
opens a 30 s vote for the best build (one vote each, not yourself).

## Host options

A mode's options are one list in `mode_options.gd`; each is also a `server.cfg` key and a command line option, read through `Config.sv()` exactly as before
(`barricade_waves`, `deadlands_days`, `deadlands_pvp`, `lastzone_squad`, `mutators`, `mutator_ballot`). The host dialog writes them before hosting (`Config.args`),
the pause menu sends `/option <key> <value>`. They apply from the next round on.

## Tests (run from the work folder, ports 31000 to 31099)

`bash game/tests/l1_mut.sh`, `l1_gm.sh`, `l1_night.sh`, `l1_awards.sh`: a dedicated server plus real clients each. `./gd shot` scenes in `tests/l1_shots.gd`.
