class_name WeaponHandler
extends ItemHandler
## OWNER N. Client side of "weapon:" items for every weapon in data/weapons.json: aiming, reload, aim down sights, instant
## local feedback and the FIRE request. The server (WeaponNet) decides hits, ammo and reloads.
## Touch controls can call fire_press/fire_release, request_reload and set_aim directly; keys go through the InputMap
## actions "primary", "reload", "secondary" and "aim_down".
var world: World
var _vm: Viewmodel
var _kind := ""
var _def := {}
var _down := false
var _cd := 0.0
var _ads_want := false
var _ads_sent := false
var _ads_k := 0.0
var _reload_end := 0.0
var _reload_total := 1.0
var _reload_voices: Array = []  ## the voices of the last own reload sound, so that putting the gun away can stop it
var _reload_asked := -99.0  ## when this client last asked for a reload
var _predicted_at := -1.0   ## when this client began a reload on its own (the server's RELOADING answer then only corrects the time); -1 = none waiting for an answer
var _swing := 0.0
var _kick_anim := 0.0
var _wn: WeaponNet
var _scope: ScopeOverlay
var _scope_layer: CanvasLayer
const REFUSE_GAP := 5.0         ## a refusal is spoken once; the same cause is spoken again only after this many seconds without a try
var _why_last := ""             ## cause of the latest refused shot ("reloading", "empty", "dry", "phase", "mode"), its line and time
var _why_t := -99.0
var _refused_at := -99.0        ## when a shot was last refused: the crosshair answers for a moment
var _snd_t := -99.0
var _bloom := 0.0               ## 1 right after a shot, then falls: the crosshair opens a little (the weapon itself does not change)
var _block := ["", ""]          ## [cause, line] of why firing is not allowed now ("" = allowed), read at 5 Hz
var _block_t := -99.0

static func def_by_id(id: int) -> Dictionary: return WeaponNet.def_of(id)

static func ensure_actions() -> void:
	if not InputMap.has_action("aim_down"):
		InputMap.add_action("aim_down")
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_RIGHT; InputMap.action_add_event("aim_down", e)

func _init() -> void:
	process_priority = 50
	ensure_actions()

func handles(item: String) -> bool: return item.begins_with("weapon:") and Registry.weapons.has(item.get_slice(":", 1))

func _ready() -> void:
	_wn = world.combat.weapons
	_wn.ammo_state.connect(_on_ammo)
	_wn.reload_started.connect(_on_reload)
	_warm_sounds()

## The sounds of every weapon are loaded when the world starts: the first reload click used to cost about 7 ms (a load on first use).
func _warm_sounds() -> void:
	var names: Array = ["equip", "empty", "reload", "swing"]
	for k in Registry.weapons:
		var d: Dictionary = Registry.weapons[k]
		for key in ["snd", "rsnd"]:
			if d.has(key): names.append(d[key])
	NSfx.warm(names)

func hint(_item: String) -> String:
	var t := "LMB " + ("swing" if _def.get("type", "") == "melee" else ("throw" if _def.get("type", "") == "thrown" else "fire"))
	if _def.get("zoom", 0) > 0: t += "   RMB aim"
	if _def.get("type", "") in ["gun", "projectile"] and world.mode.uses_ammo(): t += "   R reload"
	return t

func stock(_item: String) -> Dictionary:
	var a := _ammo()
	if a[0] < 0 or _def.get("type", "") == "melee": return {}
	var st: Array = _wn.state.get(int(_def.id), [])
	var cap: int = int(st[2]) if st.size() > 2 and int(st[2]) > 0 else int(_def.get("mag", -1))   # an upgraded gun has a larger magazine
	var r := -1.0
	if _reloading() and _reload_total > 0.0: r = clampf(1.0 - (_reload_end - Time.get_ticks_msec() / 1000.0) / _reload_total, 0.0, 1.0)
	return {"now": a[0], "reserve": a[1], "full": cap, "reload": r}

