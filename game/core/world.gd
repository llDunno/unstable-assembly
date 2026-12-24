class_name World
extends Node3D
## One loaded map. Exists on the server and on each client; freed and rebuilt on every session change.
var map: MapDef
var mode: GameMode
var voxels: VoxelWorld
var props: PropManager
var constraints: ConstraintManager
var tools: ToolServer
var players: PlayerManager
var vehicles: VehicleManager
var combat: Combat
var logic: LogicManager
var forge: ForgeManager
var npcs: NpcManager
var items: ItemManager
var sim: CellSim          ## loose blocks, fire, water (sim/)
var debris: DebrisSim     ## blocks cut off from the ground fall as bodies (debris/)
var verbs: UseVerbs       ## what E does on the aimed thing (player/use_verbs.gd)
var matter: PropMatter    ## what props do because of their material (props/prop_matter.gd)
var ping: Pings           ## player markers (ui/ping.gd)
var share: ShareManager
var watchdog: TickWatchdog   ## server: eases a slow tick in fair steps (watchdog/tick_watchdog.gd)
var factory: FactoryManager  ## belts, machines, crates (factory/)
var impacts: ImpactBreaks    ## props break blocks, impacts make noise (impact/)
var lblocks: LbManager       ## signal blocks: wire, switch, gates, delay, lamp (blocklogic/)
var plans: PlanManager       ## ghost plans: translucent blueprints that anyone fills in (plans/)
var decor: Node3D
var handlers: Array[ItemHandler] = []
var session := 0            ## session number this world belongs to; world messages carry it so stale ones are dropped
var _up := false

func setup(map_id: String, mode_id: String, seed_value: int) -> void:
	map = Registry.new_map(map_id)
	mode = Registry.new_mode(mode_id); mode.name = "Mode"; mode.world = self
	decor = Node3D.new(); _add(decor, "Decor")
	voxels = VoxelWorld.new(); _add(voxels, "Voxels")
	props = PropManager.new(); _add(props, "Props")
	constraints = ConstraintManager.new(); _add(constraints, "Constraints")
	tools = ToolServer.new(); _add(tools, "Tools")
	vehicles = VehicleManager.new(); _add(vehicles, "Vehicles")
	combat = Combat.new(); _add(combat, "Combat")
	players = PlayerManager.new(); _add(players, "Players")
	logic = LogicManager.new(); _add(logic, "Logic")
	forge = ForgeManager.new(); _add(forge, "Forge")
	npcs = NpcManager.new(); _add(npcs, "Npcs")
	items = ItemManager.new(); _add(items, "Items")
	sim = CellSim.new(); _add(sim, "Sim")
	debris = DebrisSim.new(); _add(debris, "Debris")
	verbs = UseVerbs.new(); _add(verbs, "Verbs")
	matter = PropMatter.new(); _add(matter, "Matter")
	ping = Pings.new(); _add(ping, "Ping")
	share = ShareManager.new(); _add(share, "Share")
	watchdog = TickWatchdog.new(); _add(watchdog, "Watchdog")
	factory = FactoryManager.new(); _add(factory, "Factory")
	impacts = ImpactBreaks.new(); _add(impacts, "Impacts")
	lblocks = LbManager.new(); _add(lblocks, "LogicBlocks")
	plans = PlanManager.new(); _add(plans, "Plans")
	add_child(mode)
	# setup(world) registers message handlers. Managers may use each other only after this loop.
	for m in [voxels, props, constraints, tools, vehicles, combat, players, logic, forge, npcs, items, sim, debris, verbs, matter, ping, share, watchdog, factory, impacts, lblocks, plans]: m.setup(self)
	map.build_decor(decor)
	if not Net.is_dedicated(): RecordBoard.place(decor, map)
	if not Net.is_dedicated(): _environment()
	if Net.is_server():
		if voxels.streaming: voxels.begin_stream(map, seed_value)   # large world: columns are made on demand
		else:
			map.generate(voxels, seed_value)
			voxels.finish_generation()
		var tags := {}
		for d in map.initial_props():
			var pr := props.spawn(d.id, d.xf, 0, d.get("frozen", false))
			if pr != null and d.has("tag"): tags[d.tag] = pr.pid
		map.populate(self, tags)
		voxels.block_changed.connect(func(c, o, n, by): mode.on_block_changed(c, o, n, by))
		mode.on_start()
	_up = true

func _add(n: Node, nm: String) -> void:
	n.name = nm; add_child(n)

func add_handler(h: ItemHandler) -> void:
	handlers.append(h); add_child(h)

func handler_for(item: String) -> ItemHandler:
	for h in handlers: if h.handles(item): return h
	return null

func _physics_process(dt: float) -> void:
	if _up and Net.is_server(): mode.server_tick(dt)

## Physics ray used by both sides (call from _physics_process or message handlers). Colliders carry meta
## "kind" ("block", "prop", "player", "decor") and "ref" (prop id or peer id). Returns {} on a miss, else
## {kind, ref, pos, normal, node, cell, place, dist}; `cell` is the block hit, `place` the empty cell in front.
func aim(from: Vector3, dir: Vector3, dist: float, mask := Layers.ALL_SOLID, exclude: Array[RID] = []) -> Dictionary:
	if mask & Layers.WORLD != 0: mask |= Layers.PICK   # a ray that hits blocks also hits ladders
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * dist, mask, exclude)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty(): return {}
	var c: Node = h.collider
	return {"kind": c.get_meta("kind", "decor"), "ref": c.get_meta("ref", 0), "pos": h.position, "normal": h.normal, "node": c,
		"cell": Vector3i((h.position - h.normal * 0.01).floor()), "place": Vector3i((h.position + h.normal * 0.01).floor()),
		"dist": from.distance_to(h.position)}

## Server: can a person stand with the feet here without touching blocks, decor or props?
func spot_free(feet: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new(); c.radius = 0.3; c.height = 1.5
	q.shape = c; q.collision_mask = Layers.WORLD | Layers.PROPS; q.transform = Transform3D(Basis(), feet + Vector3.UP * 1.0)
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _environment() -> void:
	GfxEnv.install(self, map)
