class_name LogicApi
extends RefCounted
## Globals one chip's script sees: chip, timer, time, blocks, and (trusted chips only) game. Everything goes through
## the LogicManager and the World managers; scripts never hold engine objects.
var lm: LogicManager
var g: Gadget
var vm: BLVm
var c: BLCtl
var _win_start := 0.0
var _win_count := 0

static func attach(manager: LogicManager, gadget: Gadget, machine: BLVm) -> void:
	var a := LogicApi.new()
	a.lm = manager; a.g = gadget; a.vm = machine; a.c = machine.c
	machine.keep.append(a)
	a._install()

func _fn(name: String, f: Callable) -> BLFunc: return vm.new_native(name, f)

func _install() -> void:
	var gl := vm.globals
	gl["timer"] = _fn("timer", f_timer)
	gl["timer_stop"] = _fn("timer_stop", f_timer_stop)
	gl["time"] = _fn("time", f_time)
	var b := vm.new_table()
	b.hash["get"] = _fn("blocks.get", f_blocks_get)
	b.hash["set"] = _fn("blocks.set", f_blocks_set)
	gl["blocks"] = b
	var ct := vm.new_table()
	ct.hash["id"] = float(g.pid)
	ct.hash["owner"] = g.owner_name
	ct.hash["trusted"] = g.trusted
	ct.hash["x"] = 0.0; ct.hash["y"] = 0.0; ct.hash["z"] = 0.0
	gl["chip"] = ct
	gl["inputs"] = g.inputs_t
	gl["outputs"] = g.outputs_t
	gl["state"] = g.state_t
	ArcadeApi.attach(lm, g, vm)
	FactoryChip.attach(lm, g, vm)
	LogicUiApi.attach(lm, g, vm)   # every chip has `ui`; what it may do depends on trust (logic_ui_api.gd)
	if g.trusted:
		LogicGameApi.attach(lm, g, vm)

# --- conversion between GDScript values and script values ---
static func to_lua(m: BLVm, v: Variant, depth := 0) -> Variant:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING: return v
		TYPE_INT, TYPE_FLOAT: return float(v)
		TYPE_STRING_NAME: return str(v)
		TYPE_VECTOR3, TYPE_VECTOR3I:
			var t := m.new_table()
			t.hash["x"] = float(v.x); t.hash["y"] = float(v.y); t.hash["z"] = float(v.z)
			return t
		TYPE_COLOR:
			var t := m.new_table()
			t.hash["r"] = v.r; t.hash["g"] = v.g; t.hash["b"] = v.b; t.hash["a"] = v.a
			return t
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_FLOAT32_ARRAY:
			if depth > 4: return null
			var t := m.new_table()
			for x in v: t.set_v(float(t.arr.size() + 1), to_lua(m, x, depth + 1))
			return t
		TYPE_DICTIONARY:
			if depth > 4: return null
			var t := m.new_table()
			for k in v: t.set_v(k if typeof(k) in [TYPE_STRING, TYPE_FLOAT] else (float(k) if typeof(k) == TYPE_INT else str(k)), to_lua(m, v[k], depth + 1))
			return t
		TYPE_OBJECT:
			if v is PlayerInfo: return player_table(m, v)
	return str(v)

static func player_table(m: BLVm, p: PlayerInfo) -> BLTable:
	var t := m.new_table()
	t.hash["id"] = float(p.id); t.hash["name"] = p.name; t.hash["team"] = float(p.team); t.hash["health"] = float(p.health)
	t.hash["alive"] = p.alive; t.hash["score"] = float(p.score); t.hash["kills"] = float(p.kills); t.hash["deaths"] = float(p.deaths)
	t.hash["admin"] = p.admin; t.hash["ping"] = float(p.ping); t.hash["yaw"] = p.yaw; t.hash["pitch"] = p.pitch
	t.hash["position"] = to_lua(m, p.position)
	return t

## Script value to a plain GDScript value: arrays and dictionaries for tables, floats, strings, bools.
static func from_lua(v: Variant, depth := 0) -> Variant:
	if v is BLTable:
		if depth > 4: return null
		var t: BLTable = v
		if t.hash.is_empty():
			var out: Array = []
			for x in t.arr: out.append(from_lua(x, depth + 1))
			return out
		var d := {}
		for i in t.arr.size(): d[i + 1] = from_lua(t.arr[i], depth + 1)
		for k in t.hash: d[k] = from_lua(t.hash[k], depth + 1)
		return d
	if v is BLFunc: return null
	return v

