# Finished state: making and sharing

Area: Forge modeler, model import, wardrobe and costumes, item store, blueprints, sharing builds, cartridges.
Written 2026-12-23 for the feature freeze. Nothing here asks for a new tool, item or system.
How I know: **[seen]** my pictures (`scratch/fin_maker/`) or NX_play's (`NX_play/scratch/np_ward/`); **[run]** my own test run; **[code]** read; **[others]** measured by another team; **[guess]**.

## 1. What it is for

This is where a player makes something of their own and passes it on: a look, a shaped part, a machine, a game mode. It is also most of the answer to "how is this different from Garry's Mod or s&box?": you model a part in the running game, it becomes a real physics object, and a friend gets the build as a text code, with no upload, no account and no missing add-on. That promise only holds if what is shared always arrives whole. Today it does not always.

## 2. Honest state today

**In one line:** deep and well tested underneath, but the seams between the tools are where a player falls through. One promise is broken, one feature cannot be reached, and the costumes have visible faults.

| Tool | State | Main facts |
|---|---|---|
| Wardrobe | Works, confusing, visible faults | Changes, colours, bodies, saved looks and rejoining pass on a real server with a second player watching **[others]** (np_ward: 20, 2 and 1 checks, none failed). Faults below |
| Item store | Works, mostly a duplicate | 14 built-in pieces, nearly all with the same names as wardrobe pieces (Hard Hat, Beanie, Scarf, Backpack...) but other meshes **[code][seen]** |
| Forge | Strong, no way in | Opens empty with about 50 controls in Workshop; no starting model, no first step shown **[seen]** |
| Model import | Not reachable | See below |
| Blueprints | Very good, one broken promise | Copy, ghost, paste, code, file, send all exist. Forged parts break them |
| World copy | Works **[others]**, not tried by me | One request, one answer, clear text |
| Cartridges | Works **[others]**, for experts | Two built in. Making one needs a chip, wires and a selection. The panel text is about 60 words before the first button |

**Faults found, worst first**

1. **A build with a forged part cannot leave the world it was made in.** I baked a part, copied it as a blueprint, removed the shape as another server would lack it, and read the blueprint again: refused, "It contains an item this version of the game does not have (forge_398c30b27522)" **[run]**. The file holds only the name of the shape (`props/blueprint.gd`, capture and normalize). `docs/MODELER.md` section 7 says the recipe travels with it; it does not. In the player's own library the same file is then listed as "damaged file" (`blueprint_library.gd:65`) **[code]**. The same message is what makes shared Garry's Mod builds fail: missing models.
2. **Forge models have no home.** A model lives on its bench in that world. It can leave only as a wearable or an STL/GLB export **[code]**. A wearable can be opened again anywhere; a machine part cannot.
3. **Heads poke through headwear** on the default bodies **[seen]** (`head_7_a_front.png`, `head_8_a_front.png`): the nose through the welding mask (Man and Woman), the forehead through the traffic cone (Man), the forehead above the peak of the cap (both), the headlamp over an eye (Woman), the eye patch straps standing off the face (both). 5 of the 14 head and face pieces.
4. **Two rules for putting something on.** In the wardrobe a card is "Try on" and a big Wear button confirms. In the store "Wear" acts at once. A player who closes the wardrobe without Wear had their choice silently dropped in beta 4, the likely reason for "costumes did not work as intended" **[others, cause is a guess]**. In the round now being built: the change is kept, a notice explains it, a second hat replaces the first, and Wear says which key shows you yourself. It is still two steps and two rules.
5. **Import cannot be switched on by a normal host.** `allow_model_import` is read from `server.cfg`, and `core/config.gd` reads that file only for a dedicated server or relay. The Host screen has no switch and the supplied `packaging/server.cfg` does not mention it **[code]**. The button is simply absent.
6. **STL sizes are 1000 times off.** Export writes metres: a 0.9 m part is 0.9 units in the file **[run]**. Printing programs take STL numbers as millimetres, so it arrives 0.9 mm wide, although the button calls it a 3D-print file. Import has the reverse fault: a 100 mm part reads as 100 m and is over the 8 m limit **[code]**.
7. **The Body tab offers nine bodies**, first the five small cartoon characters, then "Build A" and "Build B", then Man and Woman last **[seen]**. The help text under it speaks only of Build A and B. Ready outfits show each name twice, one marked "(classic)", as text without pictures.
8. **The wrong person models the clothes.** Clothing thumbnails and the store's preview show the older body, arms out, with a different face, not you **[seen]**.
9. **33 blueprints without a picture.** A new player's library lists 33 stock machines and none has a thumbnail **[run]**, though finished pictures exist as `data/thumbs/zoo_*.webp`.
10. **Text for makers, shown to everyone:** triangle counts on every card, "The server took your item", "Its chips run with the game API".
11. "Sway" in the Wear window is stored and never drawn (`docs/MODELER.md` section 13).
12. The Forge's top bar lets the world show through to its right, and on a host's screen "Forge off", which closes it for everybody, sits in the normal side panel without a question **[seen]**.

