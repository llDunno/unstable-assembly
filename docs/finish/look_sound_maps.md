# Finished state: look, sound and the maps

Written 2026-12-23 on branch `agent/finish` (beta 4). Marks: **[seen]** in pictures I looked at, **[code]** read in the code, **[measured]** measured by an earlier team or the gate, **[guess]** my judgement. Nobody, me included, has *listened* to this game for this report: everything about sound is from code and numbers.

## 1. What it is and what it is for
Everything a player sees and hears that is not a rule: one lighting rule for all maps, block and prop materials, effects, the dark panels with amber accent, about 260 sound files, and the maps. Its job: at a glance you know it is this game, you can read the scene (who, where, what can I use), and each place feels like a place. The registry lists **35** maps, not 36 [code, `core/registry.gd`]: 25 general, race and Slipstream maps (one of them the empty shell for custom courses), 3 lesson worlds, 5 party and show maps, and Vault Row twice (night and day).

## 2. Honest state today

**Light: finished, keep it.** One file decides sun, sky and haze (`gfx/light_look.gd`); a map cannot drift away from it, and a test checks that. In the light team's table no day map was near-black or blown out, on High, Medium or Low [measured, before the map dressing]. Clean daylight, no childish colours, with the exceptions below [seen].

**Interface look: close.** Menu, settings, host and end panels are one family [seen]. The gate passes transitions, button states, contrast 4.81 to 1, sizes 75 to 150 percent, no overlaps [measured]. Weak spot: the first seconds of a round. In Slipstream four plates sit above the crosshair (title and time, stage clock, "The rule", "GO!"), a fifth box left, a sixth right, over the ramp you must read [seen]. Barricade and Last Stand also stack three or four plates [seen]. Nothing overlaps, so the gate is happy; it is still a lot.

**Action sounds: good on paper.** Every action answers in 0 to 1 frames, repeats vary, guns differ by spectrum, the master never clips, loops have no seam [measured]. The gate's only open sound item (65) is a false alarm: the sound `none` is generated in `tools_game/tool_sound.gd`, and the gate only looks in the file list [code].

**The world itself is silent.** The largest hole of this area. No map has any background sound: no wind, birds, sea, night, room tone. `ambience.ogg` (63 s) is in the download and nothing plays it [code, and the gate says so]. Exceptions tied to a thing: fire, electric hum, machines, engines, and the wind of speed in Slipstream. Stand still on Meadow, beside the sea at Tidewater or in the night horde map and there is nothing between your own footsteps. There is no ambience slider either.

**Music: one 20-second loop, off by default** [code]. Ducking works [measured]. A 20 s loop is not something anybody keeps on for an hour [guess]. Off by default is right.

