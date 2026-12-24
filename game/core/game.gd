extends Node
## Autoload "Game": session state, handshake, players, map and mode changes, hotbar.
signal session_started                 ## world exists (a client may still be receiving chunks)
signal session_changing               ## a map or round change is about to freeze the frame while the new world is built
signal session_ready                   ## the local player is in the game
signal session_ended(reason: String)   ## back to the menu
signal player_added(p: PlayerInfo)
signal player_changed(p: PlayerInfo)
signal player_removed(p: PlayerInfo)
signal mode_state_changed(state: Dictionary)
signal announced(text: String, color: Color, seconds: float)
signal hotbar_changed
signal selected_changed(slot: int)
signal loading_progress(f: float)      ## emitted by VoxelWorld on clients while chunks arrive, 0..1

var players := {}          ## peer id -> PlayerInfo
var world: World
var mode_state := {}
var map_id := "meadow"
var mode_id := "sandbox"
var server_name := "Unstable Assembly server"
var max_players := 16
var password := ""         ## of the running listen server
var hotbar: Array = ["", "", "", "", "", "", "", "", ""]
var selected := 0
var services: Services
var share: ShareHub          ## item sharing and the store (share/)
var loading_up := false     ## a loading screen is up (ui/loading_screen.gd): block and column jobs then run as high priority, so they may use every worker thread, not the 30 percent low-priority share (1 thread of 4)
var _changing := false
var _hello := []
var _dial := ""                ## host:port this client dialled, signed into the handshake
var _challenges := {}           ## server: peer -> the 32 random bytes it must sign
var test_tamper := ""           ## tests only: "sig" breaks the signature, "addr:<host:port>" signs another address
var _connect_time := {}
var _slow := 0.0
var _pulse := 0.0

func _ready() -> void:
	InputSetup.apply()
	if Config.args.has("mcp-bridge"): return   # the stdio relay needs nothing of the game
	if not Config.is_dedicated(): Identity.start()
	Net.peer_connected.connect(_on_peer_connected)
	Net.peer_left.connect(_on_peer_left)
	Net.on_client(Proto.CHALLENGE, _cl_challenge)
	Net.connect_failed.connect(func(r): leave(r))
	Net.disconnected.connect(func(r): leave(r))
	Net.on_server(Proto.HELLO, _sv_hello, [Proto.I, Proto.I, Proto.S, Proto.I, Proto.S, Proto.S, Proto.BYTES, Proto.S], 2, false)
	Net.on_server(Proto.WORLD_READY, _sv_world_ready, [Proto.I], 2, false)
	Net.on_client(Proto.WELCOME, _cl_welcome)
	Net.on_client(Proto.KICK, func(d): Net.last_kick = d[0])
	Net.on_client(Proto.PLAYER_INFO, _cl_info)
	Net.on_client(Proto.PLAYER_LEAVE, func(d): _drop(d[0]))
	Net.on_client(Proto.SESSION, _cl_session)
	Net.on_client(Proto.SYNC_DONE, func(_d): session_synced = true; session_ready.emit())
	Net.on_client(Proto.MODE_STATE, _cl_mode_state)
	Config.rule_changed.connect(func(k: String): if k == "bhop" and Net.is_server() and world != null and world.mode != null: world.mode.push_state())
	Net.on_client(Proto.ANNOUNCE, func(d): announced.emit(d[0], d[1], d[2]))
	Net.on_client(Proto.LOADOUT, _cl_loadout)
	services = Services.new(); services.name = "Services"; add_child(services)
	share = ShareHub.new(); add_child(share)
	add_child(AiServer.new())   # L4: AI access policy, journal and undo (server side)
	if not Config.is_dedicated(): add_child(AiAccess.new())   # L4: the local MCP server of this player

func _exit_tree() -> void: Identity.shutdown()

