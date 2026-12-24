class_name StateBadges
extends Control
## Client: what the crosshair rests on, and you, as icons with words: live (bolt), hot (flame), wet (drop). The fire, the
## electric glow and the drip are told by colour in the world, so this row says the same thing a second way (docs/DEPTH.md
## item 271). It shows nothing when there is nothing to say. `kinds_of_*` are the pure parts that tests call.
var world: World
var _row := UIKit.hbox(8)
var _t := 0.0
var _shown := ""

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_row.position = Vector2(-60, 54)
	add_child(_row)

## Kinds ("live", "hot", "wet") a prop shows.
static func kinds_of_prop(w: World, prop: Prop) -> Array[String]:
	var out: Array[String] = []
	if prop == null: return out
	if w.sim != null and w.sim.electric != null and w.sim.electric.is_live(prop.pid): out.append("live")
	if w.matter != null:
		if w.matter.is_burning(prop) or (str(PropState.fixture(prop.def_id).get("kind", "")) in ["flame", "burner"] and w.matter.is_lit(prop)): out.append("hot")
		if w.matter.is_wet(prop): out.append("wet")
	return out

## Kinds a block cell shows.
static func kinds_of_cell(w: World, cell: Vector3i) -> Array[String]:
	var out: Array[String] = []
	if w.sim != null and w.sim.electric != null and w.sim.electric.live_at(cell): out.append("live")
	if w.sim != null and w.sim.view != null and w.sim.view.fire.has(cell): out.append("hot")
	var id := w.voxels.get_block(cell)
	if id != 0 and BlockTable.fluid[id] == 1: out.append("wet")
	return out

## Kinds the local player shows: standing in water, burning.
static func kinds_of_me(w: World) -> Array[String]:
	var out: Array[String] = []
	var l := w.players.local if w.players != null else null
	if l == null or not l.alive: return out
	if w.sim != null and w.sim.view != null and w.sim.view.fire.local_burning(): out.append("hot")
	if l.in_water or l.underwater: out.append("wet")
	return out

const WORDS := {"live": "Live", "hot": "Hot", "wet": "Wet"}
const ICONS := {"live": "bolt", "hot": "flame", "wet": "drop"}

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0: return
	_t = 0.2
	var l := world.players.local
	var kinds: Array[String] = []
	if l != null and l.alive and Game.is_ready(Net.my_id()) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var hit: Dictionary = (world.players.local_aim() as Dictionary).get("hit", {})
		match str(hit.get("kind", "")):
			"prop": kinds = kinds_of_prop(world, world.props.get_prop(int(hit.ref)))
			"block": kinds = kinds_of_cell(world, hit.cell)
		for k in kinds_of_me(world):
			if not kinds.has(k): kinds.append(k)
	show_kinds(kinds)

## Rebuilds the row for `kinds` (tests call it too).
func show_kinds(kinds: Array[String]) -> void:
	var sig := ",".join(kinds) + str(Palette.index())
	if sig == _shown: return
	_shown = sig
	for c in _row.get_children(): _row.remove_child(c); c.queue_free()
	for k in kinds:
		var chip := UIKit.panel("Dark")
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var h := UIKit.hbox(4)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(Palette.icon(ICONS[k], Palette.state(k), 22))
		var lab := UIKit.label(WORDS[k], 18, Palette.state(k), "OutlinedBody")
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(lab)
		chip.add_child(h)
		_row.add_child(chip)
