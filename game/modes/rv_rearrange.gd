class_name RvRearrange
extends RvBase
## TEAM V3, Blaster Brawl variant "Last Place Rearranges" (idea 113). The arena has one set of movable cover in its middle, in three
## layouts. Every minute the player in last place (fewest kills, then most deaths) gets ten seconds to pick the next layout; with no
## pick, chance does. Three seconds of warning, then the old cover sinks and the new cover rises, a layer at a time, and anyone
## standing where a wall grows is lifted onto it. The cover is real blocks on the server, so it stops shots and can be shot to bits.
const EVERY := 60.0
const PICK_SECONDS := 10.0
const WARN_SECONDS := 3.0
const STEP_SECONDS := 0.35
const HEIGHT := 4
const NAMES := ["Crossfire", "Pillars", "Corridors"]
## Boxes per layout, relative to the centre of the open ground: [dx0, dz0, dx1, dz1, block key].
const BOXES := [
	[[-9, 0, 9, 0, "concrete"], [0, -9, 0, 9, "concrete"], [-2, -2, 2, 2, "brick"]],
	[[-10, -10, -9, -9, "brick"], [9, -10, 10, -9, "brick"], [-10, 9, -9, 10, "brick"], [9, 9, 10, 10, "brick"], [-1, -1, 0, 0, "concrete"], [-10, -1, -9, 0, "concrete"], [9, -1, 10, 0, "concrete"]],
	[[-12, -6, 12, -6, "concrete"], [-12, 6, 12, 6, "concrete"], [-3, -3, 3, -3, "brick"], [-3, 3, 3, 3, "brick"]],
]
var center := Vector3(64, 16, 64)
var current := -1
var pending := -1
var picker := 0
var pick_round := 0
var state_name := "wait"       ## wait | pick | warn | move
var t_left := 0.0                ## seconds in the current state
var _cells: Array = []         ## layers (index 0 = bottom) of the cells of the layout in place: Array[Array[Vector3i]]
var _anim_layers: Array = []   ## the layers still to change: [[cells, block id]]
var _step := 0.0
var _avoid: Array = []         ## spawn and pickup points: no cover grows within 1.5 m of one

func key() -> String: return "rearrange"
func rules() -> Array:
	return ["The middle of the arena has movable cover in three layouts.",
		"Every minute the player in last place picks the next layout. Nobody picks: chance does.",
		"Walls sink and rise within seconds. First to 15 kills wins, as usual."]
func chip() -> String:
	if state_name == "pick": return "LAST PLACE PICKS"
	if state_name in ["warn", "move"]: return "REARRANGING"
	return "LAYOUT: %s" % NAMES[maxi(current, 0)].to_upper()
func extra() -> Dictionary:
	return {"names": NAMES, "current": current, "pending": pending, "picker": picker, "pick_round": pick_round, "state": state_name,
		"left": snappedf(maxf(0.0, t_left) / Config.rule_scale, 0.1)}

## The cover sits in the middle of the map: the flat enough spot nearest to the middle of all spawn points (the map's own middle
## when there are none). One cheap pass at the start; no scan of the whole map.
func begin() -> void:
	var c := Vector3(64, 16, 64); var n := 0
	var sum := Vector3.ZERO
	for t in [0, 1, 2]:
		for xf: Transform3D in world.map.spawns(t): sum += xf.origin; n += 1
	if n > 0: c = Vector3(sum.x / n, 16, sum.z / n)
	_avoid = []
	for t in [0, 1, 2]: for xf: Transform3D in world.map.spawns(t): _avoid.append(xf.origin)
	for p: Vector3 in world.map.points("pickups"): _avoid.append(p)
	var best := 1e9; var best_c := c
	var v := world.voxels
	for r in range(0, 49, 4):
		for k in maxi(1, r / 2):
			var ang := TAU * k / float(maxi(1, r / 2))
			var x := int(c.x + cos(ang) * r); var z := int(c.z + sin(ang) * r)
			if x < 16 or z < 16 or x > 111 or z > 111: continue
			var h0 := v.height_at(x, z)
			if h0 < 1 or float(h0) - world.map.surface_y(x, z) > 1.5: continue
			var lo := h0; var hi := h0
			for a in range(-12, 13, 4):
				for b in range(-12, 13, 4):
					var h := v.height_at(x + a, z + b); lo = mini(lo, h); hi = maxi(hi, h)
			if hi - lo > 2: continue
			var d := Vector2(x - c.x, z - c.z).length()
			if d < best: best = d; best_c = Vector3(x + 0.5, h0, z + 0.5)
		if best < 1e9: break
	center = best_c if best < 1e9 else c

func play_started() -> void:
	if not applies(): return
	_clear_all()
	pending = -1; picker = 0; pick_round = 0
	_place_instant(0)
	current = 0
	state_name = "wait"; t_left = mode.sc(EVERY)
	mode.push_state()

