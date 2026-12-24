class_name ImpactBreaks
extends Node
## Impact Breaks Blocks (moonshot 1) and Noise Is Physics (moonshot 134). Server only, one per World (`world.impacts`).
## Every hard hit of a prop is `PropManager.prop_impact(prop, speed lost, other)`. Two things come of it:
##  * noise: the existing signal (`world.ping.noise`, comfort/sound_events.gd, row "impact" of data/sound_table.json) already wakes idle creatures in range of every hard prop
##    impact and counts it for clips. On top, a hit of at least NOISE_DV m/s by something of at least NOISE_MASS kg calls `NpcManager.noise_at`, which makes the dead
##    come to the place (idle ones wake, walkers that are not fighting anybody walk there for a while). Rate limited per prop and for the whole world.
##  * breaking: energy = 1/2 x mass x speed lost squared against the energy a block needs, K x hardness squared (data/blocks.json hardness).
##    Planks 3 need 720 J, stone 5 2000 J, concrete 7 3920 J, metal 10 8000 J: a 70 kg fridge thrown at 8 m/s goes through a plank wall and bounces off
##    concrete. The blocks in front of the prop are broken nearest first while the energy lasts, at most MAX_PER_IMPACT, and the prop keeps the speed
##    the energy left it. Bounded for the network: a token bucket of MAX_PER_SEC broken blocks a second for the whole world and a gap per prop.
## The host rule is the option `impact_blocks` (modes/mode_options.gd): 0 off, 1 soft blocks (hardness up to 3), 2 up to concrete (7), 3 everything
## but bedrock and cores. The default is 0 in every mode (DEFAULTS), the round twist "wrecking" lifts it to at least 2.
const MIN_DV := 4.0
const NOISE_DV := 5.0
const NOISE_MASS := 8.0
const NOISE_GAP := 0.5          ## per prop
const NOISE_PER_SEC := 8.0      ## for the world
const K := [0.0, 80.0, 80.0, 60.0]
const HARD_CAP := [0, 3, 7, 99]
const MAX_PER_IMPACT := 6
const MAX_PER_SEC := 30.0
const PROP_GAP := 0.2
## Mode id -> default level. The normal rules of a mode never change: every mode breaks nothing unless the host asks for it with the option or the vote offers the
## twist "Wrecking props". (Rule changes are variants the host picks; the table stays empty on purpose.)
const DEFAULTS := {}
const LEVEL_NAMES := ["Off", "Soft blocks", "Walls", "Everything"]

var world: World
var broken_total := 0            ## stats
var noise_total := 0
var _tokens := MAX_PER_SEC
var _noise_tokens := NOISE_PER_SEC
var _clock := 0.0
var _last := {}                  ## pid -> clock of the last break
var _last_noise := {}            ## pid -> clock of the last noise
var _hard := PackedInt32Array()

func setup(w: World) -> void:
	world = w
	if not Net.is_server(): return
	w.props.prop_impact.connect(_on_impact)
	w.props.prop_removed.connect(func(p: Prop) -> void: _last.erase(p.pid); _last_noise.erase(p.pid))

func _physics_process(dt: float) -> void:
	_clock += dt
	_tokens = minf(MAX_PER_SEC, _tokens + dt * MAX_PER_SEC)
	_noise_tokens = minf(NOISE_PER_SEC, _noise_tokens + dt * NOISE_PER_SEC)

## The level in force: the host's setting (or the mode's default), at least 2 while the round twist "wrecking" is on.
func level() -> int:
	if world == null or world.mode == null: return 0
	var lv := clampi(int(Config.sv("impact_blocks", DEFAULTS.get(world.mode.id, 0))), 0, 3)
	var mx: Variant = world.mode.get("mx")
	if mx != null and mx.has("wrecking"): lv = maxi(lv, 2)
	return lv

static func level_default(mode_id: String) -> int: return int(DEFAULTS.get(mode_id, 0))

## True where a round mode is between rounds or still building: nothing breaks then.
func _quiet() -> bool:
	var m := world.mode
	return m.has_method("has_rounds") and bool(m.call("has_rounds")) and m.phase != GameMode.Phase.PLAY

## The ground itself (dirt, grass, sand, gravel, snow, clay) is never broken by an impact: a crate that lands does not dig a crater, and the maps keep their floors.
func _is_ground(id: int) -> bool: return str(Registry.blocks[id].get("mat", "")) in ["dirt", "sand", "gravel", "snow"]

