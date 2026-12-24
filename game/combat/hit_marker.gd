class_name HitMarker
extends CanvasLayer
## Crosshair hit marker. Three answers that differ in shape and in time, never in colour alone, and none covers the middle of the view:
##   hit     a small X that is gone in a fifth of a second
##   strong  (a headshot or a heavy hit) a bigger, thicker X with a dot at the end of each arm, a third of a second
##   kill    the biggest X inside a ring, and a second ring that opens outward; it stays for a third of a second, thinning out after a third of it
## All have a dark outline so they read on snow and on black. Reduced motion: no flying outward and no second ring.
const LIFE := {"hit": 0.22, "strong": 0.34, "kill": 0.36}
const RANK := {"hit": 0, "strong": 1, "kill": 2}
const KEEP := 0.1   ## a marker younger than this is not replaced by a lower kind
var _box: Control
var _alpha := 0.0
var _kind := "hit"
var _age := 0.0
var _kill := false   ## the last marker was a kill (kept for tests that read it)

func _ready() -> void:
	layer = 20
	_box = Control.new(); _box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.draw.connect(_draw_x)
	add_child(_box)

## `amount` is the damage the server counted, `head` whether the shot hit the head (the server knows; false when it does not say).
func flash(killed: bool, amount := 0, head := false) -> void:
	var kind := "kill" if killed else ("strong" if head or amount >= 60 else "hit")
	if _alpha > 0.0 and _age < KEEP and RANK[kind] < RANK[_kind]: return   # a blast sends one confirm per victim in one frame: a young kill is not replaced by a plain hit
	_kill = killed
	_kind = kind
	_age = 0.0
	_alpha = lerpf(0.6, 1.0, Comfort.flash())   # a marker is not a flash of the whole view: the flash setting only softens it, never to nothing

func is_kill() -> bool: return _kill
func kind() -> String: return _kind

func _process(dt: float) -> void:
	if _alpha > 0.0:
		_age += dt
		if _age >= float(LIFE[_kind]): _alpha = 0.0
		_box.queue_redraw()

func _draw_x() -> void:
	if _alpha <= 0.0: return
	var ks := maxf(1.0, 1.0 / Comfort.ui_scale())   # not smaller than at 100 % interface size
	_box.draw_set_transform(_box.size * 0.5, 0.0, Vector2(ks, ks))
	var c := Vector2.ZERO
	var life := float(LIFE[_kind])
	var k := clampf(_age / life, 0.0, 1.0)
	var a := _alpha * (1.0 - pow(maxf(k - 0.35, 0.0) / 0.65, 2.0))   # holds a third of its life, then fades: the target shows through again
	var calm := Comfort.reduced_motion()
	var near := 7.0 + (0.0 if calm else k * 4.0)   # the marker flies outward as it fades, unless motion is reduced
	var len := {"hit": 8.0, "strong": 9.0, "kill": 10.0}[_kind] as float
	var wid := {"hit": 3.0, "strong": 3.5, "kill": 3.2}[_kind] as float
	var col := Color(1.0, 0.25, 0.2, a) if _kind == "kill" else (Color(1.0, 0.85, 0.4, a) if _kind == "strong" else Color(1, 1, 1, a))
	var dark := Color(0.04, 0.05, 0.08, 0.8 * a)
	var far := near + len
	for pass_i in 2:
		var cc := dark if pass_i == 0 else col
		var w := wid + (2.5 if pass_i == 0 else 0.0)
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_box.draw_line(c + s * near, c + s * far, cc, w, true)
			if _kind == "strong": _box.draw_circle(c + s * (far + 1.5), 2.6 + (1.5 if pass_i == 0 else 0.0), cc)
		if _kind == "kill": _box.draw_arc(c, far + 6.0, 0.0, TAU, 40, cc, 2.0 + (1.2 if pass_i == 0 else 0.0), true)   # the dark under-ring is thin: it sits on the target
	if _kind == "kill" and not calm:
		var k2 := clampf(_age / life * 1.4, 0.0, 1.0)   # the second ring opens outward and is gone before the marker
		if k2 < 1.0: _box.draw_arc(c, far + 6.0 + 22.0 * k2, 0.0, TAU, 40, Color(col.r, col.g, col.b, a * (1.0 - k2)), 2.0, true)
