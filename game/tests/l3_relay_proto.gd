extends Node
## Unit tests for the relay wire helpers: codes, typed input, addresses (IPv4 and IPv6), MACs.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/l3_relay_proto.gd
var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok: _fails += 1; print("[test] FAIL ", what)

func _ready() -> void:
	var seen := {}
	for i in 3000:
		var c := RelayProto.random_code()
		_check(c.length() == 6 and RelayProto.clean_code(c) == c, "code %s is clean" % c)
		for ch in c: _check(ch not in "AEIOU01L", "no vowels or look-alikes in %s" % c)
		seen[c] = true
	_check(seen.size() > 2990, "codes are spread out (%d distinct of 3000)" % seen.size())
	_check(RelayProto.parse_join("k7q-m4d").code == "K7QM4D", "lower case and dash")
	_check(RelayProto.parse_join(" K7Q M4D ").code == "K7QM4D", "spaces")
	var j := RelayProto.parse_join("K7Q-M4D@relay.example.com:24581")
	_check(j.code == "K7QM4D" and j.relay == "relay.example.com:24581", "code at relay")
	_check(RelayProto.parse_join("K7Q-M4D@[2001:db8::1]:24580").relay == "[2001:db8::1]:24580", "code at IPv6 relay")
	for bad in ["", "K7Q", "K7Q-M4DD", "AAA-AAA", "00000-00000", "K7Q-M4D@", "K7Q-M4D@bad host", "192.168.1.2", "192.168.1.2:24565", "00AQK-GPA5P"]:
		_check(RelayProto.parse_join(bad).is_empty(), "not a relay code: '%s'" % bad)
	for ip in ["1.2.3.4", "255.255.255.255", "0.0.0.0", "2001:db8:0:0:0:0:0:1", "::1", "fe80::1234:5678", "::", "2001:db8::"]:
		var b := RelayProto.ip_to_bytes(ip)
		_check(b.size() == 16, "%s encodes" % ip)
		var back := RelayProto.bytes_to_ip(b)
		_check(RelayProto.ip_to_bytes(back) == b, "%s survives a round trip (%s)" % [ip, back])
	_check(RelayProto.bytes_to_ip(RelayProto.ip_to_bytes("10.1.2.3")) == "10.1.2.3", "IPv4 text is kept")
	for bad in ["", "1.2.3", "1.2.3.256", "a.b.c.d", "1::2::3", "12345::", "gggg::1", "1:2:3:4:5:6:7:8:9", "::1::"]:
		_check(RelayProto.ip_to_bytes(bad).is_empty(), "invalid address '%s'" % bad)
	_check(RelayProto.split_address("relay.example.com", 24580).port == 24580, "default port")
	_check(RelayProto.split_address("1.2.3.4:99", 1).port == 99, "explicit port")
	_check(RelayProto.split_address("[::1]:99", 1).host == "::1", "bracketed IPv6")
	_check(RelayProto.split_address("::1", 1).host == "::1", "bare IPv6")
	for bad in ["", "a b", "host:xx", "host:70000", "[::1", "ho$t"]: _check(RelayProto.split_address(bad, 1).is_empty(), "bad relay address '%s'" % bad)
	var key := RelayProto.random_bytes(16)
	var p := RelayProto.new_packet(RelayProto.T.KEEPALIVE, 64)
	RelayProto.seal(key, p, 10)
	_check(RelayProto.verify(key, p, 10), "MAC verifies")
	p[3] ^= 1
	_check(not RelayProto.verify(key, p, 10), "MAC detects a changed byte")
	_check(not RelayProto.verify(RelayProto.random_bytes(16), p, 10), "MAC needs the key")
	_check(not RelayProto.verify(key, PackedByteArray([1, 2]), 10), "short packet is not verified (no crash)")
	_check(RelayHost.same_relay("Relay.Example.com", "relay.example.com:24580"), "default port is implied")
	_check(not RelayHost.same_relay("a.com:1", "a.com:2"), "different ports differ")
	_check(Services.shown_code("K7QM4D", "1.2.3.4:24580", "relay.example.com") == "K7Q-M4D@1.2.3.4:24580", "joined via a foreign relay: code carries the relay")
	_check(Services.shown_code("K7QM4D", "Relay.Example.com:24580", "relay.example.com") == "K7Q-M4D", "default relay: plain code")
	var rh := RelayHost.new()
	rh.relay_address = "garbage:::"; rh.state = RelayHost.S.FAILED
	_check(rh.status_text().contains("not a valid address"), "malformed address is reported as such")
	rh.relay_address = "relay.example.com"
	_check(rh.status_text().contains("did not answer"), "unreachable service says did not answer")
	rh.free()
	print("[test] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
