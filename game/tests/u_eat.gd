extends Node
## Eating and the E toggles (docs/DEPTH.md items 239, 220's E part): food heals, cooked food more, burnt food hurts, a plated meal
## leaves the dirty plate, candles switch, and a mode can forbid a verb.
## ./gd run -- --host --map=void --port=27307 --no-ui --no-save --test=res://tests/u_eat.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

class NoVerbs extends GameMode:
	func can_use_verb(_p: PlayerInfo, _verb: String, _prop: Node) -> bool: return false

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "u_eat"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	await _food()
	await _toggles()
	await _rules()
	T.finish(get_tree(), "u_eat")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func eat(def_id: String, health: int, owner := 1) -> Prop:
	me.health = health
	var food := U.prop(w, def_id, Vector3(0, 0.3, -1.4), 0.0, false, owner)
	await wait(0.3)
	U.aim_at(w, me, Vector3(0, 0.05, 0), food.global_position)
	return food

func _food() -> void:
	var n := 0
	for id: String in Registry.prop_ids: if UseData.food(id) != UseData.NOT_FOOD and not id.begins_with(FactoryItems.CRATE_PREFIX): n += 1   # crates of bread and stew are eaten a portion at a time (r_farm)
	T.ok(n == 37, "37 food props (%d)" % n)
	var burger := await eat("kitchen_food_burger", 50)
	var v := w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v.get("label", "") == "Eat" and "+10 HP" in v.get("noun", ""), "the prompt says Eat and how much it heals (%s)" % [v.get("noun", "")])
	var pid := burger.pid
	U.press_e(w, me)
	T.ok(me.health == 60 and not w.props.props.has(pid), "a burger heals 10 and is gone (health %d)" % me.health)
	var cooked := await eat("kitchen_food_ingredient_burger_cooked", 50)
	U.press_e(w, me)
	T.ok(me.health == 75, "a cooked burger heals 25 (health %d)" % me.health)
	var trash := await eat("kitchen_food_ingredient_burger_trash", 50)
	U.press_e(w, me)
	T.ok(me.health == 50 and not w.props.props.has(trash.pid), "a burnt one is eaten but harmless in the sandbox (health %d)" % me.health)
	Config.args["sandbox_damage"] = "true"
	var trash2 := await eat("kitchen_food_ingredient_ham_trash", 50)
	U.press_e(w, me)
	Config.args.erase("sandbox_damage")
	T.ok(me.health == 45, "and costs 5 where damage is on (health %d)" % me.health)
	var full := await eat("kitchen_food_burger", 98)
	U.press_e(w, me)
	T.ok(me.health == 100, "health stops at 100")
	var dinner := await eat("kitchen_food_dinner", 40)
	var dpid := dinner.pid
	U.press_e(w, me)
	T.ok(w.props.props.has(dpid) and w.props.props[dpid].def_id == "kitchen_plate_dirty" and me.health == 65, "a plated dinner leaves a dirty plate (%s, health %d)" % [w.props.props[dpid].def_id if w.props.props.has(dpid) else "gone", me.health])
	w.props.remove(dpid)
	var plate := await eat("dungeon_plate_food_a", 40)
	var ppid := plate.pid
	U.press_e(w, me)
	T.ok(w.props.props.has(ppid) and w.props.props[ppid].def_id == "dungeon_plate" and me.health == 50, "a dungeon meal leaves the plate")
	w.props.remove(ppid)
	# not somebody else's
	var theirs := await eat("kitchen_food_burger", 50, 77)
	var stranger := U.fake(w, 3091, Vector3(0, 0.05, 0))
	stranger.health = 50
	U.aim_at(w, stranger, Vector3(0, 0.05, 0), theirs.global_position)
	var shown := w.verbs.verbs_of(theirs, stranger, 1.5)
	T.ok(shown.size() > 0 and shown[0].dim and shown[0].why == "Not yours", "somebody else's burger is not yours")
	U.press_e(w, stranger)
	T.ok(stranger.health == 50 and w.props.props.has(theirs.pid), "and stays where it is")
	U.drop_fake(w, 3091)
	w.props.remove(theirs.pid)

func _toggles() -> void:
	var candle := U.prop(w, "dungeon_candle", Vector3(0, 0.3, -1.4), 0.0, false)
	await wait(0.3)
	U.aim_at(w, me, Vector3(0, 0.05, 0), candle.global_position)
	var v := w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v.get("label", "") == "Light", "a candle offers Light")
	var pid := candle.pid
	U.press_e(w, me)
	T.ok(w.props.props[pid].def_id == "dungeon_candle_lit" and w.props.props[pid].pid == pid, "E lights it (the same prop)")
	v = w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v.get("label", "") == "Put out", "a lit one offers Put out")
	U.press_e(w, me)
	T.ok(w.props.props[pid].def_id == "dungeon_candle", "E puts it out")
	w.props.remove(pid)

func _rules() -> void:
	var old := w.mode
	var strict := NoVerbs.new(); strict.world = w; strict.id = "sandbox"
	w.mode = strict
	var burger := await eat("kitchen_food_burger", 50)
	U.press_e(w, me)
	T.ok(me.health == 50 and w.props.props.has(burger.pid), "a mode that forbids a verb stops it")
	w.mode = old
	strict.free()
	w.props.remove(burger.pid)
	# dead players cannot use anything
	var cand := await eat("kitchen_food_burger", 50)
	me.alive = false
	U.press_e(w, me)
	me.alive = true
	T.ok(w.props.props.has(cand.pid), "the dead eat nothing")
	w.props.remove(cand.pid)
