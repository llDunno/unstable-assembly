class_name AiBuildBridge
extends Node
## Connects the AI tools (docs/MCP.md section 9) to blueprints and the Game Master. One of these lives under the world's
## ShareManager. It is the "blueprints" provider (runs in the player's game, uses the ordinary blueprint requests, so the
## server applies the player's own rights) and the "gm" provider (runs on the server: only the player who holds the seat may
## use the actions, and each action keeps its cooldown and announcement). Nothing here has any rights of its own.
const WAIT := 8.0

var world: World
var sc: BuildShareClient   ## null on a dedicated server

func setup(w: World, client: BuildShareClient) -> void:
	world = w; sc = client
	if AiAccess.instance != null:
		AiAccess.instance.add_provider("blueprints" if sc != null else "gm", self)
		if sc != null: AiAccess.instance.add_provider("gm", self)
		AiAccess.instance.add_provider("carts", self)
	if Net.is_server() and AiServer.instance != null: AiServer.instance.providers["gm"] = self; AiServer.instance.providers["carts"] = self

func _exit_tree() -> void:
	if AiAccess.instance != null:
		for id: String in AiAccess.instance.reg.providers.keys(): if AiAccess.instance.reg.providers[id] == self: AiAccess.instance.reg.providers.erase(id)
	if AiServer.instance != null:
		for id: String in AiServer.instance.providers.keys(): if AiServer.instance.providers[id] == self: AiServer.instance.providers.erase(id)

static func _res(ok: bool, text: String, extra := {}) -> Dictionary:
	var d := {"ok": ok, "message": text}
	d.merge(extra); return d

func _until(done: Callable, seconds := WAIT) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call():
		if Time.get_ticks_msec() > end or not is_inside_tree(): return false
		await get_tree().process_frame
	return true

# --- blueprints (client side) ------------------------------------------------------------------------------------------
func _find(name: String) -> String:
	var want := name.strip_edges().to_lower()
	for e: Dictionary in sc.lib.list():
		if str(e.slug).to_lower() == want or str(e.name).to_lower() == want: return e.slug
	return ""

func ai_blueprint_list() -> Dictionary:
	if sc == null: return _res(false, "not in a game")
	var out := []
	for e: Dictionary in sc.lib.list(): out.append({"name": e.name, "summary": e.summary, "author": e.author})
	return _res(true, "%d blueprints" % out.size(), {"blueprints": out})

func ai_blueprint_place(name: String, pos: Vector3, yaw_degrees: float) -> Dictionary:
	if sc == null: return _res(false, "not in a game")
	var slug := _find(name)
	if slug == "": return _res(false, "no blueprint with that name; use blueprint_list")
	var bytes := sc.lib.load_bytes(slug)
	var r := Blueprint.parse(bytes)
	if not r.ok: return _res(false, str(r.error))
	var prev := [sc.clip, sc.clip_bytes, sc.clip_ready, sc.clip_token]
	sc.hold(r.bp, bytes)
	var up := {"done": false, "ok": false}
	sc.ensure_uploaded(func(ok: bool): up.done = true; up.ok = ok)
	var got: bool = await _until(func(): return up.done)
	var out := _res(false, "the server did not take the blueprint in time")
	if got and up.ok:
		var token := sc.clip_token
		var ans := {"done": false}
		var cb := func(t: int, ok: bool, text: String): if t == token: ans.done = true; ans.ok = ok; ans.text = text
		sc.result.connect(cb)
		sc.paste_at(pos, deg_to_rad(yaw_degrees))
		var answered: bool = await _until(func(): return ans.done)
		sc.result.disconnect(cb)
		out = _res(bool(ans.get("ok", false)), str(ans.get("text", "no answer from the server")) if answered else "no answer from the server")
	elif got: out = _res(false, "the server refused the blueprint")
	sc.clip = prev[0]; sc.clip_bytes = prev[1]; sc.clip_ready = prev[2]; sc.clip_token = prev[3]
	sc.clip_changed.emit()
	return out

