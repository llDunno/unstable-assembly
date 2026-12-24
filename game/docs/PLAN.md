# Unstable Assembly design plan (Godot 4.8, GDScript, Jolt, ENet)

Asset names below were read from `.tools\src`; nothing was run or imported, so import behaviour of the ~600 glTFs is untested.

## 1. Core loop and first 60 seconds

Loop: pick a server (or press Play) -> spawn into the current gamemode -> build with blocks, spawn props, join them with tools -> the round or sandbox continues -> vote for the next mode/map.

First 60 seconds:
- The main menu has three buttons: **Play** (starts a local listen server, Sandbox on Meadow, in under 5 s), **Join**, **Host**.
- Join lists LAN games automatically, has one box that accepts either a join code or `ip:port`, and shows recents/favourites.
- On spawn the hotbar is pre-filled: slots 1-5 blocks, 6 Physgun, 7 Gravity Gun, 8 Weld, 9 Blaster.
- Three dismissible hint toasts appear: "LMB break / RMB place", "Q spawn menu", "Z undo".
- The host's join code is always visible in the Tab scoreboard with a Copy button.

Controls (one scheme; the active hotbar slot decides what the buttons mean):

| Input | Block slot | Prop in hand / spawn | Tool slot |
|---|---|---|---|
| LMB | break block | throw/place | primary (grab, weld pick, fire) |
| RMB | place block | place frozen | secondary (freeze, punt, clear) |
| R | cycle block variant | rotate 45 deg | tool reload/reset selection |
| Wheel / 1-9 | change slot (while holding Physgun LMB: push/pull distance) | | |
| Q (hold) | spawn menu: Blocks / Props / Tools / Vehicles tabs; click assigns to slot | | |
| E | use / enter vehicle / pick up small prop | | |
| Z | undo own last action | | |
| WASD, Space, Shift, Ctrl | move, jump, sprint, crouch | | |
| V | noclip (Sandbox only); double-tap Space also toggles | | |
| Tab, T/Enter, Esc, F3 | scoreboard + join code, chat, menu, net/perf overlay | | |

## 2. Gamemodes

Shared round flow: `WARMUP (wait for min players, 15 s) -> [BUILD] -> PLAY -> END (10 s scoreboard, vote) -> next`.

| Mode | Rules | Win | Map needs | Min | Solo |
|---|---|---|---|---|---|
| **Sandbox** | All tools, blocks, props, noclip; no damage by default; world saves | none | any (Meadow, Flatgrass, Town) | 1 | identical |
| **Fort Wars** | 2 teams. BUILD 4 min: blocks and props on own half, midline barrier. PLAY 6 min: blasters, blocks breakable; each team has a Core block with 40 HP | destroy enemy Core, else higher Core HP | symmetric arena, 2 core pads, team spawns | 2 | defend Core against waves of `enemy-flying.glb` drones |
| **Sky Stack** (physics) | Each player gets an 8x8 pad (6x6 before beta 4) and a random prop stream (Box_A, Barrel_A, Pallet_Large, table_medium, crate). Physgun only, 3 welds, no freezing. 3 min, then a 10 s shake (server impulses) | highest prop still chained by contact to own pad | flat map with N pads | 1 | beat par height; personal best stored |
| **Prop Hunt** | Hiders become a prop from the catalogue (E on a prop), can lock rotation. Seekers are released after 25 s, have blasters, and lose 5 HP per miss. 4 min | seekers: all hiders found; hiders: any survive | Town or Dungeon set with 150+ props | 2 | seeker practice against 5 hopping decoys |
| **Blaster Brawl** | FFA, respawn, `blaster` + `blaster-repeater` pickups, explosive Barrel_C | first to 20 kills, or most at 8 min | arena with cover | 2 | versus drones |

## 3. Tools (all server-side; the client only sends intent)

