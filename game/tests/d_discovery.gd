extends Node
## LAN beacon heard by a listener on the same machine, then master announce / list / expiry / rate limit.
const BEACON_PORT := 25401
const MASTER_PORT := 25402
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	await _beacon()
	await _master()
	_reach()
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " discovery")
	get_tree().quit(1 if _fails else 0)

## 0.7: host-facing reachability sentences for every UPnP outcome.
func _reach() -> void:
	_check("Checking" in Services.reach_text("pending", "", 24565, false, true), "reach: pending says it is checking")
	var ok := Services.reach_text("ok", "203.0.113.5", 24565, false, true)
	_check("anywhere on the internet" in ok and "Wi-Fi" not in ok, "reach: UPnP ok with a public address")
	_check("shares one address" in Services.reach_text("ok", "100.72.1.9", 24565, false, true), "reach: provider-shared address is called out")
	var failed := Services.reach_text("failed", "", 24577, false, true)
	_check("forward UDP port 24577" in failed and "same Wi-Fi" in failed, "reach: failed tells what to forward")
	_check("unless you forward UDP port 24565" in Services.reach_text("", "", 24565, false, false), "reach: no router attempt")
	_check("is forwarded" in Services.reach_text("failed", "", 24565, true, true), "reach: configured public address")
	_check(Services.is_private_address("192.168.1.4") and Services.is_private_address("172.20.0.1") and not Services.is_private_address("172.32.0.1") and not Services.is_private_address("8.8.8.8"), "reach: private ranges")

func _beacon() -> void:
	var listener := LanListener.new(); listener.port = BEACON_PORT
	add_child(listener)
	var beacon := LanBeacon.new(); beacon.port = BEACON_PORT
	beacon.info = func(): return {"name": "Test <server>", "map": "meadow", "mode": "sandbox", "players": 2, "max": 8, "port": 24565, "version": 1, "password": true}
	add_child(beacon)
	var t := 0.0
	while listener.servers.is_empty() and t < 6.0: await _wait(0.2); t += 0.2
	_check(listener.servers.size() == 1, "beacon heard (%.1fs)" % t)
	if not listener.servers.is_empty():
		var s := listener.servers[0]
		_check(s.name == "Test <server>" and s.map == "meadow" and s.players == 2 and s.max == 8 and s.port == 24565 and s.password, "beacon fields")
	await _wait(2.0)
	_check(listener.servers.size() == 1, "same server is not listed twice")
	beacon.queue_free()
	await _wait(LanListener.EXPIRY + 1.5)
	_check(listener.servers.is_empty(), "entry expires after the beacon stops")
	listener.queue_free()

func _master() -> void:
	var m := MasterServer.new(); m.port = MASTER_PORT; m.expiry = 3.0
	add_child(m)
	var c := MasterClient.new(); c.url = "http://127.0.0.1:%d" % MASTER_PORT
	c.info = func(): return {"name": "Announced", "map": "town", "mode": "brawl", "players": 1, "max": 4, "port": 24999, "version": 1, "password": false}
	add_child(c)
	await _wait(0.3)
	c.announce_now()
	await _wait(0.8)
	_check(c.announced_ok == 1 and m.entries.size() == 1, "announce accepted")
	c.fetch_list()
	var res: Array = await c.list_received
	_check(res.size() == 1 and res[0].name == "Announced" and res[0].port == 24999 and res[0].ip == "127.0.0.1", "list returns the server")
	c.announce_now(); await _wait(0.5)
	_check(m.entries.size() == 1, "re-announce refreshes, no duplicate")
	await _wait(3.6)
	c.fetch_list()
	res = await c.list_received
	_check(res.is_empty(), "entry expires")
	# bad input and rate limit with a raw client
	var bad := await _raw("POST /announce HTTP/1.1\r\nContent-Length: 5\r\n\r\nhello")
	_check(bad.begins_with("HTTP/1.1 400"), "bad json rejected: " + bad.get_slice("\r\n", 0))
	var nf := await _raw("GET /nothing HTTP/1.1\r\n\r\n")
	_check(nf.begins_with("HTTP/1.1 404"), "unknown path 404")
	var limited := 0
	for i in 40:
		var r := await _raw("GET /list HTTP/1.1\r\n\r\n")
		if r.begins_with("HTTP/1.1 429"): limited += 1
	_check(limited > 5, "rate limit answers 429 (%d of 40)" % limited)
	c.queue_free(); m.queue_free()

func _raw(req: String) -> String:
	var p := StreamPeerTCP.new()
	p.connect_to_host("127.0.0.1", MASTER_PORT)
	var t := 0.0
	while p.get_status() != StreamPeerTCP.STATUS_CONNECTED and t < 2.0: p.poll(); await get_tree().process_frame; t += 0.016
	p.put_data(req.to_utf8_buffer())
	var out := ""
	t = 0.0
	while t < 2.0:
		p.poll()
		if p.get_status() != StreamPeerTCP.STATUS_CONNECTED: break
		var n := p.get_available_bytes()
		if n > 0: out += p.get_data(n)[1].get_string_from_utf8()
		await get_tree().process_frame; t += 0.016
	return out
