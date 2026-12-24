class_name LogicUiApi
extends RefCounted
## The `ui` table of BlockLua (docs/plans/SCRIPT_UI.md section 3): a chip declares panels made of typed elements and the game draws them
## with its own theme inside its screen slots. Every chip has it unless the server says script_ui = "off"; with
## "trusted" an ordinary chip's calls say why they do nothing. What a chip may do depends on its owner's trust (plan section 6): trusted chips show panels to
## everybody, put world panels at free points and use game.hud_part; ordinary chips show a panel only to players who pressed E on them, and hang world panels
## on themselves or on props of their owner. Every call checks trust again, so a change takes effect at once. Unlike the `game` table this works on a chip that sleeps
## because nobody is near: clicks and events still reach such a chip, so its panels must keep answering.
##   ui.panel(id, {title, kind = "hud" | "window" | "world", slot, to, priority, at, range}) -> panel     ui.budget()     ui.users()     ui.notify(player, text, kind?)
##   ui.confirm(player, text, function(player, yes) end)     ui.choose(player, title, options, function(player, index, text) end)
##   panel:text(key, text, opts?)  :bar(key, 0..1, opts?)  :timer(key, seconds, opts?)  :icon(key, name, opts?)
##   panel:button(key, text, fn, opts?)  :list(key, rows, fn?, opts?)  :set(key, value, opts?)  :set_for(player, key, value, opts?)
##   panel:clear_for(player, key)  :remove(key)  :show(player?)  :hide(player?)  :close()      panel.on_close = function(player, reason) end
var lm: LogicManager
var g: Gadget
var vm: BLVm
var c: BLCtl
var hub: ScriptUiHub
var _meta: BLTable          ## the metatable of every panel table: its __index holds the methods
var _asked := {}            ## peer -> {done, end}: the ui.confirm or ui.choose question open for that player

static func attach(manager: LogicManager, gadget: Gadget, machine: BLVm) -> void:
	if manager.sui == null: return   # (script_ui = off still gives the table: every call then says why it does nothing)
	var a := LogicUiApi.new()
	a.lm = manager; a.g = gadget; a.vm = machine; a.c = machine.c; a.hub = manager.sui
	machine.keep.append(a)
	a._install()

func _install() -> void:
	var t := vm.new_table()
	for pair in [["panel", f_panel], ["budget", f_budget], ["users", f_users], ["confirm", f_confirm], ["choose", f_choose], ["notify", f_notify]]:
		t.hash[pair[0]] = vm.new_native("ui." + pair[0], pair[1])
	var methods := vm.new_table()
	for pair in [["text", f_text], ["bar", f_bar], ["timer", f_timer], ["icon", f_icon], ["button", f_button], ["list", f_list],
			["set", f_set], ["set_for", f_set_for], ["clear_for", f_clear_for], ["remove", f_remove],
			["show", f_show], ["hide", f_hide], ["close", f_close]]:
		methods.hash[pair[0]] = vm.new_native("panel:" + pair[0], pair[1])
	_meta = vm.new_table()
	_meta.hash["__index"] = methods
	t.hash["_meta"] = _meta          # reachable from a global, so the collector keeps it
	vm.globals["ui"] = t

func _ok() -> bool:
	if lm.perm.script_ui == "off":
		c.fail("script panels are switched off on this server (script_ui = off)")
		return false
	if lm.perm.script_ui == "trusted" and not lm.chip_trusted(g):
		c.fail("this server shows script panels only for trusted chips (an admin can /trust you)")
		return false
	return true

func _trusted(what: String) -> bool:
	if lm.chip_trusted(g): return true
	c.fail("%s is for trusted chips only (an admin can /trust you)" % what)
	return false

func _lim() -> Dictionary: return lm.perm.ui_limits(g.trusted)

# --- arguments -----------------------------------------------------------------------------------------------------------
func _str_arg(a: Array, i: int, what: String, fname: String) -> String:
	if i < a.size() and typeof(a[i]) == TYPE_STRING: return a[i]
	if i < a.size() and typeof(a[i]) == TYPE_FLOAT: return BLVm.fmt_num(a[i])
	c.fail("bad argument #%d to '%s' (%s expected)" % [i + 1, fname, what]); return ""

