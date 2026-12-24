extends Node
## POLISH gate, GUN: the sight of shooting, read as numbers (polish wave 4; items 14, 41, 42, 43, 44 and the "did it hit?" chain).
##   ./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --out=<dir> --test=res://tests/gate/gate_gun.gd
## (set APPDATA to a scratch folder first). Writes <out>/values.gun.json and <out>/md.gun.md; prints "[gate_gun] RESULT DONE".
## Part 1, REFUSED SHOTS (item 43): for every one of the 11 weapons and every state in which a shot cannot happen (still reloading,
##   empty with ammo to load, out of ammo, before the round starts, after it, a mode that keeps weapons from you, a reason the mode names
##   itself such as a safe zone) the real WeaponHandler is asked to fire with a stand-in mode (tests/gun_stub.gd). A case passes when NO shot
##   left, ONE line was said, a sound started, and the crosshair state says so. Then 20 more tries must add no second line and a pause must
##   allow it again. Values: gun.refuse_cases, gun.refuse_ok, gun.refuse_silent (no line or no sound), gun.refuse_shots (a shot went out),
##   gun.refuse_repeat_lines (== 1), gun.refuse_again_after_gap (== 1), gun.refuse.<weapon>.<cause> (1 = passed).
## Part 2, THE CROSSHAIR (44, 42, 14): cross_state() of the weapon in the hand and the eased numbers of a real Crosshair node.
## Part 3, DID IT HIT (41): a real shot, hit, headshot, kill, blast and blade, through the server and back: the marker that answers.
##   gun.confirm.<weapon> = 1 when the shooter was told (all 11), gun.confirm_head_strong, gun.confirm_kill, gun.marker_kinds_distinct (== 3).
const Stub := preload("res://tests/gun_stub.gd")
var out := ""
var w: World
var l: LocalController
var values := {}
var notes := PackedStringArray()
var _lines: Array[String] = []
var _marks := 0
var _real: GameMode

func _ready() -> void:
	out = str(Config.args.get("out", ""))
	process_priority = 1000
	get_tree().create_timer(150.0).timeout.connect(func() -> void: printerr("[gate_gun] timeout"); _finish())
	await get_tree().create_timer(4.0).timeout
	w = Game.world; l = w.players.local; _real = w.mode
	if get_tree().root.find_children("*", "NoticeView", true, false).is_empty():   # the lines come out of this view, and so does the error sound (a run with --no-ui has none)
		var nv := NoticeView.new(); nv.world = w; add_child(nv)
	w.ping.noticed.connect(func(text: String, _k: int, _p: Vector3) -> void: _lines.append(text))
	w.combat.hit_marker.connect(func(_k: bool) -> void: _marks += 1)
	l.bot = {"yaw": 0.0, "pitch": 0.0}
	await _refused()
	await _hold()
	await _crosshair()
	await _confirm()
	_finish()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _pick(key: String) -> WeaponHandler:
	Game.set_slot(0, "weapon:" + key); Game.select(0)
	return w.handler_for("weapon:" + key) as WeaponHandler

## Names of the sounds that are playing, by player id: a snapshot before and after tells what started in between.
func _playing() -> Dictionary:
	var d := {}
	for cls: String in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for p: Node in get_tree().root.find_children("*", cls, true, false):
			if p.playing: d[p.get_instance_id()] = [p.stream.resource_path.get_file() if p.stream != null else "?", p.get_playback_position()]
	return d

func _started(before: Dictionary, after: Dictionary) -> Array:
	var n := []
	for id: int in after:
		var a: Array = after[id]; var b: Array = before.get(id, [])
		if b.is_empty() or a[1] < float(b[1]) - 0.001: n.append(a[0])
	return n

