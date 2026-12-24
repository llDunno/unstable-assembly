# Running well on weak PCs

Plan only, 2026-12-23, branch `agent/plans`. Nothing was run and no code was changed. Target machine: old laptop, integrated graphics,
4 threads, 8 GB of memory. Paths are under `game/` unless they start with `docs/`, `tools/`, `packaging/` or `build/`.

**How to read it.** "Read" = seen in our code at that line. "Engine" = seen in Godot 4.8 source or documentation (links at the end).
"Assumed" = my judgement. **Every gain and cost below is unmeasured** unless a number is given with its source. The only frame rates we have
(about 400 a second on Medium, `docs/POLISH_BASELINE.md`) come from the strong development PC and say nothing about a laptop.

## 1. Short answer

1. There is no measurement on a weak PC yet. That comes first; the list in section 3 is a list of suspects.
2. Five things look like waste or mistakes, and can be fixed without changing the look:
   - the sky's lighting map is rebuilt in full every frame (A1);
   - on Low, changing any setting in a running game switches SSAO (soft contact shadows) back on (A2);
   - on Low, 2x anti-aliasing stays on (A3);
   - 203 copies of one identical 1024 x 1024 texture (A4);
   - on a 4-thread PC the engine gives block meshing only one thread (B1).
3. The biggest missing setting is **3D resolution**. The game always draws the world at full window size. Drawing it at 60 to 75 percent
   with a sharp interface on top is the most reliable help for integrated graphics (assumed).
4. Do not change the renderer for everybody. Keep Forward+, repair the Compatibility path we already ship, and try Mobile on the laptop.
5. A third of the Windows download is `ffmpeg.exe`: 55.6 of 164.4 MB (read from the beta-3 zip in `build/`).

## 2. Goals to agree on (proposed)

| | Weak laptop, "Lowest" or "Low" | Strong PC, High |
|---|---|---|
| Frame rate, normal play | 30 steady at least, 60 wanted, at 1366 x 768 or 1600 x 900 | not lower than today |
| Slow frames (95th percentile) | under 33 ms | not worse |
| Longest frame after the first 10 s | under 100 ms | under 75 ms (existing gate) |
| Memory of the game process | under 1.5 GB, graphics memory included (it is the same memory on such a laptop) | not worse |
| Menu to walking in a default map | under 20 s from a normal disk | not worse |
| Hosting for 3 friends while playing | server step p95 under 16.6 ms | not worse |

Rules for every step:

- **Play stays the same.** Physics rate, reach, movement, hit tests, fog distance, streamed view distance, and the distance at which players,
  props, bullets' cover and markers can be seen do not depend on the graphics level.
- **High stays the same.** Compare pictures before and after. A1 to A4 must show no visible difference on High.
- Reduced motion, interface size 75 to 150 percent and the slot system are not touched. A resolution setting must never blur the interface.

## 3. Suspected costs, ranked

Gain is for the weak laptop. Risk means risk of changing look or play, or of new faults.

### A. Graphics

