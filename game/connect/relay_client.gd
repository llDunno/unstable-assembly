class_name RelayClient
extends Node
## The joining side of the join-code relay. `join(code, relay)` asks the relay where the host is and opens this player's router
## for the host's answer by sending punching packets from a UDP port. That port is then handed to the game (`direct_ready`), which
## connects from the same port, so the router lets the host's replies in. If that does not work within a few seconds the
## caller says so with `use_relay()` and the game talks to the host through the relay instead (`relay_ready`).
signal status(text: String)
signal direct_ready(ip: String, port: int, local_port: int)
signal relay_ready(ip: String, port: int, local_port: int)
signal failed(text: String)

enum S { IDLE, RESOLVING, JOINING, PUNCHING, DIRECT, ASKING_RELAY, RELAY, FAILED }
var state := S.IDLE
var io_factory: Callable = func() -> RelayIO: return RelayIO.new()
var force_relay := false
var relay_ip := ""
var relay_port := 0
var relay_possible := false
var host_ip := ""
var host_port := 0
var local_port := 0
var code := ""

var _io: RelayIO
var _resolve_id := -1
var _nonce := PackedByteArray()
var _ticket := PackedByteArray()
var _tries := 0
var _timer := 0.0
var _clock := 0.0
var _todo: Array = []

func join(join_code: String, relay_address: String) -> void:
	_reset()
	code = RelayProto.clean_code(join_code)
	var a := RelayProto.split_address(relay_address, RelayServer.DEFAULT_PORT)
	if code == "" or a.is_empty() or int(a.port) == 0:
		_fail("That is not a valid join code."); return
	relay_port = a.port
	_io = io_factory.call()
	if _io.open(0) != OK: _fail("Could not open a network port on this computer."); return
	local_port = _io.local_port()
	if str(a.host).is_valid_ip_address(): relay_ip = a.host; _begin_join()
	else:
		_resolve_id = IP.resolve_hostname_queue_item(a.host)
		_enter(S.RESOLVING, "Looking up the join-code service...")

func cancel() -> void:
	_reset()

func _reset() -> void:
	if _resolve_id >= 0: IP.erase_resolve_item(_resolve_id); _resolve_id = -1
	if _io != null: _io.close()
	_io = null; _todo.clear(); state = S.IDLE; local_port = 0; _ticket = PackedByteArray()

func _enter(s: int, text: String) -> void:
	state = s
	if text != "": status.emit(text)

func _fail(text: String) -> void:
	if _io != null: _io.close()
	_io = null; _todo.clear()
	state = S.FAILED
	failed.emit(text)

func _process(dt: float) -> void:
	if state != S.IDLE and state != S.FAILED: step(dt)

func step(dt: float) -> void:
	_clock += dt
	if state == S.RESOLVING:
		var st := IP.get_resolve_item_status(_resolve_id)
		if st == IP.RESOLVER_STATUS_DONE:
			relay_ip = IP.get_resolve_item_address(_resolve_id)
			IP.erase_resolve_item(_resolve_id); _resolve_id = -1
			if relay_ip == "": _fail("The join-code service address could not be found.")
			else: _begin_join()
		elif st != IP.RESOLVER_STATUS_WAITING:
			IP.erase_resolve_item(_resolve_id); _resolve_id = -1
			_fail("The join-code service address could not be found.")
		return
	if _io == null: return
	for p in _io.recv(): _on_packet(p[0], p[1], p[2])
	for i in range(_todo.size() - 1, -1, -1):
		if _todo[i][0] <= _clock:
			var fn: Callable = _todo[i][1]
			_todo.remove_at(i)
			fn.call()
	if state == S.JOINING or state == S.ASKING_RELAY:
		_timer -= dt
		if _timer <= 0.0: _send_request()

func _begin_join() -> void:
	_tries = 0; _timer = 0.0
	_enter(S.JOINING, "Looking up the code...")