func _text_arg(a: Array, i: int, limit: int) -> String:
	if i >= a.size() or a[i] == null: return ""
	var v: Variant = a[i]
	if typeof(v) == TYPE_FLOAT: v = BLVm.fmt_num(v)
	return IMsg.clean(str(v), limit) if typeof(v) == TYPE_STRING else ""

func _key(a: Array, i: int, fname: String) -> String:
	var k := _str_arg(a, i, "string", fname)
	if c.failed: return ""
	k = k.strip_edges()
	if k == "" or k.length() > SuiMsg.KEY_LEN: c.fail("an element key is 1 to %d letters (got '%s')" % [SuiMsg.KEY_LEN, k.substr(0, 30)]); return ""
	return k

func _finite(v: Variant, def := 0.0) -> float:
	var n: Variant = BLVm.to_num(v)
	if n == null or is_nan(n) or is_inf(n): return def
	return n

## The panel a method call is on. Null when it does not exist any more (a closed panel does nothing and writes one console line).
func _panel(a: Array, fname: String) -> ScriptUiHub.SuiPanel:
	if a.is_empty() or not (a[0] is BLTable):
		c.fail("use panel:%s(...) with a colon, not panel.%s(...)" % [fname, fname]); return null
	var id: Variant = (a[0] as BLTable).hash.get("id")
	var p: ScriptUiHub.SuiPanel = hub.panel_of(g, id) if id is String else null
	if p == null or p.tbl != a[0] or p.closed:
		if p == null or not p.warned:
			if p != null: p.warned = true
			lm._console(g, "ui: that panel is closed, panel:%s did nothing" % fname)
		return null
	return p

func _peer(v: Variant) -> int:
	if v is BLTable: v = (v as BLTable).hash.get("id")
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT: return int(v)
	return 0

## An options table as a Dictionary, checked against the names `allowed`. Returns null after c.fail.
func _opts(v: Variant, allowed: Array, fname: String) -> Variant:
	var out := {}
	if v == null: return out
	if not (v is BLTable):
		c.fail("the options of %s are a table, for example {color = \"amber\"}" % fname); return null
	var t: BLTable = v
	for k: Variant in t.hash:
		var key := str(k)
		if key not in allowed:
			c.fail("%s has no option '%s' (allowed: %s)" % [fname, key, ", ".join(allowed)]); return null
		var x: Variant = t.hash[k]
		match key:
			"size": if not _one_of(x, SuiMsg.SIZES, "size"): return null
			"color": if not _one_of(x, SuiMsg.COLORS, "color"): return null
			"style": if not _one_of(x, SuiMsg.STYLES, "style"): return null
			"label", "right", "text":
				x = IMsg.clean(str(BLVm.fmt_num(x) if typeof(x) == TYPE_FLOAT else x), 60 if key == "text" else int(_lim().ui_text))
			"up", "enabled", "visible": x = BLVm.truthy(x)
			"selected": x = int(_finite(x))
			"over": x = clampf(_finite(x), 0.0, 10.0)
			"range": x = clampf(_finite(x, SuiMsg.RANGE_DEFAULT), SuiMsg.RANGE_MIN, SuiMsg.RANGE_MAX)
			_: pass
		out[key] = x
	return out

func _one_of(x: Variant, list: Array, what: String) -> bool:
	if typeof(x) == TYPE_STRING and x in list: return true
	c.fail("unknown %s '%s' (allowed: %s)" % [what, str(x), ", ".join(list)])
	return false

func _rows(v: Variant, cap: int) -> Variant:
	if not (v is BLTable):
		c.fail("the rows of a list are a table of texts, for example {\"one\", \"two\"}"); return null
	var lim := _lim()
	var out: Array = []
	for x: Variant in (v as BLTable).arr:
		if out.size() >= mini(cap, int(lim.ui_rows)): break
		out.append(IMsg.clean(str(BLVm.fmt_num(x) if typeof(x) == TYPE_FLOAT else x), int(lim.ui_row_len)))
	return out

