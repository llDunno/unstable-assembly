class_name LogicGameApi
extends RefCounted
## The `game` table: only given to chips whose owner is trusted. Every function re-checks trust when called,
## so untrusting a player takes effect immediately.
var lm: LogicManager
var g: Gadget
var vm: BLVm
var c: BLCtl

static func attach(manager: LogicManager, gadget: Gadget, machine: BLVm) -> void:
	var a := LogicGameApi.new()
	a.lm = manager; a.g = gadget; a.vm = machine; a.c = machine.c
	machine.keep.append(a)
	a._install()

func _install() -> void:
	var t := vm.new_table()
	for pair in [["players", f_players], ["player", f_player], ["damage", f_damage], ["heal", f_heal], ["kill", f_kill],
			["teleport", f_teleport], ["impulse", f_impulse], ["set_team", f_set_team], ["set_loadout", f_set_loadout],
			["announce", f_announce], ["chat", f_chat], ["change_session", f_change_session], ["spawn_prop", f_spawn_prop],
			["remove_prop", f_remove_prop], ["props", f_props], ["set_block", f_set_block], ["get_block", f_get_block],
			["fill", f_fill], ["explode", f_explode], ["rule", f_rule], ["mode", f_mode], ["mode_call", f_mode_call],
			["mode_get", f_mode_get], ["mode_set", f_mode_set], ["set_phase", f_set_phase], ["end_round", f_end_round],
			["set_score", f_set_score], ["set_player", f_set_player], ["freeze", f_freeze], ["respawn", f_respawn],
			["map", f_map], ["trust", f_trust], ["untrust", f_untrust],
			["hud", f_hud], ["timer", f_timer], ["hud_part", f_hud_part], ["hud_label", f_hud_label], ["team_score", f_team_score], ["teams", f_teams]]:
		t.hash[pair[0]] = vm.new_native("game." + pair[0], pair[1])
	vm.globals["game"] = t

## `watched`: false for calls that only change what players see on their own screen (game.hud_part, game.hud_label): they work wherever nobody is
## near, so a cartridge that starts before its players are close does not stop.
func _ok(watched := true) -> bool:
	if not lm.chip_trusted(g):
		c.fail("the game API needs a trusted owner (an admin can /trust you)")
		return false
	if watched and lm.world != null and lm.world.factory.anchors.unwatched_chip(g):
		c.fail("the game API does not run where nobody is near (not even inside an Anchor area)")
		return false
	return lm.world != null

func _num(a: Array, i: int, fname: String, def: Variant = null) -> float:
	if i < a.size() and a[i] != null:
		var n: Variant = BLVm.to_num(a[i])
		if n != null: return n
	if def != null: return def
	c.fail("bad argument #%d to '%s' (number expected)" % [i + 1, fname])
	return 0.0

func _str(a: Array, i: int, fname: String, def: Variant = null) -> String:
	if i < a.size() and typeof(a[i]) == TYPE_STRING: return a[i]
	if i < a.size() and typeof(a[i]) == TYPE_FLOAT: return BLVm.fmt_num(a[i])
	if def != null: return def
	c.fail("bad argument #%d to '%s' (string expected)" % [i + 1, fname])
	return ""

func _vec(a: Array, i: int, fname: String) -> Vector3:
	return Vector3(_num(a, i, fname), _num(a, i + 1, fname), _num(a, i + 2, fname))

## Player by id or (part of a) name.
func _pl(a: Array, i: int, fname: String) -> PlayerInfo:
	var v: Variant = a[i] if i < a.size() else null
	if v is BLTable: v = (v as BLTable).hash.get("id")
	if typeof(v) == TYPE_FLOAT:
		var p: PlayerInfo = Game.players.get(int(v))
		if p == null: c.fail("no player with id %d" % int(v))
		return p
	if typeof(v) == TYPE_STRING:
		var p := lm.find_player(v)
		if p == null: c.fail("no player named '%s'" % v)
		return p
	c.fail("bad argument #%d to '%s' (player id or name expected)" % [i + 1, fname])
	return null