func ai_blueprint_save(name: String, from: Vector3, to: Vector3) -> Dictionary:
	if sc == null: return _res(false, "not in a game")
	var a := Vector3i(from.floor()); var b := Vector3i(to.floor())
	var lo := a.min(b); var hi := b.max(a)
	var size := hi - lo + Vector3i.ONE
	if size.x > Blueprint.MAX_BOX or size.y > Blueprint.MAX_BOX or size.z > Blueprint.MAX_BOX:
		return _res(false, "the box may be at most %d blocks on a side" % Blueprint.MAX_BOX)
	var box := AABB(Vector3(lo), Vector3(size))
	var props := {}
	for pid: int in world.props.props:
		var p: Prop = world.props.props[pid]
		if is_instance_valid(p) and box.has_point(p.global_position) and Game.me() != null and p.owner_peer == Game.me().id: props[pid] = true
	var prev_sel: Dictionary = sc.selected; var prev_min := sc.box_min; var prev_max := sc.box_max
	sc.selected = props; sc.set_box(lo, hi)
	var got := {"done": false}
	sc.request_copy(func(_bp: Dictionary, bytes: PackedByteArray): got.done = true; got.bytes = bytes)
	var arrived: bool = await _until(func(): return got.done)
	sc.selected = prev_sel; sc.box_min = prev_min; sc.box_max = prev_max; sc.selection_changed.emit()
	if not arrived: return _res(false, "the server did not send the copy in time (is there anything in that box?)")
	var slug := sc.lib.save_bytes(got.bytes, name)
	if slug == "": return _res(false, "could not save the blueprint")
	return _res(true, "saved as '%s'" % name, {"slug": slug})

# --- Game Master (server side) -------------------------------------------------------------------------------------------
func ai_server_call(peer: int, tool: String, args: Dictionary) -> Dictionary:
	match tool:
		"gm_action": return _gm(peer, args)
		"cartridge_list": return _cart_list()
		"cartridge_play": return _cart_play(peer, str(args.get("name", "")))
	return _res(false, "unknown tool")

# --- cartridges (server side) ------------------------------------------------------------------------------------------------
func _cart_list() -> Dictionary:
	var out := []
	for c in CartLibrary.all():
		out.append({"name": c.slug, "title": c.title, "map": c.map, "players": "%d-%d" % [c.min_players, c.max_players], "state": CartCommands.state_text(c), "text": c.desc})
	return _res(true, "%d cartridges on this server" % out.size(), {"cartridges": out})

## Only the host or an admin may start one, and only an approved cartridge: the same rules as /cartridge play.
func _cart_play(peer: int, name: String) -> Dictionary:
	var p: PlayerInfo = Game.players.get(peer)
	var mgr: ShareManager = get_parent()
	if p == null or not mgr._is_host(p): return _res(false, "only the host or an admin can start a cartridge")
	var c := CartLibrary.find(CartLibrary.slugify(name))
	if c == null: return _res(false, "no cartridge with that name; use cartridge_list")
	if not CartLibrary.approved(c): return _res(false, "%s is not approved on this server; the host approves it with /cartridge approve" % c.title)
	Game.services.system_message("%s started the cartridge %s." % [p.name, c.title])
	Game.switch_session.call_deferred(c.map, CartLibrary.mode_id(c.slug))
	return _res(true, "starting %s" % c.title)

# --- Game Master ----------------------------------------------------------------------------------------------------------------
func _gm(peer: int, args: Dictionary) -> Dictionary:
	var m: Variant = world.mode
	if m == null or not ("mx" in m) or m.mx == null: return _res(false, "there is no Game Master in this mode")
	var p: PlayerInfo = Game.players.get(peer)
	if not m.mx.gm.is_gm(p): return _res(false, "this player does not hold the Game Master seat (the host gives it with /gm <name>)")
	var id := str(args.get("action", ""))
	if MxGm.action(id).is_empty():
		return _res(false, "unknown action '%s'; choose one of: %s" % [id.left(24), ", ".join(MxGm.ACTIONS.map(func(d: Dictionary): return d.id))])
	var inner: Variant = args.get("args", {})
	var text := str(inner.get("text", "")) if inner is Dictionary else ""
	var ran: bool = m.mx.gm.act(peer, id, text)
	return _res(ran, "%s ran" % id if ran else "%s did not run: it is on cooldown, or the round is in a phase where the Game Master may not act" % id)
