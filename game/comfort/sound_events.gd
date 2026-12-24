class_name SoundEvents
extends RefCounted
## Server: every sound event has one loudness (docs/DEPTH.md item 255), the number of data/sound_table.json. `emit` wakes the
## creatures inside that reach (`world.npcs.noise`), counts the event towards clip detection and returns the radius. Events seen
## here: shots (the weapon's own `noise` number, `emit_radius`), explosions, hand-broken and placed blocks, hard prop impacts,
## horns, electric shocks. A burst of loud events inside two seconds reports a "loud" moment to the replay recorder (a clip
## marker). Member `world.ping.noise`; the client side of the same table is Captions.
const WINDOW := 2.0          ## seconds of events that count together
const LOUD_SUM := 400.0      ## summed reach (metres) in the window that makes a loud moment: four explosions, seven shots
const THROTTLE := 0.12       ## the same sound from about the same place counts once per this many seconds
const MIN_IMPACT := 4.0      ## speed a prop must lose, m/s
var world: World
var window: Array = []       ## [time, radius, pos, by]
var emitted := 0             ## events counted so far (tests)
var _clock := 0.0
var _last := {}              ## "name:cell" -> clock
var _quiet_until := 0.0   # clock time until which no second loud moment is reported

func setup(w: World) -> void:
	world = w
	if not Net.is_server(): return
	world.props.prop_impact.connect(_on_impact)
	world.voxels.hand_edited.connect(func(peer: int, cell: Vector3i, _old: int, id: int) -> void:
		emit("break" if id == 0 else "place", Vector3(cell) + Vector3(0.5, 0.5, 0.5), peer))

func _on_impact(p: Prop, dv: float, _other: Node) -> void:
	if dv < MIN_IMPACT or p == null or not is_instance_valid(p) or p.mass < 1.0: return
	emit("impact", p.global_position, 0, clampf(dv / 8.0, 0.5, 2.0))

## A sound of the table happened at `pos` (caused by player `by`, 0 = nobody). `scale` multiplies the reach. Returns the reach.
func emit(name: String, pos: Vector3, by := 0, scale := 1.0) -> float:
	return emit_radius(name, pos, SoundTable.loudness(name) * scale, by)

## Same with a reach the caller knows (a weapon's `noise` in weapons.json). Wakes the creatures and counts for clips.
func emit_radius(name: String, pos: Vector3, radius: float, by := 0) -> float:
	if not Net.is_server() or radius <= 0.0 or not pos.is_finite(): return 0.0
	var key := "%s:%d,%d,%d" % [name, floori(pos.x / 3.0), floori(pos.y / 3.0), floori(pos.z / 3.0)]
	if _clock - float(_last.get(key, -9.0)) < THROTTLE: return radius
	_last[key] = _clock
	if world.npcs != null: world.npcs.noise(pos, radius)
	window.append([_clock, radius, pos, by])
	emitted += 1
	return radius

## Server step (the interface layer's 0.25 s tick).
func tick(dt: float) -> void:
	_clock += dt
	while not window.is_empty() and _clock - float(window[0][0]) > WINDOW: window.pop_front()
	if _last.size() > 256: _last.clear()
	if window.is_empty() or _clock < _quiet_until: return
	var sum := 0.0
	var where := Vector3.ZERO
	var peers: Array = []
	for e: Array in window:
		sum += float(e[1]); where += (e[2] as Vector3) * float(e[1])
		if int(e[3]) != 0 and not peers.has(int(e[3])): peers.append(int(e[3]))
	if sum < LOUD_SUM: return
	_quiet_until = _clock + 8.0
	window.clear()
	ReplayServer.report(world, "loud", where / sum, peers, "Loud moment")

## Summed reach inside the window (tests).
func energy() -> float:
	var s := 0.0
	for e: Array in window: s += float(e[1])
	return s