**Finished, leave alone:** the eight ready outfits now look good from front and back **[seen]**; blueprint ghost, turning, undo and limits; the checks on foreign files; remix with credit; the safety rule that foreign chips start stopped.

**How others do it**
- *Garry's Mod duplicator (Advanced Duplicator 2):* copy and paste a whole machine is loved; the lasting complaints are missing models and add-on conflicts ([search summary only](https://steamcommunity.com/sharedfiles/filedetails/comments/773402917)) and a left click that does nothing and gives no error ([read](https://steamcommunity.com/app/4000/discussions/1/1700541698701103182)). Lesson: a build is whole or it says in words what is missing.
- *Trailmakers:* one button places a subscribed blueprint straight in the builder ([search summary only](https://steamdb.info/patchnotes/6431381)). When a save folder moved, players believed their builds were gone ([read](https://www.playtrailmakers.com/post/dude-where-are-my-blueprints)). Lesson: never let a good file look lost or damaged.
- *Roblox avatar page:* players were angry when merged categories made one garment remove another ([read](https://devforum.roblox.com/t/customize-page-merging-all-clothing-categories-limiting-avatar-outfits/3877432)). Lesson: when a piece replaces another, say so. The round now being built does.
- *Tinkercad:* the usual first lesson is one small object made from a solid and a hole ([search summary only](https://all3dp.com/2/tinkercad-tutorial-easy-beginners/)). Clay mode with Add and Cut is already that; only the first step is missing.

## 3. FINISHED MEANS

| # | Statement | How it is checked | Today |
|---|---|---|---|
| 1 | **Blueprints:** every build a player may copy, forged parts included, pastes whole in another world by code, file and Send; if something was left out, the message names it | Test with two servers: 33 stock builds plus 5 with forged parts, prop and weld counts equal | Not met |
| 2 | **Blueprints:** no good file is ever called damaged, and every stock entry has a picture | Test: 0 "damaged" among stored builds; 33 of 33 thumbnails | Not met (0 of 33) |
| 3 | **Wardrobe:** no skin shows through any headwear | Pictures: 14 head and face pieces x 2 bodies, front, side, back; 0 faults | Not met (5 pieces fail from the front; side not checked) |
| 4 | **Wardrobe:** one rule for wearing in wardrobe and store, and closing never loses or hides a choice | np_ward extended to the store; 4 of 5 newcomers wear a hat and see themselves within 60 s, unaided | Partly |
| 5 | **Wardrobe:** what the preview shows is what others see, after a change, a rejoin and in a car | np_ward pictures of a second player | Met for change and rejoin; car picture does not show the driver clearly |
| 6 | **Store:** each piece exists once, and it is shown on your own body | Test: no two built-in pieces share a name; picture | Not met |
| 7 | **Forge:** a newcomer makes a shape, bakes it and holds it with the physgun in 5 minutes without help | 4 of 5 people, screen recorded | Unknown |
| 8 | **Forge:** a model can be saved and opened again in another world, through a tool that exists already | Test: bake, blueprint, other server, paste, open on the bench, same recipe | Not met |
| 9 | **Forge:** all panels fit without overlap at 1280x720 and at 150 % interface size, with at least half the width free | Picture and overlap test as for the other screens | Unknown at those sizes; 62 % free at 1600x900 |
| 10 | **Import and export:** a host can allow import on the Host screen, and a 100 mm STL comes in as 100 mm and goes out as 100 mm | Test: export, import, size within 1 %; picture of the switch | Not met |
| 11 | **Cartridges:** a friend's cartridge is received, approved, played and offered in the vote without typing a command | `l2_listen.sh`, clicks only | Partly: buttons exist, clicks-only path not checked |
| 12 | **Everywhere:** no card or message in the player's path uses triangle, recipe, API, hull or bake outside the Forge | Word test over the screens | Not met |

## 4. The gap, in the order a player notices

| # | Work | Size | Files |
|---|---|---|---|
| 1 | Fit the 5 faulty head pieces to Man and Woman; hide the covered part of the head under the welding mask; keep the picture sheet as a test | Small | `assets/humans/fit.json`, `humans/human_char.gd`, `wardrobe/items/` |
| 2 | One wearing rule. Suggestion: with unworn changes the close button reads "Wear and close" beside "Discard"; the store uses the same words | Small | `wardrobe/screen/wardrobe_screen.gd`, `share/store_screen.gd` (after NX_play merges) |
| 3 | Body tab: Man and Woman first and large, the other seven folded under "Older characters"; correct the help text; ready outfits as pictures, no "(classic)" twins | Small | `wardrobe/screen/tab_body.gd`, `tab_clothing.gd`, `tab_outfits.gd`, `wardrobe/source.gd` |
| 4 | Blueprints carry the recipes of the forged parts in them; the receiving server bakes them under its own limits. This is the documented promise, not a new feature | Medium | `props/blueprint.gd`, `share_builds/share_manager.gd`, `forge/forge_manager.gd`, `core/registry.gd` |
| 5 | Library: stock pictures from `data/thumbs`; own builds first (done), stock ones folded under a heading; "needs a shape this world does not have" instead of "damaged file" | Small | `share_builds/blueprint_library.gd`, `share_panel.gd` |
| 6 | Clothing thumbnails and store preview on the player's own body in a standing pose | Medium | `share/item_mesh.gd`, `item_preview.gd`, `tools_dev/x1_thumbs.gd` |
| 7 | Forge first step: an empty bench shows one line, "Pick Box, click the bench, then Make it real"; the six shapes stand out; the bench may start from an existing starter item or stock part | Small | `forge/forge_ui.gd`, `forge_edit.gd` |
| 8 | "Edit on the bench" for a pasted forged part (uses the recipe from 4) | Medium, after 4 | `forge/forge_edit.gd`, `forge_manager.gd` |
| 9 | STL in millimetres both ways; GLB stays in metres; show the size before the import is sent | Small | `forge/forge_io.gd`, `forge_ui.gd` |
| 10 | Host screen switch "Players may import model files", off by default; a line in `packaging/server.cfg` | Small | `ui/host_dialog.gd`, `core/config.gd`, `forge/forge_manager.gd`, `packaging/server.cfg` |
| 11 | Remove duplicate built-in items from the store view; plain words on cards and messages | Small | `share/builtin_items.gd`, `store_screen.gd`, `wardrobe/screen/item_card.gd` |
| 12 | Forge panel fit at 1280x720 and 150 %; top bar over the full width; "Forge off" asks first and moves to host settings | Small | `forge/forge_ui.gd` |
| 13 | Correct `docs/MODELER.md` sections 7 and 9 to what is true | Small | `docs/MODELER.md` |

Old codes must still load: item and blueprint ids are stored on players' computers, so number 11 hides pieces and deletes none, and number 4 only adds a field. Whether older versions accept that field needs a check.
The script panels and block coding that cartridges will use are in the round now being built (NX_ui, NX_blocks); do not touch the cartridge display before they merge.

## 5. Cut, hide or simplify (proposals; the owner decides)

- **Merge the Store into the Wardrobe** as its last tab. Today that tab holds a button that opens the other window. Key N may stay and open it there.
- **Hide the five cartoon characters and Build A and B** from new choices; whoever wears one keeps it. They also clash with "not childish".
- **Hide Sway** until it is drawn.
- **Hide triangle counts** outside the Forge; keep the limit and speak up only when it is reached.
- **Move maker key, reports and trust lists** behind one "Advanced" entry in the store.
- **Workshop window:** the name is also a Forge mode. Rename the window "Builds". Show the cartridge form only after pressing "Make one".
- **Import:** if nobody asks for it, hiding it for good is honest too. The STL export is the more useful half.
- **Do not build:** a hosted catalogue, ratings, an exact CAD kernel, touch layout, more clothes.

## 6. What only a person can judge

1. The friend from the playtest: "What did you do with the costume, step by step, and what did you expect to happen?" (Everything about fault 4 is a guess until this is answered.)
2. Owner: "Do these eight outfits and fourteen hats look like characters you want on the first screenshot? Which would you throw out?" (sheets in `scratch/fin_maker/`)
3. Owner: "May the five cartoon characters and Build A and B be hidden from new players?"
4. Owner: "Should a host be able to allow model import with a switch, or should import go away?"
5. Five newcomers, one at a time, no help: "Make something at this bench and pick it up." Note where they stop.
6. Somebody who uses CAD: "Is Workshop mode something you would use again, and what stopped you first?"
7. Owner: "Closing the wardrobe with changes: put them on, or ask?"

## 7. Sources

- Read as a page: the two Steam, Trailmakers and Roblox links marked "read" above (through a page reader, not in full).
- Search summary only: the links marked so. Two of them were tried and refused to load (Steam comments, All3DP); the Trailmakers patch note was not opened.
- Runs: 3 (one opened the wrong map and gave nothing). Logs `run2.log`, `run3.log`, scripts `look.gd`, `look3.gd` in `scratch/fin_maker/` (not in git).
- Older pictures used only for the look of the panels: `docs/forge_shots/`, `J1/deliver/j1/`, `L0/scratch/l2shots/`.
- Not checked: Forge at 1280x720, a real two-computer blueprint transfer with a forged part, making a cartridge by hand, the Wear window on the newest bodies, headwear from the side.

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Ask the friend first** what he did with the costume; it costs one message. Then one wearing rule, then the five hats. If the version built in the round passes with a newcomer, the wardrobe is left alone and only the store is brought in line.
- **Struck as new:** "Edit on the bench" and starting the Forge from a stock part. The statement is reduced to: a forged part arrives whole in another world.
- **Blueprints with forged recipes, two added cases:** over the server's limit (20 shapes per player, 200 in all) pastes the rest and names what is missing; an older version says "update the game" and never "damaged file".
- **The host switch for model import keeps a standing decision** (import exists, off by default, each host decides). It is not asked again, and it ships together with the millimetre fix.
- **The word test is replaced:** a newcomer reads ten cards and messages aloud and says what will happen. For duplicate store pieces the owner picks the better mesh from side-by-side pictures; worn copies keep working.
- The Forge five-newcomer test is not planned; one Forge part is in a shared newcomer session.
- Blueprints do not wait for a network format change: every wave version is installed by everyone anyway.
