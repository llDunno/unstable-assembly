extends Node
## Team P2 tool, wave 4: where the beam of the physgun and the gravity gun starts, and the flash of a tool click seen by the others. One listen host, no window needed:
##   ./gd run -- --host --map=meadow --port=P --no-save --no-ui --test=res://tests/pl2_beams.gd [--out=<dir>] [--part=others,own,flash,bytes]
## Fake players are driven on the server like a client's state would (position, view, held tool); the local client draws them from the 20 Hz snapshots as it draws any
## other player. For every drawn frame the start of the beam (BeamFx, read in that frame) is compared with the muzzle of the body as it is DRAWN (the marker at
## the tip of the tool, read at the start of the next frame): the error in centimetres, standing, walking, running, crouching, turning, for both adult bodies, a classic
## one and a far one (detail 2), and for the own body in third person. "before" is the old start (1.25 m above the feet).
const DT := 1.0 / 60.0
var w: World
var l: LocalController
var vals := {}
var fails := 0
var _drive := {}      ## fake peer -> {pos, yaw, pitch, vel, crouch}

func check(name: String, ok: bool, detail := "") -> void:
	if ok: print("[pl2b] ok   ", name, "  ", detail)
	else: fails += 1; print("[pl2b] FAIL ", name, "  ", detail)

func _ready() -> void:
	get_tree().create_timer(300.0).timeout.connect(func() -> void: print("[pl2b] FAIL timeout"); get_tree().quit(2))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _physics_process(_dt: float) -> void:
	if w == null: return
	for id: int in _drive:
		var d: Dictionary = _drive[id]
		var p: PlayerInfo = Game.players.get(id)
		var sp := w.players.server_player(id)
		if p == null or sp == null: continue
		p.position = d.pos; p.yaw = d.yaw; p.pitch = d.pitch
		sp.vel = d.vel; sp.grounded = true; sp.crouch = d.crouch; sp.held = d.held
		sp.record(p.position)

func _fake(id: int, body: int, at: Vector3, held := 12) -> void:
	var p := PlayerInfo.new()
	p.id = id; p.name = "Fake%d" % id; p.uid = "pl2b%d" % id; p.alias = "pl2balias%d" % id; p.ping = 20
	Game.players[id] = p
	WardrobeHub.looks[id] = {"outfit": Outfit.default_for(body)}
	Game._enter(p)
	p.position = at
	_drive[id] = {"pos": at, "yaw": 0.0, "pitch": 0.0, "vel": Vector3.ZERO, "crouch": false, "held": held}

func _grab(id: int, at: Vector3, dir: Vector3, dist: float, kind := "physgun") -> Prop:
	var pr := w.props.spawn("proto_box_a", Transform3D(Basis(), at), id, false)
	w.tools._sv_aim(id, [dir, dist])
	w.tools._sv_req(id, [kind, "primary" if kind == "physgun" else "secondary", pr.pid, pr.global_position, Vector3.UP, 0.0])
	return pr

