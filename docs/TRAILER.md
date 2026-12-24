# The trailer (60 s, filmed from the game itself)

Every picture in the trailer is real game footage: a real map, real mechanics, real physics, a scripted camera. Staging (placing
props, scripted players, time of day, triggering an event) is allowed, faking a feature is not. Everything is a script, so the
whole film can be shot again after the visual polish with one command.

## Rerun

    ./gd import                     # once per work copy and whenever a script was added (new class names)
    tools/trailer_check.sh          # compiles the trailer scripts in a few seconds
    tools/trailer.sh A1             # film one shot  -> trailer_out/raw/A1.mp4 (1920x1080, 60 fps, with the game's sound)
    tools/trailer.sh all            # film every shot that has a script
    TRAILER_PREVIEW=-0.5,0,1,2 tools/trailer.sh A1    # no movie: stills at those shot times in trailer_out/preview/ (about 20 s)

`trailer_out/` is not in git. Raw files are encoded to H.264 (NVENC, constant quality) with AAC sound and the AVI is deleted
(`TRAILER_KEEP_AVI=1` keeps it). Each file holds the cut plus 0.5 s of handle on both sides, so a shot of 2.0 s is a 3.0 s file and
the edit starts the cut 30 frames in. No window ever reaches a monitor: the game runs on the invisible desktop of
`tools/run_hidden.ps1` (as `./gd shot` does) with Movie Maker (`--write-movie --fixed-fps 60`). Ports 33900-33949, one per shot
(`slot` in shots.json). Two things the script does that are not obvious:

* `--disable-vsync` is essential. On the invisible desktop vsync waits 260 ms per frame (4 frames per second).
* The movie size comes from project settings, so the script writes `user://ovr.cfg` (1920x1080, borderless) like the clip renderer does.
  The instance deletes it at start. A lock in `.tools/trailer_ovr.lock` makes concurrent runs from different work copies take turns.

Render time (RTX 4070, highest graphics level): boot and staging 5-10 s, then about 2.6 s of wall time per second of film
while recording (23 fps). A 3 s file (A1) takes 30 s in all. Staging runs with the 3D view off, so waiting for belts to fill or fire
to spread costs sim time only (about 40 frames per second).

## The film rig (game/trailer)

| file | what it is |
|---|---|
| `shots.json` | the shot list: id, script, map, mode, seconds, slot (port), cut time in the 60 s edit, caption, extra game arguments |
| `trailer_rig.gd` | the entry point (`--test=res://trailer/trailer_rig.gd --shot=ID`): waits for the world, runs `setup()` with 3D off, settles 90 frames, records seconds + 1.0 s, writes the status file the encoder reads (first recorded frame) |
| `trailer_shot.gd` | base of a shot: `setup()` (coroutine, sim clock, before the camera rolls), `play()` (events inside the cut), `camera()`, `frame(t, dt)` |
| `cam_path.gd` | camera moves: `dolly`, `spline` (Catmull-Rom), `orbit`, `follow`, free function; look-at point/path/callable; `lens`, `roll`, `whip`, easing; moves go straight on past their ends so handles keep moving |
| `puppet.gd` | scripted players: the game's own RemotePlayer (real human character, real animation tree, held tool and beam anchor) driven at the movie's fixed frame time; `walk`, `face`, `hold("physgun")`, `grab`, `aim_hold`, `release` (the real ToolServer calls), `sit` (real seat code) |
| `check_scripts.gd` | what `tools/trailer_check.sh` runs |

Rig calls available inside a shot: `rig.puppet(slot, feet, yaw, preset)`, `rig.sun(elevation, yaw)`, `rig.dof(focus, transition, amount)`
(far-side depth of field, cheap), `rig.wait(s)`, `rig.until(t)`, `rig.park_local(pos)`, `rig.prop_near(def_id, pos)`, `rig.hide_ui()`.
HUD layers, every Label3D (signs, name tags) and the host's own body are hidden automatically (a sign board stays as a bare board).
Outfit presets for `puppet()`: 0 site foreman, 1 weekend, 2 lab, 3 courier, 4 rainy day, 5 workshop, 6 field trip (shorts, sandals: avoid), 7 wasteland.
Not in the rig: motion blur (Godot has none built in and a cheap one does not exist); depth of field is there.