## [magazine, reserve] of the selected weapon, -1 = infinite or n/a.
func _ammo() -> Array:
	if _kind == "" or not world.mode.uses_ammo(): return [-1, -1]
	return _wn.state.get(int(_def.id), [-1, -1])

func select(item: String) -> void:
	_kind = item.get_slice(":", 1)
	_def = WeaponNet.def_key(_kind)
	if _vm == null or not is_instance_valid(_vm):
		var cam := world.players.camera()
		if cam == null: return
		_vm = Viewmodel.new(); _vm.local = world.players.local; cam.add_child(_vm)
	_vm.set_weapon(_kind); _vm.shown = true
	_cd = 0.25
	NSfx.play("equip")
	_emit_ammo()

func deselect() -> void:
	_cancel_reload()
	_kind = ""; _def = {}; _down = false; set_aim(false)
	if is_instance_valid(_vm): _vm.shown = false; _vm.ads = 0.0

func primary(pressed: bool) -> void:
	if pressed: fire_press()
	else: fire_release()
func fire_press() -> void:
	_down = true
	if _kind != "" and not _def.auto: _fire()
func fire_release() -> void: _down = false
func secondary(pressed: bool) -> void: set_aim(pressed)
func reload(pressed: bool) -> void: if pressed: request_reload()

func set_aim(on: bool) -> void:
	_ads_want = on and _kind != "" and _def.get("zoom", 0) > 0
	if _ads_want != _ads_sent:
		_ads_sent = _ads_want
		Net.to_server(WeaponNet.ADS, [_ads_want])

func request_reload() -> void:
	if _kind == "" or _def.type in ["melee", "thrown"]: return
	if not world.mode.uses_ammo(): NSfx.play("equip", null, -7.0); return   # nothing to reload here: a small check of the gun
	var a := _ammo()
	var cap: int = _wn.state.get(int(_def.id), [0, 0, int(_def.mag)])[2]
	if a[0] >= (cap if cap > 0 else int(_def.mag)) or a[1] <= 0 or _reloading(): return
	Net.to_server(WeaponNet.RELOAD, [int(_def.id)])
	_reload_asked = Time.get_ticks_msec() / 1000.0
	world.players.local_act(HumanMotion.ACT_RELOAD)
	# the hand and the sound answer now, not after the round trip (the server sends the same seconds back; a refusal takes it back in tick())
	_start_reload(float(_def.get("reload", 1.0)), true)

## Putting a gun away ends its reload, here and on the server: the next gun is ready at once, shows no ring and says nothing, and the first
## keeps the rounds it had. (RELOAD with weapon id 0 means "stop mine"; an older server ignores it.)
func _cancel_reload() -> void:
	if _kind == "" or _def.get("type", "") not in ["gun", "projectile"]: return
	var recent := Time.get_ticks_msec() / 1000.0 - _reload_asked < float(_def.get("reload", 1.0)) + 1.0   # asked for lately: the server may still be at it although our clock ran out
	if _reloading() or _predicted_at >= 0.0 or recent: Net.to_server(WeaponNet.RELOAD, [0])
	var was_loading := _reloading() or _predicted_at >= 0.0
	_reload_end = 0.0; _predicted_at = -1.0; _reload_asked = -99.0
	if is_instance_valid(_vm): _vm.reload = 0.0
	if was_loading:   # the sound and the body's reload movement of the gun that was put away stop too (what others see of it is unchanged: no new message)
		NSfx.stop(_reload_voices)
		if world.players.local != null: world.players.local.avatar.stop_act(HumanMotion.ACT_RELOAD)
	_reload_voices = []

func _reloading() -> bool: return Time.get_ticks_msec() / 1000.0 < _reload_end