func _icon(v: Variant) -> Variant:
	var s := str(v).to_lower().strip_edges()
	if typeof(v) != TYPE_STRING or s == "" or s.length() > 40:
		c.fail("an icon name is a word like \"goal\", \"danger\", \"bolt\" or an item such as \"block:stone\""); return null
	for ch in s: if not (ch >= "a" and ch <= "z" or ch >= "0" and ch <= "9" or ch in "_:-"):
		c.fail("an icon name has only letters, digits, _ : and - (got '%s')" % s.substr(0, 30)); return null
	return s

func _new_table(id: String) -> BLTable:
	var t := vm.new_table()
	t.hash["id"] = id
	t.meta = _meta
	return t

## `at` of a world panel: "chip", the id of a prop, or {x, y, z} (trusted chips only). Null after c.fail.
func _at(v: Variant) -> Variant:
	if typeof(v) == TYPE_STRING and v == "chip": return g.pid
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT: return int(v)
	if v is BLTable and (v as BLTable).hash.has("x") and (v as BLTable).hash.has("z"):
		var t: BLTable = v
		return Vector3(_finite(t.hash.get("x")), _finite(t.hash.get("y")), _finite(t.hash.get("z")))
	c.fail("'at' is \"chip\", the id of a prop, or {x = 0, y = 1, z = 0}"); return null

func _to(v: Variant) -> Variant:
	if v == null: return "users"
	if typeof(v) == TYPE_STRING:
		if v in ["all", "users"]: return v
		c.fail("'to' is \"all\", \"users\", a player or a list of players (got '%s')" % str(v).substr(0, 20)); return null
	if v is BLTable and (v as BLTable).hash.has("id"): return [_peer(v)]
	if v is BLTable:
		var out: Array = []
		for x: Variant in (v as BLTable).arr: out.append(_peer(x))
		return out
	return [_peer(v)]

func _decl(p: ScriptUiHub.SuiPanel, key: String, type: String, value: Variant, opts: Dictionary, fn: Variant) -> void:
	var e := hub.declare(g, p, key, type, value, opts, fn)
	hub.roots(g)
	if e != "": c.fail(e)

