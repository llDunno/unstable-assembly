# Depth: the overlooked things

Code read on 2026-12-21; "Today" cells name the file checked. Numbers are guesses unless a file is cited. Moonshots are cited by id, not repeated. Data: `depth_items.json`. The factory layer on top of these rules: [FACTORY.md](FACTORY.md).

What players try. **Ten minutes:** shoot a window, sit on a chair, open a chest, light a candle, eat a burger, jump in the water, honk. **Two hours:** burn a house, flood a pit, lock a friend in, hide a key, drive four friends off a ramp. **Fifty hours:** electric fences, working kitchens, sand-and-glass traps, tuned server rules. Today almost none of the first list works.

## 1. The principle

**Everything is made of a material, and only elements change things.** A material is a row of numbers. Elements (fire, water, electricity, wind, impact, blast) read those numbers; materials never act on each other except through physics. Breath of the Wild uses the same split: a rule-based state calculator beside the physics engine (source 1). New content gets depth by naming its material: a block (`"mat"` in `blocks.json`), a prop (name rules in a new `data/materials.json`, e.g. `banner|rug|pillow|bed -> cloth`, with per-id overrides), a vehicle (metal), a player or npc (flesh), a Forge model (the density list in MODELER.md section 7 becomes this table).

Second multiplier: **state siblings.** The catalogue already holds Candle/Candle Lit, Burger Uncooked/Cooked/Trash, Plate/Plate Dirty, Table/Table Broken, Window Closed/Open. `data/states.json` rows `{from, on, to, after}` (`on` = use, heat, hit, cut, wash, break) make them react with no code per prop.

### Material table (complete)

|mat|density kg/m3|hard 0-20|flam 0-3|fuel s|conducts|brittle 0-3|absorbs|friction|bounce|loose|melts to|sound|
|-|-|-|-|-|-|-|-|-|-|-|-|-|
|wood|600|3|2|20|0|0|1|0.7|0.1|0|-|wood|
|plant|200|1|3|3|0|0|1|0.6|0|0|-|soft|
|cloth|150|1|3|4|0|0|1|0.9|0|0|-|soft|
|food|800|1|1|6|0|0|1|0.7|0|0|-|soft|
|metal|7800|10|0|0|1|0|0|0.5|0.1|0|-|metal|
|glass|2500|1|0|0|0|3|0|0.4|0|0|-|glass|
|stone|2400|5|0|0|0|1|0|0.8|0|0|-|stone|
|dirt|1500|2|0|0|0|0|1|0.8|0|0|-|dirt|
|sand|1600|2|0|0|0|0|0|0.7|0|1|glass|dirt|
|snow|300|1|0|0|0|0|0|0.5|0|1|water|soft|
|ice|900|2|0|0|0|2|0|0.1|0|0|water|glass|
|plastic|950|3|1|8|0|1|0|0.5|0.3|0|-|plastic|
|rubber|1100|2|1|15|0|0|0|1.0|0.8|0|-|plastic|
|foam|60|1|2|4|0|0|1|0.9|0.4|0|-|soft|
|flesh|1000|-|1|3|1|0|1|0.8|0|0|-|soft|
|explosive|1000|1|3|fuse|0|0|0|0.6|0|0|-|wood|
|water|1000|-|0|0|1|0|-|-|-|flows|ice|liquid|

Flam: 0 never, 1 chars, 2 burns, 3 flashes. Brittle divides break thresholds. Blocks may override hardness (obsidian 20). Catalogue props keep their `mass`; they float when mass / (box volume x 0.5) is under 1000. Forge models use real volume.

### Interaction matrix

★ = players tell each other. · = expected, quiet. ✖ = would annoy: do not build.