func _tip(av: Avatar) -> Vector3: return av._muzzle.global_position if av._muzzle != null else Vector3.INF

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players == null or Game.world.players.local == null: await get_tree().process_frame
	w = Game.world; l = w.players.local
	await _wait(2.0)
	Engine.max_fps = 60
	var parts := str(Config.args.get("part", "others,own,flash,trailer,bytes")).split(",")
	for p: String in parts: if has_method("_" + p): await call("_" + p)
	var out := str(Config.args.get("out", ""))
	if out != "":
		var f := FileAccess.open(out.path_join("values.tool_beams.json"), FileAccess.WRITE)
		if f != null: f.store_string(JSON.stringify(vals, " ")); f.close()
	print("[pl2b] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

# ---------------------------------------------------------------------------------------- other players
## modes: [name, speed along the heading, crouch, turn rate rad/s, sweep of the view pitch]
const MODES := [["stand", 0.0, false, 0.0, false], ["walk", 2.0, false, 0.0, false], ["run", 6.0, false, 0.0, false], ["crouch", 0.0, true, 0.0, false],
	["turning 2.5 rad/s", 0.0, false, 2.5, false], ["walk and turn", 2.0, false, 1.5, true]]

func _others() -> void:
	var here := l.global_position
	l.yaw = 0.0; l.pitch = 0.0
	var cases := [[3001, 7, 6.0, "adult body A", 12], [3002, 8, 6.0, "adult body B", 12], [3003, 0, 6.0, "classic body", 12], [3004, 7, 45.0, "far detail (45 m)", 13]]
	for c: Array in cases:
		var id: int = c[0]
		_fake(id, c[1], here + Vector3(((id - 3001) % 3 - 1) * 3.0, 0.0, -float(c[2])), c[4])
	await _wait(1.5)
	var props := {}
	for c: Array in cases:
		var id: int = c[0]; var d: Dictionary = _drive[id]
		var eye: Vector3 = d.pos + Vector3.UP * 1.62
		props[id] = _grab(id, eye + Vector3(0, 0, -4.0), Vector3(0, 0, -1), 4.0, "physgun" if c[4] == 12 else "gravgun")
	await _wait(1.5)
	var worst_all := 0.0; var worst_before := 0.0
	for c: Array in cases:
		var id: int = c[0]
		var rp: RemotePlayer = w.players._remotes.get(id)
		if rp == null: check("a remote body exists for " + str(c[3]), false); continue
		print("[pl2b] ", c[3], ": detail level ", rp.avatar._detail, ", distance ", snappedf(rp.global_position.distance_to(l.global_position), 0.1), " m")
		var worst := 0.0
		for mode: Array in MODES:
			var yaw := 0.0; var worst_m := 0.0; var worst_old := 0.0
			var d: Dictionary = _drive[id]
			var start_pos: Vector3 = d.pos
			for f in 150:
				yaw += float(mode[3]) * DT
				var pitch: float = sin(f * 0.07) * 0.9 if mode[4] else 0.0
				var v := Vector3(0, 0, -float(mode[1])).rotated(Vector3.UP, yaw)
				d.pos = (d.pos as Vector3) + v * DT; d.yaw = yaw; d.pitch = pitch; d.vel = v; d.crouch = mode[2]
				# the held prop is aimed along the view of the body
				var dir := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
				w.tools._sv_aim(id, [dir, 4.0])
				await get_tree().process_frame
				if f > 50 and is_instance_valid(rp.avatar):
					var tip := _tip(rp.avatar)
					var b: Dictionary = w.tools.beams._beams.get(props[id].pid, {})
					if tip != Vector3.INF and b.has("start"):
						worst_m = maxf(worst_m, ((b.start as Vector3).distance_to(tip)) * 100.0)
						worst_old = maxf(worst_old, ((rp.global_position + Vector3(0, 1.25, 0)).distance_to(tip)) * 100.0)
			print("[pl2b] %-18s %-18s beam start against the drawn tip: %.2f cm (old start: %.0f cm)" % [str(c[3]), mode[0], worst_m, worst_old])
			worst = maxf(worst, worst_m); worst_before = maxf(worst_before, worst_old)
			d.vel = Vector3.ZERO; d.crouch = false
			await _wait(0.3)
		print("[pl2b] %s worst %.2f cm" % [c[3], worst])
		vals["beam.cm." + str(c[3]).replace(" ", "_")] = snappedf(worst, 0.01)
		worst_all = maxf(worst_all, worst)
		check("beam start is the drawn tool tip (%s), worst %.2f cm" % [c[3], worst], worst < (6.0 if id == 3004 else 2.0))
	vals["beam.cm.others_worst"] = snappedf(worst_all, 0.01)
	vals["beam.cm.old_start_worst"] = snappedf(worst_before, 1.0)
	for id in [3001, 3002, 3003, 3004]:
		w.tools.release(id)
		_drive.erase(id)
		Game.players.erase(id)
	await _wait(0.5)

# ------------------------------------------------------------------------------------------- own body
func _own() -> void:
	l.third = true
	l.yaw = 0.0; l.pitch = 0.0
	await _wait(1.5)
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	await _wait(0.5)
	var pr := w.props.spawn("proto_box_a", Transform3D(Basis(), l.eye_pos() + Vector3(0, 0, -4.0)), Net.my_id(), false)
	w.tools._sv_aim(Net.my_id(), [Vector3(0, 0, -1), 4.0])
	w.tools._sv_req(Net.my_id(), ["physgun", "primary", pr.pid, pr.global_position, Vector3.UP, 0.0])
	await _wait(1.0)
	check("the own body is drawn in third person", l.avatar.visible, "boom %.2f" % l._boom)
	var worst := 0.0; var first_person_used := false
	for f in 120:
		l.yaw = sin(f * 0.04) * 0.8; l.pitch = sin(f * 0.07) * 0.5
		w.tools._sv_aim(Net.my_id(), [-l.cam.global_transform.basis.z, 4.0])
		await get_tree().process_frame
		var b: Dictionary = w.tools.beams._beams.get(pr.pid, {})
		var tip := _tip(l.avatar)
		if f > 30 and b.has("start") and tip != Vector3.INF:
			worst = maxf(worst, (b.start as Vector3).distance_to(tip) * 100.0)
	print("[pl2b] own body, third person, turning and looking about: beam start against the drawn tip worst %.2f cm" % worst)
	vals["beam.cm.own_third"] = snappedf(worst, 0.01)
	check("own beam in third person starts at the tool in the hand (%.2f cm)" % worst, worst < 2.0)
	# the own body carries like another player's: the lean of a heavy prop
	check("own body gets carry_load from the held prop", l.avatar.carry_load > 0.0, "%.2f" % l.avatar.carry_load)
	w.tools.release(Net.my_id())
	l.third = false
	await _wait(0.5)
	var b2: Dictionary = {}
	# first person: the start is the tool in the camera
	w.tools._sv_req(Net.my_id(), ["physgun", "primary", pr.pid, pr.global_position, Vector3.UP, 0.0])
	await _wait(1.0)
	await get_tree().process_frame
	b2 = w.tools.beams._beams.get(pr.pid, {})
	var h := w.handler_for("tool:physgun") as ToolHandler
	if b2.has("start") and h != null and is_instance_valid(h.view):
		var e := (b2.start as Vector3).distance_to(h.view.muzzle.global_position) * 100.0
		print("[pl2b] first person: beam start against the tool in the camera %.2f cm" % e)
		check("first person beam starts at the tool model", e < 2.0, "%.2f cm" % e)
	w.tools.release(Net.my_id())
	await _wait(0.3)

# ------------------------------------------------------------------------ the flash of a click seen by others
func _flash() -> void:
	var here := l.global_position
	l.yaw = 0.0; l.pitch = 0.0; l.third = false
	_fake(3011, 7, here + Vector3(4, 0, -6), 12)
	await _wait(1.2)
	var fp := Vector3(here.x, here.y + 0.5, here.z - 8.0)
	var before := w.tools.beams._pulses.size()
	# the server side of a weld click by the fake player: the flash goes to the others
	w.tools.flash_for(3011, "weld", fp)
	await get_tree().process_frame
	await get_tree().process_frame
	var n := w.tools.beams._pulses.size() - before
	check("the other player's click is seen: a pulse from his tool to the spot", n == 1, "%d pulses" % n)
	if n >= 1:
		var p: Dictionary = w.tools.beams._pulses[w.tools.beams._pulses.size() - 1]
		check("the pulse starts at his avatar", p.from is Avatar)
	# rate limit: a burst is capped
	for i in 20: w.tools.flash_for(3011, "paint", fp)
	await get_tree().process_frame
	var burst := w.tools.beams._pulses.size()
	check("a burst of clicks is rate limited and inside the pulse cap (%d)" % burst, burst <= 6)
	vals["flash.pulses_after_burst"] = burst
	w.tools.release(3011)
	_drive.erase(3011)
	await _wait(0.4)

# ----------------------------------------------------------------------------------------------- bandwidth
func _bytes() -> void:
	var msg := [w.session, 3011, ToolServer.FLASH_TOOLS.find("weld"), Vector3(60.5, 16.25, 70.125)]
	var n := var_to_bytes(msg).size()
	# worst case a rate limited player can cause: rate per second x bytes, to every other player in range
	var rate := ToolServer.FLASH_RATE
	var per_client := rate * float(n) * 5.0   # six players: five others click
	print("[pl2b] one flash message is %d bytes of payload; at the cap of %.0f per player per second, five clickers reach each client with %.0f bytes/s (%.2f kbit/s)" % [n, rate, per_client, per_client * 8.0 / 1000.0])
	vals["flash.bytes_per_message"] = n
	vals["flash.worst_bytes_per_s_6_players"] = per_client
	var typical := 1.0 * float(n) * 5.0   # one click a second each
	vals["flash.typical_bytes_per_s_6_players"] = typical
	check("the flash message is small (%d bytes)" % n, n <= 64)
	check("worst case for a client with six players stays under 2.5 kB/s (%.0f)" % per_client, per_client < 2500.0)

# ------------------------------------------------------------------------------------------ the trailer rig
## The film rig's scripted player is a RemotePlayer too (trailer/puppet.gd): its beam must start at the tool in its hand like any other player's (trailer shot A1).
func _trailer() -> void:
	var here := l.global_position
	var pp := TrailerPuppet.create(w, 1, here + Vector3(-3.0, 0.0, -7.0), 0.0, 0)
	await _wait(0.6)
	var pr := w.props.spawn("proto_box_a", Transform3D(Basis(), pp.position + Vector3(0, 1.62, -4.0)), pp.info.id, false)
	pp.grab(pr, Vector3(0, 0, -1), 4.0)
	await _wait(1.2)
	check("the trailer puppet holds the prop", pp.is_holding())
	var worst := 0.0
	pp.walk([pp.position + Vector3(4.0, 0, 0), pp.position + Vector3(4.0, 0, -2.0)], 1.6)
	for f in 240:
		await get_tree().process_frame
		var b: Dictionary = w.tools.beams._beams.get(pr.pid, {})
		var tip := _tip(pp.avatar)
		if f > 20 and b.has("start") and tip != Vector3.INF:
			worst = maxf(worst, (b.start as Vector3).distance_to(tip) * 100.0)
	print("[pl2b] trailer puppet walking while holding: beam start against the drawn tip worst %.2f cm" % worst)
	vals["beam.cm.trailer_puppet"] = snappedf(worst, 0.01)
	check("trailer rig: beam starts at the tool in the puppet's hand (%.2f cm)" % worst, worst < 2.0)
	pp.release()
	await _wait(0.3)
	w.players._remotes.erase(pp.peer)
	pp.queue_free()
	Game.players.erase(pp.info.id)
