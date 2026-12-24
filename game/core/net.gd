extends Node
## Autoload "Net": the only node with RPCs. Everything else registers message handlers here.
##
## Listen server rule: the host is peer 1 and also a player. to_server() on the host calls the server
## handler directly, and send(1)/broadcast() call the host's own CLIENT handlers directly. Client handlers
## that replicate state the server already changed must start with `if Net.is_server(): return`.
## Handlers for effects and UI run everywhere. A dedicated server never gets client messages.
signal connected
signal disconnected(reason: String)
signal connect_failed(reason: String)
signal peer_connected(id: int)
signal peer_left(id: int)

var _server_h := {}
var _client_h := {}
var _limits := {}      # peer -> {msg: [tokens, last_time]}
var _violations := {}  # peer -> [count, window_start]
var _live := {}        # remote peers whose world exists; broadcast() targets
var active := false
var last_kick := ""
var last_rx_msec := 0   ## client: when anything last came from the server (see Proto.PULSE)

func _ready() -> void:
	multiplayer.peer_connected.connect(func(id): if is_server(): peer_connected.emit(id))
	multiplayer.peer_disconnected.connect(_peer_gone)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): close(); connect_failed.emit(UNREACHABLE))
	multiplayer.server_disconnected.connect(_server_gone)

## Dialling a dead address gives up after CONNECT_GIVE_UP seconds (ENet waits 30); once connected the normal limit applies.
const UNREACHABLE := "Could not reach the server"
const CONNECT_GIVE_UP := 10000
const LINK_GIVE_UP := 30000

func _on_connected() -> void:
	last_rx_msec = Time.get_ticks_msec()
	var p := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if p != null and p.get_peer(1) != null: p.get_peer(1).set_timeout(32, 5000, LINK_GIVE_UP)
	connected.emit()

## Seconds since the server last sent anything (the server pulses every Proto.PULSE_EVERY seconds), 0 unless this is a connected remote client.
func silence() -> float:
	if not is_remote_client() or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return 0.0
	return (Time.get_ticks_msec() - last_rx_msec) / 1000.0

func _server_gone() -> void:
	var r := last_kick if last_kick != "" else "Lost connection to the server"
	close(); disconnected.emit(r)

func is_server() -> bool: return active and multiplayer.is_server()
func is_client() -> bool: return active and not Config.is_dedicated()  ## true on a listen host too
func is_remote_client() -> bool: return active and not multiplayer.is_server()
func is_dedicated() -> bool: return Config.is_dedicated()
func my_id() -> int: return multiplayer.get_unique_id() if active else 0
func peers() -> Array: return _live.keys()

func host(port: int, max_players: int) -> Error:
	close()
	var p := ENetMultiplayerPeer.new()
	p.set_bind_ip(Config.sv("bind", "*"))
	var err := p.create_server(port, clampi(max_players + 2, 2, 64), 6)
	if err != OK: return err
	p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = p
	active = true
	return OK

## `local_port` (0 = any) is the UDP port to connect from; the join-code relay needs the one it just opened a hole with.
func join(ip: String, port: int, local_port := 0) -> Error:
	close()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(ip, port, 6, 0, 0, local_port)
	if err != OK: return err
	p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	for pk in p.host.get_peers(): pk.set_timeout(32, 5000, CONNECT_GIVE_UP)
	multiplayer.multiplayer_peer = p
	last_kick = ""
	last_rx_msec = Time.get_ticks_msec()
	active = true
	return OK

func close() -> void:
	if active and multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	active = false
	_limits.clear(); _violations.clear(); _live.clear()

func _peer_gone(id: int) -> void:
	_live.erase(id); _limits.erase(id); _violations.erase(id)
	if is_server(): peer_left.emit(id)

func set_live(id: int, on: bool) -> void:
	if on: _live[id] = true
	else: _live.erase(id)

func clear_live() -> void: _live.clear()

## Server handler: fn(peer: int, data: Array). `schema` is an array of Proto type constants. `rate` is
## messages per second. needs_ready drops the message until the player has finished loading.
func on_server(msg: int, fn: Callable, schema: Array, rate: float, needs_ready := true) -> void:
	_server_h[msg] = [fn, schema, rate, needs_ready]

## Client handler: fn(data: Array).
func on_client(msg: int, fn: Callable) -> void: _client_h[msg] = fn

func to_server(msg: int, data: Array = [], ch := Proto.CH_CTRL) -> void:
	if not active: return
	if multiplayer.is_server(): _dispatch_server(1, msg, data)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: _tx(1, msg, data, ch)

func send(peer: int, msg: int, data: Array = [], ch := Proto.CH_CTRL) -> void:
	if not is_server(): return
	if peer == 1:
		if not Config.is_dedicated(): _dispatch_client(msg, data)
	elif _reachable(peer): _tx(peer, msg, data, ch)

func _reachable(peer: int) -> bool:
	if peer not in multiplayer.get_peers(): return false
	return (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer).get_state() == ENetPacketPeer.STATE_CONNECTED