# --- part 1 ----------------------------------------------------------------------------------------
func _refused() -> void:
	var cases := 0; var ok := 0; var silent := 0; var shots := 0
	var rows := PackedStringArray()
	for key: String in Registry.weapons:
		var h := _pick(key)
		await _wait(0.12)
		var d: Dictionary = WeaponNet.def_key(key)
		var id := int(d.id)
		var melee: bool = d.type == "melee"; var thrown: bool = d.type == "thrown"
		var causes := ["phase", "end", "mode", "named"]
		if not melee and not thrown: causes = ["reloading", "empty", "dry"] + causes
		if thrown: causes = ["dry"] + causes
		for cause: String in causes:
			var st := Stub.new(); st.world = w
			st.ammo = not melee
			var line := ""; var cross_ok := false
			h._wn.state[id] = [5, 20, int(d.mag)] if not thrown else [3, -1, 0]
			h._reload_end = 0.0; h._cd = 0.0; h._bloom = 0.0; h._why_last = ""; h._why_t = -99.0; h._snd_t = -99.0; h._block_t = -99.0
			match cause:
				"reloading": h._on_reload(id, 2.0); line = "Still reloading"
				"empty": h._wn.state[id] = [0, 20, int(d.mag)]; line = "Magazine empty"
				"dry": h._wn.state[id] = [0, 0, int(d.mag)] if not thrown else [0, -1, 0]; line = "No grenades left" if thrown else "No ammo left"
				"phase": st.only_play = true; st.phase = GameMode.Phase.BUILD; line = "Weapons come out when the round starts"
				"end": st.only_play = true; st.phase = GameMode.Phase.END; line = "The round is over"
				"mode": st.can = false; st.phase = GameMode.Phase.PLAY; line = "Weapons are not allowed for you in Test Mode"
				"named": st.can = false; st.named = "Safe zone: no shooting here"; line = st.named
			w.mode = st
			await get_tree().process_frame
			var ammo_before: Array = (h._wn.state[id] as Array).duplicate()
			while Time.get_ticks_msec() - int(Sfx._last.get("error", -1000)) < 80: await get_tree().process_frame   # the sound player drops a name that started less than 35 ms ago (something else plays 'error' now and then)
			_lines.clear()
			var snd0 := _playing()
			var err0 := int(Sfx._last.get("error", -1))
			h.fire_press(); h.tick(0.016, {}); h.fire_release()
			var snd1 := _playing()
			var sounds := _started(snd0, snd1)
			if int(Sfx._last.get("error", -1)) != err0: sounds.append("error (Sfx)")   # a restarted pooled player may still report its old position, the sound table's clock does not
			var shot: bool = h._bloom > 0.5 or h._wn.state[id] != ammo_before
			h._block_t = -99.0
			var cs := h.cross_state()
			match cause:
				"reloading": cross_ok = float(cs.get("reload", -1.0)) >= 0.0
				"empty": cross_ok = float(cs.get("reload", -1.0)) >= 0.0 or bool(cs.get("empty", false))   # the empty click starts the reload by design (weapons.gd _fire): the ring is the answer; the empty state is for "nothing on its way"
				"dry": cross_ok = bool(cs.get("empty", false))
				_: cross_ok = str(cs.get("blocked", "")) == line
			var said := _lines.size() == 1 and _lines[0] == line
			var pass_all := not shot and said and not sounds.is_empty() and cross_ok
			cases += 1
			if pass_all: ok += 1
			if shot: shots += 1
			if _lines.is_empty() or sounds.is_empty(): silent += 1
			values["gun.refuse.%s.%s" % [key, cause]] = 1 if pass_all else 0
			if not pass_all: rows.append("- %s / %s: shot=%s said=%s (%s) sounds=%s cross=%s; error sound clock %d -> %d at %d" % [key, cause, shot, said, _lines, sounds, cross_ok, err0, int(Sfx._last.get("error", -1)), Time.get_ticks_msec()])
			if key == "blaster" and cause == "mode": await _repeat(h)
			w.mode = _real
			st.free()
			h._reload_end = 0.0
			await _wait(0.06)   # the sound player lets one name start only every 35 ms
	values["gun.refuse_cases"] = cases; values["gun.refuse_ok"] = ok; values["gun.refuse_silent"] = silent; values["gun.refuse_shots"] = shots
	notes.append("Refused shots: %d cases (11 weapons, every state each can be in), %d answered fully (no shot, one line, a sound, the crosshair state), %d without line or sound, %d let a shot out." % [cases, ok, silent, shots])
	for r in rows: notes.append(r)

## 21 tries at the same refusal make ONE line; after a pause the same refusal speaks again.
func _repeat(h: WeaponHandler) -> void:
	_lines.clear(); h._why_last = ""
	for i in 20:
		h.fire_press(); h.tick(0.016, {}); h.fire_release(); await get_tree().process_frame
	values["gun.refuse_repeat_lines"] = _lines.size()
	h._why_t -= 6.0
	_lines.clear()
	h.fire_press(); h.tick(0.016, {}); h.fire_release()
	values["gun.refuse_again_after_gap"] = _lines.size()

