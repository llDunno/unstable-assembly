extends Node
## Writing on things (DEPTH 242): a gravestone, a plaque, a book and a menu hold 120 characters; the owner writes, a stranger only reads;
## the host's rule switches writing off; the text is on the stone for everybody, saved with the prop and cleaned of markup.
## ./gd run -- --host --map=void --port=32906 --no-ui --no-save --test=res://tests/g1_text.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g1_text"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	var kinds := {"halloween_gravestone": "front", "halloween_plaque": "top", "furniture_book_set": "page", "furniture_book_single": "page", "kitchen_menu": "page", "halloween_grave_a": "front", "halloween_grave_a_destroyed": "", "halloween_floor_dirt_grave": "", "halloween_plaque_candles": "", "kitchen_plate": "", "dungeon_key": ""}
	var bad := []
	for id: String in kinds: if PropText.kind_of(id) != kinds[id]: bad.append(id)
	T.ok(bad.is_empty(), "the writable props are the book, menu, plaque and gravestone kinds %s" % [bad])
	var stone := U.prop(w, "halloween_gravestone", Vector3(0, 0.6, -3), 0.0)
	var book := U.prop(w, "furniture_book_set", Vector3(3, 0.2, -3), 0.0)
	await wait(0.4)
	U.aim_at(w, me, Vector3(0, 0.05, 0), stone.global_position)
	var verb := w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(verb.get("label", "") == "Write" and verb.get("noun", "") != "", "the prompt says Write on a gravestone of yours (%s)" % [verb.get("label", "")])
	U.press_e(w, me)
	await wait(0.2)
	var panel := w.verbs.text.panel
	T.ok(panel.visible and panel._can and panel.pid == stone.pid, "E opens the panel with the right to write")
	Net.to_server(PropText.SET, [stone.pid, "Here lies [b]Bob[/b]. He tried <fire>."])
	await wait(0.2)
	var shown: String = w.verbs.text.texts.get(stone.pid, "")
	T.ok(shown == "Here lies bBob/b. He tried fire.", "the text is cleaned of markup (%s)" % shown)
	var label: Label3D = stone.get_node_or_null("Writing")
	T.ok(label != null and label.text == shown and label.position.z > stone.size.z * 0.49, "and stands on the front of the stone")
	var long := "x".repeat(300)
	Net.to_server(PropText.SET, [book.pid, long])
	await wait(0.2)
	T.ok(str(w.verbs.text.texts.get(book.pid, "")).length() == 120, "a book keeps 120 characters")
	T.ok(book.get_node_or_null("Writing") == null, "and shows nothing on its cover")
	# a stranger reads but cannot write
	var p2 := U.fake(w, 3060, Vector3(0.5, 0.05, 0))
	U.aim_at(w, p2, Vector3(0.5, 0.05, 0), stone.global_position)
	w.props.give_to(stone, 1)
	var before: String = w.verbs.text.texts[stone.pid]
	w.verbs.text._sv_set(3060, [stone.pid, "my name was here"])
	T.ok(w.verbs.text.texts[stone.pid] == before, "a stranger cannot change it")
	var h2 := w.aim(w.players.eye(p2), w.players.look(p2), 7.0, Layers.WORLD | Layers.PROPS)
	var list := w.verbs.verbs_of(stone, p2, float(h2.get("dist", 2.0)))
	T.ok(list.size() > 0 and list[0].verb == "write" and list[0].label == "Read", "his prompt says Read")
	# the host switches writing off
	Config.set_rule("writing", false)
	Net.to_server(PropText.SET, [stone.pid, "after the switch"])
	await wait(0.2)
	T.ok(w.verbs.text.texts[stone.pid] == before, "with the rule writing off nothing can be written (%s)" % str(Config.rule("writing")))
	Config.set_rule("writing", true)
	Net.to_server(PropText.SET, [stone.pid, ""])
	await wait(0.2)
	T.ok(not w.verbs.text.texts.has(stone.pid) and stone.get_node_or_null("Writing") == null, "an empty text takes it off the stone")
	# saved with the prop
	w.verbs.text.set_text(book.pid, "page one")
	var saved := w.verbs.prop_save(book.pid)
	T.ok(saved.get("text", "") == "page one", "a save keeps the text")
	var book2 := U.prop(w, "furniture_book_single", Vector3(6, 0.2, -3), 0.0)
	w.verbs.prop_load(book2.pid, saved)
	T.ok(w.verbs.text.texts.get(book2.pid, "") == "page one", "and a load puts it back")
	w.props.remove(book2.pid)
	T.ok(not w.verbs.text.texts.has(book2.pid), "a removed prop forgets its text")
	U.drop_fake(w, 3060)
	T.finish(get_tree(), "g1_text")
