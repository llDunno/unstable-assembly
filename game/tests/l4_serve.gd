extends Node
## Keeps a listen host with AI access switched on for an external MCP client (tests/mcp_client.py). The token comes
## from the environment variable L4_TOKEN. Writes .l4_flags/serve_ready, flips an area when .l4_flags/flip appears
## (so the client can watch a tools/list_changed notification), and quits when .l4_flags/stop appears.
## Run with tests/l4_py.sh.
var _dir := ""

func _ready() -> void:
	_dir = ProjectSettings.globalize_path("res://").path_join("../.l4_flags/")
	DirAccess.make_dir_recursive_absolute(_dir)
	get_tree().create_timer(100.0).timeout.connect(func(): get_tree().quit(1))
	_go.call_deferred()

func _go() -> void:
	while not (Game.me() != null and Game.me().ready and Game.world != null and Game.world.players.local != null and Game.world.players.local.alive):
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(1.0).timeout
	var a := AiAccess.instance
	Config.set_setting("ai_token_hash", OS.get_environment("L4_TOKEN").sha256_text())
	a.set_port(int(Config.args.get("mcp-port", 31320)))
	a.set_area("build", true)
	a.set_on(true)
	while not a.listening(): await get_tree().create_timer(0.1).timeout
	var pos := Game.world.players.local.global_position
	var f := FileAccess.open(_dir + "serve_ready", FileAccess.WRITE)
	f.store_string("%f,%f,%f" % [pos.x, pos.y, pos.z]); f.close()
	var flipped := false
	while not FileAccess.file_exists(_dir + "stop"):
		if not flipped and FileAccess.file_exists(_dir + "flip"):
			flipped = true; a.set_area("chips", true)
		await get_tree().create_timer(0.1).timeout
	print("[l4] serve done")
	get_tree().quit(0)
