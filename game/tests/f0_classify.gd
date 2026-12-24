extends Node
## Click answers that must not promise what the server refuses: a prop another player holds, the mass limit, tools a game
## mode forbids (also on empty air), and a punt inside the server's cooldown.
##   ./gd run -- --host --map=void --port=30120 --no-ui --no-save --test=res://tests/f0_classify.gd
const T := preload("res://tests/b_util.gd")
const O := ToolFeedback.Outcome

class NoTools extends GameMode:
	func can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return false

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "f0_classify"))
	await get_tree().process_frame
	var w := Game.world
	T.add_floor(w)
	T.player(1, Vector3.ZERO)
	var fb: ToolFeedback = w.tools.feedback
	var box := w.props.spawn("proto_box_c", Transform3D(Basis(), Vector3(0, 1.5, -4)), 1)
	var hit := {"kind": "prop", "ref": box.pid, "pos": box.global_position, "dist": 4.0}
	var air := {}
	T.ok(fb.classify("physgun", "primary", hit) == O.HIT, "free prop: physgun click is a hit")
	T.ok(fb.classify("gravgun", "secondary", hit) == O.HIT, "free prop: gravity gun grab is a hit")
	box.held_by = 77
	T.ok(fb.classify("physgun", "primary", hit) == O.DENIED, "prop held by another player: physgun grab is denied at once")
	T.ok(fb.classify("gravgun", "secondary", hit) == O.DENIED, "prop held by another player: gravity gun grab is denied at once")
	T.ok(fb.classify("gravgun", "primary", hit) == O.HIT, "punting a held prop is still allowed by the server")
	box.held_by = 1
	T.ok(fb.classify("physgun", "primary", hit) == O.HIT, "own hold is not 'taken'")
	box.held_by = 0
	var heavy := w.props.spawn("dungeon_wall_shelves", Transform3D(Basis(), Vector3(4, 1.5, -4)), 1)
	heavy.mass = 5000.0
	var hh := {"kind": "prop", "ref": heavy.pid, "pos": heavy.global_position, "dist": 4.0}
	T.ok(fb.classify("physgun", "primary", hh) == O.DENIED, "5000 kg prop: denied (above the 3000 kg limit)")
	# a mode that forbids tools: empty air answers as refused, not as 'nothing there'
	var old := w.mode
	T.ok(fb.classify("physgun", "primary", air) == O.NONE, "sandbox: a click on air is 'nothing there'")
	var m := NoTools.new(); w.mode = m
	for tool in ["physgun", "gravgun", "weld", "remover", "paint", "thruster"]:
		T.ok(fb.classify(tool, "primary", air) == O.DENIED, "mode forbids %s: a click on air is denied" % tool)
		T.ok(fb.classify(tool, "primary", hit) == O.DENIED, "mode forbids %s: a click on a prop is denied" % tool)
	w.mode = old
	m.free()
	# punt cooldown: the second punt inside 400 ms shows no hit cue
	var h2 := {"kind": "prop", "ref": box.pid, "pos": box.global_position, "dist": 3.0}
	var a := fb.react("gravgun", "primary", h2, null, Vector3.ZERO, Vector3.FORWARD)
	var b := fb.react("gravgun", "primary", h2, null, Vector3.ZERO, Vector3.FORWARD)
	T.ok(a == O.HIT and b == O.NONE, "punt spam: first %d, second inside the cooldown %d" % [a, b])
	while Time.get_ticks_msec() < fb._punt_until + 20: await get_tree().process_frame
	var c := fb.react("gravgun", "primary", h2, null, Vector3.ZERO, Vector3.FORWARD)
	T.ok(c == O.HIT, "punt cue returns after the cooldown (outcome %d, until %d, now %d)" % [c, fb._punt_until, Time.get_ticks_msec()])
	T.finish(get_tree(), "f0_classify")