| # | Suspect | Evidence | Why it may cost | Fix | Gain | Risk |
|---|---|---|---|---|---|---|
| A1 | **Sky lighting map rebuilt every frame, at every level** | Read: `gfx/gfx_env.gd:34` and `ui/menu_scene.gd:93` ask for QUALITY mode at size 256; `gfx/sky.gdshader:38` uses TIME. Engine: a sky shader that uses TIME marks the map dirty every frame, and QUALITY then renders and filters all of it in that frame | Work every frame for a result that never changes: the clouds are left out of that map (`sky.gdshader:36`), so only the picture of the sky moves | Take TIME out of the sky shader. First try a **global shader uniform** for the cloud clock: `sky.cpp` has no check that ties those to a rebuild. A normal material parameter will NOT work, it also triggers one. Second choice: INCREMENTAL mode and a smaller map on Low | Possibly large | Low |
| A2 | **Low gets SSAO back** | Read: `Quality.ssao()` is off on Low (`gfx/quality.gd:14`, `gfx_env.gd:110`), but every settings change calls `apply_video()` (`ui/settings_panel.gd:66-68`), which sets SSAO and sun shadows from the raw switches only (`:201-202`, both default on). Also overrides Safe and Compatibility, which should have no shadows. | A full-screen pass the player believes is off | Those two lines ask `Quality.ssao()` and `Quality.shadows()` | Medium, only after a settings change | Very low |
| A3 | **Anti-aliasing (2x MSAA) at every level** | Read: `project.godot` `msaa_3d=1`; only a safe start turns it off (`core/main.gd:22`); `gfx_env.gd:123-124` sets FXAA per level but not MSAA | More memory traffic, the weak point of integrated graphics | Set it per level: off on Low and below, 2x on Medium and High as today | Medium | Low: harder edges on Low |
| A4 | **203 identical textures** | Read: `assets/models/dungeon/*_dungeon_texture.png` are 203 files with one checksum, 1024 x 1024, lossless import with mipmaps, one per model. `gfx/prop_style.gd:46-52` keeps one material per source material | About 5.6 MB of graphics memory for each **different** dungeon piece loaded (calculated), 1.1 GB if someone spawned all 203; each first use also decodes a picture. Different materials cannot be batched. Maps name up to 12 pieces (`maps/neonrow.gd`), so about 65 MB there | Point all of them at one shared texture and key the style cache by texture and values | Large for memory and first-spawn hitches; small for a map without them | Low. Same pixels. `tools/import_assets.py` must keep doing it |
| A5 | **World always drawn at full resolution** | Read: no `scaling_3d` anywhere in `game/` | Cost of the block shader, sky, water and lights grows with pixels | Add 3D resolution 50 to 100 percent. Bilinear works in every renderer; FSR 1 only in Forward+ and may itself be too slow on such chips (Engine) | Large if the graphics chip is the limit | Medium: softer picture. Never on High |
| A6 | **Block shader is heavy and covers most of the screen** | Read: `voxel/block_atlas.gd:97-133`: noise (5 hashes a pixel) plus, on nearly all blocks within 90 m, four more array-texture reads for relief (`:121-130`). Same at every level | Up to 5 texture reads a pixel, with anisotropic filtering | A Low version without relief, with the same colours, edges, light cap and glow. As a separate shader, not an `if` | Medium to large | Medium: flatter close up. Textures and readability stay |
| A7 | **Sun shadows** | Read: Low still has a 2048 map, 2 cascades, 90 m (`gfx_env.gd:106-108`, `quality.gd:28`); Medium and High 4 cascades with blending (`:56-60`) | The chunks and props are drawn again for each cascade. Low has no blob shadow under props to replace it | Low: 1 to 2 cascades, 45 to 60 m, no blending. Lowest: off, with a simple dark spot under players and held or falling props | Medium | Medium: judging heights needs some shadow, so the dark spot is required |
| A8 | **Procedural clouds** | Read: `sky.gdshader:21-46`: two 5-step noise sums per sky pixel, all levels | Much of the screen on open maps | Low: fewer steps, or one repeating noise texture made at start | Small to medium | Low |
| A9 | **Water** | Read: `sim/water.gdshader` works out three layers of noise three times per pixel even at `q = 0` (the test for quality comes later); the far sea does the same (`gfx/water.gdshader:15-29`); `cloudsea.gdshader:14-18` two 5-step sums | Flood and Tidewater can be nearly all water; the block water is see-through and also lies over itself | Low: noise from a small texture, no per-pixel waves at `q = 0`. The surface height and colour must stay | Medium on water maps | Low |
| A10 | **High is dear by design** | Read: SDFGI with 4 cascades, SSIL, volumetric fog, 8192 shadow map, grass (`quality.gd:15-18, 28-34`, `gfx_env.gd:112-122`) | Too much for the target machine | Nothing on High. Make sure weak PCs never start there (A11) | Large if one lands there now | None |
| A11 | **The first-run check judges the wrong scene** | Read: `gfx/first_run.gd:14-15`: 9 and 17 ms of the menu scene, set on one PC; it cannot tell a slow processor from slow graphics; the world check only acts under 30 fps (`:16`). The menu background picks its settings once (`ui/menu_scene.gd:31, 101-109`) and has no size reduction, although its comment says so. The menu check also starts with no level saved, so the scene it times is the High one with 4x MSAA | A wrong first level | Measure graphics and processor time separately (`viewport_get_measured_render_time_*`, already used in `trailer/trailer_rig.gd:56`), re-tune on real laptops, let it pick resolution too | Decides whether all else reaches the player | Low |
| A12 | **Draw calls** | Read: a default world is up to 192 chunks, each with up to two mesh nodes and four surfaces (`voxel_world.gd:522-540`), without distance limit or occluders; each player is one mesh with several materials plus accessories; tints and highlights add a second pass (`props/prop.gd:170-182`) | Processor cost in the driver, times the shadow cascades | Count first. Then: accessory limits by distance, opaque things sharing materials (after A4). Occlusion culling only as a trial for Town, Bunker, Vault Row: it costs processor time (Engine), the other scarce thing | Unknown | Low to medium |
| A13 | **Interface redraws** | Read: redrawn every frame: health bar and damage overlay (`ui/hud.gd:275-296, 340`), world labels (`ui/world_labels.gd:109`), minimap, compass and bars (`modes/y_hud.gd:215`), Slipstream and party marks | Building text and shapes in GDScript each frame even when nothing changed | Redraw on change; minimap 20 to 30 times a second. Hit markers and the crosshair stay immediate | Small to medium, processor | Low |
| A14 | **Particles** are processor particles (`gfx/fx_pool.gd:88-95`) capped at 150, 300, 400 (`:11`); fire, smoke and machines are not under the cap (`docs/TODO.md:194`) | Read | See-through layers and per-frame work | Bring the loops under the cap. Leave the burst pool alone, it is good | Small, large only near big fires | Low |

