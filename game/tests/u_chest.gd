extends Node
## Containers (docs/DEPTH.md item 236): E opens a grid, stored props leave the prop cap, add mass, 24 stacks fit, a broken
## container spills what the caps allow, one viewer at a time, locks, saves.
## ./gd run -- --host --map=void --port=27304 --no-ui --no-save --test=res://tests/u_chest.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
const ITEMS := ["kitchen_knife", "dungeon_coin", "halloween_candle_thin", "kitchen_plate_small", "halloween_bone_b", "dungeon_plate_small", "dungeon_candle_thin", "kitchen_ketchup",
	"kitchen_mustard", "halloween_bone_a", "kitchen_plate", "furniture_book_single", "dungeon_key", "halloween_candle_melted", "halloween_bone_c", "kitchen_menu", "furniture_pillow_a",
	"halloween_candle", "dungeon_candle_melted", "kitchen_stew_bowl", "kitchen_jar_a_medium", "kitchen_jar_b_medium", "kitchen_bowl_small", "kitchen_jar_a_small"]
var w: World
var me: PlayerInfo
var chest: Prop

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "u_chest"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	await _open_and_fill()
	await _rules()
	await _take_and_spill()
	await _lock_and_save()
	T.finish(get_tree(), "u_chest")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func loose(def_id: String, i: int, owner := 1, at := Vector3.ZERO) -> Prop:
	return w.props.spawn(def_id, Transform3D(Basis(), at + Vector3(-1.0 + (i % 6) * 0.4, 0.3 + (i / 6) * 0.15, -1.0 - (i / 6) * 0.3)), owner)

func _open_and_fill() -> void:
	chest = U.prop(w, "dungeon_chest", Vector3(0, 0.49, -2.2), 0.0, false)
	await wait(0.5)
	U.aim_at(w, me, Vector3(0, 0.05, 0), chest.global_position)
	var v := w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v.get("label", "") == "Open" and v.get("noun", "") == "Chest", "the prompt says Open on a chest")
	U.press_e(w, me)
	T.ok(w.verbs.boxes.viewing.get(1, 0) == chest.pid and w.verbs.panel.visible and w.verbs.panel.pid == chest.pid, "E opens the grid, the panel shows")
	T.ok(Engine.get_meta("ui_modal", false), "and the mouse is free for it")
	var before := w.props.props.size()
	var owned := w.props.count_for(1)
	var mass0 := chest.mass
	var made: Array[Prop] = []
	for i in ITEMS.size(): made.append(loose(ITEMS[i], i))
	await wait(0.3)
	T.ok(w.props.props.size() == before + 24 and w.props.count_for(1) == owned + 24, "24 props lie around")
	var failed := 0
	for p in made:
		var why := w.verbs.boxes.store(me, chest.pid, p.pid)
		if why != "": failed += 1; print("  refused ", p.def_id, ": ", why)
	T.ok(failed == 0 and w.verbs.boxes.stacks_of(chest.pid).size() == 24, "24 different props make 24 stacks (%d)" % w.verbs.boxes.stacks_of(chest.pid).size())
	T.ok(w.props.props.size() == before and w.props.count_for(1) == owned, "stored props leave the prop cap (%d -> %d, mine %d -> %d)" % [before + 24, w.props.props.size(), owned + 24, w.props.count_for(1)])
	T.ok(chest.mass > mass0 + 0.5, "and add their mass to the chest (%.1f -> %.1f kg)" % [mass0, chest.mass])
	var extra := loose("dungeon_coin", 30)
	var why := w.verbs.boxes.store(me, chest.pid, extra.pid)
	T.ok(why == "" and w.verbs.boxes.stacks_of(chest.pid).size() == 24 and w.verbs.boxes.stacks_of(chest.pid)[stack_of("dungeon_coin")][2] == 2, "a second coin joins its stack")
	var other := loose("kitchen_food_ingredient_tomato_slice", 31)
	why = w.verbs.boxes.store(me, chest.pid, other.pid)
	T.ok(why.begins_with("All 24") and w.props.props.has(other.pid), "the 25th kind is refused (%s)" % why)
	w.props.remove(other.pid)
	var tinted := loose("dungeon_coin", 32)
	w.props.set_tint(tinted, 3)
	w.verbs.boxes.store(me, chest.pid, tinted.pid)
	T.ok(w.verbs.boxes.stacks_of(chest.pid).size() == 24, "same prop, other tint is another stack: no room")
	if w.props.props.has(tinted.pid): w.props.remove(tinted.pid)