||wood, plant, cloth|metal|glass, ice|stone|sand, snow, dirt|food|flesh|explosive|water|
|-|-|-|-|-|-|-|-|-|-|
|**Fire**|burns and spreads ★|unharmed ·|ice melts ★|firebreak ★|sand smothers, snow melts ★|cooks, then burns ★|5/s until wet or crouched ·|fuse, then blast ★|both go out, steam ·|
|**Water**|wets, wood floats ★|sinks, conducts ★|ice floats ·|sinks ·|sinks; mud ✖|floats; soggy ✖|swims ·; drowning ✖|wet powder is dead ★|levels ·|
|**Current**|insulates ★|conducts ★|insulates ·|insulates ·|insulates ·|-|shocks ★|spark detonates ★|conducts ★|
|**Wind**|fans fire, sways cloth ★|-|-|-|blowing sand ✖|-|pushes players ✖|-|waves ✖|
|**Impact**|splinters ·|clangs ·|shatters ★|chips ·|soft landing ★|splats ·|hurts ★|shock detonation ✖|splash ·|
|**Blast**|breaks, 30% ignite ★|survives, flies ·|shatters at 2x radius ★|by hardness ·|slumps in ★|-|knockback (exists)|chains (exists)|no crater below water ★|

Sound and light are outputs: every event emits a loudness and a material sound (205, 255).

## 2. Simulation budget

GDScript manages roughly 150 cell updates per millisecond (guess; measure first). Rules:

- **Event-driven.** `sim/cell_sim.gd` keeps active sets woken by `VoxelWorld.block_changed`; an idle world costs nothing.
- **Budget.** 1.5 ms per 10 Hz tick; the rest waits. Fire 2 Hz, water 5 Hz, loose 10 Hz.
- **Caps.** 192 burning cells, 24 burning props, 48 water moves and 64 falls started per tick. At a cap, new work waits; fire refuses new ignitions.
- **Few block writes.** Fire is an overlay until burn-out; a fall is two writes; water must not rebuild collision (hook 1).
- **Network.** Block writes use the existing 4 bytes per cell; fire sends ignite and out lists at 2 Hz; worst case about 1.5 kB/s per client. Smoke, sparks, splashes, debris, scrape sounds are client-only.
- **Sleep.** A floating prop at rest is slept, or bobbing streams snapshots forever.
- **Griefing.** Every effect has an instigator and may only do what that player could do by hand: `mode.can_edit_block`, `PropManager.may_modify`, and at most 12 cells per second (today's `EDIT_RATE`). Host `[rules]` per element: off, contained (stops at 32 cells from the start), on. Defaults: Sandbox contained, round modes on, Barricade off. Changes are logged for `/rollback` (275); `/freeze` pauses (276).

### Large maps (up to 2048 x 256 x 2048, streamed)

- Active sets are keyed by region (64 x 64 columns) and saved with it. Unload = serialise the bucket; load = resume.
- **Nothing burns unwatched.** Fire with no player within 96 m stops spreading and burns out its fuel. Water and nets pause at the loaded edge and resume.
- Falls resolve at once on unload.
- Caps become per region under a global ceiling.
- Sim messages address chunk id + cell index, not three bytes: today `_changed` packs x, y, z as single bytes (`voxel/voxel_world.gd`), which breaks beyond 255.
- Containers, seats, states, writing are prop data and stream with it.

## 3. The overlooked list

**Foundations that multiply**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|201|Everything is made of something|props carry only mass, blocks only hardness and alpha (`props/prop.gd`, `data/blocks.json`)|one material per block, prop, vehicle, npc and Forge model (section 1)|M|4|1|-|
|202|E does the obvious thing, and says so|E reaches vehicles, gadgets and a mode hook; no prompt (`player/player_manager.gd` `_sv_use`)|data-driven verb per prop with a crosshair prompt: E Sit, E Open, E Eat|M|5|1|-|
|203|Things change state|a prop can only vanish (`props/prop_manager.gd` `remove`), though Lit, Cooked, Broken, Dirty siblings exist|`swap(pid, def)` keeps id, pose, owner, tint, welds; `data/states.json` maps event to sibling|M|5|1|201|
|204|The world keeps going after I stop|only TNT timers (`voxel/voxel_world.gd` `_ignite`)|one budgeted server cell simulation woken by `block_changed`|M|3|1|201|
|205|Materials sound like themselves|one break, place, step and impact sound for all (`audio/sfx.gd` MAP)|sound and debris colour from material: 8 families x step, hit, break, scrape|M|4|1|201|
|206|Nature cannot grief more than its starter|only explosions check the attacker's rights (`combat/combat.gd` `_break_blocks`)|every effect has an instigator, obeys `can_edit_block`/`may_modify`, is rate-limited, logged|S|3|1|204|

**I hit it**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|207|Shot glass breaks|a shot at a block does nothing (`combat/combat.gd` `_sv_fire`, world branch)|brittle blocks (glass, ice) break from any hit of 10+ damage, with shards|S|5|1|201|
|208|Bottles smash|a bottle has the same 30 HP floor as a crate (`props/prop.gd` `setup`)|brittle props: HP x0.2, break at 4 m/s impact instead of 9|S|4|1|201|
|209|Breaking leaves wreckage|broken props disappear in a puff|swap to the Broken, Cracked, Destroyed or Pieces sibling where one exists|S|4|1|203|
|210|A thrown fridge hurts|props never damage players (no call in `props/`)|above 6 m/s: damage (v-6) x sqrt(mass) x 1.5, cap 80 (guess); off in Sandbox|M|5|2|-|
|211|Ropes can be cut|ropes end only by tool or undo (`props/constraint_manager.gd`)|a shot, knife or flame within 0.3 m of the line cuts it|S|4|2|-|
|212|Explosions respect materials|a sphere removes every visible block alike (`_break_blocks`)|break chance = falloff x 6 / hardness: ragged craters, sand slumps in|S|4|2|201,215|
|213|Every surface answers a hit|one impact sound and decal (`combat/fx.gd`)|sparks on metal, splinters on wood, dust on dirt, ricochet whine|S|3|1|205|
|214|Hard blocks feel hard|`hardness` is never read in `voxel/`; every block breaks in one click|modes may set dig time = hardness x 0.08 s; Sandbox stays instant|S|3|2|201|

**I let go of it**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|215|Sand and gravel fall (moonshot 31)|sand is an ordinary static block|rule in wave 1|M|5|1|204|
|216|Cut trees come down|logs and leaves float when the trunk is cut|log and leaf cells with no path to ground within 12 cells creak, then fall|M|5|3|215|
|217|Ice is slippery|ground acceleration is 60 on every block (`player/local_controller.gd` `_walk`)|acceleration x block friction (ice 0.1); props and wheels too|S|5|1|201|
|218|I can stand on moving things|not verified: no platform handling found in `local_controller.gd`|ride truck beds, pistons, carried props; keep their velocity on jump|M|4|2|-|

**I set fire to it**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|219|Fire spreads (moonshot 32)|no fire in the game|rule in wave 1: fuel, caps, rights|L|5|1|201,204,206|
|220|A lit candle gives light|Candle Lit, Torch Lit and lanterns are plain meshes|lit siblings light, heat and ignite; E toggles|S|5|1|202,203|
|221|Fire can be put out|no fire|water, rain, a loose block on top, or crouching for a burning player|S|4|1|219,225|
|222|Smoke rises and fills rooms|none|client particles that pool under ceilings and leave through holes|S|4|2|219|
|223|Stoves cook|Stove, Oven, Burger Uncooked/Cooked/Trash, Ham, Stew are inert|food on a lit stove or fire: Cooked after 8 s, Trash 20 s later|S|5|1|203,220|
|224|Ice melts, water freezes|ice is static|ice beside heat becomes water; water refreezes only on cold maps|S|4|2|219,225|

**I put it in water**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|225|There is water to get into (moonshot 4)|water is a plane outside the map (`gfx/horizon.gd` `_water`)|non-solid water block, flow rule in wave 1|L|5|1|204|
|226|Wood floats, metal sinks|none|buoyancy from density; a closed container floats|M|5|1|201,225|
|227|I can swim|none|gravity x0.15, 3 m/s, jump swims up, no fall damage, muffled sound|M|4|1|225|
|228|Wet things are wet|none|wet for 30 s: cannot ignite, drips, cloth weighs double|S|3|2|225,219|
|229|Taps and hydrants run|Kitchencounter Sink and Firehydrant are inert|a sink stream douses and washes Plate Dirty; a broken hydrant jets 20 s and lifts props|S|5|2|202,203,225|
|230|Things splash|none|client splash and sound scaled by mass x speed|S|4|1|225,205|

**I plug it in**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|231|Metal carries current|wires are abstract port links (`logic/logic_manager.gd`)|a Spark gadget makes touching metal and water live (256 cells); a Probe reads it|M|5|2|201,204|
|232|Live metal shocks|none|10 damage per second and a twitch; anything non-conducting under the feet insulates, however thin (a rug, a board); zombies and npcs are shocked too; where shocks cannot hurt (default Sandbox) they do not throw or flash either; live water shocks swimmers; an oversized net trips|S|4|2|231|
|233|Lamps light|Lamp Standing, Lamp Table, Streetlight are inert; only the gadget lamp glows|E switches them; they also light on a live net|S|5|1|202,220|

**I press E on it**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|234|Chairs are for sitting|vehicles only, driver only (`vehicles/vehicle_manager.gd` `enter`); a sit animation exists|30+ chairs, couches, benches seat players; a carried chair carries its sitter (43)|M|5|1|202|
|235|Beds are for sleeping|7 bed props are inert|lie down; sets a respawn point in Sandbox|S|4|2|234|
|236|Containers contain|Chest, Trunk, Crate, Barrel, Fridge, Cabinet are solid lumps|E opens a grid; stored props leave the prop cap, add mass, spill on break|M|5|1|202|
|237|Doors open|only the wired gadget door slides (`logic/gadget_defs.gd`); 12 door props are loose slabs|E swings a door 90 degrees about its edge; it stops for a body|M|5|1|202|
|238|Windows and grates open|Wall Window Closed/Open, Floor Tile Grate/Open pairs are inert|E swaps the pair; open passes shots, smoke, water|S|3|1|203|
|239|Food is edible|37 food props are inert; `items/item_manager.gd` is a stub|E eats: +10 HP, cooked +25, burnt -5; leaves Plate Dirty; no hunger|S|4|1|202,203|
|240|Knives chop|Lettuce, Onion, Carrot, Potato, Cheese, Tomato have unused chopped siblings|a knife hit on food on a Cuttingboard steps to the next sibling|S|4|2|203|
|241|Keys fit locks|Key and Keyring are inert|an owner locks a door or chest; a Key painted the same tint opens it|S|5|2|236,237|
|242|I can write on things|text only on the Screen gadget|Book, Menu, Plaque, Gravestone hold 120 characters; host can disable|S|5|2|202|
|243|Ladders and ropes are climbable|no ladder; no climb code|a ladder block (3 m/s); E on a rope climbs it|M|5|2|-|
|244|I can pull myself up|jump apex 1.3 m; a 2-block ledge needs stairs|hold jump facing a ledge up to 2.2 m|M|4|2|-|
|245|Bushes are soft, cacti are not|Bush and Cactus are rigid|bushes let players through, rustle, hide name tags; a cactus pricks for 2|S|4|2|201|

**I pick it up**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|246|I can carry small things by hand|carrying needs the Physgun or Gravity Gun item (`tools_game/tool_server.gd`)|hold E on a prop up to 20 kg with any item out; LMB throws at 8 m/s|S|5|1|202|
|247|I can turn what I hold|the Physgun cannot rotate (`tools_game/tool_handler.gd` `hint`)|hold R and move the mouse; Shift snaps to 45 degrees|S|5|1|-|

**I drive it**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|248|Friends can ride along|`enter` refuses when a driver exists|seat lists: cars 4, trucks 2 plus the bed, motorcycle 2|S|5|1|234|
|249|Cars have horns|none|H: positional horn; npcs react (moonshot 134)|S|4|1|205|
|250|Headlights|none|L toggles two pooled spotlights; brake lights automatic|S|4|2|-|
|251|Crashes matter|immune: `breakable = mass < 700` (`props/prop.gd`)|above 8 m/s lost: occupants hurt, sparks, smoke under 30%; no explosion|M|4|2|210|

**I look and listen**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|252|I have a flashlight|none|G toggles a spotlight others can see|S|5|1|-|
|253|I hear others walk|only my own steps play, one sound, no position (`local_controller.gd`)|positional steps for everyone by ground material; crouching is silent|S|5|1|205|
|254|Walls muffle sound|3D pool without occlusion (`audio/sfx.gd`)|one ray per voice at 5 Hz: -10 dB and low-pass when blocked|S|4|2|-|
|255|Loudness is one number|`npc_manager.noise()` is a stub|every sound event has a loudness feeding npcs, captions, clip detection|S|4|2|205|
|256|Props clatter and scrape|props sound only when they break|client-side sounds from mirror velocity change; no network|S|4|1|205|
|257|It can be dark|no clock; sun fixed per map (`core/map_def.gd` `sky`)|host sets a fixed hour now; the cycle is moonshot 30|S|4|2|-|
|258|Walls hide name tags|tags draw through walls (`player/avatar.gd` `no_depth_test`)|tags hide behind cover unless a teammate; modes choose|S|3|1|-|

**I build**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|259|Undo undoes blocks|undo covers props, constraints, tint, freeze, not blocks (`prop_manager.gd` `_undo_apply`)|Z reverts your last 64 block edits where the cell is unchanged since|S|5|1|-|
|260|Middle click picks|none|copies the aimed block or prop into the hotbar slot|S|5|1|-|
|261|Tell me why not|a refusal is an error beep (`prop_manager.gd` `_sv_spawn`)|toast with the reason: limit 60/60, too far, mode forbids|S|4|1|-|
|262|Whose is this?|owner, mass, material are invisible|hold Alt: owner, mass, material, state of the aimed thing|S|4|1|201|
|263|Things line up|ghost turns in 45 degree steps only (`tools_game/prop_handler.gd`)|hold Alt: 0.25 m grid and face-to-face snap|M|4|2|-|
|264|Drag a row of blocks|holding repeats every 0.2 s (`voxel/block_handler.gd`)|drag places a straight line with a count|S|4|2|-|

**I point, talk, watch**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|265|I can point at things|none|X: named marker at the aim point for 5 s|S|5|1|-|
|266|Chat appears over heads|chat lives in a box (`ui/chat_box.gd`)|the last line floats over the speaker for 4 s within 20 m|S|4|1|-|
|267|I can wave|no emotes (`player/avatar.gd` STATES)|wheel of fifteen human emotes (wave, point, cheer, sit, lie, dance ...; classic bodies map them to wave, point, cheer, sit, shrug, lie)|S|4|2|-|
|268|Dead players watch|a dead player keeps a body camera (`_dead_step`)|click cycles living players; free camera where the mode allows|S|4|2|-|
|269|I can mute someone|none|scoreboard click mutes their chat, pings and speakers for me|S|4|1|-|

**I need it my way**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|270|Captions for sounds|none|optional captions with a direction arrow, from the sound table|S|4|2|205,255|
|271|Colour is never the only signal|fixed colours (`props/prop.gd` HIGHLIGHT, PALETTE)|three palettes; live, hot, wet, team states also carry an icon|S|3|2|-|
|272|Hold or toggle|crouch, sprint, grab, spawn menu are hold only|a toggle option for each|S|4|1|-|
|273|Readable text|no UI scale (`ui/settings_panel.gd`)|UI scale 80 to 150%; sliders for flash and shake|S|3|2|-|

**I host**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|274|I choose what nature does|server.cfg has no physics rules|`[rules]` per element: off, contained, on; `/rule` live; mode defaults|S|4|1|204|
|275|I can undo a disaster|`/cleanup` deletes all props; blocks cannot be restored (`connect/services.gd`)|`/rollback <player or sim> <minutes>` from the effect and edit log|M|4|2|206,259|
|276|Stop everything|none|`/freeze`: sleeps all props, pauses the simulation|S|4|1|204|
|277|I can see the load|F3 is a client overlay (`ui/net_overlay.gd`)|burning cells, flowing water, awake props against caps; admins warned at 80%|S|3|1|204|

**Sixteen of us at once**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|278|One arsonist cannot use up the fire|none|caps split per instigator: cap / active starters|S|3|1|219|
|279|Doors and seats in a crowd|none|one user at a time with a clear prompt; doors never crush; owners may lock|S|3|1|237,234|
|280|Sixteen horns|no rate limit found on the speaker gadget|per-source rate limit and distance cap for horns, speakers, pings|S|3|1|249|
|281|Wreckage is not my quota|400 props in total (`prop_manager.gd` `spawn`)|swaps and spills keep the original owner; debris is client-only|S|3|1|203|

**The world answers**

|#|Expectation|Today|Should|Size|Joy|Wave|Needs|
|-|-|-|-|-|-|-|-|
|282|Wind is one vector (moonshot 5)|none|one server vector bends smoke, biases fire, sways banners|S|4|3|219,222|
|283|Creatures react (moonshot 38)|`npc/npc_manager.gd` is a stub|one table: flee fire, startle at loud sounds, avoid water, gather at light|M|4|4|255|

## 4. Twenty stories nobody scripts

1. A candle on a wooden shelf burns the library; the stone stairwell survives.
2. Dig the sand under a tower and it sinks one storey, intact.
3. Shoot the window, throw the lit torch through it.
4. Four barrels under a pallet ferry two seated friends.
5. A chest of bottles pushed off a roof spills and shatters.
6. Break the hydrant under a parked car; the jet lifts it.
7. Burn the rope bridge while they cross.
8. Lock the key in a fridge and sink it: metal sinks.
9. Dig above a fire so sand falls on it.
10. Ice in front of a door: pursuers slide past.
11. A physgunned couch is a four-seat flying taxi.
12. Metal fence plus Spark: electric fence; attackers bridge it with planks.
13. Tip a metal beam from the live fence into the moat.
14. Cook burgers over a burning shed.
15. A blast beside a dune buries the loot.
16. Honk to pull the horde off a friend (134).
17. Cloth is quiet: burglars carpet their route with rugs.
18. A glass floor over a pit, and one bullet.
19. Melt the ice bridge behind you with a torch.
20. Float logs down a dug channel to the mill ([FACTORY.md](FACTORY.md)).

## 5. What not to simulate

- **Collapse of ordinary blocks.** Floating builds are the genre's freedom; only loose blocks and cut trees fall (a mode may opt in, 137).
- **Water pressure, levels, currents.** Flat readable pools; remeshing is the real cost.
- **Temperature, hunger, thirst, rot, drowning, fuel.** Upkeep without stories; modes may add them.
- **The ✖ cells.** They punish movement.
- **Mirrors.** A second viewport on weak laptops.
- **Rigid-body debris and per-cell block damage.** Wreckage is a state swap or particles; only brittle blocks break from hits.

## 6. Build order

**Wave 1** (three programmers, new files only). Why this order: materials and verbs unlock everything; sand, fire and water are what players test first; conduction waits for wave 2 because it needs owner F's gadgets and pays off once water exists.

|Owner|Files|Msg ids|Ports|Items|
|-|-|-|-|-|
|S sim| `sim/`, `data/materials.json`, block entries water, gravel|160-169|256xx|201, 204, 206, 207, 215, 217, 219, 225, 274, 276-278|
|T things|`props/prop_state.gd`, `props/prop_matter.gd`, `data/states.json`, sounds|170-179|257xx|203, 205, 208, 209, 213, 220, 221, 223, 226, 230, 233, 256, 281|
|U use|`player/use_verbs.gd`, `player/carry.gd`, `vehicles/seats.gd`, `ui/use_prompt.gd`, `ui/ping.gd`|240-249|258xx|202, 227, 234, 236-239, 246-249, 252, 253, 258-262, 265, 266, 269, 272, 279, 280|

U is longest; give 259-272 to a fourth programmer if one is free.

**Exact rules (all numbers are guesses to tune):**

- **Loose (sand, gravel, snow).** When the cell under a loose block becomes air or water: after 0.15 s the server finds the landing cell (first cell above a solid one), clears the source, and writes the landing cell after sqrt(2h/20) s. Clients animate a falling cube. The cell above is checked next tick, so columns fall bottom-up. A player in the landing cell takes 10 x h damage (cap 40) and is lifted on top.
- **Fire.** A burning cell has fuel = material fuel. Every 0.5 s, each flammable neighbour ignites with chance 0.06 x flam (above x2, below x0.5); wet or water-adjacent never. At fuel 0 the block becomes air (30% of wood: loose `charcoal`). Burning props lose 5 HP/s and test 8 nearest props within radius + 0.5 m. Players burn 5/s for 3 s.
- **Water.** Non-solid block. Each tick a water cell moves down if it can; otherwise it copies into empty side cells that have a floor, up to 6 cells from where it last fell. Removing the source drains its copies after 2 s.
- **Buoyancy.** At 10 Hz per awake prop: submerged fraction from 5 sample points; force = fraction x volume x 1000 x 20 up; damping 2.0 while wet.
- **Glass.** Brittle block: any shot or prop hit above 4 m/s removes it if the instigator may edit it.
- **Sitting.** `seats: [[offset, yaw]]` from name rules; E sets `p.vehicle = pid` with no driver.
- **Containers.** Stored volume up to 50% of the box, 24 stacks; contents are def ids with tint; break spills what the cap allows.
- **Household.** `states.json`: candle, torch, lamp, stove (use; a lit stove heats what rests on it), food (heat 8 s, then 20 s), window, plate.

**Hooks in existing files (their owners apply them first):**

1. A: `BlockTable.solid[]` and `mat[]`; `VoxelWorld._mark_cell` skips COL when solidity is unchanged; mesher ignores non-solid cells for collision.
2. C: `Combat._sv_fire` world branch and `explode` call `world.sim.hit_block(cell, dmg, peer)`.
3. B: `Prop.setup` reads friction, bounce, brittle from the material; `Prop` applies `ext_force`; `PropManager.swap(pid, def)` and signal `prop_impact(p, dv)`.
4. C: `_sv_use` asks `world.verbs.on_use(p, hit)` after logic; `_walk` multiplies acceleration by ground friction and reads water.
5. E: `VehicleManager.enter` accepts seat lists.
6. Lead: `World` gains `sim` and `verbs`; `sync_to(peer)` for both.

**Tests** (headless, under a minute, DESIGN.md rules):

- `s_loose.gd`: remove the base of a 20-high sand column; all land one cell lower within 3 s in exactly 40 writes.
- `s_fire.gd`: seeded; a 10 x 10 plank floor is gone within 60 s, its stone ring intact, burning cells at most 192, tick at most 1.5 ms.
- `s_water.gd`: one source fills one layer of a 5 x 5 basin and stops; zero collision rebuilds.
- `s_rights.gd`: fire started by a player in Fort Wars never crosses x = 64.
- `t_float.gd`: Barrel A rests within 0.3 m of the surface and sleeps within 5 s; a metal prop sinks.
- `t_states.gd`: every `states.json` row names two existing defs; a swap keeps pid, owner, tint and one weld.
- `u_seat.gd`, `u_chest.gd`: second sitter refused; 24 stacks in, break, same count out.
- `int_depth.sh`: a late joiner sees the same burning and water cells.

**Wave 2:** the 31 items marked 2, conduction (231, 232) first. *Status (agent/P1): done 231, 232, 233 (lamps on a net), 211, 228, 229, 235 (respawn point), 240, 245 (cactus; bushes stay rigid), 251; 210 and 224 were already on main; open: 212, 214, 218, 222, 242, 243, 244, 250, 254, 255, 257, 263, 264, 267, 268, 270, 271, 273, 275, 241. Details in game/docs/DESIGN.md.* *Status (agent/G1): done 212, 214 (Fort Wars play phase), 218, 222, 224 (cold maps: Frostline), 235 (lying pose), 241 (painted keys), 242 (120 characters on books, menus, plaques, gravestones; rule `writing`), 243 (ladders and ropes), 244 (mantle), 245 (bushes), 250 (headlights on U, brake lights automatic). Details in game/docs/DESIGN.md.* *Status (agent/G2): done 254, 255, 257, 263, 264, 267, 268, 270, 271, 273, 275; 275 restores blocks only (props have undo and `/cleanup`); keys: emote wheel period, snap (hold) comma, since Alt is the inspect key. Details in game/docs/DESIGN.md, section "Comfort layer".* **Wave 3:** 216, 282 and FACTORY.md wave 1, which needs 201, 203, 225, 231, 236. **Wave 4:** 283.

Sources: 1 [BotW chemistry engine](https://gamesbeat.com/the-legend-of-zelda-breath-of-the-wild-makes-chemistry-just-as-important-as-physics/); 2 [Noita dirty-rect chunks](https://80.lv/articles/noita-a-game-based-on-falling-sand-simulation/); 3 [Minecraft fire odds](https://minecraft.fandom.com/wiki/Fire).