func me() -> PlayerInfo: return players.get(Net.my_id())
func is_ready(id: int) -> bool: return players.has(id) and players[id].ready
func player_name() -> String: return Config.args.get("name", Config.setting("name", "Player%d" % (OS.get_process_id() % 1000)))

## Zero-width, bidi-control and other invisible format characters let two players look identical or flip the text.
static func _lookalike_mark(u: int) -> bool:
	return u == 0xAD or u == 0x34F or u == 0x61C or (u >= 0x200B and u <= 0x200F) or (u >= 0x202A and u <= 0x202E) or (u >= 0x2060 and u <= 0x206F) \
		or u == 0xFEFF or (u >= 0xFFF9 and u <= 0xFFFB) or (u >= 0x7F and u <= 0x9F) or (u >= 0xE0000 and u <= 0xE007F)

## True when `name` equals a player's name ignoring case (the way /trust, /kick and the tab list match names).
func name_taken(name_: String) -> bool:
	var l := name_.to_lower()
	return players.values().any(func(o: PlayerInfo) -> bool: return o.name.to_lower() == l)

func clean_name(s: String) -> String:
	var out := ""
	for c in s:
		var u := c.unicode_at(0)
		if u < 32 or c in "[]<>" or _lookalike_mark(u): continue
		out += c
	out = out.strip_edges().substr(0, 16).strip_edges()
	return out if out.length() >= 2 else "Player"

# --- starting and leaving ---------------------------------------------------
func host_game(map: String, mode: String, port := 24565, players_max := 16, pass_word := "") -> Error:
	leave("", false)
	max_players = players_max
	var err := Net.host(port, max_players)
	if err != OK: return err
	server_name = Config.sv("name", server_name) if Net.is_dedicated() else player_name() + "'s game"
	password = Config.sv("password", "") if Net.is_dedicated() else pass_word
	if not Net.is_dedicated():
		var p := PlayerInfo.new(); p.id = 1; p.name = clean_name(player_name()); p.admin = true
		Identity.ensure_sync()
		p.uid = Identity.uid(); p.alias = services.alias_for(p.uid)
		p.skin = clampi(int(Config.setting("skin", 0)), 0, PlayerInfo.SKINS.size() - 1)
		players[1] = p; player_added.emit(p)
	change_session(map, mode)
	return OK

## `local_port` and `dial` are for joins by relay code: the UDP port to use and the name to sign into the handshake instead of ip:port.
func join_game(ip: String, port: int, pass_word := "", local_port := 0, dial := "") -> Error:
	leave("", false)
	_hello = [Proto.VERSION + int(Config.args.get("test-proto-shift", 0)), Registry.catalog_hash() + int(Config.args.get("test-catalog-shift", 0)), player_name(), int(Config.setting("skin", 0)), pass_word]   # the shifts are for tests: pretend to be another version
	_dial = dial if dial != "" else Identity.dial_string(ip, port)
	return Net.join(ip, port, local_port)

func leave(reason := "", notify := true) -> void:
	var was := Net.active or world != null
	if world and Net.is_server(): services.session_closing(true)
	Net.close()
	ScriptUiView.forget_hides()
	_free_world(); players.clear(); mode_state = {}; PMsg.hop_on = false; _connect_time.clear()
	if notify and (was or reason != ""): session_ended.emit(reason)

func _free_world() -> void:
	if world:
		var w := world
		world = null
		remove_child(w); w.queue_free()

## Like change_session, but first lets the UI draw its loading screen: building the world freezes the frame for a second or two.
## Use it (deferred) for changes inside a running game; change_session itself stays synchronous for hosting and tests.
func switch_session(map: String, mode: String) -> void:
	if world != null and not Net.is_dedicated() and not _changing:
		session_changing.emit()
		await get_tree().process_frame
		await get_tree().process_frame
	change_session(map, mode)