func hardness(id: int) -> int:
	if _hard.is_empty():
		_hard.resize(Registry.blocks.size())
		for i in Registry.blocks.size(): _hard[i] = int(Registry.blocks[i].get("hardness", 0))
	return _hard[id] if id >= 0 and id < _hard.size() else 0

## Joules a block of this id needs at `lv`, or -1 when this level cannot break it at all.
func need_of(id: int, lv: int) -> float:
	if id == 0 or BlockTable.protected_[id] == 1 or BlockTable.fluid[id] == 1 or BlockTable.coll[id] != BlockTable.COL_SOLID or _is_ground(id): return -1.0
	var h := hardness(id)
	if h <= 0 or h > int(HARD_CAP[lv]): return -1.0
	return float(K[lv]) * float(h * h)

func _on_impact(p: Prop, dv: float, _other: Node) -> void:
	if not is_instance_valid(p) or dv < MIN_DV: return
	_make_noise(p, dv)
	var lv := level()
	if lv == 0 or _quiet(): return
	if _clock - float(_last.get(p.pid, -9.0)) < PROP_GAP or _tokens < 1.0: return
	var v0: Vector3 = p._prev_v
	var speed0 := v0.length()
	if speed0 < MIN_DV: return
	var dir := v0 / speed0
	if absf(dir.y) > 0.85: return   # a drop onto a floor does not break it, a throw at a wall does
	var energy := 0.5 * p.mass * dv * dv
	var cells := _ahead(p, dir)
	if cells.is_empty(): return
	var by: int = p.held_by if p.held_by != 0 else p.last_toucher
	var done: Array[Vector3i] = []
	var spent := 0.0
	for c: Vector3i in cells:
		if done.size() >= MAX_PER_IMPACT or _tokens < 1.0: break
		var need := need_of(world.voxels.get_block(c), lv)
		if need < 0.0: continue
		if energy - spent < need: break
		spent += need; _tokens -= 1.0
		done.append(c)
	if done.is_empty(): return
	_last[p.pid] = _clock
	for c: Vector3i in done: world.voxels.set_block(c, 0, by)
	broken_total += done.size()
	world.matter.cut_effect(Vector3(done[0]) + Vector3(0.5, 0.5, 0.5), true)
	var keep := sqrt(maxf(0.0, speed0 * speed0 - 2.0 * spent / maxf(p.mass, 0.1)))
	if keep > 1.0:
		p.sleeping = false
		p.linear_velocity = dir * minf(keep, speed0 * 0.9)   # it goes on through what it broke with what is left

## Solid cells the prop is pushing into, nearest first: those around its box in front of its path.
func _ahead(p: Prop, dir: Vector3) -> Array[Vector3i]:
	var r := minf(p.radius(), 2.5)
	var pos := p.global_position
	var lo := Vector3i((pos - Vector3.ONE * (r + 0.3)).floor())
	var hi := Vector3i((pos + Vector3.ONE * (r + 0.3)).floor())
	var tip := pos + dir * r
	var found: Array = []
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var c := Vector3i(x, y, z)
				if BlockTable.coll[world.voxels.get_block(c)] != BlockTable.COL_SOLID: continue
				var mid := Vector3(c) + Vector3(0.5, 0.5, 0.5)
				if (mid - pos).normalized().dot(dir) < 0.45: continue   # in front of the prop, inside a cone of about 60 degrees
				found.append([mid.distance_squared_to(tip), c])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Vector3i] = []
	for e: Array in found: out.append(e[1])
	return out

func _make_noise(p: Prop, dv: float) -> void:
	if dv < NOISE_DV or p.mass < NOISE_MASS or _noise_tokens < 1.0 or world.npcs.count() == 0: return
	if _clock - float(_last_noise.get(p.pid, -9.0)) < NOISE_GAP: return
	_last_noise[p.pid] = _clock; _noise_tokens -= 1.0
	noise_total += 1
	world.npcs.noise_at(p.global_position, noise_radius(p.mass, dv))

## How far an impact is heard: 10 m plus a few for every doubling of its energy, at most 45 m. A bin thrown at 6 m/s: about 13 m; a fridge dropped 10 m: about 28 m.
static func noise_radius(mass: float, dv: float) -> float:
	var e := 0.5 * mass * dv * dv
	return clampf(10.0 + 3.2 * log(maxf(e, 1.0) / 100.0) / log(2.0), 10.0, 45.0)
