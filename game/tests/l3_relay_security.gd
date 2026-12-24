extends Node
## Hostile traffic against the relay: forged and replayed host messages, code guessing, ticket theft, slot spoofing, amplification,
## floods, random garbage. Real sockets on 127.0.0.x, no routers needed.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/l3_relay_security.gd
const PORT := 31230
var _fails := 0
var _relay: RelayServer

func _check(ok: bool, what: String) -> void:
	if not ok: _fails += 1; print("[test] FAIL ", what)

func _pump(n := 6) -> void:
	for i in n:
		OS.delay_msec(4)
		_relay.poll()

func _sock(ip: String) -> RelayIO:
	var s := RelayIO.new()
	s.open(0, ip)
	return s

func _send(s: RelayIO, p: PackedByteArray, port := PORT) -> Array:
	s.send("127.0.0.1", port, p)
	_pump()
	return s.recv()

func _register(s: RelayIO) -> Dictionary:
	var p := RelayProto.new_packet(RelayProto.T.REGISTER, RelayProto.MIN_REQUEST)
	var nonce := RelayProto.random_bytes(8)
	for i in 8: p[2 + i] = nonce[i]
	p[10] = RelayProto.VERSION
	var r := _send(s, p)
	if r.is_empty() or r[0][2][1] != RelayProto.T.REGISTERED: return {}
	var d: PackedByteArray = r[0][2]
	return {"sid": d.decode_u32(10), "key": d.slice(14, 30), "code": d.slice(30, 36).get_string_from_ascii(), "nonce": nonce}

func _host_msg(type: int, sid: int, seq: int, key: PackedByteArray) -> PackedByteArray:
	var p := RelayProto.new_packet(type, RelayProto.MIN_REQUEST)
	p.encode_u32(2, sid); p.encode_u32(6, seq)
	RelayProto.seal(key, p, 10)
	return p

func _join_packet(code: String) -> PackedByteArray:
	var p := RelayProto.new_packet(RelayProto.T.JOIN, RelayProto.MIN_REQUEST)
	var nonce := RelayProto.random_bytes(8)
	for i in 8: p[2 + i] = nonce[i]
	for i in 6: p[10 + i] = code.unicode_at(i)
	p[16] = RelayProto.VERSION
	return p