Shot time `t`: 0 is the first frame of the cut, `seconds` the end, -0.5 and +0.5 the handles. Camera moves are built over the whole
span `rig.path()`, events use `rig.until(t)` or `frame(t, dt)`.

## Shot list (60.0 s, cut grid 0.5 s = one beat at 120 BPM)

The storyboard says 25 shots but lists 26 (A1-A4, B1-B5, C1-C4, D1-D8, E1-E4, F1); the times add up to 60.0 s with all 26.
Captions (all true; assert `Registry.MODES.size() >= 21` before burning "20+ MODES", 23 at c1200db):
BUILD ANYTHING (B1), WIRE IT. DRIVE IT. (B4), RUN A FACTORY (C1), 20+ MODES (D1), BREAK IT ALL (E1).

| id | at s | s | group | map / mode | what | status |
|---|---|---|---|---|---|---|
| A1 | 0.0 | 2.0 | 1 | yard / sandbox | player holds the red car in the physgun beam, swings, lets go; car leaves frame right | filmed |
| A2 | 2.0 | 2.0 | 1 | yard | the car arcs across the plaza into a pile of barrels and crates | |
| A3 | 4.0 | 1.5 | 1 | yard | catapult button, ram fires a pumpkin at the target | |
| A4 | 5.5 | 2.5 | 1 | yard | four players at work, crane up and forward | |
| B1 | 8.0 | 2.5 | 1 | yard | a wall goes up row by row, glass beside it | |
| B2 | 10.5 | 2.0 | 1 | yard | wheels and seat go onto a sofa | |
| B3 | 12.5 | 2.0 | 1 | yard | wire drawn, lamp counter counts | |
| B4 | 14.5 | 3.0 | 1 | yard | the sofa car drives out through the gate | |
| B5 | 17.5 | 2.5 | 2 | race_ring / racecircuit | three carts through the banked corner | |
| C1 | 20.0 | 3.5 | 2 | millrace / millrace | production line, matched-speed dolly | |
| C2 | 23.5 | 2.5 | 2 | millrace | the press stamps a plate | |
| C3 | 26.0 | 2.5 | 2 | millrace | last crate onto the pickup, it drives off | |
| C4 | 28.5 | 3.5 | 2 | millrace | the lighthouse lights, crane up | |
| D1 | 32.0 | 2.5 | 3 | surf_over / slipstream | runner surfs ramp, flies the gap | |
| D2 | 34.5 | 2.5 | 2 | tidewater / flood | the sea rises, four rafts lift off | |
| D3 | 37.0 | 1.5 | 2 | tidewater | one raft at water level | |
| D4 | 38.5 | 3.0 | 3 | town / barricade | the Beacon truck with the crowd behind | |
| D5 | 41.5 | 2.5 | 3 | wasteland / lastzone | the ground breaks away, a runner jumps the gap | |
| D6 | 44.0 | 3.0 | 3 | bunker / traitor | lamps go out one by one, flashlights snap on | |
| D7 | 47.0 | 1.5 | 2 | robot_arena / robots | two robots collide | |
| D8 | 48.5 | 1.5 | 3 | stackpads / skystack | the tower leans and falls at the lens | |
| E1 | 50.0 | 2.0 | 2 | millrace | the burning plank bridge | |
| E2 | 52.0 | 1.5 | 3 | town | chain of barrels blows a hole in a wall | |
| E3 | 53.5 | 1.5 | 3 | town | thrown car through a block wall | |
| E4 | 55.0 | 2.0 | 1 | yard | everything at once, the A4 crane in reverse, pumpkin to the lens | |
| F1 | 57.0 | 3.0 | 1 | yard | UNSTABLE ASSEMBLY built from blocks, two lines, last block placed | |