func stack_of(def_id: String) -> int:
	var st := w.verbs.boxes.stacks_of(chest.pid)
	for i in st.size(): if st[i][0] == def_id: return i
	return -1

func _rules() -> void:
	var stranger := U.fake(w, 3061, Vector3(1.0, 0.05, 0))
	U.aim_at(w, stranger, Vector3(1.0, 0.05, 0), chest.global_position)
	var shown := w.verbs.verbs_of(chest, stranger, 2.0)
	T.ok(shown.size() > 0 and shown[0].dim and "using" in shown[0].why, "while I look inside, the prompt of another says it is in use (%s)" % [shown[0].why if shown.size() > 0 else "-"])
	U.press_e(w, stranger)
	T.ok(w.verbs.boxes.viewing.get(3061, 0) == 0, "a second viewer is refused")
	var barrel := U.prop(w, "proto_barrel_a", Vector3(-1, 0.5, -1.0), 0.0, false)
	var small := U.prop(w, "proto_box_a", Vector3(3, 0.2, -2.0), 0.0, true)
	await wait(0.3)
	var why := w.verbs.boxes.put(me, small, barrel)
	T.ok(why != "", "a barrel does not fit into a small box (%s)" % why)
	var frozen := U.prop(w, "dungeon_candle", Vector3(0.5, 0.2, -1.0), 0.0, true)
	T.ok(w.verbs.boxes.store(me, chest.pid, frozen.pid) != "", "a fixed prop is not taken")
	var theirs := w.props.spawn("dungeon_key", Transform3D(Basis(), Vector3(-0.5, 0.3, -1.0)), 77)
	T.ok(w.verbs.boxes.store(me, chest.pid, theirs.pid) == "Not yours" or me.admin, "somebody else's prop is not taken (unless admin)")
	var chest2 := U.prop(w, "dungeon_trunk_small_a", Vector3(-3, 0.2, -1.0), 0.0, true)
	T.ok(w.verbs.boxes.put(me, chest, chest2) != "", "a container does not go into a container")
	var car := w.props.spawn("vehicle_car_sedan", Transform3D(Basis(), Vector3(5, 1, -5)), 1, true)
	T.ok(w.verbs.boxes.put(me, chest, car) != "", "nor a car")
	for p: Prop in [barrel, small, frozen, theirs, chest2, car]: w.props.remove(p.pid)
	# walking away closes it
	me.position = Vector3(0, 0.05, 8)
	w.players.server_player(1).reset_motion(me.position)
	await wait(0.3)
	T.ok(w.verbs.boxes.viewing.get(1, 0) == 0 and not w.verbs.panel.visible and not Engine.get_meta("ui_modal", false), "walking away closes the grid")
	U.drop_fake(w, 3061)