Grass, glow-block lights and headlights are already limited by level and are not suspects on Low.

### B. Processor, loading, memory

| # | Suspect | Evidence | Why it may cost | Fix | Gain | Risk |
|---|---|---|---|---|---|---|
| B1 | **One thread for block work** | Read: chunks, columns and far terrain are added as low-priority tasks (`voxel_world.gd:458`, `voxel/column_streamer.gd:415`, `gfx/far_terrain.gd:60`). Engine: low-priority tasks get 30 percent of the threads, at least one: with 4 threads that is **1**. `project.godot` does not change it | World start waits for collision of every chunk (`voxel_world.gd:543-547`); it asks for one job per processor and gets one | High priority **only while a loading screen is up**; in play keep it low, so frames stay smooth | Large for loading (assumed, up to about 2 to 3 times for that phase) | Low |
| B2 | **Chunk meshing in GDScript** | Read: `voxel/chunk_mesher.gd:118-181`: one script loop over 4096 cells and 6 faces. An edit on a chunk corner redoes up to 8 chunks (`voxel_world.gd:411-424`), each with collision and mesh; applying them has a 4 ms budget but one apply is never split (`:477-485`) | Slow cores: digging, explosions, floods | In order: measure (a test exists); skip mesh work for border chunks whose faces and shading did not change; then a C++ version in the native library we already build (`ext/forge`), with the script kept as fallback and an exact comparison test | Large for block edits, large maps and Flood | Medium for the C++ version |
| B3 | **Collision shapes** | Read: two triangles per exposed face, a whole new shape per chunk edit on the main thread (`voxel_world.gd:506-520`) | Hitches at edits | Measure first. Merging flat faces changes contacts, so treat it as a physics change, not as an optimisation | Unknown | High: may change how it plays |
| B4 | **Slow frames repeat physics** | Read: 60 steps a second, `max_physics_steps_per_frame` not set. Engine: default 8 | At 20 fps each frame runs 3 steps, and a listen host runs the server in them: slow makes slower | Lower the cost of a step (B5, B6). Do **not** lower the physics rate; a smaller limit would slow the game's time for everyone on that host | Medium | Fix: low. Changing rates: high |
| B5 | **Per-prop work** | Read: every server prop has a script step each tick even at rest (`props/prop.gd:365-375`), contact reports on every one (`:107`); snapshots walk all props 20 times a second (`props/prop_manager.gd:315-381`); on a client moving props are posed each drawn frame, 3 ms allowed (`prop.gd:74-76`) | Hundreds of props on a slow core | Turn off the step of sleeping props; keep one list of awake ones; test the ready-made switch point (`prop.gd:67-76`: `mirror_far`, `mirror_budget_us`) on Lowest | Medium in built-up worlds | Medium: waking must never be missed |
| B6 | **Scripts (BlockLua)** | Read: server only, 20 steps a second (`logic/logic_manager.gd:24, 266-275`); a limit of 200 000 operations a second per owner (`logic/logic_perm.gd:16`); the watchdog slows chips when steps pass 24 ms (`watchdog/tick_watchdog.gd:27`) | Only the host pays. A listen host on a laptop has a third of the room | Keep the language and its limits. For listen hosts on weak PCs suggest fewer players and say why | Small for clients | Low |
| B7 | **Bodies and the undead** | Read: detail levels at 12 and 35 m and slower animation far away exist (`player/avatar.gd:420-428`, `wardrobe/wardrobe_hub.gd:410-415`, `npc/npc_view.gd:4-9`); near bodies run the animation tree every frame. A crowd of 60 takes about 2 s to create (`docs/TODO.md:111`) | Last Stand, Deadlands, 16 players | Lowest: use the middle level from about 6 m. Create crowds over several frames | Medium in those modes | Low |
| B8 | **Memory: textures** | Read: characters, weapons and props use lossless (uncompressed in memory) import; about 45 MB for the classic characters if all are loaded, plus A4. Engine: texture streaming is new in 4.8 but not for Compatibility | 8 GB shared with graphics | A4 first. Then compress the large ones. No streaming: our set is small once A4 is fixed | Medium | Low; flat colour palettes can smear under compression, so look |
| B9 | **Everything is built at start** | Read: all menus, wardrobe, store and spawn menu are made at boot (`ui/ui_root.gd:70-87`); 648 KB of `data/props.json` is parsed (`core/registry.gd:97`) | Start time on a slow disk | Measure. Build the store and wardrobe on first opening | Small to medium | Low |
| B10 | **Networking** | Measured before, on the strong PC: 1.8 to 3.1 KB/s of columns per walking player (its own note: about four times more when sprinting), join 90 to 115 KB (`docs/LARGE_WORLDS.md` section 3). Read: range-coder compression on all traffic (`core/net.gd:63, 74`) | Not a suspect. A 16-player host pays for one packet per player 20 times a second | Nothing until the server profile says so | Small | - |

