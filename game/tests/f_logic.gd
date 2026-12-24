extends Node
## Server-side logic test: chips, hot swap, wires, loop breaking, permission tiers, budgets, gadgets, saving.
## Run: ./gd run -- --server --port=25601 --no-save --test=res://tests/f_logic.gd
var _pass := 0
var _fail := 0
var w: World
var lm: LogicManager
var fk: Dictionary
var alice: PlayerInfo
var bob: PlayerInfo

func _ok(name: String, cond: bool, extra := "") -> void:
	if cond: _pass += 1
	else:
		_fail += 1; print("FAIL: ", name, " ", extra)

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[f_logic] TIMEOUT"); get_tree().quit(2))
	await get_tree().process_frame
	await _run()
	print("[f_logic] %d passed, %d failed" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func tick(n := 1) -> void:
	for i in n:
		lm.clock += LogicManager.STEP
		lm._step()

func chip(owner: PlayerInfo, code: String, pos := Vector3(10, 5, 10)) -> Gadget:
	var p := FFakes.spawn(w, "gadget_chip", pos, owner.id)
	var g: Gadget = lm.gadgets[p.pid]
	var e := lm.upload_code(g, code)
	if e != "": print("  chip upload failed: ", e)
	return g

func gad(kind: String, owner: PlayerInfo, pos := Vector3(10, 5, 10)) -> Gadget:
	var p := FFakes.spawn(w, "gadget_" + kind, pos, owner.id)
	return lm.gadgets[p.pid]

func _run() -> void:
	w = Game.world
	lm = w.logic
	_ok("server world has logic", lm != null and Net.is_server())
	fk = FFakes.install(w)
	w.factory.pause_unwatched = false   # chips and the game API run where nobody stands (the rule since the factory addendum; the tests put no player near the chips)
	alice = FFakes.player(7, "alice", false, Vector3(10, 5, 10))
	bob = FFakes.player(8, "bob", true, Vector3(10, 5, 12))
	lm.perm.mode = "admins"; lm.perm.names.clear()
	lm.perm.chips = 500
	await _chip_basics()
	await _hot_swap()
	await _wires()
	await _loops()
	await _permissions()
	await _budgets()
	await _gadgets()
	await _saving()
	_borrowed_trust()
	await _session_change()

# --- chips ---
func _chip_basics() -> void:
	var g := chip(alice, "--@inputs A B:number Name:string\n--@outputs Out Vec:vector Msg:string\nfunction on_input(n, v)\n  outputs.Out = inputs.A + inputs.B\n  outputs.Msg = inputs.Name .. '!'\n  outputs.Vec = {x = 1, y = 2, z = inputs.A}\nend")
	_ok("chip runs", g.state == Gadget.S_RUN, g.err)
	_ok("ports parsed", g.in_ports == [["A", "number"], ["B", "number"], ["Name", "string"]] and g.out_ports == [["Out", "number"], ["Vec", "vector"], ["Msg", "string"]], str(g.in_ports))
	lm.deliver(g, "A", 3.0, "number", 0); lm.deliver(g, "B", 4.0, "number", 0); lm.deliver(g, "Name", "hi", "string", 0)
	tick()
	_ok("on_input sets outputs", g.outs.Out == 7.0 and g.outs.Msg == "hi!" and g.outs.Vec == Vector3(1, 2, 3), str(g.outs))
	_ok("input table reflects", g.inputs_t.get_v("A") == 3.0)
	var t := chip(alice, "--@outputs N\nstate.n = 0\nfunction on_tick(dt) state.n = state.n + 1 outputs.N = state.n end")
	tick(10)
	_ok("on_tick at step rate", t.outs.N == 10.0, str(t.outs))
	var idle := chip(alice, "--@outputs N\noutputs.N = 5")
	tick(3)
	_ok("no tick without handler", idle.ops_last < 20 and idle.outs.N == 5.0, str(idle.ops_last))
	var tm := chip(alice, "--@outputs N\nstate.n = 0\ntimer('t', 0.5, true)\nfunction on_timer(name) state.n = state.n + 1 outputs.N = state.n end")
	tick(41)
	_ok("repeating timer fires ~4 times in 2s", tm.outs.N >= 3.0 and tm.outs.N <= 4.0, str(tm.outs.N))
	var once := chip(alice, "--@outputs N\ntimer('o', 0.2, false)\nfunction on_timer() outputs.N = (outputs.N or 0) + 1 end")
	tick(30)
	_ok("one-shot timer fires once", once.outs.N == 1.0, str(once.outs.N))
	var tf := chip(alice, "--@outputs N\ntimer('f', 0.1, false, function(name) outputs.N = 9 end)")
	tick(5)
	_ok("timer callback function", tf.outs.N == 9.0)
	var u := chip(alice, "--@outputs Used:string\nfunction on_use(p) outputs.Used = p.name .. ':' .. p.team end")
	_ok("E on chip with on_use handled", lm.on_use(alice, {"kind": "prop", "ref": u.pid, "dist": 2.0}))
	_ok("on_use received the player", u.outs.Used == "alice:0", str(u.outs))
	_ok("E on chip without on_use not handled", not lm.on_use(alice, {"kind": "prop", "ref": idle.pid, "dist": 2.0}))
	_ok("E too far away refused", not lm.on_use(FFakes.player(9, "far", false, Vector3(90, 5, 90)), {"kind": "prop", "ref": u.pid}))
	_ok("on_use on non-gadget false", not lm.on_use(alice, {"kind": "block", "ref": 0}))
	var bad := chip(alice, "--@inputs A\nfunction on_input(n, v)\n  local t = nil\n  return t.x\nend")
	lm.deliver(bad, "A", 1.0, "number", 0); tick()
	_ok("runtime error halts chip", bad.state == Gadget.S_ERROR and bad.err.contains("line 4") and bad.err.contains("local 't'"), bad.err)
	_ok("error is in status and console", lm.statuses[bad.pid].text.contains("line 4") and bad.console.back().begins_with("ERROR"))
	var e := lm.upload_code(g, "function on_input( oops")
	_ok("compile error reported", e.contains("line 1"), e)
	_ok("old version still runs after rejected upload", g.state == Gadget.S_RUN and g.code.contains("inputs.A + inputs.B"))
	e = lm.upload_code(g, "--@inputs A\nerror('main chunk failed')")
	_ok("runtime error in main chunk rejects upload", e.contains("main chunk failed") and g.state == Gadget.S_RUN and g.in_ports.size() == 3, e)
	lm.deliver(g, "A", 10.0, "number", 0); tick()
	_ok("rejected upload left the chip working", g.outs.Out == 14.0, str(g.outs))
	e = lm.upload_code(g, "--@inputs A:bogus\n")
	_ok("bad header rejected", e.contains("bad port"), e)
	var pr := chip(alice, "print('hello', 42)\nprint(nil)")
	_ok("print reaches the console", pr.console.has("hello\t42") and pr.console.has("nil"), str(pr.console))
	var spam := chip(alice, "for i = 1, 100 do print(i) end")
	_ok("print spam limited", spam.console.size() < 20, str(spam.console.size()))
	await get_tree().process_frame

func _hot_swap() -> void:
	var g := chip(alice, "--@outputs N\nstate.count = (state.count or 0) + 1\nstate.list = {1, 2, 3}\nstate.name = 'x'\nfunction on_tick() end\noutputs.N = state.count")
	_ok("state initialised", g.outs.N == 1.0)
	var old_vm := g.vm
	var e := lm.upload_code(g, "--@outputs N M\nstate.count = (state.count or 0) + 1\nfunction on_tick() outputs.M = #state.list end\noutputs.N = state.count")
	_ok("hot swap ok", e == "", e)
	_ok("state kept across hot swap", g.outs.N == 2.0)
	tick()
	_ok("nested state kept", g.outs.M == 3.0, str(g.outs))
	_ok("new vm installed", g.vm != old_vm)
	_ok("outputs kept across swap", g.outs.N == 2.0 and g.out_ports.size() == 2)
	var lamp := gad("lamp", alice)
	_ok("wire chip->lamp", lm.add_wire(g.pid, "N", lamp.pid, "On", alice.id) == "")
	tick(2)
	_ok("lamp got it", lamp.ins.On == 2.0)
	lm.upload_code(g, "--@outputs N\nfunction on_tick() end")
	_ok("wire kept across swap", lm.wires.size() == 1 and lm.wires[0][2] == lamp.pid)
	_ok("state survives a second swap", g.state_t.get_v("count") == 2.0)
	lm.remove_wires_of(lamp.pid)
	tick(2)
	_ok("removing a wire resets the input", lamp.ins.On == 0.0)

# --- wires ---
func _wires() -> void:
	var btn := gad("button", alice)
	var lamp := gad("lamp", alice, Vector3(12, 5, 10))
	_ok("wire button->lamp", lm.add_wire(btn.pid, "Out", lamp.pid, "On", alice.id) == "")
	_ok("press via E", lm.on_use(alice, {"kind": "prop", "ref": btn.pid}))
	_ok("press sets Out immediately", btn.outs.Out == 1.0)
	_ok("lamp not yet updated (next step)", lamp.ins.On == 0.0)
	tick()
	_ok("lamp on after one step", lamp.ins.On == 1.0)
	_ok("vis queued for clients", lm.vis.has(lamp.pid) and lm.vis[lamp.pid][0] == 1.0, str(lm.vis.get(lamp.pid)))
	tick(11)
	_ok("button released after 0.5 s", btn.outs.Out == 0.0)
	tick(2)
	_ok("lamp off again", lamp.ins.On == 0.0)
	var inv := chip(alice, "--@inputs In\n--@outputs Out\nfunction on_input(n, v) outputs.Out = 1 - v end\noutputs.Out = 1")
	_ok("wire into chip", lm.add_wire(btn.pid, "Out", inv.pid, "In", alice.id) == "")
	_ok("wire chip into lamp replaces the old input wire", lm.add_wire(inv.pid, "Out", lamp.pid, "On", alice.id) == "" and lm.wires.filter(func(x): return x[2] == lamp.pid).size() == 1)
	tick(3)
	_ok("inverter drives lamp on", lamp.ins.On == 1.0, str(lamp.ins))
	lm.on_use(alice, {"kind": "prop", "ref": btn.pid}); tick(3)
	_ok("button press turns lamp off through the chip", lamp.ins.On == 0.0)
	_ok("unknown output refused", lm.add_wire(btn.pid, "Nope", lamp.pid, "On", alice.id) != "")
	_ok("unknown input refused", lm.add_wire(btn.pid, "Out", lamp.pid, "Nope", alice.id) != "")
	_ok("number to vector refused", lm.add_wire(btn.pid, "Out", lamp.pid, "Color", alice.id) != "")
	_ok("others cannot wire my gadgets", lm.add_wire(btn.pid, "Out", lamp.pid, "On", 99) != "")
	_ok("admin can wire anything", lm.add_wire(btn.pid, "Out", lamp.pid, "On", bob.id) == "")
	var scr := gad("screen", alice, Vector3(14, 5, 10))
	_ok("number to string input allowed", lm.add_wire(btn.pid, "Out", scr.pid, "Text", alice.id) == "")
	tick(2)
	_ok("number coerced to string", scr.ins.Text == "0" or scr.ins.Text == "1", str(scr.ins.Text))
	var n := lm.wires.size()
	FFakes.remove(w, scr.pid)
	_ok("removing a gadget removes its wires", lm.wires.size() == n - 1 and not lm.gadgets.has(scr.pid))
	lm._sv_wire_clear(alice.id, [lamp.pid])
	_ok("clear removes wires touching the gadget", lm.wires_of(lamp.pid).is_empty())
	_ok("sync data exists", lm.wires.size() >= 1 and lm.vis.has(lamp.pid))
	var lim: int = lm.perm.limits(false).wires
	var chipn := chip(alice, "--@outputs " + " ".join(range(10).map(func(i): return "O%d" % i)))
	var made := 0
	for i in lim + 5:
		var lamp2 := gad("lamp", alice, Vector3(20 + i % 10, 5, 10 + i / 10))
		if lm.add_wire(chipn.pid, "O%d" % (i % 10), lamp2.pid, "On", alice.id) == "": made += 1
	_ok("per player wire limit enforced", made <= lim and made >= lim - 3, "%d vs %d" % [made, lim])

func _loops() -> void:
	for kv in lm.wires.duplicate(): lm._remove_wire(kv[0], kv[1], kv[2], kv[3])
	var a := chip(alice, "--@inputs In\n--@outputs Out\nfunction on_input(n, v) outputs.Out = 1 - v end\noutputs.Out = 1")
	var b := chip(alice, "--@inputs In\n--@outputs Out\nfunction on_input(n, v) outputs.Out = v end")
	lm.add_wire(a.pid, "Out", b.pid, "In", alice.id); lm.add_wire(b.pid, "Out", a.pid, "In", alice.id)
	var t0 := Time.get_ticks_usec()
	tick(LogicManager.MAX_DEPTH * 3)
	var dt := Time.get_ticks_usec() - t0
	_ok("two-chip feedback loop gets cut", lm.wires.size() < 2, str(lm.wires))
	_ok("loop did not halt the chips", a.state == Gadget.S_RUN and b.state == Gadget.S_RUN)
	_ok("loop handling is cheap (%d us for %d steps)" % [dt, LogicManager.MAX_DEPTH * 3], dt < 400000)
	var s := chip(alice, "--@inputs In\n--@outputs Out\nfunction on_input(n, v) outputs.Out = v + 1 end\noutputs.Out = 1")
	lm.add_wire(s.pid, "Out", s.pid, "In", alice.id)
	tick(LogicManager.MAX_DEPTH * 3)
	_ok("self-wire counting loop gets cut", lm.wires_of(s.pid).is_empty())
	_ok("loop was cut before runaway", s.outs.Out <= LogicManager.MAX_DEPTH + 5, str(s.outs.Out))

# --- permission tiers ---
func _permissions() -> void:
	lm.perm.mode = "admins"
	var g := chip(alice, "--@outputs Out\nfunction on_tick() outputs.Out = game.players()[1].id end")
	_ok("untrusted chip does not have game", g.vm.globals.get("game") == null)
	tick()
	_ok("untrusted chip cannot use game", g.state == Gadget.S_ERROR and g.err.contains("global 'game'"), g.err)
	var fn := chip(alice, "--@outputs R:string\nfunction on_tick() outputs.R = tostring(blocks.get(chip.x, chip.y, chip.z + 50)) end")
	tick()
	_ok("untrusted block read far away fails", fn.state == Gadget.S_ERROR and fn.err.contains("out of range"), fn.err)
	var near := chip(alice, "--@inputs Go\n--@outputs Got:string Ok\nfunction on_input(n, v)\n  blocks.set(chip.x + 3, chip.y, chip.z, 'stone')\n  outputs.Got = blocks.get(chip.x + 3, chip.y, chip.z)\n  outputs.Ok = blocks.set(chip.x + 5, chip.y, chip.z, 'stone') and 1 or 0\nend")
	_ok("near chip compiles", near.state == Gadget.S_RUN, near.err)
	lm.deliver(near, "Go", 1.0, "number", 0); tick()
	_ok("untrusted near block write allowed", near.state == Gadget.S_RUN and fk.voxels.sets.size() >= 1, near.err)
	_ok("second near write works too", near.outs.Ok == 1.0, str(near.outs))
	var far := chip(alice, "function on_tick() blocks.set(chip.x + 40, chip.y, chip.z, 'stone') end")
	tick()
	_ok("untrusted block write 40 m away refused", far.state == Gadget.S_ERROR and far.err.contains("out of range"), far.err)
	fk.mode.deny_x_over = 5
	var before: int = fk.voxels.sets.size()
	lm.deliver(near, "Go", 2.0, "number", 0); tick()
	_ok("mode.can_edit_block is respected", fk.voxels.sets.size() == before, "%d vs %d" % [fk.voxels.sets.size(), before])
	fk.mode.deny_x_over = 1000
	var spawn := chip(alice, "function on_tick() end")
	_ok("no world or engine globals", spawn.vm.globals.get("world") == null and spawn.vm.globals.get("Game") == null and spawn.vm.globals.get("os") == null)
	var rl := chip(alice, "function on_tick() for i = 1, 40 do blocks.set(chip.x + 1, chip.y, chip.z, 'stone') end end")
	var sb: int = fk.voxels.sets.size()
	tick(2)
	_ok("block writes are rate limited (%d)" % (fk.voxels.sets.size() - sb), fk.voxels.sets.size() - sb <= 12 and rl.state == Gadget.S_RUN, rl.err)
	var t := chip(bob, "--@inputs Go\n--@outputs N\nfunction on_input(n, v)\n  local ps = game.players()\n  outputs.N = #ps\n  game.damage(7, 10, 8)\n  game.heal(8, 5)\n  game.teleport(7, 1, 2, 3)\n  game.impulse(7, 0, 5, 0)\n  game.set_team('alice', 2)\n  game.set_loadout(7, {'weapon:blaster', 'block:grass'})\n  game.announce('hi', 1, 0, 0, 2)\n  game.set_block(60, 5, 60, 'stone')\n  game.explode(1, 2, 3, 4, 50)\n  game.kill('bob')\nend")
	_ok("trusted chip has game", t.trusted and t.vm.globals.get("game") != null, t.err)
	lm.deliver(t, "Go", 1.0, "number", 0); tick()
	_ok("trusted game API ran", t.state == Gadget.S_RUN and t.outs.N >= 2.0, t.err)
	_ok("damage reached combat", fk.combat.log.any(func(e): return e[0] == "damage" and e[1] == 7 and e[2] == 10 and e[3] == 8), str(fk.combat.log))
	_ok("heal reached combat", fk.combat.log.any(func(e): return e[0] == "heal" and e[2] == 5))
	_ok("teleport / impulse / kill reached players", fk.players.log.any(func(e): return e[0] == "teleport" and e[2] == Vector3(1, 2, 3)) and fk.players.log.any(func(e): return e[0] == "impulse") and fk.players.log.any(func(e): return e[0] == "kill" and e[1] == 8))
	_ok("explode reached combat", fk.combat.log.any(func(e): return e[0] == "explode" and e[3] == 50.0))
	_ok("set_team", alice.team == 2)
	_ok("set_block anywhere", fk.voxels.cells.get(Vector3i(60, 5, 60), 0) != 0)
	bob.alive = true
	var r := chip(bob, "game.rule('can_damage', function(att, vic) if vic.name == 'alice' then return false end end)\ngame.rule('respawn_delay', function(p) return 1.5 end)")
	_ok("rule registered", r.state == Gadget.S_RUN and r.rules.has("can_damage"), r.err)
	_ok("rule decides can_damage", lm.rule("can_damage", [bob, alice]) == false)
	_ok("rule abstains with nil", lm.rule("can_damage", [alice, bob]) == null)
	_ok("rule returns number", lm.rule("respawn_delay", [alice]) == 1.5)
	_ok("unknown rule is null", lm.rule("can_use_tool", [alice, "physgun", null]) == null)
	var ev := chip(bob, "--@outputs Last:string\nfunction on_game(name, data) outputs.Last = name .. ':' .. tostring(data.who) end")
	lm.game_event("round_end", {"who": "red"}); tick()
	_ok("on_game receives game events", ev.outs.Last == "round_end:red", str(ev.outs))
	var mc := chip(bob, "--@inputs Go\n--@outputs A B\nfunction on_input()\n  local ok = game.mode_call('set_time', 42)\n  outputs.A = ok and 1 or 0\n  local bad = game.mode_call('free')\n  outputs.B = bad and 1 or 0\n  game.mode_call('set_team_score', 1, 7)\n  game.set_phase(2, 10)\nend")
	lm.deliver(mc, "Go", 1.0, "number", 0); tick()
	_ok("mode_call set_time", fk.mode.set_time_calls == [42.0] or fk.mode.set_time_calls == [42], str(fk.mode.set_time_calls) + mc.err)
	_ok("mode_call refuses engine methods", mc.outs.A == 1.0 and mc.outs.B == 0.0, str(mc.outs))
	_ok("mode_call set_team_score", fk.mode.team_scores[1] == 7)
	_ok("set_phase", fk.mode.phase == 2)
	var mg := chip(bob, "--@inputs Go\n--@outputs P\nfunction on_input() game.mode_set('objective', 'Hold the hill') outputs.P = game.mode().phase end")
	lm.deliver(mg, "Go", 1.0, "number", 0); tick()
	_ok("mode_set / mode()", fk.mode.objective == "Hold the hill" and mg.outs.P == 2.0, mg.err)
	_ok("alice untrusted", not lm.chip_trusted(g))
	_ok("admin trusts alice by name", lm.admin_command("trust", "alice").contains("alice"))
	_ok("alice now trusted", lm.chip_trusted(g) and g.trusted)
	lm.upload_code(g, "--@outputs Out\nfunction on_tick() outputs.Out = game.players()[1].id end")
	tick()
	_ok("alice's chip now has game", g.state == Gadget.S_RUN and g.outs.Out >= 7.0, g.err)
	var faker := FFakes.player(31, "ALICE", false); faker.uid = "uid_someone_else"
	_ok("trust follows the identity, not the name", not lm.perm.is_trusted(faker.uid, faker) and lm.perm.is_trusted(alice.uid, alice))
	Game.players.erase(31)
	lm.admin_command("untrust", "alice")
	_ok("untrust is immediate", not g.trusted and g.vm.globals.get("game") == null)
	tick()
	_ok("untrusted chip loses game access at once", g.state == Gadget.S_ERROR)
	lm.perm.mode = "all"
	_ok("script_trust=all trusts everyone", lm.chip_trusted(near))
	lm.perm.mode = "none"
	_ok("script_trust=none trusts nobody, not even admins", not lm.chip_trusted(t))
	lm.perm.names["uid_alice"] = "alice"
	_ok("none ignores the list", not lm.chip_trusted(near))
	lm.perm.mode = "admins"; lm.perm.names.clear()
	_ok("chat command by non-admin refused", lm.chat_command(alice, "/trust alice") and not lm.perm.names.has("uid_alice"))
	_ok("chat command by admin works", lm.chat_command(bob, "/trust alice") and lm.perm.names.has("uid_alice"))
	_ok("non-command chat ignored", not lm.chat_command(bob, "hello") and not lm.chat_command(bob, "/unknown"))
	lm.chat_command(bob, "/untrust alice")
	_ok("admin status keeps bob trusted", lm.chip_trusted(t))
	lm.perm.mode = "none"; lm._refresh_trust()
	_ok("rules disappear when trust ends", lm.rule("can_damage", [bob, alice]) == null)
	lm.perm.mode = "admins"; lm._refresh_trust()
	var mine := chip(alice, "--@outputs X\noutputs.X = 1")
	lm._sv_code_part(bob.id, [mine.pid, 0, 1, "outputs.X = 2".to_utf8_buffer()])
	_ok("admin may upload to others' chips", mine.code == "outputs.X = 2")
	lm._sv_code_part(99, [mine.pid, 0, 1, "outputs.X = 3".to_utf8_buffer()])
	_ok("strangers cannot upload", mine.code == "outputs.X = 2")
	var big := PackedByteArray()
	for i in 20: big.append_array(("-- line %d padding padding padding padding padding\n" % i).repeat(5).to_utf8_buffer())
	var parts := ceili(big.size() / 3000.0)
	for i in parts: lm._sv_code_part(alice.id, [mine.pid, i, parts, big.slice(i * 3000, (i + 1) * 3000)])
	_ok("multi-part upload assembled (%d bytes)" % big.size(), mine.code.length() == big.size())

func _budgets() -> void:
	tick(20)
	var b0 := Time.get_ticks_usec()
	tick(20)
	var base := Time.get_ticks_usec() - b0
	var g := chip(alice, "function on_tick() while true do end end")
	var t0 := Time.get_ticks_usec()
	tick()
	var dt := Time.get_ticks_usec() - t0
	print("[f_logic] one step with `while true do end` cost %d us" % dt)
	_ok("infinite loop halts the chip", g.state == Gadget.S_ERROR and (g.err.contains("budget") or g.err.contains("time limit")), g.err)
	_ok("the step stayed short", dt < 8000, str(dt))
	t0 = Time.get_ticks_usec()
	tick(20)
	var idle := Time.get_ticks_usec() - t0
	_ok("halted chip costs nothing afterwards", idle < base * 1.3 + 2000, "%d us against %d us before, %d gadgets" % [idle, base, lm.gadgets.size()])
	print("[f_logic] 20 steps: %d us before, %d us with the halted chip, %d gadgets" % [base, idle, lm.gadgets.size()])
	var rec := chip(alice, "function on_tick() local function f() return f() end f() end")
	tick()
	_ok("endless recursion halts with stack overflow", rec.state == Gadget.S_ERROR and rec.err.contains("stack overflow"), rec.err)
	var mem := chip(alice, "function on_tick() local t = {} for i = 1, 100000 do t[i] = i end end")
	tick()
	_ok("memory cap halts chip", mem.state == Gadget.S_ERROR and (mem.err.contains("memory") or mem.err.contains("budget") or mem.err.contains("time")), mem.err)
	var leak := chip(alice, "state.big = state.big or {}\nfunction on_tick() for i = 1, 100 do state.big[#state.big + 1] = i end end")
	tick(40)
	_ok("persistent growth is caught", leak.state == Gadget.S_ERROR and leak.err.contains("memory"), leak.err + " " + str(leak.mem_entries))
	var str_chip := chip(alice, "function on_tick() local s = 'x' for i = 1, 30 do s = s .. s end end")
	tick()
	_ok("huge string halts chip", str_chip.state == Gadget.S_ERROR and str_chip.err.contains("string too long"), str_chip.err)
	lm.perm.ops_second = 20000
	var heavy: Array[Gadget] = []
	for i in 6: heavy.append(chip(alice, "function on_tick() for i = 1, 400 do end end", Vector3(30 + i, 5, 30)))
	tick(40)
	var halted := heavy.filter(func(h): return h.state == Gadget.S_ERROR and h.err.contains("owner instruction budget")).size()
	_ok("owner per-second budget halts a chip (%d halted)" % halted, halted >= 1)
	lm.perm.chips = 8
	var limit: int = lm.perm.limits(false).chips
	var owner := FFakes.player(21, "carol", false, Vector3(40, 5, 40))
	var okc := 0
	for i in limit + 3:
		var p := FFakes.spawn(w, "gadget_chip", Vector3(40, 5, 40 + i), owner.id)
		if lm.upload_code(lm.gadgets[p.pid], "outputs.X = 1") == "": okc += 1
	_ok("per-player chip limit (%d of %d)" % [okc, limit], okc == limit)
	lm.perm.chips = 500
	var work := "--@inputs Go\nfunction on_input() local n = 0 for i = 1, 6000 do n = n + 1 end end"
	var tr := chip(bob, work)
	lm.deliver(tr, "Go", 1.0, "number", 0); tick()
	_ok("trusted chips get bigger budgets", tr.state == Gadget.S_RUN and tr.ops_last >= 6000, "%s %d" % [tr.err, tr.ops_last])
	var un := chip(alice, work)
	lm.deliver(un, "Go", 1.0, "number", 0); tick()
	_ok("the same work halts an ordinary chip", un.state == Gadget.S_ERROR, un.err)
	var tr2 := chip(bob, "--@inputs Go\nfunction on_input() while true do end end")
	lm.deliver(tr2, "Go", 1.0, "number", 0)
	tick()
	_ok("trusted infinite loop still halts", tr2.state == Gadget.S_ERROR, tr2.err)

func _gadgets() -> void:
	alice.position = Vector3(10, 5, 10)
	var kp := gad("keypad", alice, Vector3(10, 5, 11))
	kp.cfg.code = "4321"
	lm._sv_input(alice.id, [kp.pid, "code", "1111"])
	_ok("wrong code keeps Out low but sets Code", kp.outs.Out == 0.0 and kp.outs.Code == 1111.0)
	lm._sv_input(alice.id, [kp.pid, "code", "4321"])
	_ok("right code pulses Out", kp.outs.Out == 1.0)
	tick(12)
	_ok("keypad pulse ends", kp.outs.Out == 0.0)
	var tg := gad("toggle", alice)
	lm.on_use(alice, {"kind": "prop", "ref": tg.pid}); _ok("toggle on", tg.outs.Out == 1.0)
	lm.on_use(alice, {"kind": "prop", "ref": tg.pid}); _ok("toggle off", tg.outs.Out == 0.0)
	var tm := gad("timer", alice)
	tm.cfg.interval = 0.25
	tick(12)
	_ok("timer gadget counts", tm.outs.Count >= 2.0, str(tm.outs))
	var lamp := gad("lamp", alice, Vector3(11, 5, 10))
	var cc := chip(alice, "--@outputs Color:vector On\noutputs.Color = {x = 1, y = 0, z = 0}\noutputs.On = 1")
	lm.add_wire(cc.pid, "Color", lamp.pid, "Color", alice.id); lm.add_wire(cc.pid, "On", lamp.pid, "On", alice.id)
	tick(3)
	_ok("vector wire reaches lamp", lamp.ins.Color == Vector3(1, 0, 0) and lamp.ins.On == 1.0, str(lamp.ins))
	_ok("vis array carries On and Color", lm.vis[lamp.pid] == [1.0, Vector3(1, 0, 0)], str(lm.vis[lamp.pid]))
	var scr := gad("screen", alice)
	var sc := chip(alice, "--@outputs T:string V\noutputs.T = 'hello'\noutputs.V = 42")
	lm.add_wire(sc.pid, "T", scr.pid, "Text", alice.id); lm.add_wire(sc.pid, "V", scr.pid, "Value", alice.id)
	tick(3)
	_ok("screen values replicate", lm.vis[scr.pid] == ["hello", 42.0], str(lm.vis[scr.pid]))
	var prox := gad("proximity", alice, Vector3(120, 5, 120))
	var plate := gad("plate", alice, Vector3(120, 5, 124))
	tick(2)
	_ok("proximity far", prox.outs.Near == 0.0 and prox.outs.Distance > 30.0, str(prox.outs))
	alice.position = Vector3(121, 5, 120)
	tick(2)
	_ok("proximity near", prox.outs.Near == 1.0 and prox.outs.Distance < 3.0, str(prox.outs))
	alice.position = Vector3(120, 5.05, 124)
	tick(2)
	_ok("plate pressed with a player on it", plate.outs.Pressed == 1.0 and plate.outs.Count == 1.0, str(plate.outs))
	alice.position = Vector3(10, 5, 10)
	tick(2)
	_ok("plate released", plate.outs.Pressed == 0.0)
	var br := gad("blockreader", alice, Vector3(70.5, 5.5, 70.5))
	fk.voxels.cells[Vector3i(70, 6, 70)] = Registry.block_id("stone") if Registry.block_ids.has("stone") else 1
	tick(2)
	_ok("block reader sees solid block above", br.outs.Solid == 1.0, str(br.outs))
	var bw := gad("blockwriter", alice, Vector3(72.5, 5.5, 70.5))
	var wc := chip(alice, "--@outputs P\noutputs.P = 1")
	lm.add_wire(wc.pid, "P", bw.pid, "Place", alice.id)
	tick(3)
	_ok("block writer places a block", fk.voxels.cells.get(Vector3i(72, 6, 70), 0) != 0, str(fk.voxels.cells.get(Vector3i(72, 6, 70))))
	lm.set_out(wc, "P", 0.0); tick(3)
	_ok("block writer removes it on 0", fk.voxels.cells.get(Vector3i(72, 6, 70), -1) == 0)
	lm._sv_cfg_set(alice.id, [tm.pid, "interval", "2.5"])
	_ok("config message applied", tm.cfg.interval == 2.5)
	lm._sv_cfg_set(99, [tm.pid, "interval", "9"])
	_ok("config by strangers refused", tm.cfg.interval == 2.5)
	var th := FFakes.spawn(w, "gadget_thruster", Vector3(80, 20, 80), alice.id, 0, false)
	th.gravity_scale = 0.0
	var thg: Gadget = lm.gadgets[th.pid]
	lm.deliver(thg, "Force", 100.0, "number", 0)
	await get_tree().create_timer(0.5).timeout
	_ok("thruster pushes along up", th.linear_velocity.y > 0.5, str(th.linear_velocity))
	var motor := FFakes.spawn(w, "gadget_motor", Vector3(84, 20, 80), alice.id, 0, false)
	motor.gravity_scale = 0.0
	lm.deliver(lm.gadgets[motor.pid], "Speed", 5.0, "number", 0)
	await get_tree().create_timer(0.6).timeout
	_ok("motor spins around its axis", motor.angular_velocity.y > 2.0, str(motor.angular_velocity))
	var door := FFakes.spawn(w, "gadget_door", Vector3(90, 20, 80), alice.id, 0, false)
	var dg: Gadget = lm.gadgets[door.pid]
	await get_tree().create_timer(0.2).timeout
	var home := door.global_position
	lm.deliver(dg, "Open", 1.0, "number", 0)
	await get_tree().create_timer(1.6).timeout
	_ok("door slides by distance", (door.global_position - home).length() > 1.2, str(door.global_position - home))
	lm.deliver(dg, "Open", 0.0, "number", 0)
	await get_tree().create_timer(1.6).timeout
	_ok("door closes again", (door.global_position - home).length() < 0.4, str(door.global_position - home))
	var pis := FFakes.spawn(w, "gadget_piston", Vector3(94, 20, 80), alice.id, 0, false)
	await get_tree().create_timer(0.2).timeout
	var phome := pis.global_position
	lm.deliver(lm.gadgets[pis.pid], "Extend", 1.0, "number", 0)
	await get_tree().create_timer(1.4).timeout
	_ok("piston extends upward", pis.global_position.y - phome.y > 1.2, str(pis.global_position - phome))
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(4, 4, 1); cs.shape = bs
	wall.add_child(cs); wall.collision_layer = Layers.WORLD; wall.set_meta("kind", "block"); w.add_child(wall)
	wall.global_position = Vector3(100, 20, 70)
	var rp := FFakes.spawn(w, "gadget_ranger", Vector3(100, 20, 80), alice.id)
	await get_tree().physics_frame
	await get_tree().physics_frame
	tick(2)
	var rg: Gadget = lm.gadgets[rp.pid]
	_ok("ranger measures the wall in front (-Z)", rg.outs.Hit == 1.0 and absf(rg.outs.Distance - 9.5) < 0.6, str(rg.outs))
	wall.queue_free()

func _saving() -> void:
	var g := chip(alice, "--@inputs In\n--@outputs Out\nstate.total = 77\nfunction on_input(n, v) outputs.Out = v * 2 end")
	var lamp := gad("lamp", alice, Vector3(5, 5, 5))
	lm.add_wire(g.pid, "Out", lamp.pid, "On", alice.id)
	var saved := lm.prop_save(g.pid)
	var wsave := lm.wires_save()
	_ok("prop_save has code and state", saved.code == g.code and saved.state != null and saved.running)
	_ok("non-chip save has cfg only", lm.prop_save(lamp.pid).has("cfg") and not lm.prop_save(lamp.pid).has("code"))
	_ok("save data is JSON friendly", JSON.parse_string(JSON.stringify(saved)) != null)
	var g2p := FFakes.spawn(w, "gadget_chip", Vector3(6, 5, 5), alice.id)
	var g2: Gadget = lm.gadgets[g2p.pid]
	lm.prop_load(g2.pid, saved)
	_ok("prop_load restores code and state", g2.state == Gadget.S_RUN and g2.state_t.get_v("total") == 77.0, g2.err)
	lm.deliver(g2, "In", 4.0, "number", 0); tick()
	_ok("restored chip works", g2.outs.Out == 8.0)
	var l2 := gad("lamp", alice, Vector3(7, 5, 5))
	var before := lm.wires.size()
	lm.wires_load(wsave.filter(func(x): return x[0] == g.pid), {g.pid: g2.pid, lamp.pid: l2.pid})
	_ok("wires_load remaps ids", lm.wires.any(func(x): return x[0] == g2.pid and x[2] == l2.pid) and lm.wires.size() == before + 1)
	var g3p := FFakes.spawn(w, "gadget_chip", Vector3(8, 5, 5), alice.id)
	lm.prop_load(g3p.pid, {"code": "outputs.A = 1", "running": false, "cfg": {}, "owner_name": "alice"})
	_ok("stopped chips stay stopped after load", lm.gadgets[g3p.pid].state == Gadget.S_STOPPED)
	lm._sv_chip_ctl(alice.id, [g3p.pid, "start"])
	_ok("start via CHIP_CTL runs it", lm.gadgets[g3p.pid].state == Gadget.S_RUN)

## In shared-prop modes others may upload to a trusted player's chip; that code must run untrusted.
func _borrowed_trust() -> void:
	var t := chip(bob, "--@outputs Out\noutputs.Out = game and 1 or 0")
	_ok("admin's chip starts trusted", t.trusted and t.outs.Out == 1.0)
	lm.perm.mode = "admins"
	var parts := "--@outputs Out\noutputs.Out = game and 1 or 0".to_utf8_buffer()
	lm._sv_code_part(alice.id, [t.pid, 0, 1, parts])
	_ok("a stranger cannot upload to it", t.author_uid == bob.uid)
	t.owner = alice.id   # same effect as shared_props(): alice may modify a chip bob wrote
	lm._sv_code_part(alice.id, [t.pid, 0, 1, parts])
	_ok("her code runs without bob's trust", t.author_uid == alice.uid and not t.trusted and t.outs.Out == 0.0)
	lm._sv_code_part(alice.id, [t.pid, 0, 1, "outputs.Out = = 1".to_utf8_buffer()])
	_ok("a failed upload keeps the author", t.author_uid == alice.uid)

func _session_change() -> void:
	var t := chip(bob, "--@inputs Go\nfunction on_input() game.change_session('flatgrass', 'sandbox') end")
	lm.deliver(t, "Go", 1.0, "number", 0); tick()
	_ok("trusted chip may change session", t.state == Gadget.S_RUN, t.err)
	var bad := chip(bob, "--@inputs Go\nfunction on_input() game.change_session('nowhere', 'sandbox') end")
	lm.deliver(bad, "Go", 1.0, "number", 0); tick()
	_ok("unknown map is an error", bad.state == Gadget.S_ERROR and bad.err.contains("unknown map"), bad.err)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("session actually changed", Game.map_id == "flatgrass", Game.map_id)