## The button held for 3 s on an automatic gun (as in play: tick every frame): reloading, a mode without weapons and the build phase make
## ONE sound each (the error sound with the line); an empty magazine clicks at most every 0.25 s (the gun's own dry click) and says no more than
## ONE line, and "Still reloading" does not follow "Magazine empty" (the reload is its answer). Values: gun.hold_sounds.<cause>, gun.hold_lines.<cause>.
func _hold() -> void:
	var h := _pick("smg"); await _wait(0.15)
	var d: Dictionary = WeaponNet.def_key("smg"); var id := int(d.id)
	var bad := 0
	for cause: String in ["reloading", "mode", "phase", "empty"]:
		var st := Stub.new(); st.world = w
		h._wn.state[id] = [0, 30, int(d.mag)] if cause == "empty" else [5, 30, int(d.mag)]
		h._reload_end = 0.0; h._cd = 0.0; h._why_last = ""; h._why_t = -99.0; h._snd_t = -99.0; h._block_t = -99.0
		match cause:
			"reloading": h._on_reload(id, 5.0)
			"mode": st.can = false; st.phase = GameMode.Phase.PLAY
			"phase": st.only_play = true; st.phase = GameMode.Phase.BUILD
			"empty": h._reload_total = 1.0   # the reload starts by itself after the first dry click; the server answers it for real here
		w.mode = st
		await get_tree().process_frame
		_lines.clear()
		var seen := {}; var n := 0; var before := _playing()
		var t0 := Time.get_ticks_msec()
		h.fire_press()
		while Time.get_ticks_msec() - t0 < 3000:
			h.tick(get_process_delta_time(), {})
			await get_tree().process_frame
			var now := _playing()
			n += _started(before, now).size(); before = now
		h.fire_release()
		values["gun.hold_sounds.%s" % cause] = n
		values["gun.hold_lines.%s" % cause] = _lines.size()
		var limit := 14 if cause == "empty" else 2   # 3 s at the 0.25 s dry click; one error sound (two with a restarted pooled player) for the rest
		if n > limit or _lines.size() > 1: bad += 1; notes.append("hold %s: %d sounds, %d lines %s" % [cause, n, _lines.size(), _lines])
		w.mode = _real; st.free(); h._reload_end = 0.0
		await _wait(0.1)
	# "Magazine empty", then the reload it starts: one line, the reload is not a second cause (the ring shows it)
	var st2 := Stub.new(); st2.world = w; w.mode = st2
	h._wn.state[id] = [0, 30, int(d.mag)]
	h._reload_end = 0.0; h._cd = 0.0; h._why_last = ""; h._why_t = -99.0; h._snd_t = -99.0
	await get_tree().process_frame
	_lines.clear()
	h.fire_press(); h.tick(0.016, {}); h.fire_release()
	h._on_reload(id, 2.0); h._cd = 0.0; h._snd_t = -99.0
	h.fire_press(); h.tick(0.016, {}); h.fire_release()
	values["gun.empty_then_reload_lines"] = _lines.size()
	if _lines.size() != 1: bad += 1; notes.append("empty then reload: %s" % [_lines])
	w.mode = _real; st2.free(); h._reload_end = 0.0
	values["gun.hold_bad"] = bad
	notes.append("Button held 3 s (smg): reloading %d sounds / %d lines, mode %d / %d, build %d / %d, empty %d / %d." % [values["gun.hold_sounds.reloading"], values["gun.hold_lines.reloading"], values["gun.hold_sounds.mode"], values["gun.hold_lines.mode"], values["gun.hold_sounds.phase"], values["gun.hold_lines.phase"], values["gun.hold_sounds.empty"], values["gun.hold_lines.empty"]])

