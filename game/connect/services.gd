class_name Services
extends Node
## OWNER D. Lives for the whole program under Game: chat, admin commands, bans, LAN beacon, UPnP,
## master-server announcements, world saves and autosave.
signal chat_received(from_name: String, text: String, color: Color)  ## from_name "" = system line
signal join_info_changed                                             ## join code or its note changed
signal chat_state_changed(on: bool)                                  ## the host switched chat on or off
signal vote_state_changed(target: int, yes: int, needed: int)       ## running vote kick (target 0 = none)
signal chips_prompt(lines: Array)                                    ## admin client: show the approval prompt
signal relay_join_status(text: String)                              ## joining by relay code: what is happening now
signal relay_join_failed(text: String)                              ## joining by relay code did not work
signal world_kept(text: String)                                     ## a quick world was saved for the first time: its name and the limit (ui/ui_root.gd shows it)

const CHAT_SEND := 120   ## client -> server [text]
const CHAT_MSG := 121    ## server -> client [from_name, text, color]
const CHIPS_PROMPT := 241   ## server -> admin client [lines]: chips from a save made elsewhere wait for approval
const CHIPS_REPLY := 242    ## admin client -> server [approve]
const CHAT_STATE := 243    ## server -> client [chat is on]
const VOTE_STATE := 244    ## server -> client [target peer or 0, yes votes, needed]
const RECORDS := 245       ## server -> client [json bytes] records of this map
const PERF := 246          ## server -> client [category, value] what you achieved this round
const TONIGHT := 247       ## server -> client [json bytes] head-to-head wins this session
const MAX_CHAT := 200
const SYSTEM := Color(0.72, 0.78, 0.9)
const ERROR := Color(1.0, 0.45, 0.45)
const GOOD := Color(0.5, 1.0, 0.6)
const PUBLIC_COMMANDS := {"help": "/help  list commands", "players": "/players  who is online", "admin": "/admin <password>  become an admin",
	"votekick": "/votekick <player>  start or join a vote to kick (3+ players)", "report": "/report <player> [reason]  note it in the server log",
	"propose": "/propose <twist>  put a rule change on the next ballot",
	"ai": "/ai status  AI access on this server (admins: off|trusted|all|allow|deny|log)"}
const ADMIN_COMMANDS := {
	"kick": "/kick <player>", "ban": "/ban <player>  (by identity and IP)", "unban": "/unban <player or ip>", "map": "/map <map> [mode]",
	"mode": "/mode <mode>", "cleanup": "/cleanup  remove all props", "restart": "/restart  reload this map",
	"save": "/save <name>  save this world", "load": "/load <name>  restart with a saved world",
	"rule": "/rule [name] [off|contained|on|default]  what fire, water, sand and thrown props may do; bhop on|off is hop speed",
	"approvechips": "/approvechips  run the chips that came with a loaded world", "chat": "/chat on|off  switch player chat",
	"night": "/night [stop]  start a challenge night of six rounds", "awards": "/awards  contraption awards and the best-build vote (Sandbox)",
	"gm": "/gm <player|off>  hand the Game Master seat to a player", "ballot": "/ballot  open a rule ballot now",
	"mutator": "/mutator <twist|none>  set the twist of the next round (now <twist>: add it at once)", "option": "/option <key> <value>  change a mode option",
	"freeze": "/freeze  pause fire, water and falling blocks and sleep every prop; again to resume",
	"hour": G2Commands.HELP.hour, "rollback": G2Commands.HELP.rollback}

var want_upnp := false         ## set by the host dialog before Game.host_game()
var want_persist := false      ## same: autosave this sandbox world
var want_relay := false        ## same: register with the join-code relay (only when an address is configured)
var relay_host: RelayHost      ## server: registration with the relay, null while off
var relay_client: RelayClient  ## client: a join by relay code in progress
var relay_joined_code := ""    ## client: the relay code of the server it joined, for sharing
var remote_target := {}        ## {host, port} of the server a client joined, for its join code
var external_ip := ""
var upnp_state := ""           ## "", "pending", "ok", "failed"
var bans := {}                 ## "uid:<uid>" or ip -> {name, time}
var listen_port := 0
var beacon: LanBeacon
var master: MasterClient
var upnp: UpnpHelper
var _was_server := false
var _chat_buckets := {}        ## peer -> [tokens, last time]
var guard := AuthGuard.new()   ## wrong server or admin passwords, per address and identity (server)
var _relay_join := {}          ## client: {code, password, phase, deadline} while joining by relay code
var _autosave := 0.0
var _code_cache := ""
var _salt := ""
var social := Social.new()    ## this player's mutes and blocks (client)
var mod := Moderation.new(self)   ## chat switch, vote kick, reports (server)
var records := Records.new()
var chat_on := true            ## client view of the host's chat switch
var want_chat := true          ## set by the host dialog before Game.host_game()
var want_quick := false         ## set by Play, Continue and the first launch before Game.host_game(): keep this Sandbox as a quick world (connect/world_keep.gd)
var quick_resume := {}         ## with want_quick: the quick world Continue opens ({} = a new one)
var quick := {}                ## server: the quick world being played {slug, name, map, mode, dirty (changed since the last save), saved (its files exist)}; {} = none
var _quick_t := 0.0
var _move_t := 0.0
const QUICK_MODES := ["sandbox"]
const QUICK_EVERY := 30.0       ## a quick world with changes is saved at most this often (the usual autosave of 2 minutes still runs for kept worlds)

