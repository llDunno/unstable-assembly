extends Node
## Network and security regression tests that need no network: key re-encoding, name look-alikes, /trust, wrong-password
## lockout, vote kick by fresh identities, personal records next to server records, join address parsing.
## APPDATA=<empty dir> ./gd run -- --no-ui --test=res://tests/x_net_unit.gd      (run WITHOUT --no-save: it checks the files)
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[xnet] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[xnet] timeout"); get_tree().quit(1))
	Identity.ensure_sync()
	_pem()
	_names()
	_guard()
	_vote()
	_records()
	_parse()
	print("[xnet] unit done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)

func _pem() -> void:
	var pem := Identity.public_pem()
	var chal := Crypto.new().generate_random_bytes(32)
	var dial := "127.0.0.1:24565"
	var sig := Identity.sign(chal, dial, Proto.VERSION)
	var lines := pem.strip_edges().split("\n")
	var b64 := "".join(lines.slice(1, lines.size() - 1))
	var wrapped76 := ""
	for i in range(0, b64.length(), 76): wrapped76 += b64.substr(i, 76) + "\n"
	var variants := {"crlf": pem.strip_edges().replace("\n", "\r\n"), "one line": lines[0] + "\n" + b64 + "\n" + lines[lines.size() - 1],
		"wrap76": lines[0] + "\n" + wrapped76 + lines[lines.size() - 1], "blank line": lines[0] + "\n\n" + "\n".join(lines.slice(1)),
		"trailing spaces": "  \n".join(lines) + "  ", "indented": "\n".join(Array(lines).map(func(l: String) -> String: return "  " + l))}
	_check(Identity.canonical_pem(pem) == pem.strip_edges(), "Godot's own PEM is already canonical, so existing uids stay valid")
	_check(Identity.uid() == Identity.uid_of(pem), "uid of this player is the uid of its PEM")
	for k: String in variants:
		_check(Identity.uid_of(variants[k]) == Identity.uid_of(pem), "PEM written as '%s' gives the same uid" % k)
	_check(Identity.uid_of(pem.substr(0, 40) + ("B" if pem[40] != "B" else "C") + pem.substr(41)) != Identity.uid_of(pem), "a different key gives a different uid")
	_check(Identity.verify(variants.crlf, sig, chal, dial, Proto.VERSION), "the CRLF variant still verifies (so it must map to the same uid)")

func _names() -> void:
	_check(Game.clean_name("Bo\u200bb") == "Bob" and Game.clean_name("Al\u202eice") == "Alice", "zero-width and bidi characters are stripped from names")
	for id in [2, 3]:
		var p := PlayerInfo.new(); p.id = id; p.uid = "uid%d" % id; p.name = ["", "", "Alice", "alice"][id]
		Game.players[id] = p
	_check(Game.name_taken("ALICE") and Game.name_taken("alice") and not Game.name_taken("Bob"), "name_taken ignores case")
	var lm := LogicManager.new()
	_check(lm.set_trusted("Alice", true) and lm.perm.names.size() == 1 and lm.perm.names.has("uid2"), "/trust Alice trusts the exact match only")
	lm.perm.names.clear()
	_check(not lm.set_trusted("ALICE", true) and lm.perm.names.is_empty(), "/trust ALICE with two look-alikes trusts nobody")
	Game.players.erase(3)
	_check(lm.set_trusted("ALICE", true) and lm.perm.names.size() == 1, "one player matching by case is still trusted")
	lm.free()
	Game.players.erase(2)

func _guard() -> void:
	var g := AuthGuard.new()
	var a := ["join:ip:1.2.3.4", "join:uid:aaa"]
	for i in AuthGuard.FREE_TRIES - 1: _check(g.fail(a) == 0.0, "wrong answer %d is free" % (i + 1))
	_check(g.locked_for(a) == 0.0, "not locked before the limit")
	_check(g.fail(a) > 0.0 and g.locked_for(a) > 0.0, "the 5th wrong answer locks the keys")
	_check(g.locked_for(["join:ip:1.2.3.4"]) > 0.0 and g.locked_for(["join:uid:aaa"]) > 0.0, "the lock holds for address and identity separately (a new key or a new address alone does not escape)")
	_check(g.locked_for(["join:ip:9.9.9.9", "join:uid:bbb"]) == 0.0, "other people are not locked")
	var first := g.locked_for(a)
	g.clock_offset += first + 1.0
	_check(g.locked_for(a) == 0.0, "the lock ends after its time")
	var second := g.fail(a)
	_check(second > first, "the next lock is longer (%.0f s then %.0f s)" % [first, second])
	g.succeed(a)
	_check(g.locked_for(a) == 0.0 and g.fail(a) == 0.0, "a right answer clears the count")

func _vote() -> void:
	var s: Services = Game.services
	var m := Moderation.new(s)
	var ps := {}
	for id in [2, 3, 4]:
		var p := PlayerInfo.new(); p.id = id; p.uid = "voter%d" % id; p.name = ["", "", "Victim", "Syb1", "Syb2"][id]
		Game.players[id] = p; ps[id] = p
	m.player_joined(2)
	m._joined[2] = m.now() - 3600.0          # the victim has been here for an hour; the other two just arrived
	m.player_joined(3); m.player_joined(4)
	_check(m.established_count() == 1, "only the long-standing player counts")
	_check(m.vote_kick(ps[3], ps[2]) != "" and m.vote_kick(ps[4], ps[2]) != "" and m.vote.is_empty(), "two brand-new identities cannot start a vote against the old player")
	_check(Game.players.has(2), "the victim is still here")
	for id in [3, 4]: m._joined[id] = m.now() - 3600.0
	_check(m.established_count() == 3, "after a while everyone counts")
	_check(m.vote_kick(ps[3], ps[2]) == "" and m.vote.has("target") and m.vote.yes.size() == 1, "an established player can start a vote")
	m._end_vote()
	for id in ps: Game.players.erase(id)

func _records() -> void:
	DirAccess.make_dir_recursive_absolute("user://x_rec")
	Config.args.erase("no-save")
	# a listen host: its server records and its personal bests live in the same folder
	var srv := Records.new()
	srv.load_server("user://")
	srv.submit("height", "Hosty", 10.0, "meadow", "skystack")
	var c := Records.new()
	c.personal.clear()
	_check(c.personal_path != "user://records.json", "personal bests do not use the server's records.json")
	_check(not c.note_performance("meadow", "skystack", "height", 10.0), "first result is stored")
	_check(c.personal.has("meadow|skystack|height"), "personal best kept in memory")
	var c2 := Records.new()
	_check(c2.personal.get("meadow|skystack|height", 0.0) == 10.0, "personal best survives a restart on a host")
	_check(c2.note_performance("meadow", "skystack", "height", 12.0), "a better result is a personal best, with no script error")
	var s2 := Records.new(); s2.load_server("user://")
	_check(s2.server.has("meadow|skystack|height") and s2.server["meadow|skystack|height"].name == "Hosty", "server records are untouched by personal bests")
	# an old file in the server's format adds nothing
	var f := FileAccess.open("user://x_rec/old.json", FileAccess.WRITE); f.store_string(JSON.stringify({"meadow|skystack|height": {"name": "x", "value": 3.0, "date": "d"}, "a|b|nonsense": 4.0})); f.close()
	var c3 := Records.new(); c3.personal.clear(); c3.personal_path = "user://x_rec/old.json"; c3._read_personal(c3.personal_path)
	_check(c3.personal.is_empty(), "a file holding server records (or unknown keys) is not read as personal bests")
	Config.args["no-save"] = true

func _parse() -> void:
	var cases := {"127.0.0.1:24565": ["127.0.0.1", 24565], "localhost": ["localhost", 24565], "localhost:7000": ["localhost", 7000],
		" 192.168.1.5 :24565": ["192.168.1.5", 24565], "my-server.example.com": ["my-server.example.com", 24565], "10.0.0.2": ["10.0.0.2", 24565]}
	for k: String in cases:
		var t := JoinCode.parse_target(k)
		_check(not t.is_empty() and t.host == cases[k][0] and t.port == cases[k][1], "'%s' parses" % k)
	for bad in ["999.999.999.999:5", "1.2.3:5", "host:0", "host:99999", "", "bad host!:5", "1.2.3.4.5"]:
		_check(JoinCode.parse_target(bad).is_empty(), "'%s' is refused" % bad)
	var code := JoinCode.encode("192.168.1.20", 24565)
	_check(JoinCode.parse_target(code).get("host", "") == "192.168.1.20", "a join code still works")
