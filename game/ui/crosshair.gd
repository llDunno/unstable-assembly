class_name Crosshair
extends Control
## The crosshair, on its own so that the HUD file is never touched when the crosshair changes. Drawn while the mouse is captured,
## or in a menu scene with no world. With a gun, a blade or a launcher in the hand it also tells (WeaponHandler.cross_state):
##   spread    the four ticks stand as far apart as the shots can scatter (aiming in closes them), and open a little for a shot
##   cooldown  after a slow weapon's shot (or the gravity gun's punt) the ticks are short and grow back: when they are full, the next one is ready
##   reloading a ring fills clockwise while the ticks dim (the ring is the progress, not a colour)
##   empty     the dot is hollow and the ticks are stubs
##   refused   a ring with a slash (the "no" sign) while firing is not allowed here, bright for a moment after a refused shot
## Every shape has a dark outline, so it reads on snow and on black; no state is told by colour alone. The same layer draws where a hit
## came from (wedges round the crosshair that turn with the camera) so that the HUD file does not have to.
const GAP := 3.0            ## a gun's ticks start this far from the middle and stand further out by the scatter
const REST_GAP := 6.0       ## the plain cross of blocks, tools and blades
const TICK := 8.0
const MAX_SPREAD_PX := 32.0
const RING_R := 23.0
const SLASH_R := 16.0
const HURT_LIFE := 1.5
const HURT_MAX := 5
var _shown := false
var _st := {}                 ## the latest cross_state of the weapon in the hand, {} for anything else
var _spread_px := 0.0         ## eased
var _cd_k := 0.0              ## eased share of the pause left
var _no := 0.0                ## eased "not allowed" ring, 0..1
var _hurt: Array[Dictionary] = []   ## {dir: world direction to the source, amount, t}
var _bound: Object
var _cam: Camera3D
var _live := false
var force_shown := false      ## tests: draw and read the weapon with no captured mouse

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _exit_tree() -> void:
	if is_instance_valid(_bound) and (_bound as Combat).local_hurt.is_connected(_on_hurt): (_bound as Combat).local_hurt.disconnect(_on_hurt)

func _process(dt: float) -> void:
	var want := force_shown or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not Game.world
	if want != _shown: _shown = want; queue_redraw()
	var w := Game.world
	if w != null and w.combat != null and _bound != w.combat:
		_bound = w.combat
		if not w.combat.local_hurt.is_connected(_on_hurt): w.combat.local_hurt.connect(_on_hurt)
	_st = _read(w)
	if not _hurt.is_empty():
		for m in _hurt: m.t -= dt
		_hurt = _hurt.filter(func(m: Dictionary) -> bool: return m.t > 0.0)
	if not _shown: return
	if _st.is_empty():
		if _spread_px != 0.0 or _cd_k != 0.0 or _no != 0.0: _spread_px = 0.0; _cd_k = 0.0; _no = 0.0
	else:
		var calm: bool = _st.reduced
		var want_px := minf(_spread_to_px(float(_st.spread)) + float(_st.bloom) * 3.0 * (0.0 if calm else 1.0), MAX_SPREAD_PX)
		_spread_px = want_px if calm else lerpf(_spread_px, want_px, 1.0 - exp(-dt * 18.0))
		_cd_k = float(_st.cd)
		var no_to := 0.0 if str(_st.blocked) == "" else (1.0 if float(_st.refused) < 0.6 else 0.55)
		_no = no_to if calm else move_toward(_no, no_to, dt * 8.0)
	var live := not _st.is_empty() or not _hurt.is_empty()
	if live or _live: queue_redraw()   # only while something moves (and once more when it stops)
	_live = live

func _read(w: World) -> Dictionary:
	if w == null or not _shown or Game.me() == null: return {}
	var item := Game.item()
	var h := w.handler_for(item)
	if h == null: return {}
	if item.begins_with("weapon:"): return h.call("cross_state") if h.has_method("cross_state") else {}
	if item.begins_with("tool:"):   # the gravity gun's punt pause (item 14): the ticks shorten and grow back, as after a slow shot
		var r := h.ready_in(0)
		if r > 0.0: return {"spread": 0.0, "bloom": 0.0, "cd": clampf(r / (ToolServer.PUNT_CD_MS * 0.001), 0.0, 1.0), "reload": -1.0, "empty": false, "blocked": "", "refused": 99.0, "scope": false, "reduced": Comfort.reduced_motion()}
	return {}

## Degrees of scatter as pixels from the middle of the view at this camera.
func _spread_to_px(deg: float) -> float:
	if deg <= 0.0: return 0.0
	if _cam == null or not is_instance_valid(_cam): _cam = get_viewport().get_camera_3d()
	var fov := _cam.fov if _cam != null else 80.0
	return tan(deg_to_rad(deg)) / tan(deg_to_rad(fov) * 0.5) * size.y * 0.5