### C. Package and dedicated server

Beta-3 numbers are read from `build/beta-3`. A newer build will differ a little.

| # | Finding | Fix | Gain | Risk |
|---|---|---|---|---|
| C1 | `ffmpeg.exe` is 55.6 MB of the 164.4 MB Windows client zip; the game already keeps clips as AVI without it (`packaging/build.ps1`, `Add-Ffmpeg`) | Offer it as a separate download, or a smaller LGPL build with only what clips need | 34 percent less to download | Needs the owner |
| C2 | The server package holds the same pictures and sounds: 82 MB `.pck`, because the server presets use `all_resources` (`export_presets.cfg`, presets 2 and 3). Engine: only the "dedicated server" export mode replaces pictures with placeholders | Switch those presets to that mode, then run all server suites on the **exported** server | Smaller download and disk; memory only if the server loads them today (unmeasured) | Medium: anything on the server that reads a picture breaks |
| C3 | Test scripts go into the client: only `core_smoke` and part of `d_*` are left out (`export_presets.cfg`, preset 0); `tests/` is 6.3 MB unpacked | Leave out `tests/*` except the one file that is asked for by name; check that packaged tests do not need more | Small | Low |
| C4 | The engine alone is 104.5 MB unpacked (server exe, its data is separate) | Own export template with unused parts removed | Unknown, maybe tens of MB unpacked | Medium: every engine update must be built again. Last |
| C5 | Dedicated server: no meshes (`voxel_world.gd:108`), 60 fps cap (`core/main.gd:28`), 142 to 198 MB of memory measured before with 1 to 8 walking bots on a 1024 world (`docs/LARGE_WORLDS.md` section 3). Known: about 11 ms of a slow second lies outside our scripts (`docs/TODO.md:116`) | Find that part with an engine profile before touching scripts | Unknown | - |