func ready_in(b: int) -> float: return maxf(_cd, 0.0) if b == 0 and _kind != "" else 0.0   # the controller keeps a click that comes a little early
func tick(dt: float, _aim: Dictionary) -> void:
	_cd -= dt
	if _predicted_at >= 0.0 and Time.get_ticks_msec() / 1000.0 - _predicted_at > 1.5:   # the server never answered: it refused (full magazine, no reserve), so the pose goes back
		_predicted_at = -1.0; _reload_end = 0.0
	_bloom = maxf(_bloom - dt * 5.0, 0.0)
	var free := DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if free and _ads_want: set_aim(false)   # a menu opened
	elif not free and Input.is_action_pressed("aim_down") and not _ads_want and _kind != "": set_aim(true)
	if _down and _kind != "" and _def.auto: _fire()
	if _kind != "": _animate(dt)

func _process(dt: float) -> void:
	var cam := world.players.camera()
	var local := world.players.local
	var zoom := float(_def.get("zoom", 0.0))
	var on := _ads_want and zoom > 0.0 and local != null and local.alive and not local.is_third()
	_ads_k = move_toward(_ads_k, 1.0 if on else 0.0, dt * (40.0 if Comfort.reduced_motion() else 7.0))   # reduced motion: the zoom snaps instead of gliding
	if is_instance_valid(_vm):
		_vm.ads = _ads_k
		if _scope == null and _vm.has_scope() and DisplayServer.get_name() != "headless":
			_scope_layer = CanvasLayer.new(); _scope_layer.layer = 8; add_child(_scope_layer)
			_scope = ScopeOverlay.new(); _scope_layer.add_child(_scope)
		if _scope != null: _scope.k = _ads_k if _vm.has_scope() else 0.0
	if cam != null and _ads_k > 0.001:
		cam.fov = lerpf(float(Config.setting("fov", 80)), zoom, ease(_ads_k, -2.0))

func _animate(dt: float) -> void:
	if not is_instance_valid(_vm): return
	_swing = move_toward(_swing, 0.0, dt * 3.2)
	_kick_anim = move_toward(_kick_anim, 0.0, dt * 6.0)
	var rl := 0.0
	if _reloading(): rl = sin(clampf(1.0 - (_reload_end - Time.get_ticks_msec() / 1000.0) / _reload_total, 0.0, 1.0) * PI)
	var s := sin(_swing * PI)
	# The pose turns the gun about its grip, so a swing is an arc across the view and a reload a tilt that stays on screen.
	_vm.pose_rot = Vector3(-s * 0.95 + rl * 0.3, s * 0.6, s * 0.75 - rl * 0.2)   # a reload tips the gun down and aside, off the middle of the view (it was 0.55 and 0.35: the barrel crossed the crosshair)
	_vm.pose_pos = Vector3(-s * 0.2, -s * 0.03 - rl * 0.11, -s * 0.1 + _kick_anim * 0.03)
	_vm.reload = rl

## Why firing is not allowed now as [cause, line], or ["", ""]. A mode may name its own reason with weapon_refusal(p) (a safe zone, a role
## without weapons). Otherwise: the round has not started or is over, or the mode keeps weapons from this player altogether.
func _why_not(me: PlayerInfo) -> Array:
	var m := world.mode
	if m.can_use_weapon(me): return ["", ""]
	var named := str(m.call("weapon_refusal", me)) if m.has_method("weapon_refusal") else ""
	if named != "": return ["mode", named]
	var ph: int = m.phase
	m.phase = GameMode.Phase.PLAY   # would it work in the play phase? then it is only the wrong moment (the rule is read once, nothing is sent)
	var later := m.can_use_weapon(me)
	m.phase = ph
	if later and ph == GameMode.Phase.END: return ["phase", "The round is over"]
	if later: return ["phase", "Weapons come out when the round starts"]
	return ["mode", "Weapons are not allowed for you in %s" % m.title()]