func _ready() -> void:
	Net.on_server(CHAT_SEND, _sv_chat, [Proto.S], 8, true)
	Net.on_client(CHAT_MSG, _cl_chat)
	Net.on_client(RECORDS, func(d: Array): records.set_server_view(d[0]))
	Net.on_client(PERF, func(d: Array): records.note_performance(Game.map_id, Game.mode_id, d[0], d[1]))
	Net.on_client(TONIGHT, func(d: Array): records.set_tonight(d[0]))
	Net.on_client(CHAT_STATE, func(d: Array): chat_on = d[0]; chat_state_changed.emit(chat_on))
	Net.on_client(VOTE_STATE, func(d: Array): vote_state_changed.emit(d[0], d[1], d[2]))
	Game.player_added.connect(func(p: PlayerInfo): if Net.is_server(): mod.player_joined(p.id); Net.send(p.id, CHAT_STATE, [mod.chat_on]))
	Net.on_server(CHIPS_REPLY, _sv_chips_reply, [Proto.B], 1)
	Net.on_client(CHIPS_PROMPT, func(d: Array): chips_prompt.emit(d[0]))
	Net.peer_left.connect(func(id: int): _chat_buckets.erase(id); mod.player_left(id))
	Game.session_started.connect(_on_session_started)
	Net.connected.connect(_on_net_connected)
	Game.session_ended.connect(func(_r: String): relay_joined_code = "")
	_load_bans()

# --- directories -------------------------------------------------------------
## Where saves and bans live: next to a dedicated server's executable, otherwise in the user data folder.
func data_dir() -> String:
	if Net.is_dedicated() and OS.has_feature("template"): return OS.get_executable_path().get_base_dir()
	return OS.get_user_data_dir()

func save_dir() -> String:
	var d := data_dir().path_join("saves")
	DirAccess.make_dir_recursive_absolute(d)
	return d

# --- server lifecycle: beacon, UPnP, master ---------------------------------------
func _process(dt: float) -> void:
	_relay_tick()
	var up := Net.is_server() and Game.world != null
	if up != _was_server:
		_was_server = up
		if up: _server_up()
		else: _server_down()
	if up:
		mod.tick()
		_autosave += dt
		if not quick.is_empty():   # a quick world with changes: saved soon after the change, so a crash costs little
			_quick_t += dt
			_move_t += dt
			if _move_t >= 1.0: _move_t = 0.0; _check_moved()   # once a second: props that come to rest are noted, props that rest elsewhere are a change
			if _quick_t >= QUICK_EVERY and bool(quick.get("dirty", false)) and not _debris_flying(): _quick_t = 0.0; autosave()
		if _autosave > 120.0:
			if _debris_flying(): _autosave = 110.0   # a tower is in the air: save in ten seconds, not in the middle of its fall
			else: _autosave = 0.0; autosave()

func _debris_flying() -> bool: return Game.world != null and Game.world.debris != null and not Game.world.debris.bodies.is_empty()

func _cl_chat(d: Array) -> void:
	if d[0] != "" and social.hides_chat_from(d[0]): return
	chat_received.emit(d[0], d[1], d[2])

## Server: what a player entering the world needs to know about records and who is ahead tonight.
func send_standing(p: PlayerInfo) -> void:
	Net.send(p.id, RECORDS, [records.payload_for(Game.map_id)])
	Net.send(p.id, TONIGHT, [records.tonight_for(p.alias, Game.players.values().map(func(o): return o.alias))])

func broadcast_standing() -> void:
	for p: PlayerInfo in Game.players.values():
		if p.ready: send_standing(p)

## Server: a round produced `value` for `players` (names shown on the record). Announces a new server record.
func submit_record(cat: String, players: Array, value: float) -> void:
	var names := ", ".join(players.slice(0, 3).map(func(p: PlayerInfo): return p.name))
	for p: PlayerInfo in players: Net.send(p.id, PERF, [cat, value])
	var r := records.submit(cat, names, value, Game.map_id, Game.mode_id)
	if r.is_empty(): return
	var line := Records.announcement(r)
	print("[records] ", line)
	Game.announce(line, Color(1.0, 0.85, 0.35), 4.0)
	system_message(line)
	broadcast_standing()

func _server_up() -> void:
	records.reset_tonight()   # tonight lasts as long as this hosting session
	records.load_server(data_dir())
	mod = Moderation.new(self)
	mod.chat_on = want_chat if not Net.is_dedicated() else bool(Config.sv("chat", true))
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	listen_port = peer.host.get_local_port() if peer and peer.host else Config.DEFAULT_PORT
	external_ip = str(Config.sv("public_ip", ""))
	upnp_state = ""
	_code_cache = ""
	if bool(Config.sv("beacon", true)):
		beacon = LanBeacon.new(); beacon.port = int(Config.sv("beacon_port", LanBeacon.DEFAULT_PORT)); beacon.info = _announce_info
		add_child(beacon)
	var url: String = str(Config.sv("master_url", Config.setting("master_url", "")))
	if url != "":
		master = MasterClient.new(); master.url = url; master.info = _announce_info
		add_child(master); master.start_announcing()
	if relay_address() != "" and (want_relay or bool(Config.sv("relay_enabled", Net.is_dedicated()))): _start_relay_host()
	if (want_upnp and not Net.is_dedicated()) or bool(Config.sv("upnp", false)):
		upnp_state = "pending"
		upnp = UpnpHelper.new(); add_child(upnp)
		upnp.finished.connect(_on_upnp)
		upnp.start(listen_port)
	if Net.is_dedicated(): print("[server] join code %s  (%s)" % [join_code(), join_code_note()])
	join_info_changed.emit()

func _server_down() -> void:
	for n in [beacon, master]: if is_instance_valid(n): n.queue_free()
	beacon = null; master = null
	if is_instance_valid(upnp): upnp.stop()
	if is_instance_valid(relay_host): relay_host.stop(); relay_host.queue_free()
	relay_host = null
	upnp = null; upnp_state = ""; _code_cache = ""
	_chat_buckets.clear()
	join_info_changed.emit()

## The host pressed "check": ask the router for an open port now (it is never done on its own for a solo world).
func start_reach_check() -> void:
	if not Net.is_server(): return
	if relay_address() != "": _start_relay_host()
	if upnp != null: join_info_changed.emit(); return
	upnp_state = "pending"
	upnp = UpnpHelper.new(); add_child(upnp)
	upnp.finished.connect(_on_upnp)
	upnp.start(listen_port)
	join_info_changed.emit()

