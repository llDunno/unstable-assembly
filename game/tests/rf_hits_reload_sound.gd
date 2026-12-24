extends Node
## After R and a quick switch the first gun's reload sound and the body's reload movement must stop (the new gun is already firing).
##   ./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --test=res://tests/rf_hits_reload_sound.gd
## For each loading gun: reload, 0.3 s later switch. 0.2 s after the switch no own flat voice may still play a reload take, and the own avatar's
## Reload one-shot must not be active. Control: without a switch the sound and the one-shot are there at 0.3 s.
const Stub := preload("res://tests/gun_stub.gd")
var bad := 0
func _w(s: float) -> void: await get_tree().create_timer(s).timeout
func _check(ok: bool, t: String) -> void:
	print("[rf] ", "ok   " if ok else "FAIL ", t)
	if not ok: bad += 1

func _sound_playing() -> bool:
	for arr: Array in [NSfx._flat, NSfx._flat_far]:
		for pl: AudioStreamPlayer in arr:
			if is_instance_valid(pl) and pl.playing and pl.stream != null and pl.stream.resource_path.contains("reload"): return true
	return false

func _body_active(w: World) -> bool:
	var m: HumanMotion = w.players.local.avatar._motion
	return m != null and (bool(m.tree.get("parameters/Reload/active")) or int(m.tree.get("parameters/Reload/request")) == AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)   # started, or fired and not yet taken up by the tree

func _ready() -> void:
	process_priority = 1000
	await _w(4.0)
	var w: World = Game.world
	w.players.local.bot = {"yaw": 0.0, "pitch": 0.0}
	var st := Stub.new(); st.world = w; st.phase = GameMode.Phase.PLAY; w.mode = st
	var p := Game.me()
	var keys := ["blaster", "rifle", "shotgun", "launcher"]
	for k: String in keys: w.items.give(p, "weapon:" + k)
	for a in ["light", "shell", "heavy", "boom"]: w.items.give(p, "ammo:" + a, 400)
	w.players.local.avatar._motion.armed = true   # what the third-person view has (in first person the body is not armed, so a reload moves nothing there)
	var h := w.handler_for("weapon:blaster") as WeaponHandler
	var wn := w.combat.weapons
	var sound_left := 0; var body_left := 0; var ctrl_s := 0; var ctrl_b := 0; var n := 0
	for a: String in keys:
		var b: String = keys[(keys.find(a) + 1) % keys.size()]
		n += 1
		Game.set_slot(0, "weapon:" + a); Game.set_slot(1, "weapon:" + b)
		wn._st.erase(p.id)
		w.items.set_mag(p, a, 1); wn.push_ammo(p, a)
		await _w(0.3)
		Game.select(0); await _w(0.5)
		h.request_reload(); await _w(0.3)
		if _sound_playing(): ctrl_s += 1
		if _body_active(w): ctrl_b += 1
		Game.select(1); await _w(0.2)
		if _sound_playing(): sound_left += 1; print("[rf]   ", a, " -> ", b, ": reload sound still playing")
		if _body_active(w): body_left += 1; print("[rf]   ", a, " -> ", b, ": reload movement still active")
		await _w(2.0)
	_check(ctrl_s == n, "control: the reload sound plays 0.3 s into a reload (%d of %d)" % [ctrl_s, n])
	_check(ctrl_b == n, "control: the body's reload one-shot is active 0.3 s into a reload (%d of %d)" % [ctrl_b, n])
	_check(sound_left == 0, "0.2 s after a switch no reload sound is left (%d of %d still playing)" % [sound_left, n])
	_check(body_left == 0, "0.2 s after a switch the body's reload movement is stopped (%d of %d still active)" % [body_left, n])
	print("[rf] ", "RESULT PASS" if bad == 0 else "RESULT FAIL")
	get_tree().quit(bad)
