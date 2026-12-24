extends Node
## Client of tests/v2_net.sh: waits until the server's circuit shows lit, the plan ghost is there with its progress and the broken wall is broken in its own copy of the world.
## --ask=1 makes it press "Place nearby" for the plan once it sees the plan.
const G := 16
var _done := false
var _ask_t := 0.0
var _t := 0.0

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 70))).timeout.connect(func(): _finish(false, "timeout: " + _seen()))

func b(key: String) -> int: return Registry.block_id(key)

func _seen() -> String:
	if Game.world == null: return "no world"
	var w := Game.world
	var lit := LbDefs.is_on(w.voxels.get_block(Vector3i(45, G, 40)))
	var left := 0
	for dz in 5: for y in 3: if w.voxels.get_block(Vector3i(80, G + y, 40 + dz)) == b("planks"): left += 1
	var g: Variant = null
	if w.plans != null and w.plans.view != null and not w.plans.view.ghosts.is_empty(): g = w.plans.view.ghosts.values()[0]
	return "lamp %s, wall %d of 15, ghost %s" % [str(lit), left, g.text() if g != null else "none"]

func _finish(ok: bool, what: String) -> void:
	if _done: return
	_done = true
	print("[v2c] ", "OK " if ok else "FAIL ", what)
	if ok and Config.args.has("stay"): return   # stay until the server ends, so that the server sees both of us in
	get_tree().quit(0 if ok else 1)

var _was_in := false

func _physics_process(dt: float) -> void:
	_t += dt
	if _was_in and not Net.active: get_tree().quit(0 if _done else 1); return
	if Net.active and Game.world != null: _was_in = true
	if Game.world == null or Game.me() == null or not Game.me().ready: return
	var w := Game.world
	var g: PlanView.Ghost = null
	if w.plans != null and w.plans.view != null and not w.plans.view.ghosts.is_empty(): g = w.plans.view.ghosts.values()[0]
	if g != null and Config.args.has("ask") and g.blocks_done >= 4 and g.blocks_done < g.blocks_total and _t - _ask_t > 1.5:
		_ask_t = _t
		w.plans.ask(g.id, "near")
	var lit := LbDefs.is_on(w.voxels.get_block(Vector3i(45, G, 40)))
	var left := 0
	for dz in 5: for y in 3: if w.voxels.get_block(Vector3i(80, G + y, 40 + dz)) == b("planks"): left += 1
	if lit and left < 15 and g != null and g.blocks_total == 8 and (g.blocks_done >= 8 if Config.args.has("ask") else g.blocks_done >= 4):
		_finish(true, _seen())
