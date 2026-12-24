class_name RelayHost
extends Node
## The hosting side of the join-code relay. Registers the running game with the relay, keeps the registration alive, tells the
## relay where the game's own UDP socket is (a probe sent from that socket, so a router in between maps the same port), and
## answers the relay's "a friend is coming" notices with punching packets, or with a hello to the relay when it has to carry the game.
## `game_send(ip, port, bytes)` sends from the game's ENet socket (ENetConnection.socket_send).
signal changed

const KEEPALIVE := 8.0
const LOST_AFTER := 24.0
const HELLO_AT := [0.0, 0.15, 0.4, 0.8]

enum S { OFF, RESOLVING, REGISTERING, PROBING, READY, LOST, FAILED }
var state := S.OFF
var relay_address := ""
var game_send: Callable
var io_factory: Callable = func() -> RelayIO: return RelayIO.new()
var local_game_port := 0
var code := ""
var data_port := 0
var public_game := ""        ## "ip:port" the relay saw the game socket on
var public_control_ip := ""
var relay_ip := ""
var relay_port := 0
var punches := 0
var relayed := 0
var failures := 0            ## registration rounds that got no answer

var _io: RelayIO
var _sid := 0
var _key := PackedByteArray()
var _nonce := PackedByteArray()
var _resolve_id := -1
var _tries := 0
var _timer := 0.0
var _ka_seq := 0
var _probe_seq := 0
var _probe_timer := 0.0
var _ka_timer := 0.0
var _last_ack := 0.0
var _seen_tickets := {}      ## ticket hex -> time
var _todo: Array = []        ## [time, Callable]
var _clock := 0.0

func start(address: String, local_port: int) -> void:
	stop()
	relay_address = address
	local_game_port = local_port
	var a := RelayProto.split_address(address, RelayServer.DEFAULT_PORT)
	if a.is_empty() or int(a.port) == 0: _enter(S.FAILED); return
	relay_port = a.port
	_io = io_factory.call()
	if _io.open(0) != OK: _enter(S.FAILED); return
	if str(a.host).is_valid_ip_address(): relay_ip = a.host; _begin_register()
	else:
		_resolve_id = IP.resolve_hostname_queue_item(a.host)
		_enter(S.RESOLVING)

func stop() -> void:
	if _io != null and _io.is_open() and _sid != 0 and state in [S.PROBING, S.READY]:
		var p := _host_packet(RelayProto.T.CLOSE, 0)
		for i in 3: _io.send(relay_ip, relay_port, p)
	if _resolve_id >= 0: IP.erase_resolve_item(_resolve_id); _resolve_id = -1
	if _io != null: _io.close()
	_io = null; _sid = 0; _key = PackedByteArray(); code = ""; public_game = ""; public_control_ip = ""
	_todo.clear(); _seen_tickets.clear()
	if state != S.OFF: _enter(S.OFF)

func is_ready() -> bool: return state == S.READY

## The code as players read it: "K7Q-M4D", plus "@relay" when this relay is not the default one.
func display_code(default_relay: String) -> String:
	if code == "": return ""
	var c := RelayProto.pretty(code)
	return c if same_relay(relay_address, default_relay) else c + "@" + relay_address

static func same_relay(a: String, b: String) -> bool:
	var x := RelayProto.split_address(a, RelayServer.DEFAULT_PORT)
	var y := RelayProto.split_address(b, RelayServer.DEFAULT_PORT)
	return not x.is_empty() and not y.is_empty() and str(x.host).to_lower() == str(y.host).to_lower() and x.port == y.port

func _enter(s: int) -> void:
	if state == s: return
	state = s
	changed.emit()

func _process(dt: float) -> void:
	if state == S.OFF: return
	step(dt)

## One tick; tests call it directly.
func step(dt: float) -> void:
	_clock += dt
	if _io == null: return
	if state == S.RESOLVING:
		var st := IP.get_resolve_item_status(_resolve_id)
		if st == IP.RESOLVER_STATUS_DONE:
			relay_ip = IP.get_resolve_item_address(_resolve_id)
			IP.erase_resolve_item(_resolve_id); _resolve_id = -1
			if relay_ip == "": _enter(S.FAILED)
			else: _begin_register()
		elif st == IP.RESOLVER_STATUS_ERROR or st == IP.RESOLVER_STATUS_NONE:
			IP.erase_resolve_item(_resolve_id); _resolve_id = -1
			_enter(S.FAILED)
		return
	for p in _io.recv(): _on_packet(p[0], p[1], p[2])
	for i in range(_todo.size() - 1, -1, -1):
		if _todo[i][0] <= _clock:
			var fn: Callable = _todo[i][1]
			_todo.remove_at(i)
			fn.call()
	match state:
		S.REGISTERING, S.FAILED, S.LOST:
			_timer -= dt
			if _timer <= 0.0: _send_register()
		S.PROBING, S.READY:
			_probe_timer -= dt; _ka_timer -= dt
			if _probe_timer <= 0.0: _send_probe()
			if _ka_timer <= 0.0: _ka_timer = KEEPALIVE; _send_keepalive()
			if _clock - _last_ack > LOST_AFTER: _lose()
	if _clock > 120.0:   # forget old tickets
		for k in _seen_tickets.keys(): if _clock - _seen_tickets[k] > 120.0: _seen_tickets.erase(k)

func _begin_register() -> void:
	_tries = 0; _timer = 0.0
	_enter(S.REGISTERING)

