# Before-pictures: what is wrong in them (wave 0, input for wave 1)

Every picture below was made by `tools/polish_pictures.sh` (1920x1080, invisible desktop, same seed, camera and time of day every run) and looked at one by one for this list. Contact sheets (small JPGs) are in `docs/polish/before/`; the full PNGs stay in `deliver/polish_before/` and are not committed. The after-pictures of wave 10 come from the same command, so every line here can be checked one to one.

## How the pictures are made, and what they do not show

- **One command:** `tools/polish_pictures.sh <outdir> [mode ...]` (about 8 minutes for everything with 4 parallel processes; `PL_JOBS`, `PL_PORT`, `PL_LIMIT` in the file's header). Pictures are named `<mode>_<moment>.png`, `ui_*.png`, `yard_*.png`, `zoo_*.png`.
- **Moments per mode** (all 23 modes of `Registry.MODES`): `countdown` (warm-up, the "3"), `build_start` and `build` (modes with a build phase), `start` and `start2` (0.4 s and 1.4 s after play begins: the busiest moment for announcements), `play` (about 8 s into play, clock set to 62 % of the round so the timer reads like a real round), `end` and `end_later` (2.5 s and 4.5 s after the round is ended through the mode's own `time_up()`: result panel plus the vote). Modes without rounds (Sandbox, Millrace) get `start`, `play` and one `announce` picture.
- **Same every run:** the seed of the random numbers (20261222), the world seed (4242), the player name (Player100), an empty first-launch settings folder for every process, and `hints_done` already true so first-run toasts do not sit on top of mode pictures (they are pictured once, in `ui_yard_first_hints`). The map's own sky is kept; the hour is not forced.
- **Repeatability, measured:** two complete runs of all 178 pictures were compared pixel by pixel (a pixel counts as different when its grey value moves by more than 12 of 255). The median picture differs in 0.06 % of its pixels, 161 of 178 differ in under 1 %, the worst (Downhill Dash, 'build_start': clouds and a moving camera in the build room) in 5.2 %. Floating text and particles move by a pixel or two; no layout moved. Spawn points and the Turncoat roles are drawn from a random generator that the script fixes until play starts; before that was done, Turncoat and the first-launch Yard differed in 50 to 80 % of their pixels between runs.
- **Not shown:** two fake players (Ada, Bolt) stand still, so no fighting, hit markers, damage flashes, scoring in motion, vehicles driving or crowds. The Millrace "announce" picture uses the mode's own wording for a filled order, put on screen by the test. Sound, motion, frame rate and anything that needs a real second player are not in a still picture. Pictures say nothing about first-launch speed or graphics level (the game ran on the development PC at High).

## The reports we were asked to confirm

| Report | Confirmed? | Where to look |
|---|---|---|
| Announcements overlap in **Last Zone** | **Yes** | `lastzone_start`, `lastzone_start2`: "Drop!" is drawn over the "Alive 3  Squads 3" line and the compass; `lastzone_end`: the result panel covers that same line and the bottom of the hotbar; `lastzone_countdown`: the "3" sits on the compass bar |
| Announcements overlap in **Last Stand** | **Yes, worst case** | `laststand_start`: the big "Hold the bunker" is printed over the three lines of the "GET READY" card ("Board the windows..." and the red "POWER OFF" line), all unreadable; `laststand_start2`: "Round 1" over "Zombies left: 12" and "POWER OFF"; `laststand_countdown`: "3" over the same card. The banner says "Play" while the card still says "GET READY" |
| Announcements overlap in **Turncoat** | **Yes** | `traitor_start`: "GO!" lands in the middle of the "YOU ARE A SABOTEUR" role card and hides its second and third line |
| The plan label under the top banner | **Yes, in several modes** | `heist_*` (the card "INSPECTION / BREAK IN / GET READY / BUILD YOUR VAULT" sits directly under the banner, and the big announcement is printed over its text: `heist_start`, `heist_end`), `barricade_build` (a second "BUILD 1:55 / Pick a role..." card repeats the banner text, with the "How long should this match be?" vote box over the base), `telephone_start` ("Build!" printed over "0 of 3 finished" and the "I am done" button), the race modes (`racerelay_countdown`, `racerelay_end`: the grey "On the grid" / "Leg, gate" card is half hidden behind the banner's Red/Blue line), `robots_start` (a second banner "Dodger vs Rammer" is cut off by the top banner) |
| **AI notes** overlapping each other and the "Chip running" label | **Yes** | `zoo_notes_counter`, `zoo_notes_blinker`, `zoo_notes_traffic_light`: notes pinned on neighbouring parts are drawn on top of each other, the third and fourth note run off the top of the screen and under the Sandbox objective banner, and the green "Chip running" label sits on top of the note "the switch sends 1 to the chip" |

## New problems found while looking

### Across the whole game

1. **Three layers of announcements, no queue.** The big centre text, the mode's own card and the top banner are positioned independently. Wherever a mode announces and shows a card in the same second they collide: Last Stand, Last Zone, Turncoat, Heist Night, Telephone, Deadlands ("Day 1" over the "Day 1 Dusk in 11:59" line in `deadlands_start`), Barricade ("Wave 1" over "Zombies come from gate 2, 3" in `barricade_start`), Flood (the "set the first Tidewater record" line runs behind the result panel in `flood_end`), Prop Hunt (faint text behind the result panel in `prophunt_end`).
2. **The end panel covers the bottom of the screen.** In every mode the result and vote panel (about 430 x 350 pixels at 1080p) is placed over the hint line and the top of the hotbar ("Blaster" label cut in half) and, in Last Zone and Deadlands, over their own top lines.
3. **First-run hints sit on the objective banner.** `ui_yard_first_hints`: the three amber toasts "LMB break / RMB place", "Q spawn menu", "Z undo" at the top left overlap the left end of the Sandbox banner ("Build anything..." is cut). The same banner is also very long (one 160-character line across 70 % of the screen) and stays up for the whole Yard session.
4. **Wrong words for the situation.** Race modes announce "Fight!" at the start (`racecircuit_start`, `racedownhill_start`, `racerelay_start`) and then "GO!" faded behind it a second later; Brawl, Sky Stack and Slipstream show "GO!" (fine) while the race modes mix both words. "Ada, Bolt wins" (`skystack_end`). The end panel lists "0 vote(s)" and "3 vote(s)" for rematch even though nobody voted (the default vote counts everybody for the rematch).
5. **Default names.** The player is "Player100", "Player492" and so on in every picture; scoreboards and banners that show names look unfinished.
6. **A second typeface, as far as can be seen.** The build-phase black screens of Hide and Seek and Prop Hunt ("The hiders are hiding... 25", "Hiders are hiding...") are plain white text on pure black in a letter shape that is not Barlow, with no banner and no hotbar (`hideseek_build`, `prophunt_build`). Everything else looks like Barlow.
7. **The Loading screen is an empty bar** (`ui_loading`): no progress, no tip, only "Building the world...". (POLISH.md item 93.)
8. **Tiny hint text.** `slipstream_*` bottom right "R stage  Shift+R start  P practice  G ghosts  F spectate", race modes "Backspace: back on track", Last Zone "E open crate", Heist "CORE 35 m" and "Red: no time yet": about 8 to 10 pixel type, low contrast, readable only at 1080p with a close look.

### Contrast and readability

- White text on bright sky has only a dark box behind it in the banner; the big announcements have only an outline and are weakest on bright and busy backgrounds: "Hold the hill!", "Seekers released!" and "Fight!" in amber on a pink sunset (`koth_start`, `hideseek_start`, `fortwars_start`) are thin; "Level 1: Repeater" in `gungame_start` fades into the sky.
- Translucent panels let the world through: the Gun Game level panel shows the sign "everyone hears about it" through it (`gungame_play`), the KOTH and Barricade player lists are readable only on dark ground.
- Orange on orange: `fortwars_start` "Fight!" over the sunset sky, amber hotbar selection against the orange floor of the Arena.

### Empty floors (nothing to look at, nothing to read)

- **Arena** (Fort Wars, Brawl, King of the Hill, Gun Game): a flat paved plaza with grey blocks and one hazard stripe; the first screen of four modes looks the same and empty.
- **The Yard** (`yard_*`, `ui_yard_first_hints`): wide pale pavement with a few props far apart; `yard_car` looks at a plain white wall; `yard_range` is grass and three small targets. The first minute of the new first launch happens here.
- **Echo Works, Whisper Hall, Vault Row** (Time Loop, Build Telephone, Heist Night): bare brown or black rooms and plazas, a few lamp posts; Vault Row is almost black (`heist_countdown`, `heist_build`).
- **Stack Pads** (Sky Stack): a green field, grey stairs and a grey flat sky.
- **Tidewater, Millrace, the race rings** are the best looking; Millrace's meadow is bright but the sign and the two characters are tiny in the middle of a big green field.

### Sky and light

- **Sunset on the Arena and its modes, Deadlands, Whisper Hall, Echo Works:** a pink, orange or brown sky and long warm shadows in every picture (`brawl_*`, `fortwars_*`, `koth_*`, `gungame_*`, `deadlands_*`, `telephone_*`, `timeloop_*`). That is a "dusk" look, not clean daylight. By the owner's finish line (at most one dusk and one night map) this is far over the limit.
- **Vault Row** and **Last Stand's bunker** are night looks with strong cyan or black: legible but not the neutral daylight the plan asks for.
- **Stack Pads:** flat light grey overcast with no sun and no shadow contrast (`skystack_*`).
- **Slipstream** (`slipstream_*`): the camera at the start pad is inside the player's own head: the orange hair fills the screen and hides the course. Not checked whether it stays that way after leaving the pad. The banner also draws a second timer ("0.00", "ST... .00") through "Get ready".
- **Lighting is not one rule:** sun colour, sky and shadow strength change from map to map; two maps next to each other in a contact sheet do not look like one game.

### Debug-looking labels and wording

- Key names spelled out: `timeloop_play` "Semicolon Restart room 0/3" and "X Next loop now 0/3".
- Truck and radio parts as a checklist with brackets: `deadlands_*` "[ ] Car Battery [ ] Spark Plugs [ ] Fuel", "Respawns left: 0" at the very start.
- Yard goal list "[ ] Fire the catapult" with square brackets and "0 of 3 - look for the signs".
- Hint line of the Physgun on one very long row ("LMB grab  Wheel distance  Hold R + mouse turn (Shift snaps)  RMB freeze  R unfreeze connected") in Flood, Fort Wars, Heist, Telephone, Sky Stack and the race build phase: the sentence "unfreeze connected" has no verb.
- "Chip running", "AI: ..." labels (see the table), and a stray lowercase "r" floating next to the door in `laststand_*`.
- "Round over 0:10" and "Play" as the phase word in banners where the card still says "GET READY" (Last Stand), "Warmup 0:03" as a phase in every mode.

### Per mode, shortest form

Sandbox (Yard): hints over the banner, empty plaza. Fort Wars: "Fight!" on the sunset, end panel covers hotbar; the end card of a draw only says "Both cores have 40 HP". Sky Stack: grey sky, "Ada, Bolt wins". Prop Hunt: plain-font hiding screen, faint text behind result. Blaster Brawl: empty arena, big gap in the "Nobody scored" panel. Turncoat: "GO!" over the role card, the shop card "SABOTEUR - 2 cr  Shop" is small. Hide and Seek: black hiding screen. Gun Game: translucent level panel. King of the Hill: a translucent tan band down the left edge (probably the zone wall; not checked) that reads as a rendering error. Deadlands: three overlapping lines at the top, plain checklist. Last Zone: three overlaps (above). Barricade: a large dark ellipse (a dome or shadow shape, cause not checked) behind a bright "WAVE 1 / 10" sign in the middle of the screen; the sign competes with the banner. Last Stand: worst overlap. Slipstream: camera inside head, double timer. Flood: result line behind the panel, "Build" card long. Contraption Circuit, Downhill Dash, Relay Rally: "Fight!", the "E Stand up" prompt sits on top of the driver in the start pictures, cards half hidden behind the banner. Robot League: second banner cut off, pink-brown sunset. Millrace: bright and clean, long objective line, small sign. Time Loop: hint buttons with spelled-out keys, dim room. Build Telephone: "Build!" over step card, brown dusk. Heist Night: card text collides with the announcement, almost black map.

### The first-launch screens (`ui_*`)

Main menu (3D backdrop of a van and barrels) is clean. Join and Host screens are small panels (about 40 % of the screen width) with small text. Settings (`ui_settings_*`) is a 900 x 560 box at 1080p whose AI access page is cut off at the bottom; the Video page has no hint of what "High" costs. Pause (`ui_pause`) is a tall column of buttons and options that runs the full height; the mode options sit in a small scroll box whose last row ("Challenge night / Awards") is cut in half by the Disconnect button; the objective banner and the hotbar show through the dimmed background behind the panel; it shows a join code (OA000-CH177) although no relay is switched on, so the code cannot be used from outside the house. The scoreboard (`ui_scoreboard`) is clear; the Mute/Block/Kick/Report buttons are small.

## For wave 1

Use this order: the announcement queue and one screen slot per kind of message (fixes the five overlap reports and most of the "Per mode" lines at once), then the end panel position, then first-run toasts and hints, then words (Fight/GO, "wins", vote counts, names), then the hiding screens and the loading screen, then lighting and sky (together with wave 6).
