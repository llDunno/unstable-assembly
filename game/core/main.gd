extends Node
## Boot. Options after "--":
##   --server            dedicated server (reads server.cfg next to the program, or --config=path)
##   --connect=ip:port   join straight away        --host  start a listen server straight away
##   --map= --mode= --port= --name= --no-ui  --test=res://tests/x.gd (adds that script as a node)
##   --master            run the server-list service instead of a game
##   --relay             run the join-code relay (rendezvous and fallback relay, see relay/README.md) instead of a game
##   --connect-code=K7Q-M4D[@relay:port]   join by relay code straight away
##   --no-vsync          never wait for the screen (pictures on the invisible desktop of ./gd shot: with VSync a frame takes 260 ms there)
##   --safe-graphics     the lightest graphics for this run (the "safe graphics" start of the packages adds --rendering-method gl_compatibility before the --)
##   --no-gfx-check --no-first-run --no-start-guard --start-guard   switches of the first-run graphics check, the first launch into the Yard and the start counter (tests)
func _ready() -> void:
	var a := Config.args
	if a.has("mcp-bridge"):
		add_child(McpBridge.new()); return
	if a.has("master"):
		add_child(load("res://connect/master_server.gd").new()); return
	if a.has("relay"):
		add_child(RelayServer.new()); return
	if a.has("no-vsync"): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if not Config.is_dedicated():
		if StartGuard.begin(): get_viewport().msaa_3d = Viewport.MSAA_DISABLED   # safe graphics: no anti-aliasing either
		add_child(StartGuard.new())   # counts the start as finished once frames have been drawn for a few seconds
	var test: Node = null
	if a.has("test"):
		test = load(a.test).new(); test.name = "Test"
	if Config.is_dedicated():
		Engine.max_fps = 60
		var port: int = Config.sv("port", Config.DEFAULT_PORT)
		var err := Game.host_game(Config.sv("map", "meadow"), Config.sv("mode", "sandbox"), port, Config.sv("max_players", 16))
		if err != OK:
			printerr("[server] cannot listen on UDP %d: %s" % [port, error_string(err)]); get_tree().quit(1); return
		print("[server] listening on UDP ", port)
	else:
		if not a.has("no-ui"): add_child(load("res://ui/ui_root.gd").new())
		if a.has("connect"):
			var c := str(a.connect).split(":")
			var port := int(c[1]) if c.size() > 1 else Config.DEFAULT_PORT
			var ui := get_tree().get_first_node_in_group("ui_root")
			if ui != null: ui.connect_to(c[0], port, "", str(a.get("password", "")))   # the loading screen and the plain reasons of ui/join_error.gd
			else: Game.join_game(c[0], port, str(a.get("password", "")))
		elif a.has("connect-code"):
			var j := RelayProto.parse_join(str(a["connect-code"]))
			if j.is_empty(): printerr("[join] not a join code: ", a["connect-code"])
			else: Game.services.join_with_code(j.code, j.relay, str(a.get("password", "")))
		elif a.has("host"):
			var err := Game.host_game(a.get("map", "meadow"), a.get("mode", "sandbox"), int(a.get("port", Config.DEFAULT_PORT)))
			if err != OK: printerr("[host] ", error_string(err))
	if test: add_child(test)
