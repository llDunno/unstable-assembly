extends Node
## B1 on the joining path: how long a client stays behind the loading screen (Game.loading_up) and until its world is fully meshed.
## Start a server, then the client (each headless; the client must not use --no-ui, the loading screen is part of it):
##   ./gd run -- --server --port=35046 --map=town --mode=sandbox --no-save
##   ./gd run -- --connect=127.0.0.1:35046 --test=res://tests/wp_join.gd
## To imitate a 4-thread PC write  [threading]\nworker_pool/max_threads=4  into user://ovr.cfg (the APPDATA folder of the run) first.
var _up := -1
var _done := -1

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 100.0))).timeout.connect(func() -> void: print("[wp_join] FAIL timeout (loading_up %s, world %s)" % [Game.loading_up, Game.world != null]); get_tree().quit(1))

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	if _up < 0:
		if Game.loading_up: _up = now
		return
	if _done < 0 and not Game.loading_up and Game.world != null and Game.world.players.local != null:
		_done = now
		print("[wp_join] processors %d | loading screen was up %d ms" % [OS.get_processor_count(), _done - _up])
	if _done >= 0 and Game.world.voxels.is_idle():
		print("[wp_join] world fully meshed %d ms after the loading screen went (%d ms after it came) | PASS" % [now - _done, now - _up])
		get_tree().quit(0)