## 4. Renderer: which one

| | Forward+ (today) | Mobile | Compatibility |
|---|---|---|---|
| Needs (Engine) | Vulkan or Direct3D 12 | the same | OpenGL, works on the oldest chips |
| Missing that we use (Engine) | - | SDFGI, SSIL, volumetric fog, SSAO | the same except SSAO, which 4.8 has; FXAA; 8 lamps and 8 spots per mesh |
| Our state (read) | normal | treated as Compatibility: forced to the lightest level and no shadows (`gfx/safe_start.gd:31`, `quality.gd:11-13`) | reached by "safe graphics" (`packaging/start_safe.bat`) or by the engine's own fallback, which is on by default |

- I found no trustworthy comparison of the three on old Intel graphics, only single reports. So we measure.
- `quality.gd:8` says Compatibility has no SSAO. The 4.8 documentation says it does. We need not switch it on, but the comment is out of date.
- Forward+ stays the default. If Mobile wins clearly on the laptop, offer it as a "graphics engine" choice that needs a restart. The hook exists:
  `project_settings_override` is `user://ovr.cfg`. But the clip renderer writes **and deletes** that same file (`clips/clip_render.gd:53-104`), so it must
  share it safely first, and the start guard must fall back when a renderer does not start.
- Colours differ between renderers (Compatibility has less colour precision). Any second renderer needs its own pass over the light table.
- Separate render thread: do not use, the documentation lists known bugs. Physics on its own thread: experimental with Jolt (Engine) and our code reads the
  physics space directly in steps. Leave it.

## 5. What to measure first, and how

Do this before any fix except A2. Write the numbers into a new `docs/WEAK_PCS_BASELINE.md`.

**Machines.** (1) A real old laptop: the only one whose numbers decide. (2) The development PC for comparing two versions and for counts. It can imitate four
threads (`threading/worker_pool/max_threads=3` in a test-only override, and processor affinity on the process), but **not** a slow graphics chip.
Run with nothing else running; three runs each; keep the median and the spread. An improvement smaller than the spread is not one.

**Round 1: where does the time go?** All from the work folder; ports are free examples.

