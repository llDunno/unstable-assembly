# Judge sheet: the 21 gate items only a person can decide (about 15 minutes)

Nothing here is a verdict. The gate never marks one of these items as passed; you do, by putting an `x` in the Yes or the No column of the table at the bottom (the gate reads that table itself). Each row says what the picture shows, what to look for and when to say **yes**. A "yes" is the owner's, a "no" goes on the list for the next wave. About 40 seconds an item.

**Where the pictures are.** `deliver/gate/` (not in git: made on your machine by `game/tests/gate/gate_judge.gd`, one process, about 4 minutes: `./gd shot 290 -- --host --map=flatgrass --mode=sandbox --port=34586 --no-save --no-first-run --no-vsync --pics=../deliver/gate --test=res://tests/gate/gate_judge.gd` (the path is read from the game folder, hence `../`; `--part=32,61` makes only those), with `APPDATA` pointing at an empty folder; `--part=42` with `--map=town --mode=barricade` makes the reload strip). Every picture is a strip of frames in the order they happen, left to right, then down. The frames are real pictures of the game on the invisible desktop, nothing is drawn on top.

**How to read a row.** *Look at* names the file. *Yes if* is the plain test. *The machine says* is what the gate measured, so you do not repeat it. Open the file, answer, move on.

| # | Item | Look at | Yes if |
|---|---|---|---|
| 8 | Physgun wheel gives sight or sound | `j8.png` (6 frames: holding, then five wheel clicks); frames 1 to 6, left to right then down: 1 holding the box, 2 to 6 after each of five wheel clicks | when the wheel turns, something besides the prop moving tells you it was heard: the beam changes, the gun reacts, or you hear a tick. The prop alone moving is not enough. Listen too: hold a prop and turn the wheel. |
| 14 | Cooldown shows on the crosshair | `j14.png` (crosshair, before a punt and five moments after); frames 1 to 6 in one row: 1 aiming at the box, 2 to 6 after the click (the button is let go after frame 3) | after a punt the crosshair shows that the gun is not ready (an arc that fills, a dim, a change of shape) and shows when it is ready again. A ring that only flashes once does not count. |
| 16 | Two-click tools preview the second click | `j16.png` (weld: aiming at the first object, after the first click, aiming away, aiming at the second); frames 1 to 4: 1 aiming at the first box, 2 after the first click, 3 aiming away, 4 aiming at the second box | after the first click the first object is marked and a line follows your aim to where the second click would go. |
| 18 | Remover and paint outline their target | `j18.png` (remover on a box, paint on a box, either at the sky); frames 1 to 3: 1 remover on a box, 2 paint on a box, 3 either at the sky | the box has an outline or tint before you click, for both tools, and the sky has none. |
| 23 | LMB at nothing draws a beam | `j23.png` (7 frames after pressing the physgun at the sky); frames 1 to 8: 1 before the click, 2 to 8 while the button is held | a short beam leaves the gun toward where you aim, and keeps coming while the button is held. |
| 26 | A blocked prop shows strain, not jitter | `j26.png` (6 frames, 0.25 s apart: a held box pushed against a wall by the wheel); frames 1 to 6, a quarter second apart, the box already against the wall | the box and the beam show that it is stuck (the beam bends, glows, shakes a little the same way each time) and the box does not buzz or flicker. Live: hold a box against a wall for 3 seconds. |
| 28 | Punt has kick, sound, cooldown cue | `j28.png` (gravity gun, punt: before, then five frames); frames 1 to 6: 1 before, 2 to 6 after the click (the button is let go after frame 3) | the gun kicks back, the box flies away, and a second click right after gives a cue that it is not ready. Listen: the punt must make a sound with weight. The measured part (kick and sound exist) is in the gate; the cooldown cue is your call (item 14 has its own strip). |
| 29 | Remote beam starts at the hand | no picture: needs a second player | in a game with a friend, let them hold a prop with the physgun and stand 5 m away: the beam starts at their gun hand, not their chest. The gate measures where the muzzle is (`anim.muzzle_cm_*` in the report: 0 cm when read in the frame it is drawn in, at most 4 cm with a live beam); what is left for you is the look. |
| 30 | Ghost of the held block in the place cell | `j30.png` (planks in hand, three different aims); frames 1 to 3: three different aims | a see-through copy of the block stands in the cell where the right click would put it, and it moves with your aim cell by cell. |
| 31 | Outline readable on darkest and lightest block | `j31.png` (the top face of a black block, an obsidian block, snow, white); frames 1 to 4: black, obsidian, snow, white | the dark outline and the light edge can be seen at once on all four. |
| 32 | Invalid placement differs by shape | `j32.png` (a good cell, one where your own body stands, one out of reach); frames 1 to 3: 1 a good cell, 2 the cell your own body stands in (seen from behind, close), 3 a cell out of reach (close up, so small); remade closer | the two bad ones look different from the good one by shape or pattern (hatched, crossed, a grey cube), not only by colour. |
| 33 | Ghost and outline distinguishable together | `j33.png` (a block aimed at from three sides, planks in hand); frames 1 to 3: the same block from three sides | you can tell which lines are the outline of the block you would break and which are the ghost of the block you would place. |
| 35 | Placed block pops; broken block has debris | `j35.png` (10 frames: ghost, block placed, then the block breaking); frames 1 to 10: 1 the ghost, 2 to 5 after the place click, 6 to 10 after the break click | the placed block grows in (frames 2 and 3) rather than appearing, and the broken one throws bits that fall. |
| 38 | Ghost fades when sprinting or hurt | `j38.png` (standing, sprinting, just hurt, a moment later); frames 1 to 4: 1 standing, 2 sprinting, 3 a quarter second after a hit, 4 a moment later | the ghost is clearly weaker or gone while sprinting and for about half a second after a hit, and comes back after. |
| 42 | Reload shows progress | `j42.png` (barricade: 6 frames, 0.2 s apart; make it with `--part=42` in Barricade); frames 1 to 6: 1 before, 2 to 6 after R, 0.2 s apart | something besides the gun tilting tells how far the reload is (a ring, a bar, a number). Today only the tilt exists, so the honest answer may be no. |
| 44 | Crosshair reflects spread or aim | `j44.png` (rest, running, firing, another gun, aiming down sights); frames 1 to 5: 1 SMG standing, 2 SMG running, 3 SMG firing, 4 rifle at rest, 5 rifle aiming down the sights. Frames 1 to 4 look alike today: the crosshair does not change yet, the honest answer may be no | the crosshair is not the same in all five: it opens when you run or fire and closes when you aim. |
| 46 | Starter gun has one extra detail | `j46.png` (the blaster: before, then after a shot); frames 1 to 6: 1 before the shot, 2 to 6 after it (0, 0.04, 0.06, 0.12, 0.3 s of waiting added each) | there is one small extra besides the flash: an ejected shell or a puff of smoke. |
| 61 | Third-person boom never clips walls | `j61.png` (the camera behind the body at five angles near a brick wall); frames 1 to 6: the camera inside a small brick room open on one side (it is always pressed against a wall): 1 looking out of the open side, 2 and 3 at an angle, 4 and 5 along a side wall, 6 into the room; remade, it used to show open grass | the camera never ends up inside the wall or shows the other side of it. |
| 71 | Prop impacts differ by material | `j71_materials.wav` (about 8 seconds, one hit per material, in this order: wood, soft, metal, glass, stone, dirt, plastic, liquid) | eight clearly different sounds, not the same knock eight times. |
| 87 | Overlay shows ping | `j87.png` (F3 panel); one frame | the panel shows `ping NN ms` (a listen host shows "host": ask for a game with a friend or the test server for a number) and it is readable. |
| 97 | No meaning by colour alone | `j97.png` (colour) and `j97_grey.png` (the same, no colour); frames 1 to 8, five to a row: 1 the ring on a prop in reach, 2 on a prop too far, 3 on a frozen prop, 4 at the sky (nothing there), 5 hit marker, 6 kill marker, 7 ghost that fits, 8 ghost that does not | every pair you would need to tell apart is still different in the grey picture: the three rings (what a click would do: yes, too far, not allowed), the hit marker against the kill marker, a ghost that fits against one that does not. The markers each mode draws are not in the picture: look at them once in Last Zone and Heist. |