## Server: load a map and mode. Everyone connected follows.
func change_session(map: String, mode: String) -> void:
	if _changing: return
	_changing = true
	if world: services.session_closing()
	map_id = map if Registry.MAPS.has(map) or map == "void" else "meadow"
	mode_id = mode if Registry.MODES.has(mode) or CartLibrary.is_cart_mode(mode) else "sandbox"
	Net.clear_live(); _free_world()
	for p: PlayerInfo in players.values():
		p.ready = false; p.alive = false; p.team = 0; p.score = 0; p.kills = 0; p.deaths = 0; p.health = 100
		p.disguise = ""; p.noclip = false; p.vehicle = 0; p.seat = 0; p.meta = {}
	_session += 1; world_serial += 1
	world = World.new(); world.name = "World"; world.session = _session; add_child(world)
	world.setup(map_id, mode_id, int(Config.sv("seed", randi() % 100000)))
	for id in players: if id != 1: Net.send(id, Proto.SESSION, [map_id, mode_id, _session])
	_changing = false
	print("[game] session map=%s mode=%s" % [map_id, mode_id])
	session_started.emit()
	if players.has(1): _enter(players[1])

var _session := 0
var world_serial := 0   ## How many worlds this game has built since it started, on a client too (a server that restarts counts from 1 again, this does not); what an unsent chip draft belongs to
## Client: the server has sent everything for the current world (SYNC_DONE). Player.ready alone is stale after a round change.
var session_synced := false

## 1 for the first world this process loaded, then counting up with every map or mode change.
func session_number() -> int: return _session

# --- server handshake --------------------------------------------------------
## What a client with network version `theirs` is told; ui/join_error.gd keys on the first words and the word "older".
static func version_text(theirs: int) -> String:
	if theirs < Proto.VERSION: return "Game version mismatch: your game (network version %d) is older than the server (%d). Update your game." % [theirs, Proto.VERSION]
	return "Game version mismatch: the server (network version %d) is older than your game (%d). Ask the host to update the server." % [Proto.VERSION, theirs]

func _sv_hello(peer: int, d: Array) -> void:
	if players.has(peer): return
	if d[0] != Proto.VERSION: Net.kick(peer, version_text(d[0])); return
	if d[1] != Registry.catalog_hash(): Net.kick(peer, "Game content mismatch: your game and the server have different content (the same network version %d). Both need the same build." % Proto.VERSION); return
	var wait := services.guard.locked_for(AuthGuard.keys_for("join", peer))
	if wait > 0.0: Net.kick(peer, "Too many wrong passwords. Try again in %d minutes" % ceili(wait / 60.0)); return
	if players.size() >= max_players: Net.kick(peer, "Server is full"); return
	var challenge: PackedByteArray = _challenges.get(peer, PackedByteArray())
	_challenges.erase(peer)
	if challenge.is_empty() or not Identity.verify(d[5], d[6], challenge, d[7], Proto.VERSION):
		Net.kick(peer, "Identity check failed"); return
	var uid := Identity.uid_of(d[5])
	var keys := AuthGuard.keys_for("join", peer, uid)
	if password != "":
		if services.guard.locked_for(keys) > 0.0: Net.kick(peer, "Too many wrong passwords. Try again later"); return
		if d[4] != password:
			services.guard.fail(keys)
			Net.kick(peer, "Wrong password"); return
		services.guard.succeed(keys)
	var banned := services.refuse_reason(peer, uid)
	if banned != "": Net.kick(peer, banned); return
	var p := PlayerInfo.new()
	p.bound = services.is_own_address(d[7])
	if not p.bound: print("[auth] %s dialled %s, which is not one of this server's addresses: identity is unbound (no stored trust, no admin)" % [d[2], d[7]])
	p.id = peer; p.uid = uid; p.alias = services.alias_for(uid); p.skin = clampi(d[3], 0, PlayerInfo.SKINS.size() - 1)
	var base := clean_name(d[2]); p.name = base
	var n := 2
	while name_taken(p.name):
		p.name = "%s (%d)" % [base.substr(0, 12), n]; n += 1
	players[peer] = p
	Net.send(peer, Proto.WELCOME, [server_name, max_players, players.values().map(func(x): return x.to_net()), map_id, mode_id, _session])
	print("[game] %s joined (%d/%d)" % [p.name, players.size(), max_players])
	player_added.emit(p); push_info(p)