## To every player whose world exists, including the listen host.
func broadcast(msg: int, data: Array = [], ch := Proto.CH_CTRL, except := 0) -> void:
	if not is_server(): return
	for p in _live.keys(): if p != except: send(p, msg, data, ch)
	if except != 1: send(1, msg, data, ch)

func kick(peer: int, reason: String) -> void:
	if not is_server() or peer <= 1: return
	print("[net] kick ", peer, ": ", reason)
	send(peer, Proto.KICK, [reason])
	_live.erase(peer)
	get_tree().create_timer(0.3).timeout.connect(_drop_peer.bind(peer))

func _drop_peer(peer: int) -> void:
	if is_server() and peer in multiplayer.get_peers(): multiplayer.multiplayer_peer.disconnect_peer(peer)

func address_of(peer: int) -> String:
	if not is_server() or peer <= 1 or peer not in multiplayer.get_peers(): return ""
	return (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer).get_remote_address()

func ping_of(peer: int) -> int:
	if Config.args.has("sim-rtt") and is_server() and peer > 1: return int(Config.args["sim-rtt"])   # tests only: the round trip a lag simulation pretends (loopback has none)
	if not is_server() or peer <= 1 or peer not in multiplayer.get_peers(): return 0
	return int((multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))

var prof_rx = null      ## tests (tick_prof.gd): message id -> [microseconds, calls, worst] spent in the server handlers
var tx_bytes := {}      ## message id -> payload bytes sent; only counted with --net-stats (bandwidth tests)
var tx_count := {}      ## message id -> messages sent

func _tx(peer: int, msg: int, data: Array, ch: int) -> void:
	if Config.args.has("net-stats"):
		tx_bytes[msg] = int(tx_bytes.get(msg, 0)) + var_to_bytes(data).size()
		tx_count[msg] = int(tx_count.get(msg, 0)) + 1
	match ch:
		Proto.CH_CTRL: _r0.rpc_id(peer, msg, data)
		Proto.CH_WORLD: _r1.rpc_id(peer, msg, data)
		Proto.CH_SNAP: _u2.rpc_id(peer, msg, data)
		_: _u3.rpc_id(peer, msg, data)

@rpc("any_peer", "call_remote", "reliable", 1)
func _r0(m: int, d: Array) -> void: _rx(m, d, true)
@rpc("any_peer", "call_remote", "reliable", 2)
func _r1(m: int, d: Array) -> void: _rx(m, d, true)
@rpc("any_peer", "call_remote", "unreliable_ordered", 3)
func _u2(m: int, d: Array) -> void: _rx(m, d, false)
@rpc("any_peer", "call_remote", "unreliable_ordered", 4)
func _u3(m: int, d: Array) -> void: _rx(m, d, false)

func _rx(msg: int, data: Array, reliable: bool) -> void:
	var from := multiplayer.get_remote_sender_id()
	if from == 1: last_rx_msec = Time.get_ticks_msec()
	if not multiplayer.is_server():
		if from == 1: _dispatch_client(msg, data)
		return
	var h = _server_h.get(msg)
	if h == null:
		_violate(from, "unknown message %d" % msg); return
	if not _allow(from, msg, h[2]):
		if reliable: _violate(from, "rate %d" % msg)
		return
	if not Proto.check(data, h[1]):
		_violate(from, "bad payload %d" % msg); return
	if h[3] and not Game.is_ready(from): return
	if prof_rx != null:
		var t0 := Time.get_ticks_usec()
		if (h[0] as Callable).is_valid(): h[0].call(from, data)
		var us := Time.get_ticks_usec() - t0
		var e: Array = prof_rx.get_or_add(msg, [0, 0, 0]); e[0] += us; e[1] += 1; e[2] = maxi(e[2], us)
		return
	if (h[0] as Callable).is_valid(): h[0].call(from, data)

func _dispatch_server(from: int, msg: int, data: Array) -> void:
	var h = _server_h.get(msg)
	if h == null: push_error("No server handler for message %d" % msg); return
	if not Proto.check(data, h[1]): push_error("Bad local payload for message %d: %s" % [msg, data]); return
	if h[3] and not Game.is_ready(from): return
	if (h[0] as Callable).is_valid(): h[0].call(from, data)

func _dispatch_client(msg: int, data: Array) -> void:
	var fn = _client_h.get(msg)
	if fn != null and (fn as Callable).is_valid(): fn.call(data)

func _allow(peer: int, msg: int, rate: float) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var cap := rate * 2.0 + 2.0
	var m: Dictionary = _limits.get_or_add(peer, {})
	var t: Array = m.get_or_add(msg, [cap, now])
	t[0] = minf(cap, t[0] + (now - t[1]) * rate); t[1] = now
	if t[0] < 1.0: return false
	t[0] -= 1.0
	return true

func _violate(peer: int, why: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var v: Array = _violations.get_or_add(peer, [0, now])
	if now - v[1] > 10.0: v[0] = 0; v[1] = now
	v[0] += 1
	if v[0] == 20: kick(peer, "Too many invalid requests (%s)" % why)