# --- join codes without port forwarding (connect/relay_*.gd, relay/README.md) ----------------------
## Address of the relay: server.cfg or command line `relay_address`, then the player's setting, then the project setting. "" = off.
static func relay_address() -> String:
	var v := str(Config.sv("relay_address", "")).strip_edges()
	if v == "": v = str(Config.setting("relay_address", "")).strip_edges()
	if v == "": v = str(ProjectSettings.get_setting("blockyard/relay_address", "")).strip_edges()
	return v

## The text a client signs into the handshake when it joined by this relay code (the server accepts it as one of its own names).
static func relay_dial(code: String) -> String: return "%s.relay:1" % code.to_lower()

func _start_relay_host() -> void:
	var addr := relay_address()
	if addr == "" or relay_host != null or not Net.is_server(): return
	relay_host = RelayHost.new()
	add_child(relay_host)
	relay_host.game_send = _game_socket_send
	relay_host.changed.connect(_on_relay_changed)
	relay_host.start(addr, listen_port)
	join_info_changed.emit()

## Sends one datagram from the game's own UDP socket (so a router maps the game port, not another one).
func _game_socket_send(ip: String, port: int, data: PackedByteArray) -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer != null and peer.host != null: peer.host.socket_send(ip, port, data)

func _on_relay_changed() -> void:
	if relay_host != null and relay_host.is_ready() and Net.is_dedicated(): print("[server] join code %s  (works from anywhere, no port forwarding)" % join_code())
	join_info_changed.emit()

## Client: join the server that registered `code` with the relay at `relay` ("" = the configured one).
func join_with_code(code: String, relay: String, password := "") -> void:
	var addr := relay if relay != "" else relay_address()
	cancel_relay_join()
	if addr == "":
		relay_join_failed.emit("This copy of the game has no join-code service set up. Type the code followed by @ and the service address, like %s@relay.example.com, or ask your friend for their address." % RelayProto.pretty(code))
		return
	relay_joined_code = ""
	_relay_join = {"code": code, "relay": addr, "password": password, "phase": "lookup", "deadline": 0.0}
	relay_client = RelayClient.new()
	add_child(relay_client)
	relay_client.force_relay = bool(Config.sv("relay_force", false))
	relay_client.status.connect(func(t: String): relay_join_status.emit(t))
	relay_client.failed.connect(_relay_fail)
	relay_client.direct_ready.connect(_on_relay_direct)
	relay_client.relay_ready.connect(_on_relay_carried)
	relay_client.join(code, addr)

func cancel_relay_join() -> void:
	if is_instance_valid(relay_client): relay_client.cancel(); relay_client.queue_free()
	relay_client = null; _relay_join = {}

func _relay_fail(text: String) -> void:
	cancel_relay_join()
	Game.leave("", false)
	relay_join_failed.emit(text)

func _on_relay_direct(ip: String, port: int, local_port: int) -> void:
	_relay_join.phase = "direct"; _relay_join.deadline = Time.get_ticks_msec() / 1000.0 + 4.5
	relay_join_status.emit("Connecting to the host...")
	if Game.join_game(ip, port, _relay_join.password, local_port, relay_dial(_relay_join.code)) != OK:
		_relay_fail("Could not start the connection.")

func _on_relay_carried(ip: String, port: int, local_port: int) -> void:
	_relay_join.phase = "relay"; _relay_join.deadline = Time.get_ticks_msec() / 1000.0 + 12.0
	relay_join_status.emit("Connecting through the relay...")
	if Game.join_game(ip, port, _relay_join.password, local_port, relay_dial(_relay_join.code)) != OK:
		_relay_fail("Could not start the connection.")

func _relay_tick() -> void:
	if _relay_join.is_empty() or _relay_join.deadline == 0.0 or Time.get_ticks_msec() / 1000.0 < _relay_join.deadline: return
	_relay_join.deadline = 0.0
	if _relay_join.phase == "direct":
		Game.leave("", false)    # frees the UDP port the relay needs again
		_relay_join.phase = "ask"
		relay_client.use_relay()
	else: _relay_fail("The host did not answer through the relay either. The game may have just closed, or the host's connection is blocking everything. Check the code and try again.")

## The code as a friend must type it: with "@relay" when that relay is not this build's default.
static func shown_code(code: String, relay: String, default_relay: String) -> String:
	var c := RelayProto.pretty(code)
	return c if relay == "" or RelayHost.same_relay(relay, default_relay) else c + "@" + relay

func _on_net_connected() -> void:
	if _relay_join.is_empty(): return
	print("[relay] connected (%s)" % _relay_join.phase)
	relay_joined_code = shown_code(_relay_join.code, str(_relay_join.relay), relay_address())
	cancel_relay_join()

## Server: the address to ban for this peer. Players that joined through the relay all arrive from the relay's address, so only their key is banned.
func _ban_ip(peer: int) -> String:
	var ip := Net.address_of(peer)
	return "" if relay_host != null and ip == relay_host.relay_ip else ip

func _on_upnp(ok: bool, ip: String, msg: String) -> void:
	upnp_state = "ok" if ok and ip != "" else "failed"
	if ok and ip != "": external_ip = ip
	print("[upnp] ", msg, (" external " + ip) if ip != "" else "")
	join_info_changed.emit()

func _announce_info() -> Dictionary:
	return {"name": Game.server_name, "map": Game.map_id, "mode": Game.mode_id, "players": Game.players.size(),
		"max": Game.max_players, "port": listen_port, "version": Proto.VERSION, "password": Game.password != ""}

## Best guess of this computer's address on the local network.
static func lan_ip() -> String:
	var best := ""
	var rank := 9
	for a in IP.get_local_addresses():
		var p := a.split(".")
		if p.size() != 4 or a.begins_with("127.") or a.begins_with("169.254."): continue
		var r := 3
		if a.begins_with("192.168."): r = 0
		elif a.begins_with("10."): r = 1
		elif a.begins_with("172.") and int(p[1]) >= 16 and int(p[1]) <= 31: r = 2
		if r < rank: rank = r; best = a
	return best