func _on_peer_connected(id: int) -> void:
	_connect_time[id] = Time.get_ticks_msec()
	var c := Crypto.new().generate_random_bytes(Identity.CHALLENGE_BYTES)
	_challenges[id] = c
	Net.send(id, Proto.CHALLENGE, [c])

## Client: sign what the server sent together with the address we dialled, then introduce ourselves.
func _cl_challenge(d: Array) -> void:
	if Net.is_server() or d.size() != 1 or not d[0] is PackedByteArray or d[0].size() != Identity.CHALLENGE_BYTES: return
	await Identity.wait_ready(get_tree())
	if not Net.active: return
	var dial := _dial
	if test_tamper.begins_with("addr:"): dial = test_tamper.substr(5)
	var sig := Identity.sign(d[0], dial, Proto.VERSION)
	if test_tamper == "sig": sig[0] ^= 0xff
	Net.to_server(Proto.HELLO, _hello + [Identity.public_pem(), sig, dial])

func _sv_world_ready(peer: int, d: Array) -> void:
	var p: PlayerInfo = players.get(peer)
	if p == null or p.ready or world == null or d[0] != _session or peer in Net.peers(): return
	var w := world
	Net.set_live(peer, true)
	await w.voxels.sync_to(peer)      # returns once every chunk was acknowledged
	if world != w or players.get(peer) != p: return
	w.forge.sync_to(peer); w.props.sync_to(peer); w.constraints.sync_to(peer); w.players.sync_to(peer)
	w.sim.sync_to(peer); w.debris.sync_to(peer); w.matter.sync_to(peer); w.verbs.sync_to(peer); w.ping.sync_to(peer); w.factory.sync_to(peer)
	_enter(p)

func _enter(p: PlayerInfo) -> void:
	p.ready = true
	world.mode.on_player_join(p)
	for o: PlayerInfo in players.values(): Net.send(p.id, Proto.PLAYER_INFO, o.to_net())
	push_info(p)
	Net.send(p.id, Proto.MODE_STATE, [hop_stamp(world.mode.state())])
	Net.send(p.id, Proto.SYNC_DONE)
	world.players.spawn(p)
	services.send_standing(p)

func _on_peer_left(id: int) -> void:
	_connect_time.erase(id); _challenges.erase(id)
	var p: PlayerInfo = players.get(id)
	if p == null: return
	if world:
		world.tools.player_left(id); world.vehicles.player_left(id); world.logic.player_left(id); world.items.player_left(id); world.players.despawn(id); world.props.player_left(id)
		world.sim.player_left(id); world.debris.player_left(id); world.matter.player_left(id); world.verbs.player_left(id); world.ping.player_left(id); world.factory.player_left(id)
	print("[game] %s left" % p.name)
	_drop(id)
	Net.broadcast(Proto.PLAYER_LEAVE, [id])
	if world and p.ready: world.mode.on_player_leave(p)

func _drop(id: int) -> void:
	var p: PlayerInfo = players.get(id)
	if p: players.erase(id); player_removed.emit(p)

func _process(dt: float) -> void:
	if not Net.is_server(): return
	_pulse += dt
	if _pulse >= Proto.PULSE_EVERY:
		_pulse = 0.0
		for peer in multiplayer.get_peers(): Net.send(peer, Proto.PULSE, [], Proto.CH_SNAP)   # clients show "connection lost" when these stop (ui/link_banner.gd)
	_slow += dt
	if _slow < 2.0: return
	_slow = 0.0
	for id in _connect_time.keys():
		if players.has(id): _connect_time.erase(id)
		elif Time.get_ticks_msec() - _connect_time[id] > 10000:
			_connect_time.erase(id); Net.kick(id, "Handshake timed out")
	for p: PlayerInfo in players.values():
		var pg := Net.ping_of(p.id)
		if absi(pg - p.ping) > 5: p.ping = pg; push_info(p)