| Tool | Server behaviour | API | Pitfalls |
|---|---|---|---|
| **Physgun** | Ray -> grab point stored in body-local space. Each physics tick sets `linear_velocity = (target - grab_world) * 12`, clamped to 30 m/s, and damps angular velocity. RMB freezes; mass is unchanged | `RigidBody3D.linear_velocity`, `freeze = true`, `freeze_mode = FREEZE_MODE_STATIC` | No joint, so nothing to leak. One holder per prop (`held_by`). Wake with `sleeping = false` on grab/unfreeze. Release on disconnect/death. Cannot grab players, or props above the mode's mass cap |
| **Gravity Gun** | Props up to 60 kg held 2 m ahead (same velocity controller). LMB punts with `apply_central_impulse(dir * min(mass, 60) * 18)`; unheld LMB punts at range 6 m | same | Clamp impulse; 0.4 s cooldown; thrower stored as `last_toucher` for kill credit |
| **Weld** | Two clicks -> `Generic6DOFJoint3D` with all linear and angular limits enabled at 0, added under `World/Constraints`, with `node_a`/`node_b` set after `add_child` | `Generic6DOFJoint3D`, `exclude_nodes_from_collision = true` | Welding two frozen bodies is rejected. Joints to voxels use an empty `node_b` (world) and are recorded against the block cell, then removed when the block breaks |
| **Rope** | No joint. `ConstraintManager` applies a one-sided spring-damper when distance exceeds length: `apply_force(f, offset)` on both ends | `apply_force` | Clamp force; skip frozen ends; client draws a stretched cylinder from two attach points |
| **Axis** | `HingeJoint3D` at the hit point, axis = hit normal | `HingeJoint3D` | Jolt wants joint local Z as the axis: build the basis with `looking_at(normal)` |
| **Thruster** | Marker on a prop; fires while the owner holds F: `apply_force(-normal * power, offset)` | `apply_force` | Max 8 per player; power clamped |
| **Remover** | Deletes a prop (RMB: all constraints on it) | `queue_free` | Free joints **before** bodies, both in the same call, or Jolt logs errors on dangling paths |
| **Paint** | Sets a tint index 0-15 | replicated u8 | Per-instance shader parameter, never a duplicated material |
| **Blaster** | Hitscan; analytic ray-vs-capsule against 250 ms of player position history, plus one physics ray for world/prop occlusion | `PhysicsDirectSpaceState3D.intersect_ray` | Origin must be within 1.5 m of the server's eye position |

Cross-cutting rules:
- **Ownership**: every prop and constraint has `owner_peer`; only the owner or an admin may modify it, unless the mode sets `shared_props`.
- **Undo**: per-player stack of 64 `{kind, ids}` entries; invalid ids are skipped silently.
- **Limits** (in `server.cfg`): 40 props and 30 constraints per player, 300 props total.
- **Disconnect**: props are kept for 120 s, then removed, unless the mode overrides.
- **Spawn check**: `intersect_shape` at the spawn position; refused if it overlaps a player.
- **Fall-out**: props below y = -20 are freed.
- **Vehicles** (after the beta gate): Kenney racing rolling-sphere model (`vehicle-truck-*.glb` has `wheel-front-left` etc.), server-simulated, driver input at 30 Hz.

## 4. Networking

All traffic goes through three RPC methods on the `Net` autoload, with a message id plus payload. This is the main defence against RPC path/checksum mismatches between four authors.

Tick rates: server physics 60 Hz, snapshots 20 Hz. Ports: game 24565/UDP, LAN beacon 24566/UDP.

| Msg | Dir | Channel | Notes |
|---|---|---|---|
| HELLO(ver, name, skin, token) / WELCOME(id, mode, map, rules, catalog_hash) / KICK(reason) | C->S / S->C | 0 reliable | version and hash checked |
| CHUNK(idx, zstd bytes), CHUNK_ACK, SYNC_DONE, READY | S->C, C->S | 1 reliable | late join |
| BLOCK_REQ(pos, id, seq) / BLOCK_SET(batch) / BLOCK_DENY(seq) | C->S / S->all / S->C | 1 reliable | client predicts, reverts on deny |
| PROP_SPAWN_REQ, TOOL_REQ(tool, action, args), UNDO_REQ, USE_REQ | C->S | 0 reliable | |
| PROP_ADD(batch) / PROP_DEL / PROP_STATE(frozen, tint, owner, sleep pose) / CONSTRAINT_ADD / CONSTRAINT_DEL | S->all | 0 reliable | |
| PLAYER_STATE(seq, pos, vel, yaw, pitch, flags) | C->S | 3 unreliable, 30 Hz | |
| SNAP(tick, players[], props[]) | S->C | 2 unreliable-ordered, 20 Hz | |
| TOOL_AIM(target) while holding | C->S | 3 unreliable, 30 Hz | |
| FIRE(seq, origin, dir) / HIT_FX, DAMAGE, DEATH, RESPAWN, PLAYER_CORRECT, PLAYER_IMPULSE | C->S / S->C | 0 reliable | |
| MODE_STATE, SCORE, VOTE_REQ, CHAT, PLAYER_JOIN, PLAYER_LEAVE | both | 0 reliable | |