## What the machine already says about these (from the last gate run)

- 8: only the hand moves for about 4 frames after a wheel click; no sound, ring or beam change was found, which cannot be told from the prop moving itself (`response ... wheel`).
- 28: kick and sound exist (the punt row of the response table); the cooldown cue is `no reaction`.
- 29: the muzzle positions of `tests/pl1_anim.gd` (see the probes table).
- 97: five marks with five shapes and team chips with their own shapes (`ui.marks_distinct_shapes`, `ui.team_shapes_distinct`).
- The wheel cue, the reload bar and the crosshair states are in the hands of other teams this wave (the gun and tool teams); re-make the pictures after their merge (the command above) and look again.

## Added after beta 4 (look at when the night maps exist)

- Arcade Plaza at night: the cabinet screens, the "Chip running" label and the signs stay readable and nothing glares.
- Heist by night (the default) and the day version (picked by the host or voted by the players): the vault floor, the dressing and the signs read about equally well in both; today the day version is darker than the night one, so say no if it still is.
- The title card fades about a minute after joining or a round start; the timer stays; a new objective shows it again for 10 seconds.
- Item instructions at the lower edge: letters in the opposite colour of what is behind them, readable on dark and bright views; with another item each line drifts into place.

## Your tally

| Item | Yes | No | Note |
|---|---|---|---|
| 8 | | | |
| 14 | | | |
| 16 | | | |
| 18 | | | |
| 23 | | | |
| 26 | | | |
| 28 | | | |
| 29 | | | |
| 30 | | | |
| 31 | | | |
| 32 | | | |
| 33 | | | |
| 35 | | | |
| 38 | | | |
| 42 | | | |
| 44 | | | |
| 46 | | | |
| 61 | | | |
| 71 | | | |
| 87 | | | |
| 97 | | | |

Put an `x` in Yes or in No for each row and save this file: the next gate run reads the table (a row with both or with none says nothing). Or, if you prefer, copy `docs/polish/JUDGE_ANSWERS.template.json` to `docs/polish/JUDGE_ANSWERS.json` and replace each `null` by `true` or `false`; that file wins when it exists. A yes counts as a pass of that item, a no as a failure, with the owner's name on it in the evidence column. Until then every one of these items stays "needs a person".