# --- server helpers -----------------------------------------------------------
func push_info(p: PlayerInfo) -> void:
	Net.broadcast(Proto.PLAYER_INFO, p.to_net())
	if Net.is_dedicated(): player_changed.emit(p)

func set_team(p: PlayerInfo, team: int) -> void:
	p.team = team; push_info(p)

## Adds the hop rule (host rule `bhop`) to a mode state: the clients' controllers and the server's movement check both read PMsg.hop_on.
func hop_stamp(s: Dictionary) -> Dictionary:
	var on := bool(Config.rule("bhop"))
	PMsg.hop_on = on; s["hop"] = on
	return s

func push_mode_state(s: Dictionary) -> void:
	hop_stamp(s)
	mode_state = s
	Net.broadcast(Proto.MODE_STATE, [s])

## Big centre-screen message. peer 0 = everyone.
func announce(text: String, color := Color.WHITE, seconds := 3.0, peer := 0) -> void:
	if peer == 0: Net.broadcast(Proto.ANNOUNCE, [text, color, seconds])
	else: Net.send(peer, Proto.ANNOUNCE, [text, color, seconds])

func set_loadout(p: PlayerInfo, items: Array) -> void:
	if Net.is_server():   # the server remembers which weapons it handed out: modes without ammo only accept those
		var names: Array = []
		for it: Variant in items:
			if str(it).begins_with("weapon:"): names.append(str(it).substr(7))
		p.meta["loadout_w"] = names
	Net.send(p.id, Proto.LOADOUT, [items])

# --- client --------------------------------------------------------------------
func _cl_welcome(d: Array) -> void:
	if Net.is_server(): return
	server_name = d[0]; max_players = d[1]
	players.clear()
	for a in d[2]: _cl_info(a)
	_cl_session([d[3], d[4], d[5]])

func _cl_session(d: Array) -> void:
	if Net.is_server(): return
	session_synced = false
	if world != null and not Net.is_dedicated():   # let the loading screen be drawn before the freeze of building the next world
		session_changing.emit()
		await get_tree().process_frame
		await get_tree().process_frame
	map_id = d[0]; mode_id = d[1]
	_free_world()
	world_serial += 1
	world = World.new(); world.name = "World"; world.session = d[2]; add_child(world)
	world.setup(map_id, mode_id, 0)
	session_started.emit()
	Net.to_server(Proto.WORLD_READY, [d[2]])

func _cl_info(a: Array) -> void:
	var p: PlayerInfo = players.get(a[0])
	if Net.is_server():
		if p: player_changed.emit(p)
	elif p == null:
		p = PlayerInfo.new(); p.from_net(a); players[p.id] = p; player_added.emit(p)
	else:
		p.from_net(a); player_changed.emit(p)

func _cl_mode_state(d: Array) -> void:
	mode_state = d[0]
	PMsg.hop_on = bool(mode_state.get("hop", false))
	if world:
		if not Net.is_server():
			world.mode.phase = mode_state.phase; world.mode.time_left = mode_state.time
			world.mode.team_scores = mode_state.teams
		world.mode.client_state(mode_state)
	mode_state_changed.emit(mode_state)

func _cl_loadout(d: Array) -> void:
	for i in 9: hotbar[i] = d[0][i] if i < d[0].size() else ""
	hotbar_changed.emit(); select(selected)

# --- hotbar (client) --------------------------------------------------------------
func select(slot: int) -> void:
	selected = posmod(slot, 9); selected_changed.emit(selected)

func set_slot(slot: int, new_item: String) -> void:
	hotbar[slot] = new_item; hotbar_changed.emit()
	if slot == selected: selected_changed.emit(slot)

func item() -> String: return hotbar[selected]
