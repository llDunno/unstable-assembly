extends Node
## Join-code relay against simulated routers (tests/l3_nat.gd), all on 127.0.0.x. For every pair of router kinds the host registers,
## the client joins by code, tries the direct path and falls back to the relay; the test checks which one carried real packets.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/l3_relay_nat.gd
const RELAY_PORT := 31210
const KINDS := ["full", "restricted", "port", "symmetric"]
var _fails := 0
var _relay: RelayServer
var _step_count := 0
var _hosts: Array = []
var _clients: Array = []

func _check(ok: bool, what: String) -> void:
	if not ok: _fails += 1; print("[test] FAIL ", what)

func _ready() -> void:
	_relay = RelayServer.new()
	_relay.auto_poll = false; _relay.port = RELAY_PORT; _relay.bind_ip = "127.0.0.1"; _relay.slots = 8; _relay.log_stats = false
	_check(_relay.start() == OK, "relay starts")
	var n := 0
	var direct_wanted := 0
	for hk in KINDS:
		for ck in KINDS:
			n += 1
			var want := _direct_expected(hk, ck)
			var r := _pair(hk, ck, n)
			if want: direct_wanted += 1
			_check(r.joined, "%s host / %s client: joined" % [hk, ck])
			_check(r.direct == want, "%s host / %s client: direct path expected %s, got %s" % [hk, ck, want, r.direct])
			_check(r.direct or r.relayed, "%s host / %s client: connected one way or the other" % [hk, ck])
			print("[test] %-10s host, %-10s client -> %s" % [hk, ck, "direct" if r.direct else ("relay" if r.relayed else "FAILED")])
			_relay.advance_clock(50.0); _relay.poll()   # let the previous pair's session and slot expire
	_check(_relay.session_count() == 0 and _relay.alloc_count() == 0, "everything expired between pairs (%d sessions, %d slots)" % [_relay.session_count(), _relay.alloc_count()])
	print("[test] %d of %d pairs connect directly, the rest through the relay; relay forwarded %d packets" % [direct_wanted, n, _relay.counters.relay_packets])
	_relay.stop()
	print("[test] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)

## What hole punching can do: a symmetric router on the host side never lets a stranger in; on the client side it only works
## against a host that does not filter by port.
static func _direct_expected(hk: String, ck: String) -> bool:
	if hk == "symmetric": return false
	if ck == "symmetric": return hk in ["full", "restricted"]
	return true

func _pump(host: RelayHost, client: RelayClient, seconds: float, until: Callable = Callable()) -> void:
	var dt := 0.02
	var t := 0.0
	while t < seconds:
		if host != null: host.step(dt)
		if client != null and client.state != RelayClient.S.IDLE and client.state != RelayClient.S.FAILED: client.step(dt)
		_relay.advance_clock(dt); _relay.poll()
		OS.delay_msec(1)
		t += dt
		if until.is_valid() and until.call(): return

## Plays the part of the game: the client pings the host's game socket, the host answers. Returns true when the answer came back.
func _game_exchange(hg: RelayIO, cg: RelayIO, host: RelayHost, client: RelayClient, target_ip: String, target_port: int, seconds: float) -> bool:
	var got := [false]
	var timer := [0.0]
	var tick := func() -> bool:
		timer[0] += 0.02
		if int(timer[0] / 0.02) % 12 == 1: cg.send(target_ip, target_port, "PING".to_utf8_buffer())
		for p in hg.recv():
			if p[2].size() == 4 and p[2].get_string_from_ascii() == "PING": hg.send(p[0], p[1], "PONG".to_utf8_buffer())
		for p in cg.recv():
			if p[2].size() == 4 and p[2].get_string_from_ascii() == "PONG": got[0] = true
		return got[0]
	_pump(host, client, seconds, tick)
	return got[0]

func _pair(hk: String, ck: String, n: int) -> Dictionary:
	var out := {"joined": false, "direct": false, "relayed": false}
	var nat_h := L3NatBox.new(hk, "127.0.0.%d" % (100 + n))
	var nat_c := L3NatBox.new(ck, "127.0.0.%d" % (150 + n))
	var host := RelayHost.new()
	host.io_factory = nat_h.io
	var hg := nat_h.io(); hg.open(0)
	host.game_send = func(ip: String, port: int, b: PackedByteArray): hg.send(ip, port, b)
	host.start("127.0.0.1:%d" % RELAY_PORT, hg.local_port())
	_pump(host, null, 4.0, func(): return host.is_ready())
	_check(host.is_ready(), "%s host: registered and probed" % hk)
	if not host.is_ready(): return out
	var client := RelayClient.new()
	client.io_factory = nat_c.io
	client.join(host.code, "127.0.0.1:%d" % RELAY_PORT)
	var res := {"direct": false, "relay": false, "fail": ""}
	client.direct_ready.connect(func(_i, _p, _l): res.direct = true)
	client.relay_ready.connect(func(_i, _p, _l): res.relay = true)
	client.failed.connect(func(t): res.fail = t)
	_pump(host, client, 4.0, func(): return res.direct or res.fail != "")
	if res.fail != "": print("[test] join failed: ", res.fail); host.stop(); return out
	out.joined = res.direct
	var cg := nat_c.io(); cg.open(client.local_port)
	if _game_exchange(hg, cg, host, client, client.host_ip, client.host_port, 2.5): out.direct = true
	else:
		cg.close()
		client.use_relay()
		_pump(host, client, 4.0, func(): return res.relay or res.fail != "")
		if res.relay:
			var cg2 := nat_c.io(); cg2.open(client.local_port)
			out.relayed = _game_exchange(hg, cg2, host, client, client.relay_ip, client.relay_port + 1, 3.0)
		elif res.fail != "": print("[test] relay failed: ", res.fail)
	host.stop()
	_pump(null, null, 0.1)
	nat_h.close_all(); nat_c.close_all()
	return out
