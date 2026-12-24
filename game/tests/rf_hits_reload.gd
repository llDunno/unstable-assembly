extends Node
## Changing guns ends the reload cleanly (docs/finish/guns_combat.md, "Not finished" 2 to 4). Host, no window, stand-in mode with ammo:
##   ./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --test=res://tests/rf_hits_reload.gd
## Part 1, all 7 x 6 pairs of loading guns: reload A, switch to B during the reload. B must fire within 0.3 s of the switch (plus one frame), show no ring, and
##   the answer "Still reloading" must not be said; A must keep the rounds it had (the server does not load a gun that was put away); going back to A shows no ring.
## Part 2, the automatic reload: the last round of A is fired and B is taken at once: B must not start loading and A must not be loaded behind the player's back.
## Part 3, the same through the server alone: reload of A, then a reload or a shot of B ends A's reload on the server (a client that does not send the stop).
const Stub := preload("res://tests/gun_stub.gd")
var w: World
var bad := 0
var _t0 := 0.0

func _w(s: float) -> void: await get_tree().create_timer(s).timeout

func _check(ok: bool, t: String) -> void:
	print("[rf] ", "ok   " if ok else "FAIL ", t)
	if not ok: bad += 1

func _ready() -> void:
	process_priority = 1000
	await _w(4.0)
	w = Game.world
	w.players.local.bot = {"yaw": 0.0, "pitch": 0.0}
	var st := Stub.new(); st.world = w; st.phase = GameMode.Phase.PLAY; w.mode = st
	var p := Game.me()
	var keys := ["blaster", "repeater", "shotgun", "smg", "rifle", "marksman", "launcher"]
	for k: String in keys: w.items.give(p, "weapon:" + k)
	for a in ["light", "shell", "heavy", "boom"]: w.items.give(p, "ammo:" + a, 400)
	var h := w.handler_for("weapon:blaster") as WeaponHandler
	var wn := w.combat.weapons
	var ok_pairs := 0
	var pairs := 0
	for a: String in keys:
		for b: String in keys:
			if a == b: continue
			pairs += 1
			var da := WeaponNet.def_key(a); var db := WeaponNet.def_key(b)
			Game.set_slot(0, "weapon:" + a); Game.set_slot(1, "weapon:" + b)
			wn._st.erase(p.id)
			for ammo in ["light", "shell", "heavy", "boom"]: w.items.give(p, "ammo:" + ammo, 200)   # a reload that goes through eats the reserve
			w.items.set_mag(p, a, 1); w.items.set_mag(p, b, int(db.mag))
			wn.push_ammo(p, a); wn.push_ammo(p, b)
			await _w(0.15)
			Game.select(0); await _w(0.4)
			h.request_reload()
			await _w(0.25)
			var reloading_a := h._reloading()
			Game.select(1)
			var t_sw := Time.get_ticks_msec()
			var mag_b := int(w.items.ammo_in_mag(p, b))
			var fired_after := -1.0
			while Time.get_ticks_msec() - t_sw < 1500:
				await get_tree().process_frame
				if h._cd <= 0.0 and h._kind == b: h._fire()   # what a click does (the press of an automatic gun only arms it for the next tick)
				if int(w.items.ammo_in_mag(p, b)) < mag_b:
					fired_after = (Time.get_ticks_msec() - t_sw) / 1000.0
					break
			var ring: float = float(h.stock("weapon:" + b).get("reload", -1.0)) if not h.stock("weapon:" + b).is_empty() else -1.0
			var said := h._why_last == "reloading"
			await _w(float(da.reload) + 0.4)
			var mag_a := int(w.items.ammo_in_mag(p, a))
			Game.select(0); await _w(0.1)
			var ring_back: bool = h._reloading()
			var good: bool = reloading_a and fired_after >= 0.0 and fired_after <= 0.32 and ring < 0.0 and not said and mag_a == 1 and not ring_back
			if good: ok_pairs += 1
			else: print("[rf]   pair ", a, " -> ", b, ": was reloading ", reloading_a, ", first shot after ", fired_after, " s, ring ", ring, ", said 'still reloading' ", said, ", gun A has ", mag_a, " (had 1), ring on return ", ring_back)
			h._why_last = ""
	_check(ok_pairs == pairs, "after a switch during a reload the new gun fires within 0.3 s, no ring, no refusal, the first gun keeps its rounds: %d of %d pairs" % [ok_pairs, pairs])
	await _auto(p, h, wn)
	await _server_only(p, wn)
	print("[rf] ", "RESULT PASS" if bad == 0 else "RESULT FAIL")
	get_tree().quit(bad)

func _auto(p: PlayerInfo, h: WeaponHandler, wn: WeaponNet) -> void:
	var wrong := 0
	var n := 0
	for pair: Array in [["blaster", "smg"], ["rifle", "repeater"], ["shotgun", "blaster"]]:
		n += 1
		var a: String = pair[0]; var b: String = pair[1]
		Game.set_slot(0, "weapon:" + a); Game.set_slot(1, "weapon:" + b)
		wn._st.erase(p.id)
		w.items.set_mag(p, a, 1); w.items.set_mag(p, b, 5)
		wn.push_ammo(p, a); wn.push_ammo(p, b)
		await _w(0.15)
		Game.select(0); await _w(0.4)
		h._cd = 0.0
		h._fire()                                 # the last round
		Game.select(1)                            # at once: the timer of the automatic reload is still running
		await _w(WeaponNet.def_key(a).reload + 1.0)
		var mag_b := int(w.items.ammo_in_mag(p, b)); var loading_b: bool = h._reloading()
		var mag_a := int(w.items.ammo_in_mag(p, a))
		if mag_b != 5 or loading_b or mag_a != 0:
			wrong += 1
			print("[rf]   auto ", a, " -> ", b, ": the gun in the hand has ", mag_b, " (had 5), reloading ", loading_b, "; the empty one has ", mag_a)
	_check(wrong == 0, "the automatic reload never touches another gun: %d of %d pairs clean" % [n - wrong, n])

func _server_only(p: PlayerInfo, wn: WeaponNet) -> void:
	wn._st.erase(p.id)
	for k in ["blaster", "smg"]: w.items.set_mag(p, k, 1)
	var ida := int(WeaponNet.def_key("blaster").id); var idb := int(WeaponNet.def_key("smg").id)
	wn._sv_reload(p.id, [ida])
	_check(wn.is_reloading(p.id), "server: a reload of the Blaster is under way")
	wn._sv_reload(p.id, [idb])
	_check(wn._state(p.id).reload_w == idb, "server: asking for the SMG's reload ends the Blaster's and starts the SMG's (it was refused until the first was done)")
	wn._sv_reload(p.id, [0])
	_check(not wn.is_reloading(p.id), "server: RELOAD with weapon id 0 stops the reload")
	await _w(0.1)
	wn._sv_reload(p.id, [ida])
	wn.fire(p.id, w.players.eye(p), Vector3.FORWARD, idb)
	_check(not wn.is_reloading(p.id), "server: a shot with another gun ends the reload of the first")