func join_code() -> String:
	if Net.is_server():
		if relay_host != null and relay_host.is_ready(): return relay_host.display_code(relay_address())
		return JoinCode.encode(external_ip if external_ip != "" else lan_ip(), listen_port)
	if relay_joined_code != "": return relay_joined_code
	if not remote_target.is_empty():
		var ip := str(remote_target.host)
		return JoinCode.encode(ip, int(remote_target.port)) if ip.is_valid_ip_address() else ""
	return ""

func join_code_note() -> String:
	if not Net.is_server():
		return "" if join_code() == "" else "Share this code so friends can join the same server."
	var direct := reach_text(upnp_state, external_ip, listen_port, str(Config.sv("public_ip", "")) != "", upnp != null or want_upnp or bool(Config.sv("upnp", false)))
	if relay_host == null: return direct if relay_address() == "" else direct + " Press the check button in the Yard, or tick the join-code option when hosting, to let friends in without port forwarding."
	var text := relay_host.status_text(relay_address())
	if relay_host.is_ready():
		var lan := JoinCode.encode(lan_ip(), listen_port)
		return text + (" On your own network %s also works." % lan if lan != "" else "")
	return text + " " + direct

## Plain-language answer to "can my friends get in?" for the host, after the UPnP result is known.
static func reach_text(state: String, external: String, port: int, public_configured: bool, upnp_tried: bool) -> String:
	var lan := "Friends on the same Wi-Fi or network can join with this code."
	if state == "pending": return lan + " Checking whether your router lets friends in from the internet..."
	if public_configured: return "%s Friends elsewhere can join too, as long as UDP port %d is forwarded to this computer." % [lan, port]
	if state == "ok":
		if is_private_address(external):
			return "%s Your router opened the port, but your internet provider shares one address between many homes, so friends elsewhere probably cannot join. Hosting from a PC with a public address, or a rented server, fixes that." % lan
		return "Friends on your network and friends anywhere on the internet can join with this code. Your router opened the port for you."
	if state == "failed":
		return "%s Friends elsewhere cannot join yet: your router did not open the port by itself. In your router's settings, forward UDP port %d to this computer, then restart hosting." % [lan, port]
	if upnp_tried: return lan
	return "%s Friends elsewhere cannot join unless you forward UDP port %d on your router (or tick the router option when hosting)." % [lan, port]

static func is_private_address(ip: String) -> bool:
	var p := ip.split(".")
	if p.size() != 4: return false
	var b := int(p[1])
	return ip.begins_with("10.") or ip.begins_with("192.168.") or ip.begins_with("127.") or (p[0] == "172" and b >= 16 and b <= 31) or (p[0] == "100" and b >= 64 and b <= 127)

# --- chat and commands ------------------------------------------------------------
## Client: send a chat line or a /command to the server.
func say(text: String) -> void:
	var t := text.strip_edges().substr(0, MAX_CHAT)
	if not t.is_empty(): Net.to_server(CHAT_SEND, [t])

## Server: grey line to everyone.
func system_message(text: String) -> void:
	print("[chat] * ", text)
	Net.broadcast(CHAT_MSG, ["", text, SYSTEM])

func _tell(peer: int, text: String, color := SYSTEM) -> void:
	Net.send(peer, CHAT_MSG, ["", text, color])

## The clean-up every typed line gets (control characters and brackets out, cut to the chat length); modes that take typed text use it too.
func clean_text(s: String) -> String: return _clean_chat(s)

func _clean_chat(s: String) -> String:
	var out := ""
	for c in s: if c.unicode_at(0) >= 32 and c != "[" and c != "]": out += c
	return out.strip_edges().substr(0, MAX_CHAT)

func _chat_allow(peer: int) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var b: Array = _chat_buckets.get_or_add(peer, [4.0, now])   # burst of 4, then one line per 0.8 s
	b[0] = minf(4.0, b[0] + (now - b[1]) / 0.8); b[1] = now
	if b[0] < 1.0: return false
	b[0] -= 1.0
	return true

