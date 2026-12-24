extends Node
## V3 client for the real-network tests (tests/v3_net.sh, v3_listen.sh): joins, follows every session change, prints each new
## state of the round variant it receives ("[v3c] rv ..."), builds the real RvClient panels (no window) and answers the
## server's requests: --pick=<n> picks a layout when it is last, --listen=1 uses the listening tool when it is a seeker.
var _last := ""
var _t := 0.0
var _picked_for := -1
var _was_in := false
var _hill_y := -999.0

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 240))).timeout.connect(func(): print("[v3c] limit"); get_tree().quit(0))
	Game.mode_state_changed.connect(_on_state)
	Net.on_client(RoundVariants.LISTEN_REPLY, func(d: Array): print("[v3c] listen band=%d vertical=%d metres=%.1f" % [d[0], d[1], d[2]]))

func _on_state(s: Dictionary) -> void:
	var rv: Dictionary = s.get("rv", {})
	var line := "%s|%s|%s|on=%s|chip=%s|phase=%d" % [Game.mode_id, rv.get("key", "-"), rv.get("name", "-"), rv.get("on", "-"), rv.get("chip", ""), int(s.get("phase", -1))]
	if line != _last:
		_last = line
		print("[v3c] rv ", line, " rules=", (rv.get("rules", []) as Array).size(), " x=", str(rv.get("x", {})).substr(0, 160))

func _physics_process(dt: float) -> void:
	_t += dt
	if _was_in and not Net.active:
		print("[v3c] server gone"); get_tree().quit(0); return
	if Net.active and Game.world != null: _was_in = true
	var s := Game.mode_state
	var rv: Dictionary = s.get("rv", {})
	if rv.is_empty(): return
	if rv.get("key", "") == "hill" and Game.world != null and Game.world.mode is KingHill:
		var zy: float = (Game.world.mode as KingHill)._c.get("zone", Vector3.ZERO).y
		if not is_equal_approx(zy, _hill_y):
			print("[v3c] hill zone y %.1f -> %.1f (layers %d)" % [_hill_y, zy, int(rv.get("x", {}).get("layers", -1))])
			_hill_y = zy
	var x: Dictionary = rv.get("x", {})
	if Config.args.has("pick") and x.get("picker", 0) == Net.my_id() and _picked_for != int(x.get("pick_round", -1)):
		_picked_for = int(x.get("pick_round", -1))
		Net.to_server(RoundVariants.PICK, [int(Config.args.pick)])
		print("[v3c] picked layout ", Config.args.pick)
	if Config.args.has("listen") and int(fmod(_t, 2.0) * 10) == 0 and Game.me() != null and Game.me().team == 2 and int(s.get("phase", 0)) == GameMode.Phase.PLAY:
		Net.to_server(RoundVariants.LISTEN, [])