| Order | Question | Command | Read |
|---|---|---|---|
| 1 | Frame time per level | `./gd shot 100 -- --host --port=25702 --no-save --map=meadow --mode=sandbox --test=res://tests/g_perf.gd`, then `town`, `tidewater`, `bunker`, `neonrow` | avg, p95 per level. It uses 1920 x 1080; add a size option for the laptop's own screen |
| 2 | Other renderers | the same with `--rendering-method mobile` or `gl_compatibility --rendering-driver opengl3` **before** the `--` | Both print three rows, but all are the lightest level because the level is forced. For a fair test Mobile must stop being forced (step 3) |
| 3 | Effects | `tests/int_clientload.gd` (command in its header) | p50, p95 with fire, candles, water, sand |
| 4 | Worst frames | `tests/gate/gate_hitch.gd` with `--seconds=130`, warm and with an empty shader cache (`tools/polish_gate.sh` has `--cold-cache`) | longest frame per minute, what was being done |
| 5 | People and undead | `tests/x2_perf.gd`, `tests/x0_perf.gd`, `tests/c2_perf.gd --mode=new --n=60` | time, draw calls, triangles, graphics memory |
| 6 | One chunk; collision at start | `tests/a_voxel_unit.gd` (lines 48 and 124 print both) | ms per chunk; compare 1, 2 and 3 block threads |
| 7 | Map loading | `tests/pl1d_load.gd` | gen, mesh, decor in ms |
| 8 | Server step | `tests/int_soak.sh town barricade 3 30 33540 --prof`; `tests/q3_bench.gd`; `tests/int_prof.gd` | p95 and the scripts that take it |
| 9 | Server processor use | `tests/int_load.sh 27740 15 40 meadow` | percent of one core; its own note asks for under 50 on a weak host |
| 10 | Scripts, recorder | `tests/f_perf.gd`; `tests/h_overhead.gd` | us per chip; the recorder's 0.3 ms budget |

**Gaps in the tools.** One small new test, `tests/wp_perf.gd`, is needed. For a fixed camera path on five maps it prints: graphics ms, render-processor ms, script ms,
physics ms, draw calls, triangles, graphics and texture memory, process memory, nodes. It must be able to switch **one thing at a time**: sky mode,
SSAO, MSAA, shadows, cascades, 3D resolution, block relief, clouds, water. Without it we cannot say which suspect is guilty, because `g_perf.gd` only compares whole
levels. It should also change one setting through the panel's own path, so A2 stays fixed (`g_perf.gd` calls `Config.set_setting` and misses it).

**First decision from round 1.** Set 3D resolution to 50 percent for one run:

- frame time falls a lot: the graphics chip is the limit. Go A1, A3, A5, A6, A7, A9.
- it hardly moves: the processor is the limit. Go A12, A13, B2, B5, B7.

**After each step:** the same scenes again, `tools/polish_gate.sh` for faults, and pictures of every map on High before and after (`tools/polish_pictures.sh`, `tools/light_table.py`).

## 6. Presets (proposal; every number is a starting value to be tested)

"Lowest" is new. "Low" becomes cheaper than now. Medium and High look as they do today.

| | Lowest | Low | Medium | High |
|---|---|---|---|---|
| For | no Vulkan, or integrated graphics before about 2017 | integrated graphics about 2017 to 2021 | newer integrated or small graphics cards | gaming PCs |
| Renderer | Compatibility if needed, else what wins in section 5 | Forward+ or Mobile, measured | Forward+ | Forward+ |
| 3D resolution | 60 to 67 % | 75 to 85 % | 100 % | 100 % |
| Anti-aliasing | off | off | 2x + FXAA | 2x + FXAA |
| Sun shadows | off, dark spot under bodies | 1 to 2 cascades, 60 m | 4, 130 m (today) | 4, 170 m (today) |
| SSAO, glow | off | off | on | on |
| SDFGI, SSIL, volumetric fog, grass | off | off | off | on |
| Blocks | no relief | no relief | full | full |
| Clouds, water | simple | simple | as today | as today |
| Effect particles, decals | 100, 8 | 150, 16 | 300, 32 | 400, 48 |
| Frame cap suggested | 30 or 60 | 60 | screen rate | screen rate |
| Block threads while loading | all but one | same | same | same |
| Fog, view distance, players and props visible, physics | **same at every level** | same | same | same |

Dedicated server, small (2 threads, 2 GB): default map size, up to 8 players, 48 awake props per snapshot as now, watchdog on. Listen host on a weak laptop: suggest up to 4
players and no large world; a suggestion, never a lock.

**Fairness fault to fix on the way:** on Low, map dressing disappears at 57 or 97 m instead of 95 or 162 m (`maps/map_dress.gd:116`), and some of those pieces are solid
(`:121-135`). A player on Low can see somebody behind cover that still stops bullets. Solid pieces should keep the full distance at every level.