# --- layouts ---------------------------------------------------------------------------------------------------
func _layer_cells(layout: int, old := {}) -> Array:
	var layers: Array = []
	for i in HEIGHT: layers.append([])
	var seen := {}
	for b: Array in BOXES[layout]:
		for dx in range(int(b[0]), int(b[2]) + 1):
			for dz in range(int(b[1]), int(b[3]) + 1):
				var x := int(floor(center.x)) + dx; var z := int(floor(center.z)) + dz
				if seen.has(Vector2i(x, z)): continue
				seen[Vector2i(x, z)] = true
				if _near_point(x, z): continue
				var top := world.voxels.height_at(x, z)
				while top > 0 and old.has(Vector3i(x, top - 1, z)): top -= 1   # the old cover is about to sink: the new one stands on the ground
				for h in HEIGHT:
					var c := Vector3i(x, top + h, z)
					if world.voxels.get_block(c) == 0 or old.has(c): layers[h].append([c, Registry.block_id(str(b[4]))])
	return layers

func _near_point(x: int, z: int) -> bool:
	for p: Vector3 in _avoid:
		if absf(p.x - (x + 0.5)) < 1.5 and absf(p.z - (z + 0.5)) < 1.5: return true
	return false

func _place_instant(layout: int) -> void:
	_cells = _layer_cells(layout)
	for layer: Array in _cells:
		for e: Array in layer: _lift_players(e[0])
	for layer: Array in _cells: for e: Array in layer: world.voxels.set_block(e[0], e[1], 0)

func _clear_all() -> void:
	for layer: Array in _cells: for e: Array in layer: world.voxels.set_block(e[0], 0, 0)
	_cells = []; _anim_layers = []

## The old layout sinks from the top, then the new one rises from the bottom.
func _start_move(layout: int) -> void:
	_anim_layers = []
	for i in range(_cells.size() - 1, -1, -1): _anim_layers.append([_cells[i].map(func(e: Array): return e[0]), 0, false])
	var old := {}
	for layer: Array in _cells: for e: Array in layer: old[e[0]] = true
	var fresh := _layer_cells(layout, old)
	for i in fresh.size(): _anim_layers.append([fresh[i].map(func(e: Array): return e[0]), (fresh[i][0][1] if not fresh[i].is_empty() else 0), true, fresh[i]])
	_cells = fresh
	current = layout
	state_name = "move"; _step = 0.0

func _run_move(dt: float) -> void:
	_step -= dt
	if _step > 0.0: return
	_step = mode.sc(STEP_SECONDS)
	if _anim_layers.is_empty():
		state_name = "wait"; t_left = mode.sc(EVERY); pending = -1; mode.push_state(); return
	var a: Array = _anim_layers.pop_front()
	if a[2]:   # rising: set each cell with its own block, lift people out of the way first
		for e: Array in a[3]: _lift_players(e[0])
		for e: Array in a[3]: world.voxels.set_block(e[0], e[1], 0)
		mode._sfx("hit", 0, center)
	else:
		for c: Vector3i in a[0]: world.voxels.set_block(c, 0, 0)

func _lift_players(c: Vector3i) -> void:
	for p: PlayerInfo in Game.players.values():
		if not p.alive or not p.ready: continue
		if absf(p.position.x - (c.x + 0.5)) < 0.8 and absf(p.position.z - (c.z + 0.5)) < 0.8 and p.position.y > c.y - 1.8 and p.position.y < c.y + 1.0:
			world.players.teleport(p, Transform3D(Basis(Vector3.UP, p.yaw), Vector3(p.position.x, c.y + 1.05, p.position.z)))

# --- who picks ---------------------------------------------------------------------------------------------------
func last_place() -> PlayerInfo:
	var worst: PlayerInfo = null
	var ties: Array = []
	for p: PlayerInfo in mode.members():
		if worst == null or p.score < worst.score or (p.score == worst.score and p.deaths > worst.deaths): worst = p; ties = [p]
		elif p.score == worst.score and p.deaths == worst.deaths: ties.append(p)
	return ties.pick_random() if not ties.is_empty() else null

func open_pick() -> void:
	var p := last_place()
	if p == null: t_left = mode.sc(EVERY); return
	picker = p.id; pick_round += 1; pending = -1
	state_name = "pick"; t_left = mode.sc(PICK_SECONDS)
	Game.announce("%s is in last place and picks the next layout" % p.name, BYTheme.AMBER, 3.0)
	mode.push_state()

func on_pick(peer: int, i: int) -> void:
	if state_name != "pick" or peer != picker or i < 0 or i >= NAMES.size() or i == current: return
	_chosen(i, Game.players[peer].name)

func _chosen(i: int, who: String) -> void:
	pending = i
	state_name = "warn"; t_left = mode.sc(WARN_SECONDS)
	Game.announce("%s: %s in %d seconds" % [who, NAMES[i], int(WARN_SECONDS)], BYTheme.AMBER, 3.0)
	mode._sfx("countdown")
	mode.push_state()

func tick(dt: float) -> void:
	if mode.phase != GameMode.Phase.PLAY or current < 0 or not applies(): return
	match state_name:
		"wait":
			t_left -= dt
			if t_left <= 0.0: open_pick()
		"pick":
			t_left -= dt
			if t_left <= 0.0 or Game.players.get(picker) == null:
				var options := range(NAMES.size()).filter(func(i: int): return i != current)
				_chosen(options.pick_random(), "Chance")
		"warn":
			t_left -= dt
			if t_left <= 0.0: _start_move(pending)
		"move": _run_move(dt)