# --- part 2 ----------------------------------------------------------------------------------------
func _crosshair() -> void:
	var cr := Crosshair.new(); cr.force_shown = true; add_child(cr)
	await get_tree().process_frame
	var px := {}
	for key in ["blaster", "shotgun", "rifle", "marksman", "knife"]:
		var h := _pick(key); await _wait(0.2)
		for i in 30: await get_tree().process_frame
		var cs := h.cross_state()
		px[key] = cr._spread_px
		values["gun.cross_spread_deg.%s" % key] = snappedf(float(cs.spread), 0.001)
		values["gun.cross_spread_px.%s" % key] = snappedf(cr._spread_px, 0.1)
	values["gun.cross_spread_shotgun_over_blaster"] = 1 if px.shotgun > px.blaster + 5.0 else 0
	# aiming in closes the rifle's ticks
	var hr := _pick("rifle"); await _wait(0.2)
	for i in 10: await get_tree().process_frame
	var hip: float = cr._spread_px
	hr._ads_k = 1.0
	for i in 40: await get_tree().process_frame
	hr._ads_k = 1.0
	await get_tree().process_frame
	values["gun.cross_ads_closes"] = 1 if hr.cross_state().spread < float(WeaponNet.def_key("rifle").spread) * 0.6 else 0
	hr._ads_k = 0.0
	# the pause after a slow shot: ticks short, then back
	var hs := _pick("shotgun"); await _wait(0.2)
	hs._cd = 0.0; hs.fire_press(); hs.fire_release()
	values["gun.cross_cd_after_shot"] = snappedf(float(hs.cross_state().cd), 0.01)
	await _wait(1.0)
	values["gun.cross_cd_after_wait"] = snappedf(float(hs.cross_state().cd), 0.01)
	# the gravity gun's punt pause shortens the ticks too (item 14), then they are back
	Game.set_slot(0, "tool:gravgun"); Game.select(0); await _wait(0.3)
	var hg := w.handler_for("tool:gravgun")
	if hg != null and w.tools.feedback != null:
		w.tools.feedback._punt_until = Time.get_ticks_msec() + ToolServer.PUNT_CD_MS
		await get_tree().process_frame; await get_tree().process_frame
		values["gun.cross_punt_cd"] = snappedf(float(cr._st.get("cd", 0.0)), 0.01)
		await _wait(0.6)
		values["gun.cross_punt_cd_after_wait"] = snappedf(float(cr._st.get("cd", 0.0)), 0.01)
	else: values["gun.cross_punt_cd"] = -1.0; values["gun.cross_punt_cd_after_wait"] = -1.0
	# reload progress rises
	var st := Stub.new(); st.world = w; w.mode = st
	var hb := _pick("blaster"); await _wait(0.2)
	hb._wn.state[1] = [3, 20, 12]
	hb._on_reload(1, 1.0)
	await _wait(0.5)
	var prog := float(hb.cross_state().reload)
	values["gun.cross_reload_progress_mid"] = snappedf(prog, 0.01)
	await _wait(0.7)
	values["gun.cross_reload_done"] = 1 if float(hb.cross_state().reload) < 0.0 else 0
	cr.queue_free()
	w.mode = _real; st.free()
	notes.append("Crosshair: shotgun ticks %.1f px, blaster %.1f px, rifle aimed in closes: %s; pause after a shotgun shot %s -> %s; reload progress at half time %.2f." % [px.shotgun, px.blaster, values["gun.cross_ads_closes"], values["gun.cross_cd_after_shot"], values["gun.cross_cd_after_wait"], prog])

# --- part 3 ----------------------------------------------------------------------------------------
func _npc_at(kind: String, dist: float) -> Npc:
	w.npcs.clear()
	var me := l.global_position
	var n := w.npcs.spawn(kind, Vector3(me.x, me.y, me.z - dist), {"idle": true})   # flatgrass is flat: the player's feet are the ground
	return n