func f_players(_a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var t := vm.new_table()
	for p: PlayerInfo in Game.players.values():
		if p.ready: t.set_v(float(t.arr.size() + 1), LogicApi.player_table(vm, p))
	return [t]

func f_player(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var v: Variant = a[0] if a.size() > 0 else null
	var p: PlayerInfo = Game.players.get(int(v)) if typeof(v) == TYPE_FLOAT else lm.find_player(str(v))
	return [LogicApi.player_table(vm, p)] if p else [null]

func f_damage(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "damage")
	if p == null: return BLVm.EMPTY
	var att: PlayerInfo = Game.players.get(int(_num(a, 2, "damage", -1.0)))
	lm.world.combat.damage(p, int(_num(a, 1, "damage")), att, _str(a, 3, "damage", "script"))
	return BLVm.EMPTY

func f_heal(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "heal")
	if p: lm.world.combat.heal(p, int(_num(a, 1, "heal")))
	return BLVm.EMPTY

func f_kill(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "kill")
	if p: lm.world.players.kill(p, null, _str(a, 1, "kill", "script"))
	return BLVm.EMPTY

func f_teleport(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "teleport")
	if p == null: return BLVm.EMPTY
	var pos := _vec(a, 1, "teleport")
	lm.world.players.teleport(p, Transform3D(Basis(Vector3.UP, _num(a, 4, "teleport", p.yaw)), pos))
	return BLVm.EMPTY

func f_impulse(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "impulse")
	if p: lm.world.players.impulse(p, _vec(a, 1, "impulse"))
	return BLVm.EMPTY

func f_set_team(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "set_team")
	if p: Game.set_team(p, clampi(int(_num(a, 1, "set_team")), 0, 2))
	return BLVm.EMPTY

func f_set_loadout(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "set_loadout")
	if p == null: return BLVm.EMPTY
	var items: Array = []
	if a.size() > 1 and a[1] is BLTable:
		for x in (a[1] as BLTable).arr:
			if typeof(x) == TYPE_STRING: items.append(x)
	Game.set_loadout(p, items.slice(0, 9))
	return BLVm.EMPTY

func f_announce(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var col := Color(_num(a, 1, "announce", 1.0), _num(a, 2, "announce", 1.0), _num(a, 3, "announce", 1.0))
	var peer := 0
	if a.size() > 5 and a[5] != null: peer = int(_num(a, 5, "announce"))
	Game.announce(_str(a, 0, "announce").substr(0, 160), col, clampf(_num(a, 4, "announce", 3.0), 0.5, 20.0), peer)
	return BLVm.EMPTY

func f_chat(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	Game.services.system_message(_str(a, 0, "chat").substr(0, 200))
	return BLVm.EMPTY

func f_change_session(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var map := _str(a, 0, "change_session")
	var mode := _str(a, 1, "change_session")
	if not Registry.MAPS.has(map): c.fail("unknown map '%s'" % map); return BLVm.EMPTY
	if not Registry.MODES.has(mode): c.fail("unknown mode '%s'" % mode); return BLVm.EMPTY
	Game.switch_session.call_deferred(map, mode)
	return BLVm.EMPTY

func f_spawn_prop(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var id := _str(a, 0, "spawn_prop")
	if not Registry.has_prop(id): c.fail("unknown prop '%s'" % id); return BLVm.EMPTY
	var pos := _vec(a, 1, "spawn_prop")
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(_num(a, 4, "spawn_prop", 0.0))), pos)
	var frozen: bool = a.size() > 5 and BLVm.truthy(a[5])
	var p := lm.world.props.spawn(id, xf, g.owner, frozen)
	return [float(p.pid)] if p else [null]

func f_remove_prop(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	lm.world.props.remove(int(_num(a, 0, "remove_prop")))
	return BLVm.EMPTY

func f_props(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var filter := _str(a, 0, "props", "")
	var t := vm.new_table()
	var n := 0
	for p: Prop in lm.world.props.props.values():
		if filter != "" and p.def_id != filter: continue
		var e := vm.new_table()
		e.hash["pid"] = float(p.pid); e.hash["id"] = p.def_id; e.hash["owner"] = float(p.owner_peer)
		e.hash["position"] = LogicApi.to_lua(vm, p.global_position)
		t.set_v(float(t.arr.size() + 1), e)
		n += 1
		if n >= 300: break
	return [t]

func f_set_block(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var key := _str(a, 3, "set_block")
	if not Registry.block_ids.has(key): c.fail("unknown block '%s'" % key); return BLVm.EMPTY
	var cell := Vector3i(floori(_num(a, 0, "set_block")), floori(_num(a, 1, "set_block")), floori(_num(a, 2, "set_block")))
	return [lm.world.voxels.set_block_hand(cell, Registry.block_id(key), g.owner)]

func f_get_block(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var cell := Vector3i(floori(_num(a, 0, "get_block")), floori(_num(a, 1, "get_block")), floori(_num(a, 2, "get_block")))
	if not lm.world.voxels.in_bounds(cell): return ["air"]
	return [Registry.block(lm.world.voxels.get_block(cell)).get("key", "air")]

func f_fill(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var key := _str(a, 6, "fill")
	if not Registry.block_ids.has(key): c.fail("unknown block '%s'" % key); return BLVm.EMPTY
	var p0 := _vec(a, 0, "fill")
	var p1 := _vec(a, 3, "fill")
	var lo := Vector3i(floori(minf(p0.x, p1.x)), floori(minf(p0.y, p1.y)), floori(minf(p0.z, p1.z)))
	var hi := Vector3i(floori(maxf(p0.x, p1.x)), floori(maxf(p0.y, p1.y)), floori(maxf(p0.z, p1.z)))
	var cap := 1 << 20 if lm.perm.unlimited else 32768
	var size := (hi - lo + Vector3i.ONE)
	if size.x * size.y * size.z > cap: c.fail("fill is too large (%d blocks max)" % cap); return BLVm.EMPTY
	var cells: Array = []
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var cell := Vector3i(x, y, z)
				if lm.world.voxels.in_bounds(cell): cells.append(cell)
	lm.world.voxels.set_blocks(cells, Registry.block_id(key), g.owner, true)
	return [float(cells.size())]

func f_explode(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	lm.world.combat.explode(_vec(a, 0, "explode"), clampf(_num(a, 3, "explode", 4.0), 0.5, 40.0), _num(a, 4, "explode", 40.0), g.owner)
	return BLVm.EMPTY

func f_rule(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var nm := _str(a, 0, "rule")
	if a.size() < 2 or not (a[1] is BLFunc):
		g.rules.erase(nm); return BLVm.EMPTY
	g.rules[nm] = a[1]
	lm.note_rules(g)
	return BLVm.EMPTY

func f_mode(_a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var m := lm.world.mode
	var t := vm.new_table()
	t.hash["id"] = m.id; t.hash["title"] = m.title(); t.hash["phase"] = float(m.phase)
	t.hash["phase_name"] = GameMode.PHASE_NAMES[clampi(m.phase, 0, 3)]
	t.hash["time_left"] = m.time_left; t.hash["objective"] = m.objective
	t.hash["teams"] = LogicApi.to_lua(vm, m.team_scores)
	t.hash["map"] = Game.map_id
	return [t]

func f_map(_a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	return [Game.map_id, Game.mode_id]

## Names of the methods / properties the mode's scripts define (the whole script chain, no engine methods).
func _script_names(obj: Object, methods: bool) -> Dictionary:
	var out := {}
	var s: Script = obj.get_script()
	while s != null:
		var list: Array = s.get_script_method_list() if methods else s.get_script_property_list()
		for m in list:
			var nm: String = m.name
			if not nm.begins_with("_") and not nm.ends_with(".gd"): out[nm] = true
		s = s.get_base_script()
	return out

static func _arg(v: Variant) -> Variant:
	var x: Variant = LogicApi.from_lua(v)
	if typeof(x) == TYPE_FLOAT and x == floorf(x) and absf(x) < 1.0e9: return int(x)
	return x

func f_mode_call(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var nm := _str(a, 0, "mode_call")
	var mode := lm.world.mode
	if not _script_names(mode, true).has(nm) or not mode.has_method(nm):
		return [false, "the mode has no method '%s'" % nm]
	var args: Array = []
	for i in range(1, a.size()): args.append(_arg(a[i]))
	var r: Variant = mode.callv(nm, args)
	return [true, LogicApi.to_lua(vm, r)]

func f_mode_get(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var nm := _str(a, 0, "mode_get")
	if not _script_names(lm.world.mode, false).has(nm): return [null]
	return [LogicApi.to_lua(vm, lm.world.mode.get(nm))]

func f_mode_set(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var nm := _str(a, 0, "mode_set")
	var mode := lm.world.mode
	if not _script_names(mode, false).has(nm): return [false]
	var cur: Variant = mode.get(nm)
	var v: Variant = _arg(a[1] if a.size() > 1 else null)
	if typeof(cur) == TYPE_FLOAT and typeof(v) == TYPE_INT: v = float(v)
	if typeof(cur) != typeof(v) and cur != null: return [false]
	mode.set(nm, v)
	mode.push_state()
	return [true]

func f_set_phase(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	lm.world.mode.set_phase(clampi(int(_num(a, 0, "set_phase")), 0, 3), _num(a, 1, "set_phase", -1.0))
	return BLVm.EMPTY

func f_end_round(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var winners: Array = []
	if a.size() > 2 and a[2] is BLTable:
		for x in (a[2] as BLTable).arr:
			if typeof(x) == TYPE_FLOAT: winners.append(int(x))
	lm.world.mode.end_round({"title": _str(a, 0, "end_round", "Round over"), "text": _str(a, 1, "end_round", ""), "winners": winners})
	return BLVm.EMPTY

func f_set_score(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "set_score")
	if p: p.score = int(_num(a, 1, "set_score")); Game.push_info(p)
	return BLVm.EMPTY

func f_set_player(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "set_player")
	if p == null: return BLVm.EMPTY
	var field := _str(a, 1, "set_player")
	var v := int(_num(a, 2, "set_player"))
	match field:
		"health": p.health = clampi(v, 0, 1000)
		"score": p.score = v
		"kills": p.kills = v
		"deaths": p.deaths = v
		"team": p.team = clampi(v, 0, 2)
		"noclip": p.noclip = v != 0
		_: c.fail("player field '%s' cannot be set" % field); return BLVm.EMPTY
	Game.push_info(p)
	return BLVm.EMPTY

func f_freeze(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "freeze")
	if p: lm.world.players.set_frozen(p, a.size() > 1 and BLVm.truthy(a[1]))
	return BLVm.EMPTY

func f_respawn(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _pl(a, 0, "respawn")
	if p: lm.world.players.spawn(p)
	return BLVm.EMPTY

func f_trust(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	if not lm.perm.unlimited: c.fail("only script_unlimited servers let scripts change trust"); return BLVm.EMPTY
	lm.set_trusted(_str(a, 0, "trust"), true)
	return BLVm.EMPTY

func f_untrust(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	if not lm.perm.unlimited: c.fail("only script_unlimited servers let scripts change trust"); return BLVm.EMPTY
	lm.set_trusted(_str(a, 0, "untrust"), false)
	return BLVm.EMPTY

## game.hud(key, text, id?): a line of HUD text for everybody (or one player); empty text removes the line. At most 8 lines.
func f_hud(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	lm.sui.hud_line(g, _str(a, 0, "hud"), _str(a, 1, "hud", ""), int(_num(a, 2, "hud", 0.0)))
	return BLVm.EMPTY

## game.timer(seconds, label?, id?): a countdown on the screen; no seconds (or a negative number) clears it.
func f_timer(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	lm.sui.hud_timer(g, _num(a, 0, "timer", -1.0), _str(a, 1, "timer", ""), int(_num(a, 2, "timer", 0.0)))
	return BLVm.EMPTY

## game.hud_part(name, on, id?): shows or hides a part of the standard HUD (banner score feed hint hotbar ammo crosshair) for everybody or one player.
## Undone when the chip stops. Two chips: a part is hidden while any of them hides it. Never health, chat, warnings, votes or results.
func f_hud_part(a: Array) -> Array:
	if not _ok(false): return BLVm.EMPTY
	if not lm.perm.script_ui_hud_parts: c.fail("HUD parts are switched off on this server (script_ui_hud_parts = false)"); return BLVm.EMPTY
	var bad := lm.sui.hud_part(g, _str(a, 0, "hud_part"), a.size() > 1 and BLVm.truthy(a[1]), int(_num(a, 2, "hud_part", 0.0)))
	if bad != "": c.fail(bad)
	return BLVm.EMPTY

## game.hud_label(name, text, id?): other words for the banner's "title" or "objective" (40 letters). Empty text takes the words back. Of two chips the last call wins.
func f_hud_label(a: Array) -> Array:
	if not _ok(false): return BLVm.EMPTY
	if not lm.perm.script_ui_hud_parts: c.fail("HUD labels are switched off on this server (script_ui_hud_parts = false)"); return BLVm.EMPTY
	var bad := lm.sui.hud_label(g, _str(a, 0, "hud_label"), _str(a, 1, "hud_label", ""), int(_num(a, 2, "hud_label", 0.0)))
	if bad != "": c.fail(bad)
	return BLVm.EMPTY

## game.team_score(team, n): the team score shown at the top of the screen.
func f_team_score(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	if lm.world.mode.has_method("set_team_score"): lm.world.mode.set_team_score(int(_num(a, 0, "team_score")), int(_num(a, 1, "team_score")))
	return BLVm.EMPTY

## game.teams(on): switches team play on or off in a mode that has teams_on (cartridges do).
func f_teams(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var m := lm.world.mode
	if m.get("teams_on") != null:
		m.set("teams_on", a.size() > 0 and BLVm.truthy(a[0]))
		m.push_state()
	return BLVm.EMPTY
