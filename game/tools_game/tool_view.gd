class_name ToolView
extends Node3D
## OWNER B. First-person tool model parented to the player camera; the looks live in gfx/gun_view.gd.
## Team P2: the tool is smaller and sits lower than the gun model alone would (SCALE about its own grip, DROP below it): at 1280x720 and 1920x1080 and every field of
## view the held prop and the crosshair stay free. The scale is about the rest point of the gun, so its parts and motions keep their proportions.
const TOOL_COLORS := {"physgun": Color(0.25, 0.85, 1.0), "gravgun": Color(1.0, 0.55, 0.12), "weld": Color(1.0, 0.85, 0.2),
	"rope": Color(0.8, 0.55, 0.3), "axis": Color(0.7, 0.4, 0.9), "thruster": Color(1.0, 0.35, 0.25),
	"remover": Color(0.85, 0.85, 0.9), "paint": Color(0.3, 0.9, 0.4), "wire": Color(0.3, 0.9, 0.7),
	"belt": Color(0.95, 0.75, 0.3), "seeds": Color(0.5, 0.85, 0.35), "bucket": Color(0.35, 0.7, 1.0), "flint": Color(1.0, 0.55, 0.2)}
const SCALE := 0.62
const DROP := Vector3(0.035, 0.0, 0.0)   ## right and down of the gun's own rest point (was 0.06 down: the grip of the physgun and the gravity gun then stood behind hotbar slots 8 and 9 at 80 degrees)
const GAP := 6.0          ## px kept between the lowest part of the tool and the hotbar
const MAX_LIFT := 0.18    ## m, the most the tool is raised to clear the hotbar (more would reach the crosshair)
var muzzle: Node3D
var gun: GunView
var lift := 0.0           ## m the tool stands higher than its rest place now, so that it does not run down behind the hotbar (a low field of view or a big interface do that)
var _base := Vector3.ZERO
var _sig := ""

func build(tool: String) -> void:
	name = "ToolView"
	gun = GunView.new()
	var kind := tool if tool == "physgun" or tool == "gravgun" else "toolgun"
	gun.build(kind, TOOL_COLORS.get(tool, Color.WHITE))
	add_child(gun)
	muzzle = gun.muzzle
	var rest: Vector3 = (GunView.KINDS[kind] as Dictionary).pos
	scale = Vector3.ONE * SCALE
	_base = rest * (1.0 - SCALE) + DROP
	position = _base

func set_accent(color: Color) -> void:
	if gun != null: gun.set_accent(color)

func _process(_dt: float) -> void:
	var cam := get_parent() as Camera3D
	if gun == null or cam == null or not is_visible_in_tree(): return
	var bar := get_tree().get_first_node_in_group("hotbar") as Control
	var rect := Rect2() if bar == null or not bar.is_visible_in_tree() else bar.get_global_rect()
	var fov := float(Config.setting("fov", SettingsPanel.DEFAULT_FOV))
	var sig := "%s|%s|%s" % [fov, get_viewport().get_visible_rect().size, rect]
	if sig == _sig: return
	_sig = sig
	fit(cam, rect, fov)

## Raises the tool until nothing of it is drawn over `bar` (the hotbar's rectangle in viewport pixels; empty = no hotbar). The screen height of a metre depends on the
## field of view and the size of the interface moves the bar, so this is measured from the tool's own vertices, not tuned for one setting.
func fit(cam: Camera3D, bar: Rect2, fov: float) -> void:
	lift = 0.0; position = _base
	if bar.size == Vector2.ZERO: return
	var vp := get_viewport().get_visible_rect().size
	var tan_h := tan(deg_to_rad(fov) * 0.5)
	var pts := _vertices()
	for i in 4:
		var low := _lowest_over(cam, pts, bar, vp, tan_h)
		var over := low - (bar.position.y - GAP)
		if over <= 0.5: break
		var per_px := 2.0 * 0.46 * tan_h / vp.y   # metres per pixel at the depth of the tool
		lift = minf(lift + over * per_px, MAX_LIFT)
		position = _base + Vector3(0.0, lift, 0.0)
		if lift >= MAX_LIFT: break

## Lowest screen y of the points whose x is over the bar.
func _lowest_over(cam: Camera3D, pts: PackedVector3Array, bar: Rect2, vp: Vector2, tan_h: float) -> float:
	var low := -INF
	var inv := cam.global_transform.affine_inverse()
	var xf := global_transform
	for p: Vector3 in pts:
		var c := inv * (xf * p)
		if c.z > -0.02: continue
		var sx := vp.x * 0.5 + c.x / (-c.z * tan_h * vp.x / vp.y) * vp.x * 0.5
		if sx < bar.position.x or sx > bar.end.x: continue
		low = maxf(low, vp.y * 0.5 - c.y / (-c.z * tan_h) * vp.y * 0.5)
	return low

## The mesh points of what is drawn (not the muzzle flash), in this node's own space, with the tool held still at its rest pose: the equip, sway and kick of the
## moment must not decide where the tool is lifted to.
func _vertices() -> PackedVector3Array:
	var out := PackedVector3Array()
	var rest := Transform3D(Basis(), (GunView.KINDS[gun.kind] as Dictionary).pos) * gun.root.transform   # the gun at its rest place, then its root
	var from_root := gun.root.global_transform.affine_inverse()
	for mi: Node in gun.root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or gun.muzzle.is_ancestor_of(m) or not _shown_below(m, gun.root): continue
		var t := rest * (from_root * m.global_transform)
		for v: Vector3 in m.mesh.get_faces(): out.append(t * v)
	return out

func _shown_below(n: Node3D, top: Node3D) -> bool:
	while n != null and n != top:
		if not n.visible: return false
		n = n.get_parent() as Node3D
	return true
