# Large worlds

Status 2026-12-21, branch `agent/W`. Code: `game/voxel/column_streamer.gd`, `region_store.gd`, `world_size.gd`,
`game/maps/frontier.gd`, `game/gfx/far_terrain.gd`. Tests: `game/tests/w_large.sh`, `w_gen.gd`, `w_shots.gd`.

## 1. What can be reused (evaluation)

| Candidate | Licence | Finding |
|---|---|---|
| [Zylann/godot_voxel](https://github.com/Zylann/godot_voxel) "Voxel Tools" 1.7 (released 2026-08-20; GDExtension build `v1.7x`, same day, "Godot 4.5+") | MIT | Real streaming engine in C++: paged terrain, region-file streams, blocky mesher, `VoxelTerrainMultiplayerSynchronizer`. The extension zip is 53 MB and holds libraries for Windows, Linux, macOS, Android (arm64, x86_64) and iOS, each 5 to 12 MB. **Tested here:** it loads in our Godot 4.8 headless; `VoxelTerrain`, `VoxelBuffer`, `VoxelMesherBlocky`, `VoxelStreamRegionFiles` and the synchronizer exist; 100 000 `set_voxel` calls took 32 ms; a terrain with a viewer streamed blocks on worker threads without a window. **Not tested** (so no claim): collision cost, the synchronizer under load, rendered output. |
| [Luanti](https://www.luanti.org/) (formerly Minetest) | LGPL-2.1 | Studied as ideas only, nothing copied: 16 cubed map blocks, "active blocks" near players, a per-client send queue ordered by distance with a limit on blocks in flight, emerge threads that generate on demand. We use the same shape (columns, interest radius, ack window). Not re-read today. |
| [voxelman](https://github.com/Relintai/voxelman) | engine module, must be compiled into Godot | Not usable with the stock engine. |
| [Open World Database](https://github.com/DigitallyTailored/Godot-Open-World-Database) | MIT | Entity streaming with chunk-based visibility, no blocks. Only the visibility idea is relevant. |
| Minecraft-style chunk loading (public protocol descriptions) | n/a | Per-player view radius, chunks sent nearest first, unload packets, edits only for chunks the client holds. Same model. |

GPL code: none used.

**Decision: our own chunk code, extended with streaming.** By measurement: generating a Frontier column in GDScript
takes about 10 ms (`tests/w_gen.gd`, 64 columns), meshing a chunk 3.4 ms, so the first ring of 37 columns is ready
in under a second on four workers. The hot loops are not the limit, so no native extension (M's `ext/forge` exists,
not needed yet). Voxel Tools would replace our mesher (ambient occlusion in vertex colour, texture array atlas, three
surfaces), our palette ids, our protocol and validation, our region hooks and every test; it stays an option if
generation ever becomes the bottleneck.

## 2. What was built

* **Size**: per map and host choice. Default 128 x 48 x 128 is untouched (same code path, whole world loaded; the
  old suites pass). Anything else is *streamed*. `world_size = standard | wide | large | huge | giant | WxHxD` in
  `server.cfg` or `--world-size`, host dialog with presets. Only maps with `large_ok()` offer sizes (Frontier).
* **Columns**: 16 x 16 blocks over the full height, key `z * nx + x` (also the "region" of the hooks below).
  Server memory = columns near players (view radius + 1), near awake props, pinned; the rest lives in region files
  `r.<x>.<z>.byr` (8 x 8 columns, versioned header, block-key table, zstd per column, written to `.tmp` then swapped,
  `.bak` kept until done). Only *edited* columns are stored; the rest is regenerated from the seed in `meta.json`.
* **Generation** on `WorkerThreadPool`; `MapDef.column(cx, cz, size, seed)` must be a pure function.
* **Collision** only within `collision_distance` columns (default 3) of players, awake props and full pins. Props over a
  column whose collision is not ready are frozen ("parked") and released when it is; sleeping props stay put, so a
  contraption in an unloaded region is exactly where it was.
* **Clients**: `WORLD_INFO`, then `COLUMN` messages nearest and most-ahead first, ack window of 10 columns, bandwidth cap
  (`stream_kbps`, default 600), `COLUMN_DROP` beyond view + 2, edits (`BLOCK_SETW`) only for held columns. The local
  player is frozen until the ground under it exists. The join completes after the ring of 3 columns around spawn.
* **Positions**: `Proto.VERSION` 3. In streamed worlds snapshots carry a 6 byte view origin and 16 bit positions in a
  512 m cube (8 mm steps); props and players beyond 176 m of the viewer are left out (interest management). Default
  worlds keep the old 256 m cube. Floats: at 2048 m a float32 step is 0.24 mm; the quantisation, not the engine,
  is the limit.
* **Distant view**: `FarTerrain`, a polar mesh to 6.5 km built on a thread from `MapDef.far_sample`, sunk 3.5 m under
  the real blocks, plus a sea plane; beyond the world edge the map is ocean floor, so the edge is never seen.
  Quality: rays 64/96/128, every second ring dropped on low.
* **Frontier**: biomes (beach, plains, forest, desert, snow, rock, peaks), mountains, rivers and lakes as basins below
  sea level, spaghetti caves, trees, island falloff. Data layers for factories: `MapDef.deposits(rect)` (coal, iron,
  copper, sulfur, quartz, also visible as ore-coloured patches) and `sites(rect)` (flat dry places).
* **Requested by the depth team**: 16 bit block ids (per-chunk palette, up to 256 kinds per chunk, tables sized
  65536; save format 2 only when a palette is needed, format 1 still loads), edits as (chunk index, cell index, id),
  `region_loading / region_unloading / region_saving(key, data)` signals (data is persisted with the region),
  `is_loaded(cell)`, and pins: `pin_region(key, owner, reason, level)`, `unpin_region`, `pinned_regions()`,
  `region_cost()`, `region_last_active(key)`. Level 0 keeps blocks and machine data only; level 1 adds collision and
  props. Pins are counted per owner, limited by `pin_limit_owner` / `pin_limit_server`, saved in `meta.json` and
  restored at start, loaded even with nobody online.

## 3. Measured (shared PC, 16 threads, 30+ Godot processes from other agents running, so times are inflated)

Dedicated server, Frontier 1024 x 128 x 1024, bots walking apart (`w_large.sh walk N`):

| bots | server tick p50 / p95 | streamer cost per frame | memory | columns in memory (max) | column stream per player |
|---|---|---|---|---|---|
| 1 | 2.3 / 6.3 ms | 0.7 ms | 142 to 145 MB | 344 | 1.8 KB/s |
| 4 | 9.5 / 87 ms | 0.7 ms | 143 to 171 MB | 582 | 3.1 KB/s |
| 8 | 26 / 220 ms | n/a | 144 to 198 MB | 927 | 2.4 KB/s |

Join burst about 90 to 115 KB per player. 2048 x 256 x 2048: 1 bot 150 to 157 MB, 331 columns; 4 bots 152 to 196 MB,
760 columns, generation 16 ms per column. Tick numbers at 2048 were 77 ms (1 bot) and 116 ms (4 bots) p50 under
the same contention, so they are not trustworthy; the streamer's own cost stayed at 0.7 to 1.9 ms per frame.
Walking bots (about 2 m/s) understate real bandwidth; sprinting players need roughly four times more.
Pins: 8 areas of 64 x 64 (128 columns, 128 high, simulated) cost +30 MB (about 0.23 MB per column, 20 KB of that
block data) and 1.8 ms interest update; they were loaded in 6 s with zero players.

## 4. What limits the size

1. **Technical limit 4096 x 512 x 4096** (`WorldSize.MAX_XZ/MAX_Y`): beyond about 4 km float32 physics steps reach 0.5 mm
   and the far mesh plus fog distance stop making sense; 16 bit view origins would allow far more.
2. **Server CPU** while players explore: about 10 ms of worker time per new column, plus meshing and collision on
   the main thread for every column entering the collision radius.
3. **Players x view distance**: measured about 5 to 10 MB per player at view 8 (8 bots added 54 MB for 927 columns; chunks that are solid stone cost 4 KB each).
4. **Disk** grows with edits only (about 5 to 20 KB per edited column).
5. The index arrays are small (262 144 entries at 2048 x 256), not a limit.
6. 256 different block kinds per chunk (palette byte).

## 5. Known limits

The sea of Frontier is a sea level (section 6b), not water blocks; water blocks of the cell simulation still work next to it.
Zombies and drones work in streamed worlds since section 6b. Replays are not recorded in streamed worlds (keyframes
hold whole 128 x 48 x 128 worlds); the recorder only starts for default sizes. A guest cannot ask for a copy of a streamed
world. Vehicles are props, so they park like other props. Props in view beyond 176 m are not updated until they sleep.
Only Frontier supports sizes; other maps stay 128 x 48 x 128.
`MapDef.column()` returns byte ids (one byte per cell): a map that wants ids above 255 needs a wider return type first.

## 5b. Together with fire, water and falling sand (merge notes)

- Every world message carries `world.session` last (CHUNK, BLOCK_SETW, WORLD_INFO, COLUMN, COLUMN_DROP): a late message of
  the previous world is dropped. BLOCK_SET (byte coordinates) is gone, BLOCK_SETW replaces it everywhere; Proto.VERSION is 5.
- The simulation never reaches into a column that is not in memory: water does not flow or get poured there (`is_loaded`),
  fire cannot light what it cannot read, vertical falls stay inside one column (columns are full height). When a column
  leaves memory (`region_unloading`) blocks that are in the air land first, its fire goes out, and its water keeps the blocks
  but loses the simulation state (a pool stays; digging next to it makes the neighbouring water a source again, exactly as
  in a saved and loaded default world).
- FIRE and SHARDS messages carry 32 bit ints (x, y, z, kind or block id): bytes would wrap beyond 255 blocks.
- Block ids are 16 bit end to end: chunk palettes (256 kinds per chunk), BlockTable (65536 entries), mesher input, falling
  cube, replay keyframes (8192 byte chunks when a palette is needed) and replay edits (`blkw` events), save files (format 2,
  format 1 still loads and is remapped by key).
- Spawn requests of props, pasted blueprints and AI calls use `VoxelWorld.near_world` (world size plus a margin) instead of
  a fixed 400 m box; a blueprint box in a part of the world that is not loaded is refused; flames are not culled beyond 128 m.
- Measured on this PC while it was shared (Frontier 1024, dedicated server): 3 bots walking apart, tick p50 6.7 ms /
  p95 11 ms, memory 214 to 239 MB with 932 columns loaded, 2 KB/s of column data per player; int_soak with 3 bots: p95 11 to
  15 ms on Frontier and 3.5 to 14 ms on meadow, memory +5 MB, blocks equal on every shared column.

## 6b. Zombies, sea and lamps on streamed worlds (team G3, branch agent/G3)

* **Path grid** (`npc/npc_grid_s.gd`, `npc_flow_s.gd`, used by `NpcManager` when `world.voxels.streaming`; default worlds keep the dense `NpcGrid` / `NpcFlow`
  unchanged, the n_srv perf scenario costs the same: p50 1.4 ms, p95 2.0 ms before and after). Flags live in one page per loaded column
  (16 x 16 x height bytes), created when the search first looks at a loaded column and freed when the column leaves memory
  (`region_unloading`) or no player is within `NpcManager.KEEP_COLS` (5) columns; a cell in a column that is not in memory is blocked, so nothing plans into it; open cells under the sea level are blocked too (the dead do not walk on the sea bed).
  Node ids are 64 bit (`y << 40 | z << 20 | x`). A field keeps its costs in a dictionary and stops after `NpcFlowS.MAX_NODES` (40 000) nodes, so memory and time
  per field are bounded for any world size; a walker whose cell is not covered waits, or chases when it sees the player. Edits go through the same
  `block_changed` invalidation as before, a column that loads or unloads raises the grid version so fields rebuild.
* **Spawning and despawning.** `NpcManager.find_spawn(around, min, max)` returns a dry standing cell on loaded ground (or `Vector3.INF`); `spawn` refuses a place without a
  standing cell. Once a second every walker with no player within `CULL_DIST` (120 m) is removed (`culled` signal, not a death); a walker whose column unloads goes too.
* **Replication.** Every remote viewer gets the walkers within `Proto.INTEREST`, positions relative to the viewer (`Proto.begin_view`, 6 byte origin, the same 10 byte entries);
  `ADD` the first time a walker comes near, `EVT_REMOVE` (5) when it leaves, `DEAD` only to peers that know the walker, nothing at all for a late joiner until it is near (`sync_to` is a no-op here, so a far joiner gets no ghosts).
  Drone snapshots (`DroneField`) do the same; they also lost their last entry before (`>= 14` bytes for 12 byte entries).
* **Sea.** `MapDef.sea_cells()` (Frontier: 30 % of the height); `VoxelWorld.sea` makes every open cell below it water for `is_fluid`; while `sea` is still the map's own level, a cell with a solid block anywhere above it is dry (caves, tunnels and mines under hills are not sea; a pit dug in open ground below the level still floods, a known limit). A mode that writes another level (flood) gets every open cell, as in agent/P2. Swimming, diving, the underwater view, footsteps,
  buoyancy of props (`MatterFloat`: a crate floats, a fire hydrant sinks, a welded raft carries a barrel), `PropMatter` fire and `SimFire.wet` all ask `is_fluid`, so they follow without a
  line of their own. Nothing is stored: a column holds no water block, the surface is the far terrain's water plane (now also visible from below). **Interface shared with team P2:**
  `VoxelWorld.sea` and the `is_fluid` line are identical to agent/P2; a mode that wants another level writes `voxels.sea` (P2's `SeaLevel.snap` / `rise_to`) and overrides the map's sea; the only conflict
  of a merge is the one `var sea` line in `voxel_world.gd` (keep one). `FloodMsg` / `SeaLevel` themselves are not in this branch.
* **Lamps.** `VoxelWorld.column_added(key)` / `column_dropped(key)` (both sides) let `GlowLights` scan a column when it arrives and forget it when it leaves.
* **Deadlands on the Frontier** (`modes/deadlands.gd`, `modes/y_lazy.gd`, `maps/frontier.gd`). `Frontier.plan()` puts up to 24 sheds (planks, lamp inside, loot points), a radio tower with a console and an exit gate on dry flat
  ground on a spiral around the spawn (pure function of seed and size, built into the columns, so the client draws the same); `points()` answers `loot:<kind>`, `truck`, `radio`, `exit`, `poi`.
  Loot, parts, fuel kegs and the truck wait in `YLazy` and appear when a player is within 64 m and the ground has collision. Dead wander around each player by day, hordes spawn around players
  at night. The minimap shows a 128 m window around the player in a streamed world.
* **Why `w_large.sh contr` failed now and then.** Not the streaming: a crate dropped from 14 m (24 m/s, 0.4 m per physics step) went through the ground in about one of three runs (the spawn
  point is random, so the ground height and the phase of the fall differ) because props over 0.8 m and 8 kg had no continuous collision. `Prop` now sweeps a big prop while it is faster than 10 m/s
  (`tests/g3_drop.gd`, 6 rounds of 3 crates, also with the player standing still: 4 of 5 runs lost a crate before, 0 of 2 after; `w_large.sh contr`: 3 of 3 pass after). The test also crashed on the missing prop; it checks the block top now.
* **Measured** (shared PC): 20 to 50 dead around two players cost the server 0.7 to 1.4 ms per physics tick (p50), field build 0.14 to 0.26 ms per tick, 25 to 40 path pages; per viewer about 1.4 KB
  of walker snapshots in 36 sends of 5 walkers.
* **Tests.** `g3_npc.gd` (listen host: unloaded ground, sparse grid, a walker that walks to the player, edits and walls change paths, walkers leave with the player), `g3_net.sh` (dedicated server, a bot and a late
  joiner: walkers, a drone beyond 100 m, removal after a 450 m teleport, death, a runner that attacks), `g3_sea.gd`, `g3_dead.gd` (dedicated server, fake players: plan, lazy loot, truck, dead, night horde, radio win),
  `g3_dead_net.sh` (a bot and a late joiner: the tower streams in, its lamps glow, they are forgotten when the bot walks away), `g3_drop.gd`, pictures `g3_shots.gd`. A world dir must be fresh for each run (edits are saved in it).

## 6. Tests

`bash game/tests/w_large.sh <scn> [bots] [seconds] [port]` with scn `walk` (N bots apart, memory bound, hash match,
bandwidth, tick), `edit1` then `edit2` (edit, leave, return, save, restart), `pins1` then `pins2` (pins, limits, restart),
`far` (join far away, second join, reconnect), `contr` (welded props in an unloaded region), `respawn` (a respawn where nothing is loaded); `SIZE=2048x256x2048` selects
the size. All passed at 1024; walk passed at 2048. Old suites: a_net, a_maps, a_voxel_unit, b_net, c move and anticheat
pass; int_soak reports blocks and props equal but its 16 ms tick limit fails on this overloaded PC for the unmodified
code as well (p95 58 ms there, 76 to 1800 ms with the change under changing load): rerun on a quiet machine.

Added with the merge: `tests/n0_wide.gd` (block ids above 255 end to end, old save format, replay format),
`tests/n0_stream.gd` (water, fire and sand at the edge of the loaded part of a streamed world; needs
`--host --map=frontier --world-size=512x128x512 --world-dir=<dir>`), `int_soak.sh frontier sandbox 3 45 <port> [--chaos]`.
