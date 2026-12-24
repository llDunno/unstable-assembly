extends Node
## Join code round trip, known values, invalid input and parse_target.
var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok: _fails += 1; print("[test] FAIL ", what)

func _ready() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for i in 2000:
		var ip := "%d.%d.%d.%d" % [rng.randi() % 256, rng.randi() % 256, rng.randi() % 256, rng.randi() % 256]
		var port := 1 + rng.randi() % 65535
		var code := JoinCode.encode(ip, port)
		var d := JoinCode.decode(code)
		_check(code.length() == 11 and code[5] == "-", "format %s" % code)
		_check(not d.is_empty() and d.ip == ip and d.port == port, "round trip %s:%d via %s" % [ip, port, code])
		_check(JoinCode.decode(code.to_lower().replace("-", " ")) == d, "case and separators")
	_check(JoinCode.encode("0.0.0.1", 1) == "00000-02001", "smallest value " + JoinCode.encode("0.0.0.1", 1))
	_check(JoinCode.decode(JoinCode.encode("255.255.255.255", 65535)).ip == "255.255.255.255", "largest value")
	_check(JoinCode.decode("OOOOO-OOOO1") == JoinCode.decode("00000-00001"), "look-alike letters")
	for bad in ["", "ABC", "00000-0000", "00000-000011", "UUUUU-UUUUU", "ZZZZZ-ZZZZZ", "00000-00000", "!!!!!-!!!!!", "8AAAA-AAAAA"]:
		_check(JoinCode.decode(bad).is_empty(), "invalid '%s'" % bad)
	for bad in [["1.2.3", 80], ["1.2.3.4", 0], ["1.2.3.4", 70000], ["300.1.1.1", 80], ["a.b.c.d", 80], ["", 80]]:
		_check(JoinCode.encode(bad[0], bad[1]) == "", "encode refuses %s" % str(bad))
	var t := JoinCode.parse_target("192.168.1.20:25000")
	_check(t.host == "192.168.1.20" and t.port == 25000, "ip:port")
	_check(JoinCode.parse_target("10.0.0.5").port == Config.DEFAULT_PORT, "default port")
	_check(JoinCode.parse_target("play.example.com:1234").host == "play.example.com", "hostname")
	var c := JoinCode.encode("10.1.2.3", 24565)
	_check(JoinCode.parse_target(c).host == "10.1.2.3", "code via parse_target")
	for bad in ["", "1.2.3.4:", "1.2.3.4:99999", "bad host:80", ":80"]: _check(JoinCode.parse_target(bad).is_empty(), "parse refuses '%s'" % bad)
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " join codes")
	get_tree().quit(1 if _fails else 0)