func _confirm() -> void:
	w.mode = _real
	var marker: HitMarker = w.combat._marker
	w.npcs.process_mode = Node.PROCESS_MODE_DISABLED   # the targets stand still (they would hear the shots and walk up to the player); damage and rays are plain calls
	var missing := 0
	var order: Array = Registry.weapons.keys(); order.erase("launcher"); order.append("launcher")   # a shell digs a crater where the grenade would roll: it goes last
	for key: String in order:
		var d: Dictionary = WeaponNet.def_key(key)
		var h := _pick(key); await _wait(0.2)
		var dist := 1.4 if d.type == "melee" else 8.0
		var n := _npc_at("brute", dist)
		await _wait(0.2)
		var eye := l.cam.global_position
		var chest := n.pos + Vector3.UP * 1.0
		var dir := (chest - eye).normalized()
		l.bot = {"yaw": atan2(-dir.x, -dir.z), "pitch": asin(dir.y)}
		await _wait(0.3)
		var m0 := _marks
		h._cd = 0.0; h.fire_press(); h.tick(0.016, {}); h.fire_release()
		var waited := 0.0
		while _marks == m0 and waited < (3.6 if d.type == "thrown" else 1.0): await get_tree().process_frame; waited += get_process_delta_time()
		var told: bool = _marks > m0
		values["gun.confirm.%s" % key] = 1 if told else 0
		if not told: missing += 1; notes.append("No hit confirmation for %s (%s); the target has %d of %d hp at %s, %d targets alive; shells in flight %d, cd %.2f, last refusal %s, player at %s" % [key, d.type, n.hp, n.max_hp, n.pos, w.npcs.list().size(), w.combat.weapons._proj.size(), h._cd, h._why_last, l.global_position])
		if key == "blaster": values["gun.confirm_body_is_hit"] = 1 if marker.kind() == "hit" else 0
		await _wait(0.4)
	values["gun.confirm_missing"] = missing
	# a headshot says so
	var h2 := _pick("blaster"); await _wait(0.2)
	var n2 := _npc_at("brute", 8.0); await _wait(0.2)
	var head := n2.pos + Vector3.UP * (n2.height - n2.radius * 0.8)   # the middle of the head ball of Npcs.ray
	var dd := (head - l.cam.global_position).normalized()
	l.bot = {"yaw": atan2(-dd.x, -dd.z), "pitch": asin(dd.y)}
	await _wait(0.3)
	var m1 := _marks
	for attempt in 3:   # the bullet scatters a little and the target breathes: up to three tries, as a player would
		h2._cd = 0.0; h2.fire_press(); h2.fire_release(); await _wait(0.4)
		if _marks > m1 and marker.kind() == "strong": break
	values["gun.confirm_head_strong"] = 1 if _marks > m1 and marker.kind() == "strong" else 0
	notes.append("head shot: marks %d -> %d, kind %s, target hp %d" % [m1, _marks, marker.kind(), n2.hp])
	# a kill
	var n3 := _npc_at("crawler", 8.0); await _wait(0.2)
	n3.hp = 1.0
	var ck := (n3.pos + Vector3.UP * 0.4 - l.cam.global_position).normalized()
	l.bot = {"yaw": atan2(-ck.x, -ck.z), "pitch": asin(ck.y)}
	await _wait(0.3)
	var m2 := _marks
	for attempt in 3:
		h2._cd = 0.0; h2.fire_press(); h2.fire_release(); await _wait(0.4)
		if _marks > m2 and marker.kind() == "kill": break
	values["gun.confirm_kill"] = 1 if _marks > m2 and marker.kind() == "kill" else 0
	notes.append("kill shot: marks %d -> %d, kind %s, target hp %d" % [m2, _marks, marker.kind(), n3.hp if is_instance_valid(n3) else -1])
	# three kinds differ in shape and in time
	var kinds := {}
	marker.flash(false, 10, false); kinds[marker.kind()] = float(HitMarker.LIFE[marker.kind()])
	marker.flash(false, 10, true); kinds[marker.kind()] = float(HitMarker.LIFE[marker.kind()])
	marker.flash(false, 60, false); kinds[marker.kind()] = float(HitMarker.LIFE[marker.kind()])
	marker.flash(true, 10, false); kinds[marker.kind()] = float(HitMarker.LIFE[marker.kind()])
	# a blast sends one confirm per victim in the same frame: a young kill stays, a later plain hit shows again
	marker.flash(true, 10, false); marker.flash(false, 10, false)
	values["gun.marker_kill_kept"] = 1 if marker.kind() == "kill" else 0
	await _wait(HitMarker.KEEP + 0.1)
	marker.flash(false, 10, false)
	values["gun.marker_hit_after_window"] = 1 if marker.kind() == "hit" else 0
	values["gun.marker_kinds_distinct"] = kinds.size()
	values["gun.marker_kill_life_over_hit"] = snappedf(float(kinds.kill) / float(kinds.hit), 0.1)
	w.npcs.clear()
	w.npcs.process_mode = Node.PROCESS_MODE_INHERIT
	notes.append("Hit confirmation: %d of 11 weapons told the shooter; a headshot made the strong marker: %s; a kill the kill marker: %s." % [11 - missing, values["gun.confirm_head_strong"], values["gun.confirm_kill"]])

func _finish() -> void:
	if is_instance_valid(l): l.bot = {}
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.gun.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
		var md := PackedStringArray(["### Guns: refused shots, crosshair, hit confirmation\n"])
		for n in notes: md.append("- " + n)
		FileAccess.open(out.path_join("md.gun.md"), FileAccess.WRITE).store_string("\n".join(md) + "\n")
	for n in notes: print("[gate_gun] ", n)
	print("[gate_gun] ", JSON.stringify(values))
	print("[gate_gun] RESULT DONE")
	get_tree().quit(0)
