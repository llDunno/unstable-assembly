# Lessons and the newer maps (team L5)

## Lessons
Three short worlds, reachable from the main menu (Lessons) and from the board next to the spawn in the Yard.
Each has three tasks that tick themselves off when the server sees them done; nothing asks a question.

| id | map | tasks |
|---|---|---|
| physics | `lesson_physics` | freeze a crate on the green platform (physgun, right mouse); weld both barrels to the pallet; fit a thruster to the cart and drive it over the line |
| wiring | `lesson_wiring` | wire a button to a lamp and press it; wire the toggle to the door and flip it; wire the timer's Count to the screen's Value |
| chip | `lesson_chip` | press the button three times (a chip counts); edit the chip so a press adds 2; add a line so the alarm lamp lights at 5 |

Files: `lessons.gd` (the list: titles, tasks, tips), `lesson_map.gd` (the shared world: walled yard, lobby, three bays, signs),
`lesson_physics.gd` / `lesson_wiring.gd` / `lesson_chip.gd` (a bay each: `_build` blocks, `_props` machines, `_wire` wires and chip code,
`check` the task conditions), `lesson_guide.gd` (server node: runs `check`, sends the panel text, gives the hotbar, runs the lobby board),
`lesson_board.gd` (a table with a screen and labelled buttons; also the Yard's lessons board), `lesson_menu.gd` (the menu screen),
`lesson_sign.gd` (wooden signs).

The panel on the left of the screen is `ui/yard_prompts.gd`: the guide sends the Yard's message (`YardGuide.YARD`) with a `title` and a
`hint` on top of the goals, so no new network message exists. Restarting a lesson, going back to the Yard and going on to the next lesson are
the three buttons of the lobby board; they call `Game.change_session`.

To add a lesson: add an entry to `Lessons.ALL`, a map file that extends `LessonMap`, and one line in `Registry.MAPS`. Tag every prop a check
needs (the 5th entry of a `_props` row) and extend `tests/l5_maps.gd` with the tags.

## Maps
| map | modes | idea |
|---|---|---|
| `harbour` | Fort Wars, Brawl, King of the Hill, Gun Game | container port at sunrise, mirror symmetric about x = 64, tower cranes, warehouses, rail line on the midline |
| `topout` | Sky Stack | the open top floor of an unfinished skyscraper, twelve pads between steel columns, golden hour |
| `neonrow` | Prop Hunt, Turncoat, Hide and Seek, Gun Game, Brawl | shopping street at night: twelve themed shops with loose stock, market hall, car park, cinema, arcade, fountain plaza |
| `frostline` | Hide and Seek, Barricade, King of the Hill, Turncoat, Brawl | log lodge, four cabins, frozen lake and ski lift in a snow bowl; the Beacon stands in the courtyard |
| `switchyard` | King of the Hill, Gun Game, Brawl, Barricade, Turncoat | misty railway yard: climbable trains, a signal gantry catwalk, engine shed with pits; the Beacon stands under the gantry |

`maps/map_kit.gd` has the shared builders (containers, stairs, discs, a tower crane, mirroring).
Tests: `tests/l5_maps.gd` (offline), `tests/l5_spots.sh` (spawns in every mode), `tests/l5_soak.sh` (int_soak for every map and mode),
`tests/l5_barricade.gd`, `tests/l5_lessons.gd` (all three lessons end to end), `tests/l5_lesson_net.sh` (dedicated server, late join), `tests/l5_yard.gd`.