## A hit on the local player: where it came from, kept as a world direction so the wedge keeps pointing at it while the camera turns.
func _on_hurt(amount: int, from_dir: Vector3) -> void:
	if from_dir.length() < 0.01: return   # a fall or a burn has no side
	var d := from_dir.normalized()
	for m in _hurt:
		if (m.dir as Vector3).angle_to(d) < 0.35: m.t = HURT_LIFE; m.amount = maxi(int(m.amount), amount); m.dir = d; return   # the same side: renew, do not stack
	_hurt.append({"dir": d, "amount": amount, "t": HURT_LIFE})
	if _hurt.size() > HURT_MAX: _hurt.pop_front()

func _draw() -> void:
	_draw_hurt()
	if not _shown: return
	var c := size / 2.0
	if bool(_st.get("scope", false)): return   # the scope draws its own cross
	var k := maxf(1.0, 1.0 / Comfort.ui_scale())   # a smaller interface (75 %) must not shrink the cross below its 100 % size; the scatter is already in view pixels
	draw_set_transform(c, 0.0, Vector2(k, k)); c = Vector2.ZERO
	var reload := float(_st.get("reload", -1.0))
	var empty := bool(_st.get("empty", false))
	var dim := 1.0 if reload < 0.0 and _no < 0.3 else 0.5
	var gap := (GAP if float(_st.get("spread", 0.0)) > 0.0 else REST_GAP) + _spread_px / k   # a gun starts close in and opens by its scatter; no scatter (blade, tools, blocks): the old plain cross
	var tick := TICK
	if _cd_k > 0.0: tick = lerpf(TICK, 3.0, ease(_cd_k, 0.6))   # a long pause shows as short ticks that grow back
	if empty: gap = maxf(gap, 12.0); tick = 3.0
	var dark := Color(0.05, 0.08, 0.15, 0.85 * dim)
	var light := Color(1, 1, 1, dim)
	for pair in [[dark, 4.5], [light, 2.5]]:
		var w: float = pair[1]
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + d * gap, c + d * (gap + tick), pair[0], w)
	if empty:
		draw_arc(c, 3.6, 0.0, TAU, 16, dark, 4.5, true); draw_arc(c, 3.6, 0.0, TAU, 16, light, 2.0, true)   # hollow dot
	else: draw_circle(c, 2.0, Color(1, 1, 1, dim))
	if reload >= 0.0:
		draw_arc(c, RING_R, 0.0, TAU, 48, Color(0.05, 0.08, 0.15, 0.55), 6.0, true)
		draw_arc(c, RING_R, 0.0, TAU, 48, Color(1, 1, 1, 0.3), 2.0, true)
		if reload > 0.01: draw_arc(c, RING_R, -PI * 0.5, -PI * 0.5 + TAU * reload, maxi(4, int(48 * reload)), Color("f2a33a"), 4.0, true)
	if _no > 0.01:
		var r := SLASH_R * (1.0 + (0.0 if bool(_st.get("reduced", false)) else maxf(0.0, 0.6 - float(_st.get("refused", 9.0))) * 0.5))
		var back := Color(0.05, 0.08, 0.15, 0.8 * _no); var front := Color(1.0, 0.62, 0.55, _no)
		var a := Vector2(-0.7071, -0.7071) * r; var b := -a
		for pair in [[back, 6.0], [front, 2.5]]:
			draw_arc(c, r, 0.0, TAU, 32, pair[0], pair[1], true)
			draw_line(c + a, c + b, pair[0], pair[1], true)

## Where hits came from: a wedge of a ring round the crosshair, a pointer on it, bigger for a bigger hit. Dark under red so it reads on red ground.
func _draw_hurt() -> void:
	if _hurt.is_empty() or not (Game.world != null and Game.world.players != null): return
	var cam := Game.world.players.camera()
	if cam == null: return
	var c := size / 2.0
	var r := clampf(size.y * 0.26, 150.0, 320.0)
	var inv := cam.global_transform.basis.inverse()
	for m in _hurt:
		var l: Vector3 = inv * (m.dir as Vector3)
		var ang := atan2(l.x, -l.z)   # 0 = ahead, positive = to the right, as the screen sees it
		var a := clampf(float(m.t) / 0.6, 0.0, 1.0)
		var wide := 7.0 + 9.0 * clampf(float(m.amount) / 50.0, 0.0, 1.0)
		var mid := ang - PI * 0.5   # draw_arc counts from the right, clockwise on the screen
		var span := 0.42
		draw_arc(c, r, mid - span, mid + span, 20, Color(0.05, 0.05, 0.08, 0.7 * a), wide + 5.0, true)
		draw_arc(c, r, mid - span, mid + span, 20, Color(1.0, 0.25, 0.25, a), wide, true)
		var dir := Vector2(sin(ang), -cos(ang)); var side := dir.orthogonal()
		var tip := c + dir * (r + wide * 0.5 + 14.0); var base := c + dir * (r + wide * 0.5 + 1.0)
		var tri := PackedVector2Array([tip + dir * 3.0, base + side * 10.0, base - side * 10.0])
		draw_colored_polygon(tri, Color(1.0, 0.25, 0.25, a))
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.05, 0.05, 0.08, 0.8 * a), 2.0, true)