func _sv_chat(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var text := _clean_chat(d[0])
	if p == null or text.is_empty(): return
	if not _chat_allow(peer): _tell(peer, "You are sending messages too fast.", ERROR); return
	if Game.world and (Game.world.logic.chat_command(p, text) or Game.world.factory.chat_command(p, text) or Game.world.share.chat_command(p, text)): return
	if text.begins_with("/"): _command(peer, p, text); return
	if not mod.chat_on and not p.admin and not (peer == 1 and not Net.is_dedicated()):
		_tell(peer, "Chat is turned off on this server.", ERROR); return
	print("[chat] %s: %s" % [p.name, text])
	Net.broadcast(CHAT_MSG, [p.name, text, PlayerInfo.TEAM_COLORS[clampi(p.team, 0, 2)]])

func _command(peer: int, p: PlayerInfo, text: String) -> void:
	var args := text.substr(1).split(" ", false)
	if args.is_empty(): return
	var cmd := args[0].to_lower()
	args.remove_at(0)
	var rest := " ".join(args)
	if ADMIN_COMMANDS.has(cmd) and not p.admin:
		_tell(peer, "Only admins can use /%s." % cmd, ERROR); return
	if MxCommands.NAMES.has(cmd): MxCommands.run(peer, p, cmd, rest); return
	match cmd:
		"help":
			_tell(peer, "Commands:")
			for k in PUBLIC_COMMANDS: _tell(peer, "  " + PUBLIC_COMMANDS[k])
			if p.admin: for k in ADMIN_COMMANDS: _tell(peer, "  " + ADMIN_COMMANDS[k])
		"players":
			var names := []
			for o: PlayerInfo in Game.players.values(): names.append("%s%s" % [o.name, " (admin)" if o.admin else ""])
			_tell(peer, "%d/%d online: %s" % [Game.players.size(), Game.max_players, ", ".join(names)])
		"admin": _cmd_admin(peer, p, rest)
		"votekick":
			var msg := mod.vote_kick(p, _find_player(rest))
			if msg != "": _tell(peer, msg, ERROR)
		"report":
			var who := args[0] if not args.is_empty() else ""
			var msg := mod.report(p, _find_player(who), " ".join(args.slice(1)))
			_tell(peer, msg if msg != "" else "Thanks, the report was written to the server log.", ERROR if msg != "" else GOOD)
		"ai": if AiServer.instance != null: AiServer.instance.command(peer, p, rest)
		"chat":
			if rest.to_lower() not in ["on", "off"]: _tell(peer, "Usage: /chat on|off", ERROR); return
			mod.set_chat(rest.to_lower() == "on", p.name)
		"kick":
			var t := _find_player(rest)
			if t == null or t.id == 1: _tell(peer, "No such player (or the host).", ERROR); return
			system_message("%s was kicked by %s." % [t.name, p.name]); Net.kick(t.id, "Kicked by an admin")
		"ban":
			var t := _find_player(rest)
			var ip := _ban_ip(t.id) if t else ""
			if t == null or t.id == 1: _tell(peer, "No such player (or the host).", ERROR); return
			var stamp := {"name": t.name, "time": int(Time.get_unix_time_from_system())}
			if ip != "": bans[ip] = stamp
			bans["uid:" + t.uid] = stamp; _save_bans()
			system_message("%s was banned by %s." % [t.name, p.name]); Net.kick(t.id, "You are banned from this server")
		"unban":
			var gone := bans.keys().filter(func(k): return k == rest or k == "uid:" + rest or str(bans[k].name).to_lower() == rest.to_lower())
			if gone.is_empty(): _tell(peer, "No such ban.", ERROR); return
			for k in gone: bans.erase(k)
			_save_bans(); _tell(peer, "Unbanned %s." % rest, GOOD)
		"map": _cmd_map(peer, args)
		"mode":
			if args.size() != 1 or not Registry.MODES.has(args[0].to_lower()):
				_tell(peer, "Usage: /mode <%s>" % "|".join(Registry.MODES.keys()), ERROR); return
			var m := args[0].to_lower()
			_start(Game.map_id if Registry.modes_for(Game.map_id).has(m) else _map_for_mode(m), m)
		"cleanup":
			if Game.world == null: return
			var n: int = Game.world.props.props.size()
			for pid in Game.world.props.props.keys(): Game.world.props.remove(pid)
			system_message("%s removed %d props." % [p.name, n])
		"restart": _start(Game.map_id, Game.mode_id)
		"hour", "rollback":
			var r := G2Commands.run(cmd, p, args, Game.world)
			if r[2]: system_message(str(r[0]))
			else: _tell(peer, str(r[0]), GOOD if r[1] else ERROR)
		"rule": _cmd_rule(peer, p, args)
		"freeze":
			if Game.world == null: return
			var on: bool = not Game.world.sim.frozen
			Game.world.sim.set_frozen(on, p.name)
			system_message("%s %s the world." % [p.name, "froze" if on else "released"])
		"save":
			var err := save_world(rest)
			_tell(peer, "World saved as '%s'." % _slug(rest) if err == OK else "Could not save: " + error_string(err), GOOD if err == OK else ERROR)
		"load":
			if not load_world_next(rest): _tell(peer, "No saved world called '%s'." % rest, ERROR)
		_: _tell(peer, "Unknown command /%s. Try /help." % cmd, ERROR)

func _cmd_admin(peer: int, p: PlayerInfo, pw: String) -> void:
	var real := str(Config.sv("admin_password", ""))
	if real == "": _tell(peer, "This server has no admin password.", ERROR); return
	if p.admin: _tell(peer, "You are already an admin."); return
	if not p.bound:
		_tell(peer, "Your connection address could not be verified, so admin is unavailable. Ask the host to add the name you used to public_names in server.cfg.", ERROR); return
	var keys := AuthGuard.keys_for("admin", peer, p.uid)
	var wait := guard.locked_for(keys)
	if wait > 0.0: Net.kick(peer, "Too many wrong admin passwords. Try again in %d minutes" % ceili(wait / 60.0)); return
	if pw != real:
		var lock := guard.fail(keys)
		if lock > 0.0: Net.kick(peer, "Too many wrong admin passwords")
		else: _tell(peer, "Wrong password.", ERROR)
		return
	guard.succeed(keys)
	p.admin = true; Game.push_info(p)
	print("[admin] %s is now an admin" % p.name)
	_tell(peer, "You are now an admin. Try /help.", GOOD)

## /rule lists every host rule; /rule <name> shows one; /rule <name> <value> sets it for this server run;
## /rule <name> default drops the change.
func _cmd_rule(peer: int, p: PlayerInfo, args: PackedStringArray) -> void:
	if args.is_empty():
		for k: String in Rules.KEYS: _tell(peer, "  %s = %s%s" % [k, str(Config.rule(k)), "   (nothing uses it in this version)" if k in Rules.INACTIVE else ""])
		return
	var key := args[0].to_lower()
	if not Rules.KEYS.has(key):
		_tell(peer, "Unknown rule. Rules: %s" % ", ".join(Rules.KEYS.keys()), ERROR); return
	if args.size() == 1:
		_tell(peer, "%s = %s" % [key, str(Config.rule(key))]); return
	if args[1].to_lower() == "default": Config.reset_rule(key)
	elif not Config.set_rule(key, args[1]):
		var allowed: String = "|".join(Rules.LEVELS) if Rules.KEYS[key] == "level" else "on|off"
		_tell(peer, "Usage: /rule %s <%s|default>" % [key, allowed], ERROR); return
	system_message("%s set rule %s to %s." % [p.name, key, str(Config.rule(key))])

func _cmd_map(peer: int, args: PackedStringArray) -> void:
	if args.is_empty() or not Registry.MAPS.has(args[0].to_lower()):
		_tell(peer, "Usage: /map <%s> [mode]" % "|".join(Registry.MAPS.keys()), ERROR); return
	var map := args[0].to_lower()
	var mode := Game.mode_id
	if args.size() > 1:
		mode = args[1].to_lower()
		if not Registry.MODES.has(mode): _tell(peer, "Unknown mode '%s'." % mode, ERROR); return
	elif not Registry.modes_for(map).has(mode): mode = Registry.modes_for(map)[0]
	_start(map, mode)

func _map_for_mode(mode: String) -> String:
	for m in Registry.maps_for(mode): return m
	return Game.map_id

func _start(map: String, mode: String) -> void:
	system_message("Loading %s (%s)..." % [map, mode])
	Game.switch_session.call_deferred(map, mode)

func _find_player(q: String) -> PlayerInfo:
	if q.is_empty(): return null
	if q.is_valid_int() and Game.players.has(int(q)): return Game.players[int(q)]
	var ql := q.to_lower()
	for p: PlayerInfo in Game.players.values(): if p.name.to_lower() == ql: return p
	for p: PlayerInfo in Game.players.values(): if p.name.to_lower().begins_with(ql): return p
	return null

# --- bans --------------------------------------------------------------------------
func refuse_reason(peer: int, uid := "") -> String:
	if bans.has(_ban_ip(peer)) or (uid != "" and bans.has("uid:" + uid)): return "You are banned from this server"
	if uid != "" and mod.refuses(uid): return "You were voted out a few minutes ago. Try again later."
	return ""

## A stable pseudonym of a uid on this server only. Clients remember mutes by it, so uids are never exposed
## and the same person has a different alias on every server.
func alias_for(uid: String) -> String:
	if _salt == "":
		var path := data_dir().path_join("server_salt")
		_salt = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
		if _salt.length() != 32:
			_salt = Crypto.new().generate_random_bytes(16).hex_encode()
			if not Config.args.has("no-save"):
				var f := FileAccess.open(path, FileAccess.WRITE)
				if f: f.store_string(_salt)
	return (_salt + uid).sha256_text().substr(0, 16)

## Server: did the client dial one of this server's own addresses (see Identity)?
func is_own_address(dialled: String) -> bool:
	var ports: Array = [listen_port, int(Config.sv("public_port", 0))]
	if relay_host != null and relay_host.code != "" and dialled.to_lower() == relay_dial(relay_host.code): return true
	return Identity.is_own_address(dialled, Identity.own_hosts(external_ip), ports)

func _load_bans() -> void:
	var path := data_dir().path_join("bans.json")
	if not FileAccess.file_exists(path): return
	var v = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v is Dictionary: bans = v

func _save_bans() -> void:
	if Config.args.has("no-save"): return
	var f := FileAccess.open(data_dir().path_join("bans.json"), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(bans, "\t"))

# --- world saves -------------------------------------------------------------------
func _slug(s: String) -> String:
	var out := ""
	for c in s.to_lower(): if c in "abcdefghijklmnopqrstuvwxyz0123456789_-": out += c
	return out.substr(0, 24)

func _persist() -> bool: return want_persist or bool(Config.sv("persist", false))

func list_saves() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(save_dir()): if f.ends_with(".props"): out.append(f.get_basename())
	out.sort()
	return out

## Server: write the running world to <saves>/<name>.blocks and .props. Each file is written next to the old one and moved in
## when it is whole, and the last good copy stays as <file>.bak: a crash or a power cut in the middle of a save leaves the old
## world, never a half-written one.
func save_world(name: String) -> Error:
	var slug := _slug(name)
	if slug == "" or Game.world == null or not Net.is_server(): return ERR_INVALID_PARAMETER
	var base := save_dir().path_join(slug)
	Game.world.sim.settle()
	var err := Game.world.voxels.save_to(base + ".blocks.tmp")
	if err != OK or _file_size(base + ".blocks.tmp") <= 0: _drop_tmp(base); return err if err != OK else ERR_FILE_CANT_WRITE
	var bytes := var_to_bytes(Game.world.props.save_data())
	if not _write_bytes(base + ".props.tmp", bytes): _drop_tmp(base); return ERR_FILE_CANT_WRITE
	if not _write_bytes(base + ".sig.tmp", _sign_save(bytes).to_utf8_buffer()): _drop_tmp(base); return ERR_FILE_CANT_WRITE
	for ext in SAVE_EXTS: _swap_in(base + ext)
	return OK

const SAVE_EXTS := [".blocks", ".props", ".sig"]

func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return -1 if f == null else f.get_length()

## A streamed world's .blocks is a small JSON pointer, not a block file: it is not damaged on a world of the default kind.
func _is_pointer(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	return f != null and f.get_length() > 0 and f.get_8() == 0x7b

func _write_bytes(path: String, b: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_buffer(b)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	return ok

func _drop_tmp(base: String) -> void:
	for ext in SAVE_EXTS: DirAccess.remove_absolute(base + ext + ".tmp")

## The finished <path>.tmp replaces <path>; the file it replaces (when it has content) is kept as <path>.bak.
func _swap_in(path: String) -> void:
	if _file_size(path) > 0: DirAccess.copy_absolute(path, path + ".bak")
	DirAccess.rename_absolute(path + ".tmp", path)

## A save whose files cannot be read is put aside under a new name (never deleted, never written over) and the world starts fresh.
func _set_aside(base: String, with_copy := true) -> void:
	var stamp := str(int(Time.get_unix_time_from_system()))
	var n := 0
	while FileAccess.file_exists("%s.blocks.damaged_%s_%d" % [base, stamp, n]) or FileAccess.file_exists("%s.props.damaged_%s_%d" % [base, stamp, n]): n += 1   # a second one in the same second does not replace the first
	for ext in SAVE_EXTS + ([".blocks.bak", ".props.bak", ".sig.bak"] if with_copy else []):
		if FileAccess.file_exists(base + ext): DirAccess.rename_absolute(base + ext, "%s%s.damaged_%s_%d" % [base, ext, stamp, n])

## A save is "ours" when its .sig matches an HMAC made with a secret that lives only on this computer. A save that
## was copied from someone else, edited, or made by an older version has no valid signature, so its chips wait for approval.
func _save_secret() -> PackedByteArray:
	var path := data_dir().path_join("save_secret")
	if FileAccess.file_exists(path):
		var b := FileAccess.get_file_as_bytes(path)
		if b.size() == 32: return b
	var b := Crypto.new().generate_random_bytes(32)
	if not Config.args.has("no-save"):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f: f.store_buffer(b)
	_mem_secret = b
	return b

var _mem_secret := PackedByteArray()

func _sign_save(bytes: PackedByteArray) -> String:
	var key := _mem_secret if not _mem_secret.is_empty() else _save_secret()
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, bytes).hex_encode()

func save_is_ours(base: String, bytes: PackedByteArray, suffix := "") -> bool:
	if not FileAccess.file_exists(base + ".sig" + suffix): return false
	return FileAccess.get_file_as_string(base + ".sig" + suffix) == _sign_save(bytes)

## Server: apply the props of a save and, when it is not ours, hold its chips and ask the admin once. `suffix` ".bak" reads the
## last good copy. OK, also when there is no .props file (a world of blocks only); ERR_FILE_CORRUPT when the file cannot be read
## (nothing is applied then, and the props the map made stay as they are).
func apply_props_file(base: String, suffix := "") -> Error:
	if not FileAccess.file_exists(base + ".props" + suffix): return OK
	var bytes := FileAccess.get_file_as_bytes(base + ".props" + suffix)
	var v = bytes_to_var(bytes) if not bytes.is_empty() else null
	if not v is Array: return ERR_FILE_CORRUPT
	var lm := Game.world.logic
	lm.foreign_load = not save_is_ours(base, bytes, suffix)
	Game.world.props.clear_all()   # the save holds the map's own props too
	Game.world.props.load_data(v)
	lm.foreign_load = false
	prompt_pending_chips()
	return OK

func prompt_pending_chips() -> void:
	var lines := Game.world.logic.pending_lines()
	if lines.is_empty(): return
	print("[save] %d chip(s) from a world made elsewhere are stopped until an admin approves them" % lines.size())
	for p: PlayerInfo in Game.players.values():
		if p.admin or (p.id == 1 and not Net.is_dedicated()): Net.send(p.id, CHIPS_PROMPT, [lines])

func _sv_chips_reply(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or Game.world == null or not (p.admin or (peer == 1 and not Net.is_dedicated())): return
	var lm := Game.world.logic
	if d[0]:
		var n := lm.approve_chips()
		_tell(peer, "Started %d chip(s) from the loaded world." % n, GOOD)
	else:
		lm.decline_chips(); _tell(peer, "The chips stay stopped. Start one from its editor when you are sure.")

## Server: restart the current map and mode with a saved world applied once it is generated.
func load_world_next(name: String) -> bool:
	var slug := _slug(name)
	if slug == "" or not FileAccess.file_exists(save_dir().path_join(slug + ".props")): return false
	_pending_load = slug
	_start(Game.map_id, Game.mode_id)
	return true

var _pending_load := ""

## Host: the world with this save name is applied when the session that is about to start has been generated.
func queue_load(slug: String) -> void: _pending_load = slug
func has_pending_load() -> bool: return _pending_load != ""

func _on_session_started() -> void:
	if not Net.is_server() or Game.world == null: return
	var slug := _pending_load
	_pending_load = ""
	if slug != "": quick = {}; quick_aside = {}; want_quick = false   # a world loaded by name (/load, the host dialog) is its own file: never saved into a quick world
	_quick_session()
	if slug == "" and not quick.is_empty() and bool(quick.get("saved", false)): slug = str(quick.slug)   # Continue, or a reload of this world after /restart
	if slug == "" and _persist() and Game.mode_id in ["sandbox", "millrace"]: slug = "auto_" + Game.map_id
	if slug != "":
		var base := save_dir().path_join(slug)
		var err := _load_world_files(base)
		if err == OK: print("[save] loaded ", slug)
		elif err == ERR_INVALID_DATA: print("[save] ", slug, " does not fit this world, not loaded"); slug = ""   # a save of another world size (or a streamed pointer on a default world): its props would float in nothing
		elif err != ERR_FILE_NOT_FOUND:   # damaged: the files are put aside, so the next autosave under this name cannot destroy them
			var msg := "The saved world could not be read (%s). The damaged files were kept under a new name in the saves folder; this world starts from the map." % error_string(err)
			print("[save] ", slug, ": ", msg)
			_set_aside(base); world_kept.emit(msg); slug = ""
		else: slug = ""
	if not quick.is_empty(): _watch_touch()   # after the load: what the save put there is not the player's change

## Loads <base>.blocks and .props into the new world: the files, or the last good copy (.bak) when they are damaged.
## OK, ERR_FILE_NOT_FOUND (nothing saved under this name), ERR_INVALID_DATA (another world size) or the reason it is damaged.
func _load_world_files(base: String) -> Error:
	var err := ERR_FILE_NOT_FOUND
	for suffix in ["", ".bak"]:
		if not FileAccess.file_exists(base + ".blocks" + suffix): continue
		err = Game.world.voxels.load_from(base + ".blocks" + suffix)
		if err == ERR_INVALID_DATA or (err == ERR_FILE_UNRECOGNIZED and _is_pointer(base + ".blocks" + suffix)): return ERR_INVALID_DATA   # another world size or kind (a streamed pointer): not damaged, and the copy would not fit either
		if err == OK: err = apply_props_file(base, suffix)
		if err == OK:
			if suffix != "":   # the damaged files go aside and the good copy takes their place
				_set_aside(base, false)
				for ext in SAVE_EXTS: if FileAccess.file_exists(base + ext + ".bak"): DirAccess.copy_absolute(base + ext + ".bak", base + ext)
				print("[save] ", base.get_file(), " was damaged, the last good copy is loaded")
				world_kept.emit("The saved world was damaged. The copy from the save before is loaded, the damaged files are kept under a new name.")
			return OK
	return err

## Server: Play, Continue and the first launch keep their Sandbox as a quick world (connect/world_keep.gd); a map change
## inside it starts a new quick world for the new map. A mode that is not a Sandbox pauses it (quick_aside) and the way back
## to a Sandbox on the same map takes it up again, so a round of Barricade in between does not end the saving.
func _quick_session() -> void:
	var begin := want_quick
	want_quick = false
	if begin:
		quick = quick_resume.duplicate()
		if not quick.is_empty():   # what the world has been through so far, from its note
			var m := WorldKeep.meta(str(quick.slug))
			quick["edits"] = int(m.get("edits", 0)); quick["kept"] = bool(m.get("kept", false))
		quick_resume = {}
		quick_aside = {}
	elif quick.is_empty() and not quick_aside.is_empty() and Game.mode_id in QUICK_MODES:
		quick = quick_aside   # back from a round
		quick_aside = {}
	if quick.is_empty() and not begin: return
	if Config.args.has("no-save"): quick = {}; quick_aside = {}; return
	if Game.mode_id not in QUICK_MODES: quick_aside = quick; quick = {}; return
	if quick.is_empty() or str(quick.map) != Game.map_id: quick = WorldKeep.fresh(Game.map_id, Game.mode_id)
	quick["saved"] = FileAccess.file_exists(save_dir().path_join(str(quick.slug) + ".props"))
	quick["dirty"] = false
	_base_xf = {}

var quick_aside := {}          ## server: the quick world while a round of another mode runs (see _quick_session)
var _base_xf := {}             ## server: pid -> where each prop stood when the world was set up (a prop that ended up elsewhere is a change)
const MOVED_M := 0.35          ## a prop this far (m) or turned this much (rad) from its place counts as moved by the player
const MOVED_RAD := 0.4

func _watch_touch() -> void:
	var w := Game.world
	w.voxels.hand_edited.connect(func(_p: int, _c: Vector3i, _o: int, _n: int) -> void: _touch())
	w.voxels.block_changed.connect(func(_c: Vector3i, _o: int, _n: int, by: int) -> void: if by != 0 and not quick.is_empty(): quick["dirty"] = true)   # a blast a player set off (not the simulation: by is 0) is a change too: a shed blown open comes back blown open on Continue
	w.props.prop_added.connect(func(p: Prop) -> void: if p.owner_peer != 0: _touch())
	w.props.prop_removed.connect(func(_p: Prop) -> void: _touch())
	w.props.prop_state_changed.connect(func(_p: Prop) -> void: _touch())
	w.constraints.added.connect(func(owner: int) -> void: if owner != 0: _touch())
	w.constraints.removed.connect(_touch)
	_base_xf = {}
	_check_moved()   # the props that are at rest now are the places to compare with

func _touch() -> void:
	if quick.is_empty(): return
	quick["dirty"] = true
	quick["edits"] = int(quick.get("edits", 0)) + 1

## Props that were grabbed, thrown, driven or knocked about leave no signal; they are found by where they stand now. A prop is
## compared with the place where it first stood at rest (so a crate that was still falling when the world loaded is not a
## change) and only while it is at rest again (`final`: also in flight, for the last look when leaving). Called before every save
## of a world with no other change, so the first-minute play (arranging crates, driving the car) is kept too.
func _check_moved(final := false) -> void:
	if quick.is_empty() or bool(quick.get("dirty", false)) or Game.world == null: return
	for p: Prop in Game.world.props.props.values():
		if not is_instance_valid(p) or not p.is_inside_tree(): continue
		var rest := p.freeze or p.sleeping
		var b := p.global_transform
		if not _base_xf.has(p.pid):
			if rest: _base_xf[p.pid] = b
			continue
		if not rest and not final: continue
		var a: Transform3D = _base_xf[p.pid]
		if a.origin.distance_to(b.origin) > MOVED_M or a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()) > MOVED_RAD:
			_touch(); return

func autosave(final := false) -> void:
	if not Net.is_server() or Game.world == null: return
	if not quick.is_empty(): _check_moved(final); _save_quick(); return
	if _persist() and Game.mode_id in ["sandbox", "millrace"]:
		if save_world("auto_" + Game.map_id) == OK: print("[save] autosaved")

## An untouched quick world is not saved at all. The first save tells the player its name and the limit.
func _save_quick() -> void:
	if not bool(quick.get("dirty", false)): return
	var t0 := Time.get_ticks_msec()
	var err := save_world(str(quick.slug))
	if err != OK: print("[save] quick world not saved: ", error_string(err)); return
	quick["saved"] = true; quick["dirty"] = false
	var removed := WorldKeep.note(quick)
	if not removed.is_empty(): world_kept.emit("Made room for this world: removed %s (the oldest quick world that was only tried). Worlds you press Keep this world on stay." % ", ".join(removed.map(func(n: Variant) -> String: return "\"%s\"" % n)))
	if not bool(quick.get("told", false)):
		quick["told"] = true
		world_kept.emit("Saved as \"%s\". Continue brings it back." % quick.name)   # one line in the first minutes; the limit is explained when it removes a world (above) and under Keep this world in the pause menu
	print("[save] autosaved quick world %s in %d ms" % [quick.slug, Time.get_ticks_msec() - t0])

## Server: the pause menu's "Keep this world": the quick world is saved now and no limit ever removes it. Returns its name, or "".
func keep_quick_world() -> String:
	if quick.is_empty() or not Net.is_server() or Game.world == null: return ""
	quick["kept"] = true; quick["dirty"] = true
	_save_quick()
	return str(quick.name) if bool(quick.get("saved", false)) else ""

## The world is about to go: a map change inside the game (final false) or leaving it (final true).
func session_closing(final := false) -> void:
	autosave(true)   # leaving or changing the map: a prop in flight counts as moved
	if final: quick = {}; quick_aside = {}

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: autosave()