**Movement: owner-authoritative with server validation.**
- The client runs `CharacterBody3D` locally, so there is zero input lag and no reconciliation code to get wrong against props.
- The server keeps an `AnimatableBody3D` capsule proxy per player, so props collide with players.
- The server rejects a state when: horizontal speed exceeds 1.25x the allowed speed over a 1 s window; the player rises without a ground or jump budget; the capsule centre is inside a solid voxel; or a step exceeds 3 m.
- On rejection it sends `PLAYER_CORRECT` and ignores states until the acked seq.
- Trade-off: aimbots and small speed or air-control cheats within tolerance are possible; teleport, noclip and large speedhacks are not. Damage, tools, blocks and props are fully server-decided. This is acceptable for a non-commercial beta.

**Prop snapshots.**
- 14 bytes per prop: u16 id, 3x u16 position (2 mm resolution in a 128 m world), 3x u16 smallest-three quaternion, 2 flag bits. No velocity; clients interpolate 100 ms behind.
- Only awake props are sent. On sleep the server sends one reliable `PROP_STATE` with the exact pose, then nothing.
- Each client gets at most 48 props per packet (about 700 B, under MTU), chosen by a priority accumulator (distance, held-by-me).
- Players cost 11 B each.
- Bandwidth per client: about 4 KB/s typical (16 players, 10 awake props), 18 KB/s worst case.
- Clients mirror each prop as a kinematic `AnimatableBody3D` so the local player collides with it.
- Jolt sleep thresholds are left at default; a prop awake for more than 30 s with speed under 0.05 m/s is force-slept.

**Late join.**
1. HELLO/WELCOME.
2. 192 chunks (16^3; world 128x48x128), RLE + zstd, 8 per tick, windowed by ACK. Roughly 100-200 KB in total.
3. PROP_ADD batches of 50, then constraints, players, MODE_STATE.
4. SYNC_DONE -> client READY -> spawn.
- Live BLOCK_SET and PROP_* messages use the same reliable channels, so ordering is free. The client queues edits for chunks it has not received yet.

**Validation and rate limits** (token bucket per peer; 20 violations in 10 s -> kick):

| Request | Limit | Checks |
|---|---|---|
| BLOCK_REQ | 12/s | reach <= 6 m, in bounds, id allowed by mode, not inside any player capsule, build-zone check |
| PROP_SPAWN_REQ | 4/s | catalogue id valid, limits, reach <= 8 m, overlap test |
| TOOL_REQ | 10/s | tool allowed by mode, target exists, ownership, reach <= 50 m (physgun), tool-specific |
| TOOL_AIM / PLAYER_STATE | 35/s | finite floats, clamped |
| FIRE | weapon rate | ammo, alive, origin check |
| CHAT | 2/s | 200 chars, BBCode stripped |
| VOTE / UNDO / USE | 2 / 5 / 5 per s | |
| HELLO | once | name 3-16 chars |

Every payload is type- and length-checked before use (`Proto.check(data, schema)`).

**Connecting.**
- Join code: IPv4 + port = 48 bits -> 10 Crockford base32 characters, `XXXXX-XXXXX`.
- The host tries `UPNP.add_port_mapping` and `query_external_address()`, and falls back to the LAN IP with a "LAN only" badge. Codes do not traverse NAT without UPnP or port forwarding; the UI must say so.
- LAN: the server broadcasts JSON every 1.5 s.
- Master server: the same binary with `--master`, HTTP over `TCPServer` (`POST /announce`, `GET /list`, 90 s expiry); URL in config, empty by default.

## 5. Architecture and ownership

**Core (written first, then frozen: `project.godot`, input map, autoload list, physics layers, message ids)**

- `core/net.gd` (autoload `Net`):
  - `host(port, max_players) -> Error`, `join(ip, port) -> Error`, `close()`
  - `send(peer: int, msg: int, data: Array, ch := Proto.CH_CTRL)`, `broadcast(msg, data, ch, except := 0)`, `send_raw(peer, bytes: PackedByteArray, ch)`
  - `on(msg: int, handler: Callable, schema: Array, rate: float)`
  - signals `peer_ready(id)`, `peer_left(id)`, `connected`, `disconnected(reason)`
  - `is_server() -> bool`, `is_dedicated() -> bool`
