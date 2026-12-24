class_name InspectView
extends Control
## Client: hold Alt to see what you aim at (docs/DEPTH.md item 262): owner, mass, material and state of a prop, the material
## and hardness of a block, the health of a player. `describe` is the pure part (tests call it); the panel redraws five times a
## second while the key is held.
var world: World
var _panel := UIKit.panel("Dark")
var _title := UIKit.label("", 28, BYTheme.TEXT, "Outlined")
var _kind := UIKit.caps("")
var _grid := GridContainer.new()
var _t := 0.0
var _shown := ""
var _held := false   ## the inspect key is down

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size.x = 250
	var v := UIKit.vbox(2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_kind); v.add_child(_title)
	v.add_child(UIKit.spacer(false, 4))
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 18); _grid.add_theme_constant_override("v_separation", 2)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_grid)
	_panel.add_child(v)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.position = Vector2(46, -125)
	add_child(_panel)
	_panel.visible = false

## {kind: "Prop", title: "Crate", rows: [[label, value], ...]} for a World.aim() hit; {} when there is nothing to describe.
static func describe(world: World, hit: Dictionary) -> Dictionary:
	match str(hit.get("kind", "")):
		"prop": return _prop(world, world.props.get_prop(int(hit.ref)))
		"block": return _block(world, hit.cell)
		"player":
			var p: PlayerInfo = Game.players.get(int(hit.ref))
			if p == null: return {}
			if p.disguise != "": return _disguised(world, p.disguise)
			var rows := [["Health", str(p.health)], ["State", "Driving" if p.vehicle != 0 else ("Alive" if p.alive else "Down")]]
			if p.team != 0: rows.push_front(["Team", PlayerInfo.TEAM_NAMES[clampi(p.team, 0, 2)]])
			return {"kind": "Player", "title": p.name, "rows": rows}
		"decor": return {"kind": "Scenery", "title": "Scenery", "rows": [["State", "Fixed"]]}
	return {}

static func _prop(world: World, prop: Prop) -> Dictionary:
	if prop == null: return {}
	var rows := []
	rows.append(["Owner", owner_name(prop.owner_peer)])
	rows.append(["Mass", mass_text(prop.mass)])
	rows.append(["Material", Materials.name_of(prop.mat).capitalize()])
	rows.append(["State", state_text(world, prop)])
	rows.append(["In water", "Floats" if Materials.floats(prop.def_id) else "Sinks"])
	var ev := PropState.events_of(prop.def_id)
	if not ev.is_empty(): rows.append(["Reacts to", ", ".join(ev)])
	var kind := "Vehicle" if prop.def.get("vehicle", false) else ("Gadget" if prop.def.has("gadget") else "Prop")
	return {"kind": kind, "title": str(prop.def.get("name", prop.def_id)), "rows": rows}

## A hidden Prop Hunt hider reads exactly like the map prop they imitate: no name, team or health.
static func _disguised(world: World, def_id: String) -> Dictionary:
	var def: Dictionary = Registry.props.get(def_id, {})
	if def.is_empty(): return {}
	var rows := [["Owner", "The map"], ["Mass", mass_text(clampf(float(def.get("mass", 10.0)), 0.5, 5000.0))],
		["Material", Materials.name_of(Materials.of_prop(def_id)).capitalize()], ["State", "At rest"],
		["In water", "Floats" if Materials.floats(def_id) else "Sinks"]]
	var ev := PropState.events_of(def_id)
	if not ev.is_empty(): rows.append(["Reacts to", ", ".join(ev)])
	return {"kind": "Prop", "title": str(def.get("name", def_id)), "rows": rows}

static func _block(world: World, cell: Vector3i) -> Dictionary:
	var id := world.voxels.get_block(cell)
	if id == 0: return {}
	var mat := BlockTable.mat[id]
	var hard := Materials.hard[mat]
	var rows := [["Material", Materials.name_of(mat).capitalize()],
		["Hardness", "None" if hard == Materials.NA else "%d of 20" % int(hard)],
		["State", "Water" if BlockTable.fluid[id] == 1 else ("Solid" if BlockTable.solid[id] == 1 else "Climbable")]]
	if Materials.flam[mat] >= 2: rows.append(["Burns", "Yes"])
	rows.append(["Cell", "%d, %d, %d" % [cell.x, cell.y, cell.z]])
	return {"kind": "Block", "title": str(Registry.block(id).name), "rows": rows}

static func owner_name(peer: int) -> String:
	if peer == 0: return "The map"
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return "Left the game"
	return p.name + (" (you)" if peer == Net.my_id() else "")

static func mass_text(kg: float) -> String:
	return "%.1f kg" % kg if kg < 10.0 else "%d kg" % roundi(kg)

## Frozen, held, driven: what is going on with the prop right now ("At rest" when nothing).
static func state_text(world: World, prop: Prop) -> String:
	var parts: Array[String] = []
	if prop.user_frozen: parts.append("Frozen")
	if prop.held_by != 0:
		var h: PlayerInfo = Game.players.get(prop.held_by)
		parts.append("Held by %s" % (h.name if h != null else "someone"))
	if prop.def.get("vehicle", false):
		var d := world.vehicles.driver_of(prop)
		if d != 0:
			var dp: PlayerInfo = Game.players.get(d)
			parts.append("Driven by %s" % (dp.name if dp != null else "someone"))
	for k in StateBadges.kinds_of_prop(world, prop): parts.append(StateBadges.WORDS[k])
	return ", ".join(parts) if not parts.is_empty() else "At rest"

func _process(dt: float) -> void:
	var want := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("inspect") and world.players.local != null and world.players.local.alive
	if not want:
		if _held: _held = false; _panel.visible = false; _shown = ""
		return
	_held = true
	_t -= dt
	if _t > 0.0 and _panel.visible: return
	_t = 0.2
	show_for((world.players.local_aim() as Dictionary).get("hit", {}))

## Fills and shows the panel for a hit (hides it when there is nothing to describe).
func show_for(hit: Dictionary) -> void:
	var d := describe(world, hit)
	_panel.visible = not d.is_empty()
	if d.is_empty(): _shown = ""; return
	var sig := str(d)
	if sig == _shown: return
	if _shown == "": _panel.modulate.a = 0.0; create_tween().tween_property(_panel, "modulate:a", 1.0, 0.1)
	_shown = sig
	_kind.text = str(d.kind).to_upper(); _title.text = str(d.title)
	for c in _grid.get_children(): _grid.remove_child(c); c.queue_free()
	for r: Array in d.rows:
		_grid.add_child(UIKit.label(str(r[0]), 18, BYTheme.MUTED, "OutlinedBody"))
		_grid.add_child(UIKit.label(str(r[1]), 19, BYTheme.TEXT, "OutlinedBody"))
