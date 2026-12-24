class_name Viewmodel
extends Node3D
## First-person weapon, a child of the camera. The model, sway, bob, equip animation, recoil and muzzle flash are in
## gfx/gun_view.gd; this node feeds it aiming down sights and the swing / reload pose, and keeps the gun the same size
## on screen while the camera zooms (the viewmodel has no FOV of its own, so it is scaled about the eye instead).
var local: LocalController
var shown := false              ## the weapon is selected
var ads := 0.0                  ## 0..1 aim down sights blend
var pose_pos := Vector3.ZERO    ## swing and reload pose, in the camera's frame, about the grip
var pose_rot := Vector3.ZERO
var reload := 0.0
var _gun: GunView
var _kind := ""

func set_weapon(kind: String) -> void:
	if kind == _kind and _gun != null: _gun.equip(); return
	_kind = kind
	if _gun != null: _gun.queue_free()
	_gun = GunView.new(); _gun.local = local
	_gun.build(kind)
	add_child(_gun)

## True when this gun can be aimed down its sights.
func has_sights() -> bool: return _gun != null and _gun.sight >= 0.0

func muzzle_global() -> Vector3:
	return _gun.muzzle.global_position if _gun != null else global_position

func fire() -> void:
	if _gun != null: _gun.fire()

func _process(_dt: float) -> void:
	visible = shown and local != null and local.alive and not local.is_third()
	if _gun == null: return
	_gun.ads = ads; _gun.extra_pos = pose_pos; _gun.extra_rot = pose_rot; _gun.reload = reload
	var cam := get_parent() as Camera3D
	if cam != null:
		var k := tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(float(Config.setting("fov", SettingsPanel.DEFAULT_FOV))) * 0.5)
		scale = Vector3.ONE * k
		_gun.visible = not (has_scope() and ads >= 0.55)   # the scope overlay takes over

## The sniper rifle is aimed through a scope overlay instead of over a model.
func has_scope() -> bool: return _kind == "marksman"
