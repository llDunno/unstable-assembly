# Slipstream (surf): how it is built

Owner S. Spec: `NEW_MODES.md` section A. This file says what exists and how to run it.

## Playing
- Mode `slipstream`, maps `surf_light` (First Light, 4 stages), `surf_spiral` (Twin Spiral, 6), `surf_over` (Overpass, 5, with checkpoints), `surf_custom` (a course from the ramp editor).
- Keys (all InputMap actions, rebindable through `bind_<action>` settings): W A S D and Space move and jump, the mouse steers.
  `surf_restart` R restarts the stage, `surf_restart_map` Shift+R restarts the run, `surf_practice` P toggles practice,
  `surf_save` X / `surf_load` Z save and load a position (Z again within a second goes further back), `surf_next` N / `surf_prev` B change stage in practice,
  `surf_ghosts` G, `surf_spectate` F (cycles runners, R or Space returns).
- Hold the strafe key towards the wall and turn the view the same way to gain speed; holding back or turning against the key loses it.

## Parts
| File | Role |
|---|---|
| `player/surf_move.gd` | the mover: one 60 Hz tick, Source style air acceleration, clipping, no friction on steep surfaces |
| `modes/s_brush.gd`, `s_space.gd` | collision: convex brushes traced with the hull swept in (exact bevels, no engine contacts) |
| `modes/s_course.gd`, `s_build.gd`, `s_course_view.gd` | course data and its sanitiser, the turtle that lays ramps, the meshes/collision/markers |
| `modes/s_sim.gd`, `s_log.gd` | run rules (pad cap, clocks, gates, checkpoints, kill floor) and the 3 byte input log |
| `modes/slipstream.gd` | server: events, validator, record verification, info for clients |
| `modes/s_verify.gd`, `s_records.gd` | server re-simulation of submitted logs; record book (`user://surf_records.json`) |
| `modes/s_client.gd`, `s_driver.gd`, `s_hud.gd`, `s_fx.gd`, `s_ghost.gd` | client: driver hook, HUD, wind/FOV/trails, ghosts, practice, spectating |
| `modes/s_lab*.gd`, `maps/surf_custom.gd` | Sandbox ramp editor (`tool:ramp`), share codes, custom course map |
| `maps/surf_*.gd` | the maps; `tests/s_*` the tests |

## Hooks in files of other owners
- `player/local_controller.gd`: `var surf`, one branch in `_physics_process`, one line in `place()`.
- `player/player_manager.gd`: `_sv_state` asks `world.mode.validate_move()` when the mode has it.
- `modes/sandbox.gd`: `setup_client()` attaches the ramp lab.
- `core/registry.gd`: mode, maps, `TOOLS["ramp"]`.

## Tests (headless, from the work folder)
`./gd run -- --no-ui --no-save --test=res://tests/s_sim.gd` (movement, determinism at 30/60/144 fps, seams, strafing),
`s_valid.gd` (validator), `s_lab.gd` (editor data), `s_maps.gd` (every map completed by the autopilot `SAuto`), `s_load.gd`;
`tests/s_run.sh <full|anticheat|forge|practice|lab>` for the networked ones.
Screenshots: `tests/s_shot.gd`, `tests/s_lab_shot.gd` (see the header comments).
