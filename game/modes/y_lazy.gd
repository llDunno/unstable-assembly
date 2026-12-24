class_name YLazy
extends RefCounted
## OWNER Y. Things a survival mode wants at places of a streamed world: the column may not be in memory (nobody has been there), so
## each entry waits until a player is near and the ground has collision, then loot is dropped or a prop is spawned. Entries are
## taken in a few per second and each is placed once. Works in default worlds too (everything near enough at once).
const NEAR := 64.0
const PER_STEP := 6

var world: World
var entries: Array[Dictionary] = []   ## {pos, kind: "item" | "prop", ...}
var placed := 0                        ## stats
var _t := 0.0

func _init(w: World) -> void:
	world = w

func clear() -> void: entries.clear()

func pending() -> int: return entries.size()

## A stack of `item` lying at `pos` once somebody comes near.
func add_item(pos: Vector3, item: String, count := 1) -> void:
	entries.append({"pos": pos, "kind": "item", "item": item, "count": count})

## A prop of `def_id` at `pos` (yaw in radians); `done` is called with the Prop after it exists.
func add_prop(pos: Vector3, def_id: String, yaw := 0.0, done := Callable(), raw := false) -> void:
	entries.append({"pos": pos, "kind": "prop", "def": def_id, "yaw": yaw, "done": done, "raw": raw})

## Rolls `table` of YLoot now and leaves the item at `pos`, placed when somebody comes near.
func add_roll(pos: Vector3, table: String, rng: RandomNumberGenerator) -> void:
	var r := YLoot.roll(table, rng)
	add_item(pos + Vector3(rng.randf_range(-0.3, 0.3), 0.3, rng.randf_range(-0.3, 0.3)), r[0], r[1])

func tick(dt: float) -> void:
	if entries.is_empty(): return
	_t -= dt
	if _t > 0.0: return
	_t = 0.4
	var near: Array[Vector3] = []
	for p: PlayerInfo in Game.players.values(): if p.ready and p.alive: near.append(p.position)
	if near.is_empty(): return
	var vox := world.voxels
	var done := 0
	var i := 0
	while i < entries.size() and done < PER_STEP:
		var e: Dictionary = entries[i]
		var pos: Vector3 = e.pos
		var close := false
		for q in near: if Vector2(q.x - pos.x, q.z - pos.z).length() < NEAR: close = true; break
		if close and (vox.streamer == null or vox.streamer.collision_ready(pos)):
			entries.remove_at(i)
			_place(e)
			done += 1
		else: i += 1

func _place(e: Dictionary) -> void:
	placed += 1
	if e.kind == "item":
		world.items.drop(e.item, e.count, e.pos)
	else:
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, e.yaw), e.pos) if e.raw else MapUtil.prop_xf(e.def, e.pos, e.yaw)
		var pr := world.props.spawn(e.def, xf, 0, false)
		if pr != null and (e.done as Callable).is_valid(): (e.done as Callable).call(pr)