func _ready() -> void:
	_relay = RelayServer.new()
	_relay.auto_poll = false; _relay.port = PORT; _relay.bind_ip = "127.0.0.1"; _relay.slots = 4; _relay.log_stats = false
	_check(_relay.start() == OK, "relay starts")
	_sessions_and_replays()
	_guessing()
	_tickets_and_slots()
	_amplification_and_floods()
	_fuzz()
	_expiry()
	_relay.stop()
	print("[test] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)

func _sessions_and_replays() -> void:
	var host := _sock("127.0.0.2")
	var s := _register(host)
	_check(not s.is_empty() and s.code.length() == 6, "host gets a code")
	for c in s.code: _check(RelayProto.ALPHABET.contains(c), "code symbol %s is from the alphabet" % c)
	_check(RelayProto.clean_code(RelayProto.pretty(s.code).to_lower()) == s.code, "code survives typing in lower case with a dash")
	var game := _sock("127.0.0.2")
	# a valid keepalive is answered, a replay of the same sequence number is not
	var ka := _host_msg(RelayProto.T.KEEPALIVE, s.sid, 1, s.key)
	var r := _send(host, ka)
	_check(r.size() == 1 and r[0][2][1] == RelayProto.T.ACK and RelayProto.verify(s.key, r[0][2], 28), "keepalive is answered and the answer carries a valid MAC")
	var bad0: int = _relay.counters.dropped_bad
	r = _send(host, ka)
	_check(r.is_empty() and _relay.counters.dropped_bad == bad0 + 1, "a replayed keepalive is ignored")
	# a stranger without the key
	var stranger := _sock("127.0.0.66")
	var wrong := RelayProto.random_bytes(16)
	r = _send(stranger, _host_msg(RelayProto.T.KEEPALIVE, s.sid, 99, wrong))
	_check(r.is_empty(), "keepalive with a wrong key gets no answer")
	_send(stranger, _host_msg(RelayProto.T.PROBE, s.sid, 99, wrong))
	_check(_relay._sessions[s.sid].game_port == 0, "a forged probe cannot set the game address")
	_send(stranger, _host_msg(RelayProto.T.CLOSE, s.sid, 100, wrong))
	_check(_relay._sessions.has(s.sid), "a forged close does not end the session")
	var tampered := _host_msg(RelayProto.T.KEEPALIVE, s.sid, 5, s.key)
	tampered[7] ^= 1
	_check(_send(host, tampered).is_empty(), "a keepalive with one flipped bit is ignored")
	# the real probe, from the game socket, is accepted and reported on the control socket
	game.send("127.0.0.1", PORT, _host_msg(RelayProto.T.PROBE, s.sid, 1, s.key))
	_pump()
	var seen := host.recv()
	_check(seen.size() == 1 and seen[0][2][1] == RelayProto.T.PROBED and RelayProto.verify(s.key, seen[0][2], 28), "probe is reported to the control socket with a MAC")
	_check(_relay._sessions[s.sid].game_port == game.local_port(), "the relay learned the game socket address")
	# a stranger cannot take the game address over with an old (replayed) probe either
	stranger.send("127.0.0.1", PORT, _host_msg(RelayProto.T.PROBE, s.sid, 1, s.key))
	_pump()
	_check(_relay._sessions[s.sid].game_port == game.local_port(), "a replayed probe from another address changes nothing")
	# the close with the real key works
	_send(host, _host_msg(RelayProto.T.CLOSE, s.sid, 7, s.key))
	_check(not _relay._sessions.has(s.sid), "the host can close its session")
	for x in [host, game, stranger]: x.close()

func _guessing() -> void:
	var host := _sock("127.0.0.3")
	var s := _register(host)
	var game := _sock("127.0.0.3")
	game.send("127.0.0.1", PORT, _host_msg(RelayProto.T.PROBE, s.sid, 1, s.key)); _pump()
	var guesser := _sock("127.0.0.67")
	var unknown := 0
	var limited := 0
	for i in 20:
		var r := _send(guesser, _join_packet(RelayProto.random_code()))
		if r.is_empty(): continue
		if r[0][2][1] == RelayProto.T.ERROR:
			if r[0][2][10] == RelayProto.Err.UNKNOWN_CODE: unknown += 1
			elif r[0][2][10] == RelayProto.Err.RATE_LIMITED: limited += 1
	_check(unknown <= _relay.failed_per_minute and limited >= 1, "guessing codes is cut off after %d misses (%d unknown, %d limited)" % [_relay.failed_per_minute, unknown, limited])
	var r2 := _send(guesser, _join_packet(s.code))
	_check(r2.is_empty() or r2[0][2][1] == RelayProto.T.ERROR, "a blocked guesser does not even get the right code answered")
	var friend := _sock("127.0.0.68")
	var r3 := _send(friend, _join_packet(s.code))
	_check(not r3.is_empty() and r3[0][2][1] == RelayProto.T.JOINED, "another address is unaffected and joins")
	var old := _join_packet("222222")
	old[16] = 9
	_check(_send(friend, old)[0][2][10] == RelayProto.Err.BAD_VERSION, "wrong protocol version is refused")
	for x in [host, game, guesser, friend]: x.close()

func _tickets_and_slots() -> void:
	var host := _sock("127.0.0.4")
	var s := _register(host)
	var game := _sock("127.0.0.4")
	game.send("127.0.0.1", PORT, _host_msg(RelayProto.T.PROBE, s.sid, 1, s.key)); _pump()
	var client := _sock("127.0.0.69")
	var r := _send(client, _join_packet(s.code))
	_check(not r.is_empty() and r[0][2][1] == RelayProto.T.JOINED, "client joins")
	var ticket: PackedByteArray = r[0][2].slice(10, 18)
	var punches := host.recv()
	var punch_ok := false
	for p in punches: if p[2][1] == RelayProto.T.PUNCH and RelayProto.verify(s.key, p[2], 37): punch_ok = true
	_check(punch_ok, "the host is told about the client with a MAC'd notice")
	# someone else with the ticket
	var thief := _sock("127.0.0.70")
	var rq := RelayProto.new_packet(RelayProto.T.RELAY_REQ, RelayProto.MIN_REQUEST)
	var nonce := RelayProto.random_bytes(8)
	for i in 8: rq[2 + i] = nonce[i]; rq[10 + i] = ticket[i]
	var rt := _send(thief, rq)
	_check(not rt.is_empty() and rt[0][2][1] == RelayProto.T.ERROR and rt[0][2][10] == RelayProto.Err.BAD_TICKET, "a stolen ticket does not give a relay slot to another address")
	_check(_relay.alloc_count() == 0, "no slot was allocated for the thief")
	var rr := _send(client, rq)
	_check(not rr.is_empty() and rr[0][2][1] == RelayProto.T.RELAYED, "the owner gets a relay slot")
	_check(_relay.alloc_count() == 1, "one slot allocated")
	var slot := 0
	for a in _relay._allocs.values(): slot = a.port
	# the host side of the slot: junk and forged hellos are dropped, the real hello opens it
	var bad0: int = _relay.counters.dropped_bad
	var attacker := _sock("127.0.0.71")
	attacker.send("127.0.0.1", slot, "hello".to_utf8_buffer())
	var forged := RelayProto.new_packet(RelayProto.T.HOST_HELLO, 18)
	for i in 8: forged[2 + i] = ticket[i]
	RelayProto.seal(RelayProto.random_bytes(16), forged, 10)
	attacker.send("127.0.0.1", slot, forged)
	_pump()
	_check(_relay.counters.dropped_bad >= bad0 + 2, "junk and a forged hello on a slot are dropped")
	for a in _relay._allocs.values(): _check(a.host_port == 0, "the slot is still closed to everyone")
	var hello := RelayProto.new_packet(RelayProto.T.HOST_HELLO, 18)
	for i in 8: hello[2 + i] = ticket[i]
	RelayProto.seal(s.key, hello, 10)
	game.send("127.0.0.1", slot, hello); _pump()
	for a in _relay._allocs.values(): _check(a.host_port == game.local_port(), "the real hello opens the slot to the host")
	# the client side: a hello from another address is ignored, from the owner it binds
	var dh := RelayProto.new_packet(RelayProto.T.DATA_HELLO, 18)
	for i in 8: dh[2 + i] = ticket[i]
	thief.send("127.0.0.1", PORT + 1, dh); _pump()
	for a in _relay._allocs.values(): _check(a.client_port == 0, "a data hello from another address does not bind")
	client.send("127.0.0.1", PORT + 1, dh); _pump()
	for a in _relay._allocs.values(): _check(a.client_port == client.local_port(), "the owner's data hello binds")
	# forwarding works both ways, and a third party cannot inject
	client.send("127.0.0.1", PORT + 1, "to-host".to_utf8_buffer()); _pump()
	var got := game.recv()
	_check(got.size() == 1 and got[0][2].get_string_from_ascii() == "to-host" and got[0][1] == slot, "client packet reaches the host from the slot address")
	game.send("127.0.0.1", slot, "to-client".to_utf8_buffer()); _pump()
	got = client.recv()
	_check(got.size() == 1 and got[0][2].get_string_from_ascii() == "to-client" and got[0][1] == PORT + 1, "host packet reaches the client from the data port")
	attacker.send("127.0.0.1", slot, "inject".to_utf8_buffer()); _pump()
	_check(client.recv().is_empty(), "a stranger cannot inject packets towards the client")
	thief.send("127.0.0.1", PORT + 1, "inject".to_utf8_buffer()); _pump()
	_check(game.recv().is_empty(), "a stranger cannot inject packets towards the host")
	# bandwidth cap per client
	var big := PackedByteArray(); big.resize(1200)
	var passed := 0
	for i in 4000:
		client.send("127.0.0.1", PORT + 1, big)
		if i % 200 == 0: _relay.poll()
	_pump(10)
	passed = game.recv().size()
	_check(passed < 4000 and _relay.counters.dropped_rate > 0, "a flood through one slot is capped (%d of 4000 got through)" % passed)
	for x in [host, game, client, thief, attacker]: x.close()

func _amplification_and_floods() -> void:
	var s := _sock("127.0.0.72")
	for size in [0, 1, 2, 10, 40, 63]:
		var p := RelayProto.new_packet(RelayProto.T.REGISTER, maxi(size, 2)); p.resize(size)
		if size >= 2: p[0] = RelayProto.MAGIC; p[1] = RelayProto.T.REGISTER
		s.send("127.0.0.1", PORT, p)
	_pump()
	_check(s.recv().is_empty(), "requests shorter than the answer get no answer (no amplification)")
	var big := RelayProto.new_packet(RelayProto.T.REGISTER, 200)
	s.send("127.0.0.1", PORT, big); _pump()
	_check(s.recv().is_empty(), "oversized requests get no answer")
	# register flood from one address
	var f := _sock("127.0.0.73")
	var ok := 0
	for i in 40:
		var r := _register(f)
		if not r.is_empty(): ok += 1
	_check(ok <= _relay.max_sessions_per_ip and ok >= 1, "one address can hold at most %d sessions (got %d)" % [_relay.max_sessions_per_ip, ok])
	# packet flood from one address
	var d0: int = _relay.counters.dropped_rate
	var junk := RelayProto.new_packet(0x55, 64)
	for i in 3000: f.send("127.0.0.1", PORT, junk)
	_pump(20)
	_check(_relay.counters.dropped_rate > d0 + 500, "a packet flood from one address is dropped (%d dropped)" % (_relay.counters.dropped_rate - d0))
	s.close(); f.close()

func _fuzz() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 1234
	var now := _relay._now()
	var before := _relay.table_sizes()
	var valid := [RelayProto.T.REGISTER, RelayProto.T.KEEPALIVE, RelayProto.T.PROBE, RelayProto.T.CLOSE, RelayProto.T.JOIN, RelayProto.T.RELAY_REQ, RelayProto.T.DATA_HELLO, RelayProto.T.HOST_HELLO]
	_relay.ip_rate = 1.0e9; _relay.global_rate = 1.0e9; _relay.register_per_minute = 1000000; _relay.join_per_minute = 1000000; _relay.failed_per_minute = 1000000
	for i in 30000:
		var n := rng.randi_range(0, 160)
		var d := PackedByteArray(); d.resize(n)
		for j in n: d[j] = rng.randi() & 255
		if n >= 2 and i % 3 != 0: d[0] = RelayProto.MAGIC; d[1] = valid[rng.randi() % valid.size()]
		var ip := "10.%d.%d.%d" % [rng.randi() % 256, rng.randi() % 256, rng.randi() % 256]
		_relay._on_control(ip, rng.randi_range(1, 65535), d, now)
		_relay._on_data(ip, rng.randi_range(1, 65535), d, now)
	_check(_relay.session_count() <= _relay.max_sessions, "table sizes stay bounded after fuzzing (%d sessions)" % _relay.session_count())
	_check(_relay.table_sizes() <= before + 80000, "rate tables bounded after fuzzing (%d entries)" % _relay.table_sizes())
	_relay.ip_rate = 60.0; _relay.global_rate = 6000.0; _relay.register_per_minute = 8; _relay.join_per_minute = 40; _relay.failed_per_minute = 12
	print("[test] fuzzing: 60000 hostile packets survived")

func _expiry() -> void:
	_relay.advance_clock(100.0); _relay.poll()
	_check(_relay.session_count() == 0, "silent sessions expire (%d left)" % _relay.session_count())
	_check(_relay.alloc_count() == 0 and _relay.ticket_count() == 0, "slots and tickets expire")
	_check(_relay._free_ports.size() == _relay.slots, "relay slots are returned (%d of %d)" % [_relay._free_ports.size(), _relay.slots])