**The maps: uneven.** My sorting from two standard views of 29 maps plus mode pictures [seen, judgement; the round's own pictures for its three]. The standard is set by Meadow, Neon Row and Harbour: a landmark, three depths (near, middle, skyline), ground that changes, a spawn that looks at something.

| Group | Maps | Why |
|---|---|---|
| **At the standard** (9) | Meadow, Neon Row, Harbour, Frostline, Town, Frontier, Wasteland, Tidewater, Race Ring | own colour and shape, readable, a place |
| **In the round now being built** (4) | Vault Row night and day, Machine Zoo, Whisper Hall | large step up: vault faces and gates, brick rows and a tower, a roofed hall with a stage. Judge after the merge. Warning: Whisper Hall exists twice, as evening (`NX_minor_b`) and as roofed daylight hall (`NX_art_whisper`); one must win |
| **One clear fault** (6) | **Yard**: good, but a very large plain paved floor, and it is the first map anyone sees. **Topout**: the first spawn stares at a bare wall. **Switchyard** and **Flatgrass**: the Records board stands edge-on in the exact middle of the first view, a black post. **Millrace**: the first view is grass and trees, nothing says "mill". **Race Switchback**: white ground without texture, looks unfinished | one or two days of work each at most |
| **Below the standard** (12) | **Bunker** and **Farmstead**: undressed; Farmstead is a flat brick box with plank rooms, and Last Stand has only these two. **Echo Works**: the same grey corridor for all 8 rooms. **Arena**: four large modes on bare paving with low grey stairs. **Stack Pads**: grey pillars on an empty lawn. **Robot Arena**: lilac and sky-blue seating is the one pastel thing in the game; garages are blank white boxes. **Arcade Plaza**: a huge empty checker floor with a few cabinets. **Slipstream, five courses**: the same dark ramps, grey pillars and pale cloud; only the edge light changes | see section 4 |
| **Plain on purpose, but too blank** (3) | Lessons 1 to 3: white walls, pastel stripes, a sign. For many newcomers this is minute two | small |
| Not judged | Custom Course (an empty shell for player courses) | |

**Repeated in many maps: the Records board.** 4.2 by 2.6 m, brown, at the spawn of most maps, saying "No records yet. Be the first." to every new server. It takes the right edge of the Deadlands spawn picture and stands in front of the stage in the evening Whisper Hall [seen]. Its rule keeps 4 m from a spawn, but does not look at the *view* [code, `core/record_board.gd`].

**Low and weak PCs.** Low keeps the light and drops grass shadows and effect lights [measured]. How it runs or looks on a real weak laptop is unknown; every number comes from one strong PC.

## 3. How others do it, and what players say
- **Minecraft**: every place has a bed or small sounds of its own; block sounds need a reason (dry bush on sand, fireflies at night) and are rare; one Ambient slider. Mojang was still adding desert wind in 2025. Lesson: quiet, rare, tied to the place, own slider.
- **Garry's Mod**: Flatgrass is loved *because* it is empty; Construct is remembered as eerie, and a writer names the missing sound and emptiness as the reason. Lesson: a plain map is fine if it is meant so; silence plus emptiness reads as abandoned. We do not want eerie on a sunny meadow.
- **Teardown**: reviews praise light, the voxel look, and that each material sounds like itself when it breaks. Our first outside player also loved destruction and the grenade: that is where effects and sound must be best.
- **Roblox**: its own guide puts music, ambience and effects in separate groups, with ambience stepping back for important sounds. Players ask for a way to switch music off.
- **s&box**: launch complaints were about performance and low-quality content, not about missing content. Lesson [guess]: fewer, better maps beat 35 uneven ones.

## 4. FINISHED MEANS
Each line can be checked. "Standard views" are the eye and high picture of `tests/pl1l_light.gd`.

1. **Light.** All day maps mean 0.30 to 0.80, black and white under 10 %; night and dusk at least 0.25 and black under 15 %, on High, Medium and Low. *Check:* `pl1l_light.gd` on all three levels after every map change. *Today: met before the dressing, not re-measured since.*
2. **First view.** On every map, every spawn shows the goal, a landmark or open space: nothing solid within 6 m in front of the eyes, no board covering more than 5 % of the picture. *Check:* a ray and rectangle test over all spawns, plus one picture per map. *Today: not met (Topout, Switchyard, Flatgrass, Deadlands).*
3. **Map standard.** Each map scores yes on five questions: landmark? three depths? at least three ground or wall materials in the first view? know which map it is without the title? does the floor lead somewhere? Flatgrass and the lessons are excused from "landmark" and "depths". *Check:* the owner on one contact sheet; 5 of 5 for a map offered in a vote, 4 of 5 for the rest. *Today: about 9 of 35 by my count, 13 after the round.*
4. **Told apart.** Shown 10 pictures without titles, a player names at least 8 maps; the five Slipstream courses count. *Check:* a friend, 3 minutes. *Today: not tried; the five courses would fail.*
5. **One game.** Ten mixed screenshots are called one game by most people asked (target already in the polish plan). *Today: not asked; I say yes except Robot Arena.*
6. **No silent place.** 30 s of standing still on any map gives a quiet bed of that place at -30 to -24 dBFS RMS (my target, to be corrected by ear), no seam, no repeat a player can point at; under a roof it changes; it steps back for guns and stingers. *Check:* a test records the bus for 30 s per map; the owner listens. *Today: not met on any map.*
7. **Sliders.** Master, effects, ambience, music; each acts at once, 0 is silent. *Check:* gate item 72 with ambience added. *Today: three of four.*
8. **Music.** Off by default stays. If the switch is there, at least 10 minutes pass before a repeat, and it never plays over a round's last ten seconds. If not, the switch is gone. *Today: not met.*
9. **Sound judged by ears.** The owner says yes to the 8-material strip, the 11 guns, the hum of a held prop for 5 minutes, and an hour with headphones without turning it down. *Today: unknown, nobody listened.*
10. **Quiet screen.** Ten seconds after a round starts, no plate remains between the title bar and the crosshair, and never more than two plates at once above the crosshair, in all 23 modes. *Check:* count slots in `tests/pl1u_modes.gd`. *Today: not met (Slipstream, Barricade, Last Stand, Flood).*
11. **Meaning without colour.** Item 97 answered yes in the grey picture, and team marks have their own shape in every mode. *Today: partly, waits for a person.*
12. **Low is a choice, not a punishment.** On the real old laptop, Low holds the frame rate set in `docs/plans/WEAK_PCS.md` on Town, Tidewater and the heaviest dressed map, and an unlit or undressed corner gives nobody an advantage. *Today: unknown.*

## 5. The gap, in the order a player notices
| # | Work | Size | Files |
|---|---|---|---|
| 1 | **Yard, then every first view**: break the Yard floor into zones with paving and grass, turn Topout's spawns, move the Records board out of the view (and leave it out until there is a record), a spawn-view test | medium | `maps/yard.gd`, `maps/topout.gd`, `maps/millrace.gd`, `core/record_board.gd`, new test |
| 2 | **Background sound for places**: an Ambience bus and slider, one bed per kind of place (field, town, sea, snow, desert, night, room, high air), crossfade under a roof, ducking. First step with the file already in the project; more beds need the owner's yes to download (CC0 list in `docs/AUDIO_CATALOGUE.md`). This finishes a planned part, but it is the one item here that adds files | medium | `audio/sfx.gd`, `ui/settings_panel.gd`, `gfx/light_look.gd` or map data, `assets/sounds` |
| 3 | **Fewer plates at round start**: rule card and "GO!" share one place, the rule leaves after 6 s, Slipstream's clock moves off the ramp | medium | `ui/screen.gd`, `ui/announce_queue.gd`, `modes/s_hud.gd`, `modes/z_ui.gd` |
| 4 | **Bunker and Farmstead**: floor and wall materials per room, room names, props from the kits already in use, a house silhouette for Farmstead | large | `maps/bunker.gd`, `maps/farmstead.gd` |
| 5 | **Arena**: ground zones, two different bases, a real middle; four modes profit | medium | `maps/arena.gd` |
| 6 | **Slipstream**: one land and pillar colour per course (rock, ice, brick, steel, dusk-coloured stone), ramps lighter than the shadows | medium | `maps/surf_base.gd`, the five `surf_*.gd`, `surf_surface.gdshader` |
| 7 | **Echo Works**: an accent colour and floor mark per room, so room 5 is not room 2 | small | `maps/echo_works.gd` |
| 8 | **Small repairs**: Switchback's ground, Robot Arena's seats in grey and amber plus garage walls, Stack Pads' lawn, Arcade Plaza at half its size, lesson floors in one quiet tone | medium | `maps/race_switchback.gd`, `robot_arena.gd`, `stackpads.gd`, `arcade_hall.gd`, `lessons/lesson_map.gd` |
| 9 | **Merge care**: choose one Whisper Hall, re-measure light on all maps and levels, re-make the contact sheet | small | `maps/whisper_hall.gd`, `gfx/light_look.gd`, `tests/pl1l_light.gd` |
| 10 | **Gate**: item 65 accepts generated sounds | small | `tests/gate/gate_report.gd`, `tools/polish_gate_rules.json` |
| 11 | **Low on the laptop**: pictures and frame rate, then remove what costs most | medium | `gfx/quality.gd`, `maps/map_dress.gd` |

Every map change must rerun the paths, cover and floating-prop tests, and keep Town's and Arena's hiding places as they are.

## 6. Cut, hide or simplify (proposals, the owner decides; no mode is removed)
- **Show one Vault Row** in map lists, with night or day as a choice; the list then has one entry less to explain.
- **Hide Custom Course** until the player has a course.
- **Offer the best maps first.** Votes and "Play with others" offer only maps that meet statement 3; the rest stay in Host a game. Costs nothing and lifts the average at once.
- **Do not finish Stack Pads and Topout equally**: make the better one the default for Sky Stack, keep the other in the list.
- **Take out the music switch and the 20 s loop** unless the owner wants real music; delete `ambience.ogg` if it fails the listening test. Both are dead weight in the download.
- **Arcade Plaza**: shrink the plaza instead of filling it.
- **No more looks.** Six named lights are enough (five now, evening in the round).
- **Records board**: shown only when it has a record.

## 7. Only a person can judge
1. *Owner, headphones, 15 minutes:* "Play Sandbox, shoot all 11 guns, hold a prop for five minutes. Which sound do you want to turn down first?"
2. *Owner:* "Listen to `game/assets/sounds/ambience.ogg`. Would you leave it on in Meadow for an hour?"
3. *Owner:* "Do you want music at all? Yes: may we download calm CC0 tracks? No: we remove the switch."
4. *Owner, contact sheet:* "Mark each map: proud, fine, or would not show a friend."
5. *Owner:* "Whisper Hall: evening light, or the roofed hall by day?"
6. *A friend who has not seen the maps:* "Which of these pictures are the same place?" (ten pictures without titles)
7. *A friend, first Slipstream round:* "What did you read in the first three seconds, and did you see where to go?"
8. *Somebody with an old laptop:* "On Low, what looks broken rather than simple?"

## 8. Sources
Own: `game/docs/DESIGN.md` (One light), `docs/SOUND_TABLE.md`, `docs/polish/AFTER_BETA_4.md`, the gate report of 2026-12-23, pictures `PL1l/deliver/light/a8` (two views of 29 maps, **older than the map dressing**; the light itself is unchanged), `P3int/scratch/rev_*`, `P3int/scratch/gate/data`, and the final pictures of `NX_art_heist`, `NX_art_whisper`, `NX_art_zoo`, `NX_minor_b`. I made no run of my own: the shared lock was taken for the whole 15 minutes, so the first look at the dressed maps under today's light is still to be done (`pl1l_light.gd`, about 3 minutes).

Web, page read (through a reader that summarises):
- https://minecraft.wiki/w/Ambience
- https://exputer.com/features/gm-construct-eeriest-map-in-gaming/ (one writer's opinion)
- https://create.roblox.com/docs/sound/groups

Web, search summary only (pages refused or not opened):
- https://feedback.minecraft.net/hc/en-us/articles/35298208390797-Minecraft-Java-Edition-1-21-5-Spring-to-Life (desert wind)
- https://giantbomb.com/wiki/Locations/gm_flatgrass (why the empty map is used)
- https://www.pcgamer.com/au/teardown-is-a-chaotic-destruction-sandbox-and-a-great-puzzle-game/ and https://opencritic.com/game/13035/teardown/reviews?page=2 (light, material sounds)
- https://devforum.roblox.com/t/roblox-available-now-on-playstation/2641044?page=9 (asking for a music switch)
- https://www.gamemeca.com/en/view.php?gid=1774725 and https://80.lv/articles/garry-s-mod-successor-s-box-had-sh-t-launch-dev-admits (s&box launch reviews)

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **"The light is finished" is corrected** to: the rule is finished, the values are not proven. Vault Row read 0.32 and 0.27 on Medium and Low, under the 0.30 limit, and its night version was never measured. Re-measuring on three levels is the first job after the merge.
- **Votes keep every mode.** "Only maps at standard in votes" would have removed Last Stand, Time Loop, Robot League, Slipstream and Sky Stack from votes. Rule: a vote prefers each mode's best existing map.
- **Maps:** first views fixed everywhere, then at most two rebuilds: Bunker, and one the owner picks from the contact sheet. "One good map for every mode" is struck (it hid about six rebuilds).
- **"About 9 of 35 at standard" is too high.** Tidewater's eye view is a brown slope and Race Ring's looks into low trees. Judge again at the real round spawns; both join the first-view work.
- **Background sound:** per-place beds, roof change, a new bus and slider and downloads are a new system and are struck. Inside the freeze: the owner listens to `ambience.ogg`; it is played quietly outdoors through the existing effects slider, or deleted. The dBFS target was a guess.
- **Music:** finished means no switch and no loop.
- **Vault Row night or day as a choice is struck** (a new setting).
- **Person checks get numbers:** a friend who played three evenings sorts ten pictures by place, 8 right. May close as "works, not proven with people".
- **Start small:** Records board out of the view, Topout spawns, fewer plates at round start. Gate item 65 is a false alarm in the test and is corrected in wave 0. Low on a laptop belongs to the weak-PC plan.
- Shared screens (end of round, Tab, pause, Records board) each get one owner.