Groups: 1 = Yard stage (one host, ten shots), 2 = machines, vehicles, water, 3 = round modes and Town destruction. Shot scripts for
groups 2 and 3 go in `game/trailer/takes/<id lower>.gd` next to A1; a shot that has no script is skipped by `tools/trailer.sh all`.
Cut rules from the storyboard: every cut on a beat, motion left to right through 0-32 s, alternating in the montage, toward the lens in the chaos act,
third-person or free cameras only, humans (not the bear avatars), no HUD or name tags.

## Notes from filming A1 (read before writing the next shot)

* The Yard car is held by a puppet through `ToolServer._sv_req/_sv_aim` (the real grab, the real spring). It was placed upright
  under the hold point first, otherwise it tumbles on the way up. The throw velocity is staged (`release(velocity)`), the release is real.
* Sound: the game plays no hum for a held prop, only one-shots (grab, release). A1 has the release thump at shot time 1.0 s (about -16 dB RMS)
  and silence before it. The edit has to carry the beam hum from the game's own audio folder or leave it out.
* Sign boards stay in the picture as bare brown boards (their text is Label3D and is hidden). Keep them out of frame or low in frame.
* With `rig.dof()` the far side softens, which also hides the sparse plaza; the beam near the gun is slightly soft with it on.
* The characters are the realistic humans (`HumanChar`), outfit from `HumanChar.presets()`, tool model and beam come from the game.

## Notes from filming group 3 (D1, D4, D5, D6, D8, E2, E3)

* Shot scripts: `takes/d1.gd d4.gd d5.gd d6.gd d8.gd e2.gd e3.gd` (ports 33930-33939 were not needed, the slots of shots.json are used).
* A stuck instance after a script that does not compile: `tools/trailer_check.sh` first, the rig then quits but the hidden desktop process can linger; stop it by id.
* Impact breaks (E3): a hit breaks at most 6 blocks, a prop that has just been let go does no damage for 0.4 s (`impact_grace`, the shot sets it to 0), and a car stops
  in a wall for the 0.2 s gap between two hits. E3 therefore sends a volley of five crates first, the car follows through the hole.
* E2: barrels 2.4 m apart do not set each other off (a blast does 23 damage to a 47 hp barrel at that distance), the bangs are timed by the shot, each a real barrel blast.
* D5: the ring and the ground removal are the mode's own (`--lastzone_variant=1 --rule-scale=0.1`), V4Ground is stepped 12 times a frame so that it keeps up with ten times
  the speed. The zone wall (cylinder shader) is the game's; the runner is small in the corner view.
