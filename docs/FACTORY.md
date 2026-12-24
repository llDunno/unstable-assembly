# Millrace: factories made of real physics, scripted live

Build-ready design for automation, routing and resource gathering. It is a layer on [DEPTH.md](DEPTH.md), not a system beside it: every item has a material, so coal burns, logs float, sand pours, glass breaks, iron conducts. Numbers are starting guesses unless marked. Working name of the mode: **Millrace** (alternatives: Gearhold, Overflow). Related moonshots, not repeated here: 7 conveyors, 33 power grid, 34 item pipes, 66 trains, 71 winches, 93 overnight machines, 106, 128.

## 1. What others do not have

1. **The control layer already exists.** Every machine is a gadget with wire ports; a BlockLua chip re-routes a factory while it runs (`logic/`). Factorio needs a separate circuit network; Satisfactory has almost none.
2. **The factory is in a physics world.** A broken belt spills crates you can pick up. A truck parks under a chute. A flood shorts the power line. A fire reaches the coal store.
3. **Products are the game's own things.** Factories make blocks, props and Forge parts that players build with, not abstract science packs.

## 2. Three forms of an item

Hundreds of items on belts cannot be rigid bodies (400 prop cap, 20 Hz snapshots in `props/prop_manager.gd`). An item is `{def, count}` and exists in exactly one form:

|Form|Where|Cost|Becomes the next form when|
|-|-|-|-|
|**Bulk**|on belts, in pipes|a slot in an array, no body, no snapshot|a belt end has no receiver: it drops a crate|
|**Stored**|chests (DEPTH 236), machine buffers, silos, vehicle cargo|a count|a sorter or player takes it|
|**Loose**|in hands, on the ground, on a truck bed|one rigid body per **crate**|it touches a belt top or hopper mouth: absorbed|

- A **crate** is one prop holding up to 20 of one item (ore lump, plate stack, log bundle visuals). Its mass and material come from the contents, so a crate of coal burns and a crate of logs floats.
- Loose crates are capped at 12 per player and 96 per server, inside the normal prop caps. At the cap a belt end stalls instead of spilling.
- Breaking a belt, chest or silo spills up to the cap; the rest stays in a "heap" (one static prop with a count) that players and sorters can empty.
- Fluids (water, later oil) are never props: they are water blocks (DEPTH 225) in the world and volumes in pipes.

## 3. Resources in the world

New blocks (owner A), all with materials:

|Block|Material|Found|Gives|
|-|-|-|-|
|iron ore, copper ore|stone|veins of 40 to 400 cells, depth 4+|ore|
|coal|stone, flam 2, fuel 60|seams near the surface|coal (fuel and steel)|
|stone, sand, clay|existing rules|everywhere|gravel, glass, brick|
|log|wood|trees; saplings regrow in 10 min|planks, charcoal|
|water|water|lakes, rain barrels|steam, concrete, cooling|

Gathering really removes blocks. By hand: the pickaxe uses `hardness` dig time (DEPTH 214) and drops a loose crate. By machine: a **Drill** removes the cell under its head every 4 s and digs downward up to 16 cells, leaving a visible shaft; a **Quarry arm** works a 5 x 5 area. Veins are finite; maps mark 3 to 6 "deep veins" that never run out but yield at half speed, so late factories move or build logistics instead of starving.

On large streamed maps (up to 2048 x 2048) veins are generated from the seed per region, richer far from spawn. Distance is the reason for trucks and trains.

## 4. Machines