static func vec3(v: Variant) -> Variant:
	if v is BLTable:
		var t: BLTable = v
		var x: Variant = BLVm.to_num(t.hash.get("x"))
		var y: Variant = BLVm.to_num(t.hash.get("y"))
		var z: Variant = BLVm.to_num(t.hash.get("z"))
		if x != null and y != null and z != null: return Vector3(x, y, z)
	return null

# --- natives ---
func _num(a: Array, i: int, fname: String, def: Variant = null) -> float:
	if i < a.size() and a[i] != null:
		var n: Variant = BLVm.to_num(a[i])
		if n != null: return n
	if def != null: return def
	c.fail("bad argument #%d to '%s' (number expected)" % [i + 1, fname])
	return 0.0

func f_time(_a: Array) -> Array: return [lm.clock]

func f_timer(a: Array) -> Array:
	if a.is_empty() or typeof(a[0]) != TYPE_STRING: c.fail("bad argument #1 to 'timer' (string expected)"); return BLVm.EMPTY
	var nm: String = a[0]
	var secs := maxf(0.05, _num(a, 1, "timer"))
	var rep: bool = a.size() > 2 and BLVm.truthy(a[2])
	var fn: Variant = a[3] if a.size() > 3 and a[3] is BLFunc else null
	for i in range(g.timers.size() - 1, -1, -1):
		if g.timers[i].name == nm: g.timers.remove_at(i)
	if g.timers.size() >= (64 if g.trusted else 8): c.fail("too many timers"); return BLVm.EMPTY
	g.timers.append({"name": nm, "at": lm.clock + secs, "interval": secs, "repeat": rep, "fn": fn})
	return BLVm.EMPTY

func f_timer_stop(a: Array) -> Array:
	if a.is_empty(): return BLVm.EMPTY
	for i in range(g.timers.size() - 1, -1, -1):
		if g.timers[i].name == a[0]: g.timers.remove_at(i)
	return BLVm.EMPTY

func _cell(a: Array, fname: String) -> Vector3i:
	return Vector3i(floori(_num(a, 0, fname)), floori(_num(a, 1, fname)), floori(_num(a, 2, fname)))

func _in_range(cell: Vector3i) -> bool:
	var lim: Dictionary = lm.perm.limits(g.trusted)
	var pos := lm.gadget_pos(g)
	return Vector3(cell).distance_to(pos) <= float(lim.block_range)

func f_blocks_get(a: Array) -> Array:
	var cell := _cell(a, "blocks.get")
	if c.failed or lm.world == null: return BLVm.EMPTY
	if not _in_range(cell): c.fail("block is out of range of the chip (12 m)"); return BLVm.EMPTY
	var v := lm.world.voxels
	if not v.in_bounds(cell): return ["air"]
	return [Registry.block(v.get_block(cell)).get("key", "air")]

func f_blocks_set(a: Array) -> Array:
	var cell := _cell(a, "blocks.set")
	if c.failed or lm.world == null: return BLVm.EMPTY
	if a.size() < 4 or typeof(a[3]) != TYPE_STRING: c.fail("bad argument #4 to 'blocks.set' (block name expected)"); return BLVm.EMPTY
	var key: String = a[3]
	if not Registry.block_ids.has(key): c.fail("unknown block '%s'" % key); return BLVm.EMPTY
	if not _in_range(cell): c.fail("block is out of range of the chip (12 m)"); return BLVm.EMPTY
	var lim: Dictionary = lm.perm.limits(g.trusted)
	var now := lm.clock
	if now - _win_start >= 1.0: _win_start = now; _win_count = 0
	_win_count += 1
	if _win_count > int(lim.blocks_per_s): return [false]
	var vw := lm.world.voxels
	if not vw.in_bounds(cell): return [false]
	var owner: PlayerInfo = Game.players.get(g.owner)
	var id: int = Registry.block_id(key)
	if not g.trusted:
		if owner == null or not lm.world.mode.can_edit_block(owner, cell, id): return [false]
	return [vw.set_block_hand(cell, id, g.owner)]