func _send_request() -> void:
	_tries += 1
	if _tries > 6:
		_fail("The join-code service did not answer. Check your internet connection and the address of the service."); return
	_timer = 0.8
	if _tries == 1: _nonce = RelayProto.random_bytes(RelayProto.NONCE_BYTES)
	if state == S.JOINING:
		var p := RelayProto.new_packet(RelayProto.T.JOIN, RelayProto.MIN_REQUEST)
		for i in 8: p[2 + i] = _nonce[i]
		for i in RelayProto.CODE_LEN: p[10 + i] = code.unicode_at(i)
		p[16] = RelayProto.VERSION
		_io.send(relay_ip, relay_port, p)
	else:
		var p := RelayProto.new_packet(RelayProto.T.RELAY_REQ, RelayProto.MIN_REQUEST)
		for i in 8: p[2 + i] = _nonce[i]
		for i in 8: p[10 + i] = _ticket[i]
		_io.send(relay_ip, relay_port, p)

func _on_packet(ip: String, src_port: int, d: PackedByteArray) -> void:
	if ip != relay_ip or src_port != relay_port or d.size() < 10 or d[0] != RelayProto.MAGIC or d.slice(2, 10) != _nonce: return
	match d[1]:
		RelayProto.T.JOINED:
			if state != S.JOINING or d.size() < 37: return
			_ticket = d.slice(10, 18)
			host_ip = RelayProto.get_ip(d, 18); host_port = d.decode_u16(34)
			relay_possible = d[36] != 0
			if host_ip == "" or host_port == 0: _fail("The relay sent an unusable answer."); return
			if force_relay and relay_possible: use_relay(); return
			_enter(S.PUNCHING, "Found the game. Connecting...")
			var pk := RelayProto.new_packet(RelayProto.T.PUNCH_PACKET, 18)
			for i in 8: pk[2 + i] = _ticket[i]
			for t in [0.0, 0.12, 0.3]: _todo.append([_clock + t, func(): if _io != null: _io.send(host_ip, host_port, pk)])
			_todo.append([_clock + 0.32, _hand_over_direct])
		RelayProto.T.RELAYED:
			if state != S.ASKING_RELAY or d.size() < 14: return
			var dp := d.decode_u16(10)
			if dp == 0: _fail("The relay sent an unusable answer."); return
			var hello := RelayProto.new_packet(RelayProto.T.DATA_HELLO, 18)
			for i in 8: hello[2 + i] = _ticket[i]
			for t in [0.0, 0.1, 0.25]: _todo.append([_clock + t, func(): if _io != null: _io.send(relay_ip, dp, hello)])
			_todo.append([_clock + 0.3, _hand_over_relay.bind(dp)])
			_enter(S.RELAY, "")
		RelayProto.T.ERROR:
			if d.size() < 11: return
			_fail(error_text(d[10]))

func _hand_over_direct() -> void:
	if state != S.PUNCHING: return
	var lp := _io.local_port()
	_io.close(); _io = null
	state = S.DIRECT
	direct_ready.emit(host_ip, host_port, lp)

func _hand_over_relay(dp: int) -> void:
	if state != S.RELAY: return
	var lp := _io.local_port()
	_io.close(); _io = null
	relay_ready.emit(relay_ip, dp, lp)

## The direct connection did not come up: carry the game through the relay. The game must have released its port first.
func use_relay() -> void:
	if _ticket.is_empty() or state not in [S.DIRECT, S.PUNCHING, S.JOINING]:
		return
	if not relay_possible:
		_fail("Your connection and the host's connection do not allow a direct link, and the relay has no free capacity right now. Try again in a minute."); return
	if _io == null:
		_io = io_factory.call()
		if _io.open(local_port) != OK and _io.open(0) != OK: _fail("Could not open a network port on this computer."); return
		local_port = _io.local_port()
	_tries = 0; _timer = 0.0
	_enter(S.ASKING_RELAY, "A direct link did not work. Going through the relay...")

static func error_text(err: int) -> String:
	match err:
		RelayProto.Err.UNKNOWN_CODE: return "No game is using that code. Check the letters, or ask the host for the current code."
		RelayProto.Err.RATE_LIMITED: return "Too many tries in a row. Wait a minute and try again."
		RelayProto.Err.HOST_NOT_READY: return "The host is still getting ready. Try again in a few seconds."
		RelayProto.Err.SESSION_FULL: return "That game cannot take more people through the relay right now."
		RelayProto.Err.RELAY_BUSY: return "The join-code service is busy. Try again in a minute."
		RelayProto.Err.BAD_VERSION: return "This game version is too old or too new for the join-code service. Update the game."
		RelayProto.Err.BAD_TICKET: return "The relay does not know this attempt any more. Try again."
	return "The join-code service refused the request."