- `core/proto.gd` (`Proto`): message id constants in ranges (core 0-19, A 20-39, B 40-79, C 80-119, D 120-139), channel constants, `check()`, quantisation helpers `pack_pos`/`unpack_pos`/`pack_quat`.
- `core/config.gd` (autoload `Config`): CLI args plus `server.cfg` / `user://settings.cfg`; `get_v(section, key, default)`.
- `core/game.gd` (autoload `Game`): `players: Dictionary[int, PlayerInfo]`, `world: World`, `mode: GameMode`, `start_session(map_id, mode_id)`, `change_mode(id)`; signals `session_started`, `player_added(info)`, `player_removed(id)`.
- `core/registry.gd` (autoload `Registry`): `blocks`, `props`, `tools`, `modes`, `maps` loaded from `res://data/*.json`; `prop(id) -> PropDef`, `catalog_hash()`.
- `core/main.tscn` + `main.gd` (boot: server / client / bot / master).
- `core/world.tscn` with fixed child nodes `Voxels, Props, Constraints, Players, Mode`.
- `core/player_info.gd`, `core/rate_limiter.gd`, `core/layers.gd`.
- `core/gamemode.gd`: `class_name GameMode extends Node`. Hooks:
  - `get_rules() -> Dictionary`, `min_players() -> int`
  - `on_start()`, `on_phase_changed(phase)`, `on_tick(dt)`
  - `on_player_join(p)`, `on_player_leave(p)`, `pick_spawn(p) -> Transform3D`, `get_loadout(p) -> Array`
  - `can_edit_block(p, cell, id) -> bool`, `can_spawn_prop(p, def) -> bool`, `can_use_tool(p, tool, target) -> bool`, `can_damage(att, vic) -> bool`
  - `on_block_changed(cell, old, new, p)`, `on_player_killed(vic, att, cause)`, `check_win() -> Dictionary`, `solo_setup()`
  - helpers `set_phase()`, `add_score()`, `end_round(result)`; signal `phase_changed`
- `tests/harness/bot_base.gd`.

**A - World and content**

- `voxel/voxel_world.gd` (`VoxelWorld`): `get_block(c: Vector3i) -> int`, `set_block_server(c, id, by)`, `raycast(from, dir, max_dist) -> Dictionary`, `is_solid(c)`, `serialize_chunk(i) -> PackedByteArray`, `apply_chunk(i, bytes)`, `content_hash() -> int`; signal `block_changed(c, old, new, by)`.
- `voxel/chunk.gd`, `voxel/mesher.gd` (face-culled mesh on `WorkerThreadPool`; greedy quads for `ConcavePolygonShape3D`; at most 2 rebuilds per frame; server builds collision only), `voxel/block_sync.gd`, `voxel/world_save.gd`.
- `maps/*.gd` (`MapDef` generators: Flatgrass, Meadow, Arena, Town, StackPads), `maps/decor.gd` (static KayKit set dressing).
- `tools_dev/build_catalog.gd` (scans packs -> `data/props.json` with box/convex collider, mass, category, icon), `tools_dev/gen_textures.gd`, `data/blocks.json`.
- After any edit, wake rigid bodies in the chunk AABB.

**B - Props, tools, physics replication**

- `props/prop.gd` (`Prop`), `props/prop_manager.gd`: `spawn(def_id, xf, owner) -> Prop`, `remove(id)`, `get_prop(id)`, `count_for(peer)`; signals `prop_added`, `prop_removed`.
- `props/constraint_manager.gd`: `add(kind, a, b, params, owner) -> int`, `remove(id)`, `remove_for_prop(id)`, `remove_for_cell(c)`.
- `props/snapshot_server.gd`, `props/snapshot_client.gd`, `props/undo.gd`: `push(peer, entry)`, `undo(peer)`.
- `tools/tool_base.gd` (`ToolBase`: `server_primary(p, hit)`, `server_secondary`, `server_tick`, `client_visual`), `tools/tool_*.gd` (the eight non-combat tools), `tools/tool_server.gd`, `vehicles/*`.