func _take_and_spill() -> void:
	U.aim_at(w, me, Vector3(0, 0.05, 0), chest.global_position)
	U.press_e(w, me)
	var before := w.props.props.size()
	var cs := stack_of("dungeon_coin")
	w.verbs.boxes.take(me, chest.pid, cs, 1)
	await wait(0.2)
	T.ok(w.props.props.size() == before + 1 and w.verbs.boxes.stacks_of(chest.pid)[cs][2] == 1, "taking one coin puts one coin in front of the chest")
	w.verbs.boxes.take(me, chest.pid, cs, 99)
	T.ok(w.verbs.boxes.stacks_of(chest.pid).size() == 23 and stack_of("dungeon_coin") == -1, "taking the rest of a stack empties its slot")
	var items := w.verbs.boxes.item_count(chest.pid)
	var cpid := chest.pid
	# the prop limit of the player: nothing more comes out
	Config.args["max_props_per_player"] = "0"
	w.verbs.boxes.take(me, cpid, 0, 1)
	Config.args.erase("max_props_per_player")
	T.ok(w.verbs.boxes.item_count(cpid) == items, "the player's prop limit stops taking things out")
	# break: everything spills
	var stacks := w.verbs.boxes.stacks_of(cpid).duplicate(true)
	var total := w.verbs.boxes.item_count(cpid)
	var count0 := w.props.props.size()
	w.props.damage(chest, 100000.0, 1)
	await wait(0.4)
	T.ok(not w.props.props.has(cpid), "the chest broke")
	T.ok(w.props.props.size() == count0 - 1 + total, "and every stored prop came out: %d of %d (stacks %d)" % [w.props.props.size() - (count0 - 1), total, stacks.size()])
	T.ok(not w.verbs.panel.visible and w.verbs.boxes.viewing.get(1, 0) == 0, "the viewer's panel closed")
	var spilled := w.props.props.values().filter(func(p: Prop) -> bool: return p.def_id in ITEMS)
	T.ok(spilled.all(func(p: Prop) -> bool: return p.owner_peer == 1), "spilled props keep the owner of the chest")
	for p: Prop in spilled: w.props.remove(p.pid)
	# the cap decides what spills
	var chest3 := U.prop(w, "dungeon_chest", Vector3(4, 0.49, -2.2), 0.0, false)
	await wait(0.3)
	for i in 14:
		var it := loose("dungeon_coin" if i < 7 else "kitchen_knife", i, 1, Vector3(4, 0, 0))
		w.verbs.boxes.put(me, chest3, it)
	var stored := w.verbs.boxes.item_count(chest3.pid)
	var room := 5
	Config.args["max_props_total"] = str(w.props.props.size() - 1 + room)
	w.props.damage(chest3, 100000.0, 1)
	await wait(0.4)
	Config.args.erase("max_props_total")
	var out := w.props.props.values().filter(func(p: Prop) -> bool: return p.def_id in ["dungeon_coin", "kitchen_knife"]).size()
	T.ok(stored == 14 and out == room, "a full world spills only what the cap allows (%d stored, %d out of room %d)" % [stored, out, room])
	for p: Prop in w.props.props.values(): if p.def_id in ["dungeon_coin", "kitchen_knife"]: w.props.remove(p.pid)

func _lock_and_save() -> void:
	var box := U.prop(w, "kitchen_fridge_a", Vector3(8, 0.75, -2.5), 0.0, true)
	await wait(0.3)
	var friend := U.fake(w, 3071, Vector3(8, 0.05, 0))
	U.aim_at(w, me, Vector3(8, 0.05, 0), box.global_position)
	for i in 3: w.verbs.boxes.put(me, box, loose("kitchen_food_burger" if i < 2 else "kitchen_plate", i, 1, Vector3(8, 0, 0)))
	T.ok(w.verbs.boxes.item_count(box.pid) == 3, "a fridge takes burgers and a plate")
	var sp := w.players.server_player(1)
	sp.crouch = true
	U.press_e(w, me)
	sp.crouch = false
	T.ok(w.verbs.st.get(box.pid, 0) & UseVerbs.LOCKED != 0, "crouch + E locks it")
	U.aim_at(w, friend, Vector3(8, 0.05, 0), box.global_position)
	U.press_e(w, friend)
	T.ok(w.verbs.boxes.viewing.get(3071, 0) == 0, "a locked container stays shut for others")
	var data := w.props.save_data()
	var entry := {}
	for e: Dictionary in data: if e.get("t", "") == "prop" and e.def == "kitchen_fridge_a": entry = e
	T.ok(entry.has("use") and entry.use.has("box") and (entry.use.box as Array).size() == 2 and entry.use.get("locked", false), "a save keeps contents and lock")
	var json := JSON.stringify(entry)
	var parsed: Dictionary = JSON.parse_string(json)
	w.props.remove(box.pid)
	w.props.load_data([parsed])
	var back: Prop = null
	for p: Prop in w.props.props.values(): if p.def_id == "kitchen_fridge_a": back = p
	T.ok(back != null and w.verbs.boxes.item_count(back.pid) == 3 and w.verbs.st.get(back.pid, 0) & UseVerbs.LOCKED != 0, "after loading the fridge is full and locked")
	T.ok(back != null and back.mass > Registry.prop("kitchen_fridge_a").mass, "and heavy")
	U.drop_fake(w, 3071)
