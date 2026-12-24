class_name MachineSound
extends Node
## Client listener (a child of the Sfx autoload): quiet loops for the working machines around the player: moving belts, drills, presses,
## generators, water wheels, furnaces (a little steam) and falling water. Four voices at most (MAX_VOICES), the nearest sources win, a source
## farther than REACH is silent. Every loop is positional with a short reach, so a factory hums when you walk through it and a lone belt
## does not carry across the map. Fire has its own loop (props/matter_view.gd). Reads what the factory views already show; nothing here
## changes any game state.
const MAX_VOICES := 4
const REACH := 16.0
const SCAN := 0.4
var _t := 0.0
var _on := {}      ## source id -> loop key
var _said := {}    ## source id -> msec of its last caption ("Machine running", the loops themselves carry none)

func _process(dt: float) -> void:
	_t += dt
	if _t < SCAN: return
	_t = 0.0
	var w: World = Game.world
	var cam := w.players.camera() if w != null and w.players != null else null
	if cam == null or w.factory == null:
		_stop_all(); return
	var here := cam.global_position
	var cands: Array = []   # [distance, id, sound, db, pos]
	_machines(w, here, cands)
	_belts(w, here, cands)
	_water(w, here, cands)
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var keep := {}
	for i in mini(cands.size(), MAX_VOICES):
		var c: Array = cands[i]
		keep[c[1]] = true
		var key := "m_" + str(c[1])
		if Sfx.has_loop(key): Sfx.set_loop(key, c[3], 1.0, c[4])
		else: _sound_loop(key, c[2], c[4], c[3])
		_on[c[1]] = key
		var now := Time.get_ticks_msec()
		if now - int(_said.get(c[1], -9999)) > 1500: _said[c[1]] = now; SoundTable.heard("machine", c[4])
	for id: Variant in _on.keys():
		if not keep.has(id):
			Sfx.stop_loop(_on[id], 0.3); _on.erase(id); _said.erase(id)

## Starts one loop (the sound names stand in the calls, so that the sound table can follow them).
func _sound_loop(key: String, name: String, pos: Vector3, db: float) -> void:
	Sfx.start_loop(key, name, pos, db, 1.0, 3.5, REACH)

## What a machine kind sounds like: [sound name, level dB]. Drills and mills grind, presses thump, generators buzz, wheels splash, furnaces hiss.
func _sound_of(kind: String) -> Array:
	match kind:
		"drill": return _sound("mach_drill", -6.0)
		"mill": return _sound("mach_drill", -10.0)
		"press": return _sound("mach_press", -4.0)
		"generator": return _sound("mach_gen", -4.0)
		"waterwheel": return _sound("mach_water", -4.0)
		"assembler": return _sound("mach_belt", -4.0)
		"smelter", "oven": return _sound("mach_steam", -8.0)
		"foundry": return _sound("mach_steam", -6.0)
	return []

func _sound(name: String, db: float) -> Array: return [name, db]

func _machines(w: World, here: Vector3, out: Array) -> void:
	var cl: FactoryClient = w.factory.view
	if cl == null: return
	for pid: int in cl._views:
		var mv: MachineView = cl._views[pid]
		if mv == null or not is_instance_valid(mv): continue
		var k := _sound_of(mv.kind)
		if k.is_empty(): continue
		var d := mv.prop.global_position.distance_to(here)
		if d > REACH: continue
		var v: Array = w.logic.vis.get(pid, [])
		if v.size() < 5 or float(v[4]) <= 0.0: continue   # port 4 is "working", the same value the status light shows
		out.append([d, "p%d" % pid, k[0], k[1], mv.prop.global_position])

func _belts(w: World, here: Vector3, out: Array) -> void:
	var sim: BeltSim = w.factory.sim
	var best := REACH + 1.0; var at := Vector3.ZERO
	for sg: BeltSim.Seg in sim.seg_list:
		if sg.jam or sg.count() == 0 or sg.cells.is_empty(): continue
		var c := BeltSim.cell_of(sg.cells[sg.cells.size() / 2])
		var p := Vector3(c) + Vector3(0.5, 0.3, 0.5)
		var d := p.distance_to(here)
		if d < best: best = d; at = p
	if best <= REACH: out.append([best, "belt"] + _sound("mach_belt", -3.0) + [at])

func _water(w: World, here: Vector3, out: Array) -> void:
	var v := w.voxels
	var c0 := Vector3i(here.floor())
	var best := REACH + 1.0; var at := Vector3.ZERO
	for dx in range(-10, 11, 2):
		for dz in range(-10, 11, 2):
			for dy in range(-3, 4):
				var c := c0 + Vector3i(dx, dy, dz)
				if not v.in_bounds(c) or not v.is_fluid(c): continue
				var below := c + Vector3i.DOWN
				if v.is_fluid(below) or BlockTable.solid[v.get_block(below)] == 1: continue   # water that falls is the loud kind
				var p := Vector3(c) + Vector3(0.5, 0.5, 0.5)
				var d := p.distance_to(here)
				if d < best: best = d; at = p
	if best <= REACH: out.append([best, "water"] + _sound("mach_water", -2.0) + [at])

func _stop_all() -> void:
	for id: Variant in _on.keys(): Sfx.stop_loop(_on[id], 0.2)
	_on.clear()
