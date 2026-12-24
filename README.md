# Unstable Assembly

A multiplayer physics sandbox made with Godot 4.8. Dig and build with blocks, grab, weld and wire physics objects, drive cars,
play round-based modes, and script machines while the game runs. A non-commercial hobby project.

![The Yard, the starting map](docs/pictures/yard.jpg)

| Whisper Hall | Heist |
|---|---|
| ![Whisper Hall](docs/pictures/whisper_hall.jpg) | ![Heist](docs/pictures/heist.jpg) |

## State of the project
**Development has stopped. The project is shared as it is**, at version 0.5.0-beta. It runs and can be played, but it is not finished.

- This version loads and passes its basic tests, but it did not get the full final check that a release would have had.
- It cannot join games of the older beta 4 builds.
- The game feels smooth up to about 100 moving objects. Above that, distant objects update less often.
- It was never measured with more than four players.
- Two pieces of work are not in here because they were not finished: faster grabbing on slow connections, and keeping a player's
  builds after a lost connection.
- `docs/TODO.md` lists the open faults and ideas. Notes in `docs/` were written during development, and some are out of date.

## Get it running
You need [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET).

1. Download or clone this repository.
2. Open Godot, choose **Import**, and pick `game/project.godot`. The first import takes a few minutes.
3. Press **F5** to play.

The in-game modeler uses a small native library that is included for Windows and Linux. Saving clips as video also needs FFmpeg,
which is not included (see `game/CREDITS.md`).

### Playing with others
Host from the game's menu. Friends join from the list on the same network, or by address. The game uses UDP port 24565.

A dedicated server:
```
godot --headless --path game -- --server --map=meadow --mode=sandbox
```
Join it from the command line:
```
godot --path game -- --connect=127.0.0.1:24565
```

## For developers
The scripts need Windows with Git Bash.

| What | Command |
|---|---|
| Fetch Godot and the export templates into `.tools/` (about 1.4 GB) | `bash tools/setup.sh` |
| Import the project | `./gd import` |
| Check that every script loads | `./gd run --headless -- --no-save --no-first-run --test=res://tests/pl3_load_all.gd` |
| Take a screenshot without opening a window | `./gd shot 60 -- --host --map=town --test=res://tests/int_shot.gd --out=town` |
| Score the polish items | `tools/polish_gate.sh --quick` |
| Build the client and server packages | `powershell -ExecutionPolicy Bypass -File packaging\build.ps1` |

| Folder | Contents |
|---|---|
| `game/` | The Godot project. Start with `game/docs/DESIGN.md`; `core/` is the shared part |
| `game/tests/` | Tests: unit tests (`*.gd`) and tests with several processes (`*.sh`) |
| `docs/` | Plans, reviews and notes from development |
| `packaging/` | Export script, server settings, readmes for players and servers |
| `relay/` | Optional small service for join codes |
| `ext/` | Source of the native modeler library |
| `tools/` | Asset import, model generators, helper scripts |

## Credits and licences
The project's own code and documents are under the [MIT licence](LICENSE). Included third-party work keeps its own licence:
art and sound are CC0, the fonts use the SIL Open Font License. Sources and the licences of all included libraries are in
[`game/CREDITS.md`](game/CREDITS.md).

Much of the code, the scripts and the documents were written with Claude Code.
