extends Node
## Wave 8, party: client of tests/pl2p_net.sh. --late joins after the switch. Votes for the day once (first client sees the vote), then waits for vault_row_day and checks what it
## built from the id alone: the day look, no floodlights (they exist only by night), the core light. Prints "[pl2p-c] OK" when it has seen it.
var _done := false
var _voted := false
var _night_seen := false

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 90))).timeout.connect(func(): _finish(false, "timeout, map %s" % Game.map_id))

func _finish(ok: bool, what: String) -> void:
	if _done: return
	_done = true
	print("[pl2p-c] ", "OK " if ok else "FAIL ", what)
	get_tree().quit(0 if ok else 1)

func _spots() -> int: return Game.world.find_children("*", "SpotLight3D", true, false).size()

func _physics_process(_dt: float) -> void:
	if _done or Game.world == null or Game.me() == null or Game.world.map == null: return
	var late := Config.args.has("late")
	if Game.map_id == "vault_row" and Game.world.map.id == "vault_row" and not _night_seen and Game.world.get_node_or_null("Gfx") != null:
		_night_seen = true
		# what a client builds from the id of the night: its look and the eight floodlights of the two vaults (a late joiner, a vote winner and a host all take this path)
		print("[pl2p-c] night built: look %s, %d spot lights, title %s" % [Game.world.map.sky().look, _spots(), UIKit.map_title(Game.map_id)])
		if str(Game.world.map.sky().look) != "night" or _spots() != (8 if Quality.level() > 0 else 0): _finish(false, "the night has the wrong number of floodlights (%d on quality %d)" % [_spots(), Quality.level()])
	var st := Game.mode_state
	if not _voted and st.has("vote") and not late and Game.world.mode is RoundMode:
		var ops: Array = (st.vote as Dictionary).options
		for i in ops.size(): if ops[i][0] == "vault_row_day":
			_voted = true; (Game.world.mode as RoundMode).client_vote(i); print("[pl2p-c] voted for option %d: %s" % [i, ops[i][2]])
	if Game.map_id == "vault_row_day" and Game.world.map.id == "vault_row_day" and Game.world.get_node_or_null("Gfx") != null and Game.world.mode is HeistMode:
		await get_tree().create_timer(1.0).timeout
		var glow := Game.world.find_children("CoreGlow*", "Node3D", true, false).size()
		var ok := str(Game.world.map.sky().look) == "clear_day" and _spots() == 0 and glow == 2 and (late or _night_seen)
		_finish(ok, "day built: look %s, %d spot lights, %d core glows, title %s%s" % [Game.world.map.sky().look, _spots(), glow, UIKit.map_title(Game.map_id), "" if late else ", the night was seen first"])