# --- ui.* ---------------------------------------------------------------------------------------------------------------
func f_panel(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var id := _str_arg(a, 0, "string", "ui.panel")
	if c.failed: return BLVm.EMPTY
	if id == "" or id.length() > SuiMsg.KEY_LEN or id.begins_with(ScriptUiHub.INTERNAL): c.fail("a panel id is 1 to %d letters and does not start with _ (got '%s')" % [SuiMsg.KEY_LEN, id.substr(0, 30)]); return BLVm.EMPTY
	var o: Variant = _opts(a[1] if a.size() > 1 else null, ["title", "kind", "slot", "to", "priority", "at", "range"], "ui.panel")
	if o == null: return BLVm.EMPTY
	var p := hub.panel_of(g, id)
	var fresh := p == null
	if fresh:
		if hub.count_of(g) >= int(_lim().ui_panels): c.fail("too many panels (%d)" % int(_lim().ui_panels)); return BLVm.EMPTY
		p = hub.make_panel(g, id)
		p.tbl = _new_table(id)
		p.warned = false
	var title := p.title if not fresh else "Chip"
	if o.has("title"): title = IMsg.clean(str(o.title), SuiMsg.TITLE_LEN)
	var kind := p.kind
	var at: Variant = p.at
	if o.has("at"):
		at = _at(o.at)
		if at == null: return BLVm.EMPTY
		if not o.has("kind"): kind = SuiMsg.KIND_WORLD
	if o.has("kind"):
		if not _one_of(o.kind, [SuiMsg.KIND_HUD, SuiMsg.KIND_WINDOW, SuiMsg.KIND_WORLD], "kind"): return BLVm.EMPTY
		kind = o.kind
	var world_range: float = float(o.get("range", p.range_m))
	if kind == SuiMsg.KIND_WORLD:
		if not lm.perm.script_ui_world: c.fail("world panels are switched off on this server (script_ui_world = false)"); return BLVm.EMPTY
		if at == null: at = g.pid   # a world panel without `at` hangs on its own chip
		var bad := hub.anchor_error(g, at)
		if bad != "": c.fail(bad); return BLVm.EMPTY
	elif o.has("at") or o.has("range"):
		c.fail("'at' and 'range' belong to a world panel: use kind = \"world\" (or leave kind out when you give 'at')"); return BLVm.EMPTY
	else: at = null
	var slot := p.slot if not fresh else "right"
	if o.has("slot"):
		if not _one_of(o.slot, SuiMsg.SLOTS, "slot"): return BLVm.EMPTY
		if o.slot == "card" and not _trusted("the slot \"card\""): return BLVm.EMPTY
		slot = o.slot
	var to: Variant = p.to
	if o.has("to") and kind != SuiMsg.KIND_WORLD:
		to = _to(o.to)
		if to == null: return BLVm.EMPTY
		if not (to is String and to == "users") and not _trusted("showing a panel to \"all\" or to chosen players (an ordinary chip's panel shows to the players who press E on it: to = \"users\")"): return BLVm.EMPTY
	if o.has("priority") and not _trusted("priority"): return BLVm.EMPTY
	var prio := clampi(int(_finite(o.get("priority"), float(p.priority))), 0, 9)
	if kind != "window" and p.elems.any(func(e: Dictionary) -> bool: return e.type == "button" or (e.type == "list" and e.fn != null)):
		c.fail("panel '%s' has buttons, so it must stay kind = \"window\"" % id); return BLVm.EMPTY
	hub.set_head(p, title if title != "" else "Chip", kind, slot, to, prio, at, world_range)
	hub.roots(g)
	return [p.tbl]

func f_budget(_a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var b := hub.budget_of(g)
	var t := vm.new_table()
	t.hash["bytes"] = float(b.bytes); t.hash["panels"] = float(b.panels); t.hash["elements"] = float(b.elements)
	return [t]

func f_users(_a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var t := vm.new_table()
	for peer: int in hub.users_of(g):
		var pl: PlayerInfo = Game.players.get(peer)
		if pl != null: t.arr.append(LogicApi.player_table(vm, pl))
	return [t]

## ui.notify(player or "all", text, kind?): one line in the toast slot, always with SCRIPT and the chip's title in front. kind "info" "good" "bad".
func f_notify(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var who: Variant = a[0] if a.size() > 0 else null
	var peer := 0
	if typeof(who) == TYPE_STRING and who == "all":
		if not _trusted("ui.notify(\"all\", ...)"): return BLVm.EMPTY
	else:
		peer = _peer(who)
		if peer <= 0: return BLVm.EMPTY   # a player who has just left is never an error
	var kinds := ["info", "good", "bad"]
	var kind: Variant = a[2] if a.size() > 2 and a[2] != null else "info"
	if typeof(kind) != TYPE_STRING or kind not in kinds: c.fail("unknown kind '%s' (allowed: %s)" % [str(kind).substr(0, 20), ", ".join(kinds)]); return BLVm.EMPTY
	hub.notify(g, peer, _text_arg(a, 1, 120), kinds.find(kind) + 1)
	return BLVm.EMPTY

## ui.confirm(player, text, fn(player, yes)): a window with the text and two buttons. Closing, busy or refused count as no, so fn runs once.
func f_confirm(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	if a.size() < 3 or not (a[2] is BLFunc): c.fail("use ui.confirm(player, text, function(player, yes) ... end)"); return BLVm.EMPTY
	var peer := _peer(a[0])
	var text := _text_arg(a, 1, int(_lim().ui_text))
	var fn: BLFunc = a[2]
	_cancel_ask(peer)   # a player who is asked again: the old question ends with "no" first, so its function runs once too
	var p := _helper_panel("_confirm", "Confirm", peer)
	if p == null: return BLVm.EMPTY
	var q := {"done": false}
	var finish := func(player: Variant, yes: bool) -> void:
		if q.done: return
		q.done = true
		if _asked.get(peer) == q: _asked.erase(peer)
		hub.close_panel(g, p)   # the panel goes with the answer (before fn runs: fn may ask the same player again)
		if g.state == Gadget.S_RUN and g.vm == vm: vm.call_fn(fn, [player, yes], 0)
	q["end"] = func() -> void: finish.call(hub._player_table(g, peer), false)
	_asked[peer] = q
	var yes_fn := vm.new_native("confirm.yes", func(args: Array) -> Array:   # (only the player who was asked can answer)
		if _peer(args[0]) == peer: finish.call(args[0], true)
		return BLVm.EMPTY)
	var no_fn := vm.new_native("confirm.no", func(args: Array) -> Array:
		if _peer(args[0]) == peer: finish.call(args[0], false)
		return BLVm.EMPTY)
	var close_fn := vm.new_native("confirm.close", func(args: Array) -> Array: finish.call(hub._player_table(g, peer), false); return BLVm.EMPTY)
	hub.declare(g, p, "q", "text", text, {}, null)
	hub.declare(g, p, "yes", "button", "Yes", {"style": "primary"}, yes_fn)
	hub.declare(g, p, "no", "button", "No", {}, no_fn)
	p.extra = [fn, yes_fn, no_fn, close_fn]
	p.tbl.hash["on_close"] = close_fn
	hub.roots(g)
	var r := hub.show_panel(g, p, peer)
	if r != "ok": finish.call(hub._player_table(g, peer), false)
	return BLVm.EMPTY

## ui.choose(player, title, options, fn(player, index, text)): a window with up to 12 choices.
func f_choose(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	if a.size() < 4 or not (a[3] is BLFunc): c.fail("use ui.choose(player, title, {\"one\", \"two\"}, function(player, index, text) ... end)"); return BLVm.EMPTY
	var peer := _peer(a[0])
	var title := IMsg.clean(str(a[1]) if typeof(a[1]) == TYPE_STRING else "Choose", SuiMsg.TITLE_LEN)
	var rows: Variant = _rows(a[2], SuiMsg.LIST_MAX)
	if rows == null: return BLVm.EMPTY
	var fn: BLFunc = a[3]
	_cancel_ask(peer)
	var p := _helper_panel("_choose", title if title != "" else "Choose", peer)
	if p == null: return BLVm.EMPTY
	var q := {"done": false}
	var finish := func(args: Array, call_fn: bool) -> void:   # picked (call fn) or closed (just goes)
		if q.done: return
		q.done = true
		if _asked.get(peer) == q: _asked.erase(peer)
		hub.close_panel(g, p)
		if call_fn and g.state == Gadget.S_RUN and g.vm == vm: vm.call_fn(fn, args, 0)
	q["end"] = func() -> void: finish.call([], false)
	_asked[peer] = q
	var pick := vm.new_native("choose.pick", func(args: Array) -> Array:
		if _peer(args[0]) == peer: finish.call(args, true)
		return BLVm.EMPTY)
	var close_fn := vm.new_native("choose.close", func(_args: Array) -> Array: finish.call([], false); return BLVm.EMPTY)
	hub.declare(g, p, "rows", "list", rows, {}, pick)
	p.extra = [fn, pick, close_fn]
	p.tbl.hash["on_close"] = close_fn
	hub.roots(g)
	var r := hub.show_panel(g, p, peer)
	if r != "ok": finish.call([], false)
	return BLVm.EMPTY

## The question that is open for a player (ui.confirm or ui.choose) ends: confirm answers "no", choose just closes.
func _cancel_ask(peer: int) -> void:
	var q: Variant = _asked.get(peer)
	if q != null: (q.end as Callable).call()

## The panel behind ui.confirm and ui.choose: one for each player asked, "_confirm:<peer>" or "_choose:<peer>", shown only to that player and
## dropped when it is answered, closed, or the player leaves. Emptied and filled again by every call.
func _helper_panel(id: String, title: String, peer: int) -> ScriptUiHub.SuiPanel:
	id = "%s:%d" % [id, peer]
	var p := hub.panel_of(g, id)
	if p == null:
		p = hub.make_panel(g, id)
		p.tbl = _new_table(id)
	for e: Dictionary in p.elems.duplicate(): hub.remove_element(p, e.key)
	hub.set_head(p, title, "window", "right", "users", 5)
	p.tbl.hash.erase("on_close")
	p.extra = []
	return p

# --- panel methods --------------------------------------------------------------------------------------------------------
func f_text(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "text")
	if p == null: return BLVm.EMPTY
	var key := _key(a, 1, "text")
	if key == "": return BLVm.EMPTY
	var o: Variant = _opts(a[3] if a.size() > 3 else null, ["size", "color", "right"], "panel:text")
	if o == null: return BLVm.EMPTY
	_decl(p, key, "text", _text_arg(a, 2, int(_lim().ui_text)), o, null)
	return BLVm.EMPTY

func f_bar(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "bar")
	if p == null: return BLVm.EMPTY
	var key := _key(a, 1, "bar")
	if key == "": return BLVm.EMPTY
	var o: Variant = _opts(a[3] if a.size() > 3 else null, ["label", "color", "text", "over"], "panel:bar")
	if o == null: return BLVm.EMPTY
	_decl(p, key, "bar", clampf(_finite(a[2] if a.size() > 2 else null), 0.0, 1.0), o, null)
	return BLVm.EMPTY

func f_timer(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "timer")
	if p == null: return BLVm.EMPTY
	var key := _key(a, 1, "timer")
	if key == "": return BLVm.EMPTY
	var o: Variant = _opts(a[3] if a.size() > 3 else null, ["label", "up", "color"], "panel:timer")
	if o == null: return BLVm.EMPTY
	_decl(p, key, "timer", [clampf(_finite(a[2] if a.size() > 2 else null), 0.0, 86400.0), hub.now], o, null)
	return BLVm.EMPTY

func f_icon(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "icon")
	if p == null: return BLVm.EMPTY
	var key := _key(a, 1, "icon")
	if key == "": return BLVm.EMPTY
	var name: Variant = _icon(a[2] if a.size() > 2 else null)
	if name == null: return BLVm.EMPTY
	var o: Variant = _opts(a[3] if a.size() > 3 else null, ["text", "color"], "panel:icon")
	if o == null: return BLVm.EMPTY
	_decl(p, key, "icon", name, o, null)
	return BLVm.EMPTY

func f_button(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "button")
	if p == null: return BLVm.EMPTY
	if p.kind != "window": c.fail("buttons need kind = \"window\" (ui.panel(\"%s\", {kind = \"window\"})); a hud or world panel only shows things" % p.id); return BLVm.EMPTY
	var key := _key(a, 1, "button")
	if key == "": return BLVm.EMPTY
	if a.size() < 4 or not (a[3] is BLFunc): c.fail("a button needs a function: panel:button(key, text, function(player) ... end)"); return BLVm.EMPTY
	var o: Variant = _opts(a[4] if a.size() > 4 else null, ["enabled", "style"], "panel:button")
	if o == null: return BLVm.EMPTY
	_decl(p, key, "button", _text_arg(a, 2, 40), o, a[3])
	return BLVm.EMPTY

func f_list(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "list")
	if p == null: return BLVm.EMPTY
	var key := _key(a, 1, "list")
	if key == "": return BLVm.EMPTY
	var rows: Variant = _rows(a[2] if a.size() > 2 else null, 1000)
	if rows == null: return BLVm.EMPTY
	var fn: Variant = null
	var oi := 3
	if a.size() > 3 and a[3] is BLFunc: fn = a[3]; oi = 4
	if fn != null and p.kind != "window": c.fail("a list that can be clicked needs kind = \"window\" (without a function it only shows rows)"); return BLVm.EMPTY
	var o: Variant = _opts(a[oi] if a.size() > oi else null, ["selected", "enabled"], "panel:list")
	if o == null: return BLVm.EMPTY
	_decl(p, key, "list", rows, o, fn)
	return BLVm.EMPTY

## A value for the element `key` of `p`, in the form that element holds. Null (with c.fail) when it does not fit.
func _value_for(p: ScriptUiHub.SuiPanel, key: String, v: Variant) -> Variant:
	var i := p.find(key)
	if i < 0:
		c.fail("panel '%s' has no element '%s' (declare it first, for example panel:text(\"%s\", \"\"))" % [p.id, key, key]); return null
	match str(p.elems[i].type):
		"bar": return clampf(_finite(v), 0.0, 1.0)
		"timer": return [clampf(_finite(v), 0.0, 86400.0), hub.now]
		"icon": return _icon(v)
		"list": return _rows(v, 1000)
		_: return IMsg.clean(str(BLVm.fmt_num(v) if typeof(v) == TYPE_FLOAT else (v if typeof(v) == TYPE_STRING else "")), 60 if p.elems[i].type == "button" else int(_lim().ui_text))

func _set_common(p: ScriptUiHub.SuiPanel, peer: int, key: String, v: Variant, ov: Variant) -> void:
	var o: Variant = _opts(ov, SuiMsg.FIELDS, "panel:set")
	if o == null: return
	var value: Variant = null
	if v != null:
		value = _value_for(p, key, v)
		if value == null: return
	elif p.find(key) < 0:
		c.fail("panel '%s' has no element '%s'" % [p.id, key]); return
	var e := hub.set_value(g, p, key, value, o, peer)
	hub.roots(g)
	if e != "": c.fail(e)

func f_set(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "set")
	if p == null: return BLVm.EMPTY
	var key := _key(a, 1, "set")
	if key == "": return BLVm.EMPTY
	_set_common(p, 0, key, a[2] if a.size() > 2 else null, a[3] if a.size() > 3 else null)
	return BLVm.EMPTY

func f_set_for(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "set_for")
	if p == null: return BLVm.EMPTY
	var peer := _peer(a[1] if a.size() > 1 else null)
	var key := _key(a, 2, "set_for")
	if key == "": return BLVm.EMPTY
	if peer <= 0 or not hub._ready_player(peer): return BLVm.EMPTY   # a player who has just left is never an error
	_set_common(p, peer, key, a[3] if a.size() > 3 else null, a[4] if a.size() > 4 else null)
	return BLVm.EMPTY

func f_clear_for(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "clear_for")
	if p == null: return BLVm.EMPTY
	var peer := _peer(a[1] if a.size() > 1 else null)
	var key := _key(a, 2, "clear_for")
	if key == "" or peer <= 0: return BLVm.EMPTY
	hub.clear_overlay(p, peer, key)
	return BLVm.EMPTY

func f_remove(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "remove")
	if p == null: return BLVm.EMPTY
	var key := _key(a, 1, "remove")
	if key == "": return BLVm.EMPTY
	hub.remove_element(p, key)
	hub.roots(g)
	return BLVm.EMPTY

func f_show(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "show")
	if p == null: return ["refused"]
	var who: Variant = a[1] if a.size() > 1 else null
	if p.kind == "window" and who == null: c.fail("a window needs a player: panel:show(player)"); return BLVm.EMPTY
	return [hub.show_panel(g, p, _peer(who) if who != null else 0)]

func f_hide(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "hide")
	if p == null: return BLVm.EMPTY
	hub.hide_panel(p, _peer(a[1]) if a.size() > 1 and a[1] != null else 0)
	return BLVm.EMPTY

func f_close(a: Array) -> Array:
	if not _ok(): return BLVm.EMPTY
	var p := _panel(a, "close")
	if p == null: return BLVm.EMPTY
	hub.close_panel(g, p)
	return BLVm.EMPTY