All machines are gadgets (`data/gadgets.json`, owner F's port model), placed frozen on blocks. Common ports: in `Enable`, `Recipe` (string); out `Count`, `Rate` (items/min), `Full`, `Starved`, `Power`.

|Machine|Does|Power|Tier|
|-|-|-|-|
|Drill|cell below to 1 ore crate-unit every 4 s|2 coal/min or 20 kW|1|
|Smelter|ore to plate, sand to glass, clay to brick, log to charcoal; 5 s|heat: coal, or 40 kW|1|
|Belt block|moves bulk at 2 cells/s; `Speed` port 0 to 3|none|1|
|Hopper|absorbs loose crates and falling loose blocks into bulk|none|1|
|Sorter|moves 1 item/s between any two neighbours; `Filter` (string) and `Enable` ports|2 kW|2|
|Splitter|1 in, 2 out; `Ratio` port|none|2|
|Assembler|recipe with up to 3 inputs; 4 to 20 s|30 kW|2|
|Water wheel|15 kW per flowing water cell touching it, max 60|makes|2|
|Windmill|0 to 40 kW from the wind vector (DEPTH 282); the Windturbine props|makes|2|
|Boiler + turbine|coal + water to 200 kW|makes|3|
|Solar panel|10 kW by day (moonshot 30); the Solarpanel props|makes|3|
|Battery|stores 5 MJ|both|3|
|Pump, pipe, tank|fluids as volumes; a broken pipe pours real water blocks|5 kW|3|
|Silo, depot|2,000 or 20,000 items; `Count` per filter|none|2, 4|
|Loader, unloader|bulk to and from vehicle cargo in 5 s|5 kW|3|
|Stamper|makes any block, catalogue prop or Forge part from its material by mass|30 kW|4|
|Rail, bogie, signal|moonshot 66; signals are wire ports|50 kW|4|

**Power is conduction** (DEPTH 231). A live net of conductive cells is the grid: any metal block carries power, a cheap `cable` block is the thin version. Each net sums supply and demand once per second; under supply, every machine on it slows by the same factor. Water touching a net trips it until dried. Wood and rubber insulate, so players route cables through timber walls on purpose.

**Heat is fire.** A burner smelter holds a real flame: flammable blocks next to it can ignite under the fire rules, a stone hearth is safe.

**The Stamper** is the bridge to the rest of the game. Cost of anything = its mass in items of its material (1 item = 1 kg wood, 2 kg stone, 5 kg metal; a 7.8 kg Forge bracket costs 2 plates). In Millrace the spawn menu draws from your depot at the same prices.

## 5. Routing and logistics

- **Belts** are blocks in four directions plus up and down ramps (12 ids; cells are one byte and have no rotation). A belt also pushes loose props and players at its speed (moonshot 7), so one belt carries both forms.
- **Gravity is free transport.** Sand and gravel are loose (DEPTH 215): drop them down a shaft into a hopper. **Water is free transport:** floating crates drift along a dug channel at 1 m/s where water has a fall. Slow, cheap, and the reason the mode is called Millrace.
- **Vehicles.** Every vehicle gets `cargo` (hatchback 40 items, truck 400, large space truck 800) in bulk, plus whatever loose crates sit on its bed. Loaders make truck routes automatic only as far as a driver: there are no self-driving trucks in wave 1 to 3. Trains are the automatic long haul.
- **Chips.** `Filter`, `Speed`, `Ratio`, `Recipe` and `Enable` are ports, so a chip can balance lines, run a sushi belt, read depot counts and switch recipes. Four new read-only calls for chips: `factory.count(depot, item)`, `factory.rate(machine)`, `factory.net_power(gadget)`, `factory.orders()`.

## 6. A reason to build

Unlocks live in the world save only: no accounts, no carry-over (VISION.md: nobody owns the players).

- **The Lighthouse.** Each Millrace world has one unfinished tower at spawn. It asks for goods in five phases; each phase unlocks a tier for everyone and lights the tower higher. Phase 5 lights the beam: the world is "won", its time is recorded (LOOP_AND_CLIPS A3) and it switches to endless.
- **Order board.** A prop at spawn posts three orders at a time ("300 glass in 20 min"), sized by players online to the power 0.7. Rewards are **marks**, a world-only currency for cosmetic blueprints and deep-vein surveys.
- **Contracts between players.** Any player posts an offer on the board: goods wanted, goods or marks paid, deadline. Payment sits in escrow in the board; delivery is physical, into the buyer's depot. With 8 to 16 players, hosts may start 2 to 4 **companies** with separate tiers and depots; trade and rivalry do the rest.
- **Defence (mutator, off by default).** "Scrappers": npcs drawn by loudness (DEPTH 255) that carry crates off belts. Barricade props and wired turrets are the counter. Never destroys blocks.
- **Records.** Items per minute by item, fastest Lighthouse, longest belt, per world.

Tiers: 1 hand, drill, smelter, belt, chest. 2 power, sorter, splitter, assembler, silo. 3 steel, concrete, fluids, vehicle loaders, battery. 4 Stamper, trains, depot. 5 Lighthouse parts.

## 7. The player's time

- **First 15 minutes (solo).** Spawn beside the Lighthouse with a pickaxe, 20 planks, one burner Drill, one Smelter, 30 belts. A ghost outline shows where the starter vein is. Goal on screen: "Deliver 20 iron plates". The player digs coal by hand, drops it in the drill, lays six belts to the smelter and carries the first plates by hand. Minute 10: the first order pays out. No recipe screen before minute 5.
- **First evening (2 to 4 friends).** Phase 2: power. Someone dams a stream for a water wheel, someone drives the truck to a copper vein, someone writes the first chip to stop the smelter when the depot is full. A flood trips the grid once. They reach tier 3.
- **Endgame.** A second site on a deep vein 800 m away, a rail line, a chip-run main bus, Stamper lines producing Forge parts for other servers' blueprints, speed records, contracts.
- **1 to 16.** Alone it is a calm builder with pause-on-empty. Costs do not scale with players; orders do. Past 8 players, companies. Shared depot rights use the existing ownership rules (`may_modify`, `shared_props`).

## 8. Sandbox and mode

||Sandbox|Millrace|
|-|-|-|
|Machines|all in the spawn menu, free|unlocked by tier, cost items|
|Power|not needed unless `[rules] power = on`|needed|
|Ore|creative ore blocks in the palette|generated veins, finite|
|Spawn menu|free|pays from your depot|
|Goals|none|Lighthouse, orders, contracts|
|Damage, raids|off|off; mutators add them|

Millrace is a `RoundMode` without rounds (as `modes/sandbox.gd`), owner Z or a new owner R; maps need the point tags `lighthouse`, `board`, `starter_vein`.

## 9. Budgets

**Belts.** Straight runs merge into **segments** (up to 32 cells). A segment stores item ids and the gaps between them, and moves only its head each tick, so a full or evenly flowing belt costs the same as an empty one (the approach Factorio describes in Friday Facts 176, cited from memory, not fetched). Tick 10 Hz.

|Budget|Cap|Cost (guess, measure in wave 1)|
|-|-|-|
|Belt cells|4,000 per region set, 16,000 per server|600 segments x 10 Hz x 5 us = 30 ms/s|
|Bulk items|20,000|memory only|
|Machines|300 loaded|2 Hz, 600 updates/s|
|Power nets|16 loaded|1 Hz|
|Loose crates|96|normal prop cost|
|Server time|1.0 ms per 10 Hz tick, shared round-robin; over budget, belts run late, never lose items||

**Network.** Clients simulate belts themselves from the same rule. The server sends, only to players within 64 m, per-segment events (item entered, head blocked or freed, item removed) and a full segment state every 5 s as a correction. Target: under 2 kB/s per client beside a busy factory. Machines replicate their ports through the existing gadget visuals. Belt items render as one MultiMesh per item type per chunk.

**Nobody near, or nobody online.**

- A factory outside loaded areas **pauses, unless a chunk loader block (Anchor, see the addendum) covers it**. Inside an Anchor area with nobody near it runs as a **flow graph**: each machine keeps a moving average of its real in and out rates over its last 60 loaded seconds. There, once per second: produced = min(rate x dt, inputs in stock, room in outputs); vein cells are consumed as counts and written to the world on load.
- Chips do not run in paused areas. In an Anchor area they run at 2 Hz (addendum) while players are online elsewhere; on an empty server the measured rates stand in for them. This is stated in the chip editor.
- Fire and floods do not happen in unloaded regions (DEPTH: nothing burns unwatched). Raids target loaded regions only.
- Empty server: everything pauses except Anchor areas, which run on the flow graph for at most 8 hours (addendum). There is no separate `factory_offline` setting.
- Trucks and loose crates in unloaded regions are frozen; trains run on the flow graph as a rate between two stations.

## 10. Tuning table

|Value|Start|
|-|-|
|Belt speed|2 cells/s, 4 items per cell|
|Drill|15 units/min; vein cell = 30 units|
|Smelter|12/min; coal 1 per 6 items|
|Sorter|60/min|
|Crate|20 items; loose caps 12 per player, 96 per server|
|Hand dig|hardness x 0.08 s|
|Water wheel|15 kW per cell, max 60|
|Lighthouse phases|100 plates; 300 gears + 200 glass; 500 steel + 500 concrete; 200 stamped parts; 1,000 of five goods|
|Phase time targets (4 players)|15 min, 1 h, 3 h, 6 h, 12 h|
|Order size|base x players^0.7, deadline 20 min|
|Deep vein|endless at half drill speed|
|Offline cap|8 h at 10%|

## 11. Waves

Needs from DEPTH wave 1 and 2: materials (201), state swap (203), water (225), conduction (231), containers (236). Message ids 250-255 (check that they are free), ports 259xx, tests `tests/r_*.gd`.

**Wave 1 (three programmers in parallel, new folder `factory/`):**

|Owner|Files|Delivers|
|-|-|-|
|R1 items and belts|`factory/item_defs.gd`, `data/items.json`, `factory/belt_sim.gd`, `factory/belt_view.gd`, belt blocks|three item forms, crates, segments, client belt rendering, hopper|
|R2 machines|`factory/machine.gd`, `factory/recipes.gd`, `data/recipes.json`, gadget entries drill, smelter, sorter|machine tick, buffers, ports, burner heat, vein consumption|
|R3 world and goals|ore blocks and vein generation (with A), `modes/millrace.gd`, `factory/orders.gd`, Lighthouse and board props, HUD goal line (with D)|resources, tiers 1 to 2, first 15 minutes|

**Wave 2:** power on conduction nets, assembler, splitter, silo, vehicle cargo and loaders, the four chip calls, contracts and companies. **Wave 3:** flow graph for unloaded regions and offline, fluids, Stamper, records, scrappers. **Wave 4:** trains (moonshot 66), depot, Lighthouse phase 5.

Hooks in existing files: `VehicleManager` cargo field (E); `LogicManager` registers machine kinds (F); `BlockTable` belt direction per id (A); chunk streaming must call `factory.region_loaded / region_unloading` (streaming owner).

## 12. Tests

- `r_belt.gd`: 1,000 items across 200 belt cells for 60 s: none lost, none duplicated, tick under 0.3 ms.
- `r_forms.gd`: break a full belt: at most 12 crates appear for the owner, the heap holds the rest, total count unchanged.
- `r_machine.gd`: drill + smelter + coal for 120 s yields 30 plates within 2, and removes the right number of vein cells.
- `r_power.gd`: demand twice supply: every machine runs at 50%; a water block on the cable trips the net.
- `r_flow.gd`: run a line loaded for 120 s, cover it with an Anchor and leave for 600 s, reload: output within 10% of the loaded rate x 600, never more than inputs allowed. The same line without an Anchor produces nothing while unloaded.
- `r_net.sh`: a client 40 m from a 2,000-item factory receives under 2 kB/s and its belts match the server after each 5 s correction.
- `r_first15.gd`: a scripted bot completes "20 iron plates" with the starter kit in under 10 minutes of simulated play.

## 13. Open risks

1. Client belt simulation drifting from the server; the 5 s correction must not visibly snap.
2. The flow graph rewarding players for unloading a badly balanced factory. The average is taken from loaded time only, and never exceeds stock.
3. Belt blocks multiply block ids (12); slopes for every block (moonshot 62) would compete for the same byte.
4. Scope: this is a second game. Wave 1 alone must be fun in Sandbox, or stop there.

## Addendum: the chunk loader (owner decision, 2026-12-21)

A placeable block, the **Anchor**, keeps its own area running when nobody is near and while the server is empty, so limited farming and factory work goes on. This replaces "factories never run on an empty server": without an Anchor they still pause.

All numbers are starting guesses; every one is a `server.cfg` setting.

| Rule | Default |
|---|---|
| Area kept running | 64 x 64 blocks around the block, full height (shown as an outline while placing or aiming at it) |
| Limit | 2 per player, 8 per server; host may set 0 to switch the feature off |
| Cost | needs power or fuel, so an Anchor is something you maintain; when it runs dry the area goes to sleep, nothing is lost |
| While players are online elsewhere | machines run on the flow graph and chips at 2 Hz, inside a shared time budget of 2 ms per tick for all Anchors; over budget they slow down fairly and the block shows "slowed" |
| While the server is empty | machines and crops run as a bulk rate calculation, no physics, for at most 8 hours after the last player left |
| Never runs unwatched | fire spread, flowing water, zombies and other npcs, vehicles, thrusters, explosions, chip `game` API calls |
| Chips | run at 2 Hz with the ordinary player budget; trusted chips lose their extra rights while their author is offline unless they are on the `/trust` list |
| Output | stops when storage is full, so nothing overflows or duplicates |
| Return | the owner sees one summary line: hours run, produced, used, why it stopped |
| Host tools | `/anchors` lists owner, place, load and age; an admin can pause or remove any; the F3 overlay shows their share of the tick |

Listen servers and single player stop with the program; on the next start the same bulk calculation covers the time away, up to the same limit, if the host allows it (`anchor_catch_up`, default true).

Farming: crops (moonshot 35) grow inside an Anchor area on the same clock.

Tests: production with an Anchor equals production with a player standing there within 5%; without an Anchor nothing changes while unloaded; limits hold per player and server; eight Anchors at the budget keep the tick under its target; save, stop the server, restart and reload never duplicates or loses an item; fire next to an Anchor area does not spread while nobody is there.

## Wave 1 as built (agent FA, 2026-12-22)
Items, crates and heaps, belts (segments, client simulation, MultiMesh drawing, ramps and corners), drill, smelter, hopper, sorter, bin, burner heat,
vein cells, recipes, the Conveyor Belt tool and the machine panel are in `game/factory/`; the contract for the next teams is in `game/docs/DESIGN.md`,
section "Factory". Where this document's numbers disagreed with each other the test numbers won: a smelter makes a plate in 4 s (15 a minute, not 12), so
one drill (15 ore a minute, 30 units per cell) feeds one smelter and `r_machine` gets its 30 plates from one vein cell; coal is 24 heat seconds, a
drill burns 0.8 per second (2 coal a minute) and a smelter 1.0 (one coal per 6 plates). A belt carries 4 items per cell at 2 cells a second (8 a second);
`r_belt` therefore puts its 1,000 items on two rings of 320 cells, because 200 cells hold 800 at most. Not in wave 1: the belt `Speed` port (belts are
cells, not gadgets; `BeltSim.speed_factor` and `Seg.speed` exist), belts pushing players and props, the four chip calls, undo for belts, `r_power`, `r_flow`,
`r_first15` (the Millrace and logistics teams).


## Millrace, ores, farming and the Anchor as built (agent FB, 2026-12-22)
Resources and veins (`VeinGen`, a pure function of seed and region; starter veins by the spawn; 3 to 4 deep veins that never run out), the Millrace mode on the Millrace Valley map (Lighthouse with five
phases and a lit beam, orders board with marks, tiers, the guided first minutes and the HUD goal line, spawn menu paying from the depots), farming (wheat, potato, carrot with water and light needs, mill, oven,
bread and stew that can be eaten) and the Anchor exactly as the addendum above (64 x 64 area, flow graph for unwatched machines, 8 hour limit on an empty server, per player and server limits, fuel or power,
outline, summary line, `/anchors`, catch-up after a restart) are in `game/`; the contract is in `game/docs/DESIGN.md`, section "Millrace, farming and the Anchor".
Decisions where this document left room: the Lighthouse's phase 5 asks 200 each of iron plate, glass, brick, bread and steel (the text says "1,000 of five goods"); steel is a Foundry recipe, concrete an Assembler
recipe, stamped parts a Press recipe (the Stamper of wave 3 is not built); depots stand for the company's stock (tier 1, 4,000 items, no silo or 20,000 depot); belts and the Seed Bag are free, machines and props are paid
from the depots; cosmetic blueprints are not built (marks buy deep vein surveys only); there is no power grid yet, so tier 2 to 4 machines that say `power_kw` run free until the logistics team assigns power;
the beam is a client effect (two translucent cones and a light), the window rings are real lamp blocks. Not built: contracts between players, companies, scrappers, records other than the Lighthouse time.

### Anchor: what is built and what is not (review round)
- Gated by `FactoryManager.runs_here()` where nobody is near: fire, chip `on_tick` and the chip game API. Flowing water, falling sand, npcs, zombies, vehicles, thrusters and explosions are NOT gated yet in default-size worlds (streamed worlds keep the unloaded-column rules). Open item, also in docs/TODO.md.
- The Anchor outline size is sent by the server with the first crops message (`FactoryManager.zone_px`), so remote clients draw the right area. The outline has tinted floor and walls and a pulsing border.
- The summary line shows net output (made minus used) and is skipped when there is nothing to tell.
- Crops end when the soil goes, a block is built into the cell or water lands on it. A crop remembers its planter's uid (like the Anchor), so the per-player limit survives a reload.
- An order that runs out pays its share of the reward for what was delivered.

## Wave 2 as built (agent FC, 2026-12-22)
Assembler (gear, copper wire, circuit, motor), splitter with Ratio, merger, tunnels (the "underground belt"), silo, generator and pylon, loader and unloader with vehicle cargo, power on a small own grid or
on agent/P1's electric nets, the four chip calls, the order board with orders, contracts and marks, the factory monitor, and problem signs over the machines are in `game/factory/`; the contract is
in `game/docs/DESIGN.md`, "Wave 2". Where this document and the build differ: contracts pay in marks only (no goods payment); a contract pays the player who presses Deliver on the board, goods bought
wait at the board for the poster to collect; the depot (20,000) and companies are not built; Millrace (ores, Lighthouse) is another team's, so system orders use whatever the recipes make.

### Water wheel and the world's nets (integration N0)
- **Water wheel** (`waterwheel`, tier 2, `f_waterwheel`): a generator without fuel. Every side with running water (a cell the water simulation moved, a falling stream, or the sea of a Flood
  below `VoxelWorld.sea`) gives half of its 40 kW, still water gives nothing ("No running water"). Its power source is registered as `proof` (`SimElectric.set_supply(pid, w, true, true)`): water around the
  wheel itself does not trip its net, but every other prop and cable on the net still does (the machines stand dry, a pylon links them). `tests/n0_waterwheel.gd`.
- **Pylons on the real nets.** `SimElectric.set_links(pid, others)` joins props that do not touch (both ends become terminals); `FactoryPower` gives every pylon the machines in its range every 3 s.
  The own grid is only used when the world has no electric nets (tests that step the factory by hand set `power.use_world_nets = false`).
- **One assembler, one board.** Millrace and the logistics layer defined the same machines: `data/factory/millrace.json` keeps the farm goods and tiers, `wave2_logistics.json` the assembler (tier 2),
  generator, pylon and the rest; every machine has a `tier` and a depot price in `data/millrace.json`. The Millrace board window opens on any board in Millrace (`board_use`).