## The standard answer to a shot that cannot happen (item 43): a small sound at once, the crosshair shows the state (see cross_state) and
## ONE line says why: the same cause is not spoken again until REFUSE_GAP seconds pass without a try, so holding the button stays quiet.
func _refuse(cause: String, line: String, click := false) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var fresh := cause != _why_last or now - _why_t > REFUSE_GAP
	_why_last = cause; _why_t = now; _refused_at = now
	var heard := now - _snd_t > 0.3
	if click and heard: NSfx.play("empty")   # the dry click of the gun itself; the other causes sound only with their line (error sound), a held button repeats nothing
	if heard: _snd_t = now
	if fresh: world.ping.local_notice(line, IMsg.NOTE_REFUSE)   # shows the line (and plays the error sound)

## What the crosshair shows (ui/crosshair.gd), read each frame: spread in degrees as it is now (aiming applied), bloom 0..1 (a shot just
## left), cd = share of the pause between shots still to run (only for pauses long enough to see), reload = progress 0..1 or -1,
## empty (the magazine is dry and nothing is on its way), blocked (the line of why firing is refused: "" = allowed), refused = seconds
## since a shot was refused, scope (the scope overlay has taken over), reduced = reduced motion.
func cross_state() -> Dictionary:
	if _kind == "" or _def.is_empty(): return {}
	var now := Time.get_ticks_msec() / 1000.0
	var ads_m := lerpf(1.0, float(_def.get("ads_spread", 1.0)), _ads_k) if _def.get("zoom", 0) > 0 else 1.0
	var reload := -1.0
	if _reloading(): reload = clampf(1.0 - (_reload_end - now) / _reload_total, 0.0, 1.0)
	var a := _ammo()
	var ammo: bool = world.mode.uses_ammo() and _def.type != "melee"
	if now - _block_t > 0.2:
		_block_t = now
		var me := Game.me()
		_block = _why_not(me) if me != null and me.alive else ["", ""]
	return {"spread": float(_def.get("spread", 0.0)) * ads_m, "bloom": _bloom, "cd": clampf(_cd / float(_def.cd), 0.0, 1.0) if float(_def.cd) >= 0.4 else 0.0,
		"reload": reload, "empty": ammo and a[0] == 0 and reload < 0.0, "blocked": _block[1], "refused": now - _refused_at,
		"scope": is_instance_valid(_vm) and _vm.has_scope() and _ads_k > 0.55, "reduced": Comfort.reduced_motion()}

func _fire() -> void:
	var pm := world.players
	var me := Game.me()
	if _cd > 0.0 or me == null or not me.alive or pm.local == null or _kind == "": return
	var why := _why_not(me)
	if why[0] != "": _refuse(why[0], why[1]); return
	var d := _def
	var ammo := world.mode.uses_ammo()
	var a := _ammo()
	if ammo and d.type != "melee":
		if _reloading():   # right after "Magazine empty" the reload is the answer to that line, not a second cause
			_refuse("empty" if _why_last == "empty" and Time.get_ticks_msec() / 1000.0 - _why_t < REFUSE_GAP else "reloading", "Still reloading"); return
		if a[0] == 0:
			_cd = 0.25
			var dry: bool = a[1] <= 0 or d.type == "thrown"   # nothing to reload from
			_refuse("dry" if dry else "empty", ("No %s left" % ("grenades" if d.type == "thrown" else "ammo")) if dry else "Magazine empty", true)
			request_reload()
			return
	_cd = d.cd
	_bloom = 1.0
	var aim := pm.local_aim()
	var from: Vector3 = aim.from
	var dir: Vector3 = aim.dir
	var third := pm.local.is_third()
	if d.type == "melee": pm.local_act(HumanMotion.ACT_MELEE)
	elif d.type == "thrown": pm.local_act(HumanMotion.ACT_THROW)
	if third: pm.local.avatar.shoot()   # humans ignore this for melee and grenades, the action above plays them
	elif d.type != "melee": _vm.fire()
	var send_dir := dir
	match d.type:
		"gun": send_dir = _fire_gun(pm, from, dir)
		"melee":
			_swing = 1.0
			NSfx.play(d.get("snd", "swing"), null, 0.0, randf_range(0.92, 1.08))
		_:
			_kick_anim = 1.0
			if d.has("snd"): NSfx.play(d.snd)
			else: Sfx.play(d.sfx)
	pm.local.kick += d.kick * Comfort.recoil()
	if ammo and d.type != "melee":
		if d.type == "thrown": _wn.state[int(d.id)] = [maxi(a[0] - 1, 0), -1, 0]
		else: _wn.state[int(d.id)] = [a[0] - 1, a[1], _wn.state.get(int(d.id), [0, 0, 0])[2]]
		_emit_ammo()
	Net.to_server(PMsg.FIRE, [from, send_dir, int(d.id)])
	if ammo and d.type in ["gun", "projectile"] and a[0] - 1 == 0:   # the automatic reload belongs to the gun that ran dry, not to whatever is in the hand a moment later
		get_tree().create_timer(maxf(d.cd, 0.2)).timeout.connect(func() -> void: if _kind == str(d.name): request_reload())