func _send_register() -> void:
	if state == S.LOST: _begin_register()
	_tries += 1
	if _tries > 6:
		failures += 1; _tries = 0; _timer = 12.0
		_enter(S.FAILED); return
	_timer = 1.5
	if _tries == 1 or _nonce.is_empty(): _nonce = RelayProto.random_bytes(RelayProto.NONCE_BYTES)
	var p := RelayProto.new_packet(RelayProto.T.REGISTER, RelayProto.MIN_REQUEST)
	for i in 8: p[2 + i] = _nonce[i]
	p[10] = RelayProto.VERSION
	_io.send(relay_ip, relay_port, p)

func _lose() -> void:
	_sid = 0; _key = PackedByteArray(); code = ""; public_game = ""
	_enter(S.LOST)
	_timer = 0.0

## [type][sid][seq][mac] padded to the minimum request size.
func _host_packet(type: int, seq: int) -> PackedByteArray:
	var p := RelayProto.new_packet(type, RelayProto.MIN_REQUEST)
	p.encode_u32(2, _sid); p.encode_u32(6, seq)
	RelayProto.seal(_key, p, 10)
	return p

func _send_probe() -> void:
	_probe_timer = 1.0 if state == S.PROBING else 8.0
	_probe_seq += 1
	if game_send.is_valid(): game_send.call(relay_ip, relay_port, _host_packet(RelayProto.T.PROBE, _probe_seq))

func _send_keepalive() -> void:
	_ka_seq += 1
	_io.send(relay_ip, relay_port, _host_packet(RelayProto.T.KEEPALIVE, _ka_seq))

func _on_packet(ip: String, src_port: int, d: PackedByteArray) -> void:
	if ip != relay_ip or src_port != relay_port or d.size() < 2 or d[0] != RelayProto.MAGIC: return
	match d[1]:
		RelayProto.T.REGISTERED:
			if d.size() < 40 or state not in [S.REGISTERING, S.FAILED] or d.slice(2, 10) != _nonce: return
			_sid = d.decode_u32(10); _key = d.slice(14, 30)
			code = d.slice(30, 36).get_string_from_ascii(); data_port = d.decode_u16(36)
			_last_ack = _clock; _ka_timer = 0.0; _probe_timer = 0.0
			_enter(S.PROBING)
			changed.emit()
		RelayProto.T.ACK, RelayProto.T.PROBED:
			if d.size() < 36 or d.decode_u32(2) != _sid or not RelayProto.verify(_key, d, 28): return
			_last_ack = _clock
			if d[1] == RelayProto.T.PROBED:
				var was := public_game
				public_game = "%s:%d" % [RelayProto.get_ip(d, 10), d.decode_u16(26)]
				if state == S.PROBING: _enter(S.READY)
				elif was != public_game: changed.emit()
			else:
				var cip := RelayProto.get_ip(d, 10)
				if cip != public_control_ip: public_control_ip = cip; changed.emit()
		RelayProto.T.PUNCH: _on_punch(d)
		RelayProto.T.ERROR:
			if d.size() >= 11 and d.slice(2, 10) == _nonce and state == S.REGISTERING and d[10] == RelayProto.Err.RELAY_BUSY:
				failures += 1; _tries = 3; _enter(S.FAILED); _timer = 20.0

func _on_punch(d: PackedByteArray) -> void:
	if d.size() < 45 or d.decode_u32(2) != _sid or not RelayProto.verify(_key, d, 37): return
	var ticket := d.slice(11, 19)
	var th := ticket.hex_encode()
	if _seen_tickets.has(th + str(d[10])): return
	if _seen_tickets.size() > 512: _seen_tickets.clear()
	_seen_tickets[th + str(d[10])] = _clock
	var target_port := d.decode_u16(35)
	if target_port == 0 or not game_send.is_valid(): return
	if d[10] == RelayProto.Mode.DIRECT:
		var ip := RelayProto.get_ip(d, 19)
		if ip == "" or RelayProto.is_zero(d.slice(19, 35)): return
		punches += 1
		var pk := RelayProto.new_packet(RelayProto.T.PUNCH_PACKET, 18)
		for i in 8: pk[2 + i] = ticket[i]
		for t in HELLO_AT: _todo.append([_clock + t, func(): game_send.call(ip, target_port, pk)])
	elif d[10] == RelayProto.Mode.RELAYED:
		relayed += 1
		var hello := RelayProto.new_packet(RelayProto.T.HOST_HELLO, 18)
		for i in 8: hello[2 + i] = ticket[i]
		RelayProto.seal(_key, hello, 10)
		var rip := relay_ip
		for t in HELLO_AT: _todo.append([_clock + t, func(): game_send.call(rip, target_port, hello)])

## Plain-language line for the host dialog and the Tab screen.
func status_text(default_relay := "") -> String:
	match state:
		S.OFF: return ""
		S.RESOLVING, S.REGISTERING: return "Contacting the join-code service..."
		S.PROBING: return "Join-code service found, checking how friends can reach you..."
		S.READY:
			var mine := public_game.split(":")
			var open := not mine.is_empty() and mine[-1] == str(local_game_port) and not Services.is_private_address(public_game.rsplit(":", true, 1)[0])
			var how := "Your connection looks directly reachable, so friends will usually connect straight to you." if open else \
				"Friends connect straight to you when your router allows it, and through the relay when it does not. Nothing to set up."
			return "Friends anywhere can join with the code %s. %s" % [display_code(default_relay), how]
		S.LOST: return "The join-code service stopped answering. Trying to get a new code..."
		S.FAILED:
			if RelayProto.split_address(relay_address, RelayServer.DEFAULT_PORT).is_empty(): return "The join-code service address \"%s\" is not a valid address. Check relay_address in your settings. Friends can still join with the LAN code or your address." % relay_address
			return "The join-code service at %s did not answer. Friends can still join with the LAN code or your address. Retrying..." % relay_address
	return ""