**C - Player, combat, modes**

- `player/player.tscn`, `player/local_controller.gd`, `player/remote_player.gd`, `player/server_proxy.gd`, `player/move_validator.gd`, `player/camera_rig.gd`, `player/interaction.gd` (ray; sends BLOCK_REQ / TOOL_REQ / USE).
- `player/avatar.gd`: Knight / Barbarian / Mage / Rogue / Rogue_Hooded. Animations: `Idle`, `Running_A`, `Walking_Backwards`, `Running_Strafe_Left`/`Running_Strafe_Right`, `Jump_Start`/`Jump_Idle`/`Jump_Land`, `1H_Ranged_Shoot`, `Hit_A`, `Death_A`, `Cheer`, `Sit_Chair_Idle` (vehicles), `Interact`.
- `combat/health.gd`, `combat/weapons.gd`, `combat/tool_blaster.gd`, `combat/drone.gd`.
- `modes/sandbox.gd`, `fort_wars.gd`, `sky_stack.gd`, `prop_hunt.gd`, `brawl.gd`, `modes/round_flow.gd`, `modes/vote.gd`.

**D - Front end, connectivity, packaging**

- `ui/main_menu`, `server_browser`, `host_dialog`, `hud`, `hotbar`, `spawn_menu`, `scoreboard`, `chat`, `settings`, `toasts`, `net_overlay`.
- `connect/lan_beacon.gd`, `lan_listener.gd`, `join_code.gd` (`encode(ip, port) -> String`, `decode(s) -> Dictionary`), `favourites.gd`, `upnp_helper.gd`, `master_client.gd`, `master_server.gd`.
- `audio/sfx.gd` (autoload `Sfx`, `play(name, pos := null)`; Kenney oggs plus generated tones), `tools_dev/gen_icons.gd`.
- `export_presets.cfg`, `packaging/build.ps1`, `server.cfg.example`, `start_server.bat` / `start_server.sh`, `README`.
- UI reads state only through `Game` / `Registry` signals.

## 6. Risks and tests

Top risks:
1. **GDScript meshing and collision cost**: 16^3 chunks, threaded, frame budget; perf test below.
2. **Jolt joints with frozen or freed bodies**: all create/free goes through `ConstraintManager`.
3. **Four authors diverging on the protocol**: single `Net.on` registry, frozen id ranges.
4. **Import of ~600 glTFs**: Dungeon files are `.gltf.glb`; first `--import` is slow; trimesh colliders are forbidden for dynamic props.
5. **Standing on interpolated props jitters**: accepted for beta.
6. **NAT**: join codes need UPnP or port forwarding.
7. **Kinematic player proxies shove props with unlimited force**: proxy speed is capped by the move validator.

Tests: `tests/run_all.ps1` starts `Godot_v4.8-stable_win64_console.exe --headless --path game -- --server --port=24999 --test=<name>`, then N processes with `--bot=<script> --connect=127.0.0.1:24999`. Each exits 0 or 1; logs are grepped for `SCRIPT ERROR`.

1. `handshake`: join, version mismatch kick, name validation.
2. `late_join`: bot A edits 200 blocks and spawns 30 props; bot B joins; `content_hash` and the prop table match the server.
3. `block_rules`: reach, rate, inside-player and zone denials; predicted edit is reverted.
4. `prop_limits`: per-player and global caps, undo, cleanup on disconnect.
5. `constraints`: weld, rope and axis, then remove props in random order; zero orphans, zero errors.
6. `snapshot`: settled props within 5 cm on clients; SNAP prop bytes reach 0 when all sleep; packet <= 1200 B with 300 awake props.
7. `anticheat`: speed/teleport bot gets corrected; flood bot gets kicked.
8. `modes`: each mode runs one full round with `--time_scale_rules=0.05`; phase sequence and winner asserted, including solo.
9. `soak`: 8 random-action bots for 180 s; server p95 tick < 16 ms; memory stable.
10. Single-process unit tests: join-code round trip, quantisation error bounds, chunk RLE, mesher time (full world under 20 s on the server; one chunk remesh under 8 ms).
11. `discovery`: beacon heard on loopback; master announce/list/expiry.

### Critical Files for Implementation
- game\core\net.gd
- game\core\proto.gd
- game\core\gamemode.gd
- game\voxel\voxel_world.gd
- game\props\prop_manager.gd