* D6: the Bunker lamp blocks are swapped to their `_off` twins in four groups (what the base's own blackout does for a whole room); the flashlight beams are the game's
  `FlashView`, its flat beam mesh is removed (it draws as a big white wedge up close), the light stays.
* D8: sandbox on the Sky Stack map (Sky Stack mode does not let a scripted player use the physgun). The tower is held frozen until the camera rolls, then thawed.
* D4 and D1 use the real mode/sim: D4 is the Rolling Fortress truck with eight more runners behind it, D1 plays the game's own surf simulation and autopilot back on a runner.

## The edit (second cut, after the critic's review)

    ./gd import && tools/trailer.sh all     # only when the game changed and the raw takes must be filmed again
    python game/trailer/edit.py             # the film: build/trailer/trailer_music.mp4, trailer_game_sounds.mp4, contact_sheet.jpg (checks included)

`game/trailer/cutlist.txt` is the whole edit (one shot per line: start, length, slide into the raw file, caption, caption place, sound tail). `game/trailer/sfx.txt`
lists the few sound cues laid in from the game's own files. `edit.py` asserts that the list adds up to 60.0 s on the 0.5 s grid, that `Registry.MODES` has at least 21
entries before "20+ MODES" is burned in, and that every sound cue is a file of `game/assets/sounds`. `verify.py` (called by `edit.py`) runs ffprobe, loudness and true peak,
black and frozen frame detection and writes a contact sheet (one frame per 0.5 s).

Output: 1920x1080, 60 fps, 3600 frames, 60.000 s, H.264 (NVENC, constant quality; `--enc h264_mf` or `libopenh264` are the fallbacks of this LGPL build), yuv420p, bt709,
faststart, AAC 256k 48 kHz. Both films are about -16 LUFS integrated, true peak under -1.4 dBTP (limiter ceiling -2 dBFS before the AAC encoder).

### What changed against the first cut

| item | change |
|---|---|
| D6 | grey wedge flash fixed: `FlashView._beam_mesh` is replaced by an empty mesh before the lights exist (the mesh was only removed after the first frame in which it was drawn). Lamps out at 1.2 to 2.4 s, flashlights snap on at 2.5 s = 46.5 s, the beat of the music gap |
| D3 | dropped. D2 was retaken low across one raft with its crew, the real sea rising 7 to 10; the raft carries no barrels or crates (they made it ride under water). D2 now has D3's time |
| F1 | title rebuilt in the game: BLOCK over YARD in amber blocks (two deep) on a black block board, low camera, last (white) block placed by the real place request at 57.5 s. No overlay |
| C2 | the press model has no animated ram in the game (`machine_view.gd` animates only drill, smelter, generator, waterwheel, bin), so a press shot cannot be made. C2 is now the smelter of the line (fire, smoke, ore on the belt, workers) with a push-in. Not a "stamp" shot |
| C3 | one crate already on the bed, the second lowered to the middle of the bed, then driven off |
| C4 | the beam is held 50 to 140 degrees off the camera axis, it no longer sweeps over the lens and greys the picture. Still the game's flat translucent beam |
| A4 | closer crane (13 m from the wall instead of 22), 3.5 s |
| A3 | dropped (the catapult shot was limp). A2 got half a second, A4 a second |
| E-act | order E1, E4, E2, E3: the act ends on the car through the wall at the lens at 57.0 s; "BREAK IT ALL" moved to E4. E3 starts 0.2 s into the take so the hole is made on screen |
| D1 | 2.0 s (the frozen last second is cut), D2 starts at 34.0 |
| captions | no box, amber with an outline and a soft shadow, 118 px, 3 frame snap on the beat, a place per shot (`cpos`) that keeps them off the action |
| sound | the game's own ambience loop as a quiet bed under the whole film (no digital silence), the game's own sounds for events whose sound the movie writer did not record (`sfx.txt`: physgun hum and release, block placement, switch clicks, falling blocks, lamp relays), a gentle compressor on the game track, music lifted 5 dB for the intro with a low hit at 0.0 s (the game's `explode.wav`, low-passed) |

The music bed is the first cut's (`game/tools_dev/gen_trailer_music.py`), so the act anchors 8, 20, 32, 44, 47 (blackout gap 46.5 to 47.0), 50 and 57 s were kept; the soft ticks
of the music no longer fall on every cut.

### Why the factory act is still 12 s

The critic asked for 8.5 s. The music bed has its section hit at 20 s and 32 s, so the act keeps its length; the time went to a longer C1 (4 s), a longer C2, C3 and C4.
After the polish stage, regenerate the music with new anchors and shorten the act.

### Still weak (honest list)

* No shooter / PvP shot: the game's shooting is only in D4 (defenders on the truck), D6 (armed crew) and nothing player against player. Needs a scripted firefight staging.
* A1 still shows the blank brown sign board; A2 the car is small in a mostly empty sky; B1 is a plain wall; B5 carts are small (nothing retaken).
* C2 is not a press. C4's beam is a flat translucent wedge and a pale sphere sits round the lamp (the game's own look).
* D2: the raft rides low, water comes over the deck near the end; the cut stops before the raft breaks up. The sea gives a white foam sheet for 0.3 s.
* D5 starts in dust haze and the runner is tiny; D7's robots sit pushed together after the impact (cut shortened, slid to the impact).
* E1 flames are a row of flat tufts, E4 is wide, E3's upper wall rows hang in the air.
* Sound: the game has no sound for belts, water, fire or the machines. The game-sounds version therefore has loud shots with game sound (A1, B2, B5, D1, D4, E2-E3) and
  quiet ambience under the rest (about 15 dB lower). I did not listen to either film.
* Colour matching is only the shared light curve; D7 and D6 keep their own light.
