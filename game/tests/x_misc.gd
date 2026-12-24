extends Node
## Regression: names without invisible characters, hostile prop files do not abort loading, tonight's wins end with the hosting session.
## ./gd run -- --host --no-ui --map=meadow --mode=sandbox --no-save --port=28305 --test=res://tests/x_misc.gd
var fails := 0
func _check(ok: bool, what: String) -> void:
	print("[x] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[x] FAIL timeout"); get_tree().quit(1))
	_run()

func _run() -> void:
	while Game.world == null or Game.world.mode == null: await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(2.0).timeout
	_check(Game.clean_name("Ho\u200Bst") == "Host", "zero-width space is dropped from names")
	_check(Game.clean_name("\u202EBob\u202C") == "Bob", "bidi override is dropped from names")
	_check(Game.clean_name("Zoë Ünal") == "Zoë Ünal", "ordinary letters stay")
	var n0 := Game.world.props.props.size()
	Game.world.props.load_data([5, "x", {"t": "prop"}, {"t": "prop", "x": [1], "def": "kitchen_crate", "id": 3}, {"t": "prop", "x": [60, 20, 60, 0, 0, 0, 1], "def": "kitchen_crate", "id": 4}, {"t": "wires", "list": 7}])
	_check(Game.world.props.props.size() == n0 + 1, "a file with junk elements still loads the valid prop (%d -> %d)" % [n0, Game.world.props.props.size()])
	var s := Game.services
	s.records.add_round([["al1", 5, true], ["al2", 3, false]])
	_check(not s.records.tonight_for("al1", ["al1", "al2"]).is_empty(), "tonight has the round")
	var before: PackedByteArray = s.records.tonight_for("al1", ["al1", "al2"])
	Game.leave()
	await get_tree().create_timer(1.0).timeout
	Game.host_game("meadow", "sandbox", 28306)
	await get_tree().create_timer(2.0).timeout
	var after: PackedByteArray = Game.services.records.tonight_for("al1", ["al1", "al2"])
	_check(after != before and Game.services.records.tonight_for("al1", ["al1", "al2"]).get_string_from_utf8().find("[0,0]") >= 0, "tonight starts empty again after hosting again: " + after.get_string_from_utf8())
	print("[x] ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(fails)