## 7. Steps in order

Each step is one small branch: measure, change, measure, compare pictures, merge or drop.

0. **Tool and baseline.** `wp_perf.gd`, round 1 on the development PC, then the laptop. No fixes besides A2.
1. **Mistakes and waste, no visible change on High:** A2, A1 (game and menu), A3, A4, B1.
2. **3D resolution setting (A5) and the cheaper Low (A6 to A9),** plus the solid-dressing fix. One switch each in `gfx/quality.gd`, so each can be measured and undone alone.
3. **Renderers.** Split "Mobile" from "Compatibility" in `safe_start.gd:31`, run the three on the laptop, choose. Repair whatever is ugly or broken in Compatibility.
4. **Lowest preset and a better first-run check (A11).** Tune on at least two weak machines. Never change a level the player chose.
5. **Processor, by profile:** A13, B5, B7, then edit costs (B2 without C++).
6. **Loading and memory:** B8, B9, cold first start.
7. **Package:** C1, C3, then C2 with the full server suites on the exported program.
8. **Native chunk mesher (B2),** only if meshing still shows in the numbers. Test: same triangles, colours and collision as the script version on all maps and random chunks.
   The existing native library covers Windows and Linux x86_64; other systems keep the script version.
9. **Only if still needed:** occlusion culling for indoor maps, own engine template (C4), Voxel Tools (rejected for now, `docs/LARGE_WORLDS.md` section 1).
10. **Keep it.** Add budgets for draw calls, graphics memory, step time and load time to the polish gate, and one run on the laptop before each release.

Stop when the goals in section 2 hold on the laptop. Steps 8 and 9 are not worth doing for their own sake.

**Not to do:** lower the physics or snapshot rate; shorten view distance or fog on weak PCs; hide players or props earlier; simplify collision for speed; move scripts to
clients; change High to help Low.

## 8. What needs the owner's say

1. **The test laptop.** Which one, and can it be borrowed for a few hours? Without it, steps 3 and 4 are guesses.
2. **The goals in section 2,** above all: is 30 steady acceptable on the weakest machine, or must it be 60?
3. **How Low and Lowest may look:** softer 3D picture, flat blocks, no sun shadows on Lowest. Decide on side-by-side pictures.
4. **A fourth level** called "Lowest", or fold it into Low.
5. **FFmpeg** out of the main download (clips stay AVI until it is added), or a smaller build of it.
6. **Existing players:** may the improved check run once more for people who never chose a level? (Related open question in `docs/TODO.md:166`.)
7. Later, only if the numbers ask for it: a native chunk mesher, and an engine template of our own.

## Sources (Godot 4.8, read 2026-12-23)

- Sky rebuild: [sky.cpp, 4.8-stable](https://raw.githubusercontent.com/godotengine/godot/4.8-stable/servers/rendering/renderer_rd/environment/sky.cpp)
- Thread share: [worker_thread_pool.cpp](https://raw.githubusercontent.com/godotengine/godot/4.8-stable/core/object/worker_thread_pool.cpp), default 0.3 in [register_core_types.cpp](https://raw.githubusercontent.com/godotengine/godot/4.8-stable/core/register_core_types.cpp)
- Fallbacks, physics steps: [main.cpp](https://raw.githubusercontent.com/godotengine/godot/4.8-stable/main/main.cpp)
- [Renderers](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html), [resolution scaling](https://docs.godotengine.org/en/stable/tutorials/3d/resolution_scaling.html), [occlusion culling](https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html), [3D performance](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html), [texture streaming](https://docs.godotengine.org/en/stable/tutorials/rendering/texture_streaming.html)
- [Thread-safe APIs](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html), [Jolt](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html), [dedicated server export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_dedicated_servers.html), [size](https://docs.godotengine.org/en/stable/engine_details/development/compiling/optimizing_for_size.html)

These pages were read through a tool that summarises them; before building on a source-code claim (A1, B1), look at the lines once more.