## Draws the tracers and returns the direction to send (the server adds the spread of multi-pellet weapons itself).
func _fire_gun(pm: PlayerManager, from: Vector3, dir: Vector3) -> Vector3:
	var d := _def
	var spread: float = d.spread * (d.get("ads_spread", 1.0) if _ads_k > 0.5 else 1.0)
	var third := pm.local.is_third()
	var muzzle := pm.local.avatar.muzzle_global() if third else _vm.muzzle_global()
	var n: int = d.pellets
	var shown := mini(n, 4)
	var main_dir := _spread(dir, spread)
	for i in shown:
		var pd := main_dir if i == 0 and n == 1 else _spread(dir, spread)
		var hit := world.aim(from, pd, d.range, Layers.ALL_SOLID, pm.local.exclude_rids())
		var end: Vector3 = hit.pos if not hit.is_empty() else from + pd * minf(d.range, 80.0)
		var nh := world.npcs.view_ray(from, pd, from.distance_to(end))   # undead are not solid on this side: the ray meets them where they are drawn
		if not nh.is_empty():
			end = from + pd * nh.t; hit = {}   # the tracer ends on the body and nothing is marked on the wall behind it
		Fx.tracer(world, muzzle, end)
		if not hit.is_empty(): Fx.impact(world, hit.pos, hit.normal)
		if ReplayHub.instance != null: ReplayHub.instance.recorder.local_shot(end, int(d.id), hit.normal if not hit.is_empty() else Vector3.ZERO)
	if d.has("snd"): NSfx.play(d.snd, null, 0.0, d.get("pitch", 1.0))
	else: Sfx.play(d.sfx)
	return main_dir if n == 1 else dir

func _spread(dir: Vector3, deg: float) -> Vector3:
	var b := Basis.looking_at(dir)
	var r := deg_to_rad(deg)
	return (b * Vector3(randfn(0.0, r * 0.5), randfn(0.0, r * 0.5), -1.0)).normalized()

func _on_ammo(wid: int, _mag: int, _res: int) -> void:
	if _kind != "" and wid == int(_def.id): _emit_ammo()

func _emit_ammo() -> void:
	var a := _ammo()
	world.combat.ammo_changed.emit(a[0], a[1])

func _on_reload(wid: int, seconds: float) -> void:
	if _kind == "" or wid != int(_def.id): return
	if _predicted_at < 0.0 and not _reloading(): return   # an answer for a reload that was stopped on the way
	_start_reload(seconds, false)

func _start_reload(seconds: float, predicted: bool) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var answered := not predicted and _predicted_at >= 0.0 and now - _predicted_at < 2.0   # the server confirms what is already shown: same pose and sound, only the time is its own
	_reload_end = now + seconds; _reload_total = seconds
	if predicted: _predicted_at = now
	elif answered: _predicted_at = -1.0
	if not answered: _reload_voices = NSfx.play(_def.get("rsnd", "reload"))
