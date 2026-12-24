class_name RemotePlayer
extends Node3D
## Another player on this client: buffers 20 Hz snapshots and shows them ~100 ms behind, so motion stays smooth.
const DELAY := 0.1
const MAX_EXTRAPOLATE := 0.2
const SNAP := 12.0
const STALE := 1.2          ## streamed worlds: seconds without a record until the body is hidden (it left the interest of this client)
var peer := 0
var avatar: Avatar
var pos := Vector3.ZERO     ## displayed feet position
var vel := Vector3.ZERO
var yaw := 0.0
var flags := 0
var _buf: Array = []        ## [arrival time, pos, vel, yaw, pitch, flags]
var _shown := Vector3.ZERO      ## the position drawn last frame
var _shown_valid := false
var _last_health := 100
var _info_t := 0.0
var _seen := 0.0            ## the time of the last record

func _init(p: int) -> void:
	peer = p; name = "Remote%d" % p

func _ready() -> void:
	avatar = Avatar.new(); add_child(avatar)
	WardrobeHub.looks_changed.connect(func(p: int): if p == peer: _info_t = 0.0)
	_refresh_info()

func now() -> float: return Time.get_ticks_msec() / 1000.0

func push(p: Vector3, v: Vector3, yw: float, pt: float, fl: int) -> void:
	_seen = now()
	if not visible: visible = true; _shown_valid = false   # back in sight: appear where he is, not glide from where he was last seen
	_buf.append([now(), p, v, yw, pt, fl])
	if _buf.size() > 30: _buf.pop_front()

## Forget history and appear at p (spawn, teleport).
func reset(p: Vector3, yw: float, in_sight := true) -> void:
	_seen = now() if in_sight else -1.0e9
	if in_sight: visible = true
	_buf.clear(); pos = p; yaw = yw; vel = Vector3.ZERO; _shown_valid = false
	position = p
	_buf.append([now() - 1.0, p, Vector3.ZERO, yw, 0.0, PMsg.F_GROUND | PMsg.F_ALIVE])

func _process(dt: float) -> void:
	if _buf.is_empty(): return
	if Proto.large and now() - _seen > STALE:
		visible = false   # beyond the snapshot interest the server sends nothing: do not leave a frozen copy standing where he was last seen
		return
	var t := now() - DELAY
	var a: Array = _buf[0]; var b: Array = _buf[0]
	var found := false
	for i in range(_buf.size() - 1, -1, -1):
		if _buf[i][0] <= t:
			a = _buf[i]; b = _buf[mini(i + 1, _buf.size() - 1)]; found = true; break
	var pitch := 0.0
	if not found:
		a = _buf[0]; pos = a[1]; yaw = a[3]; pitch = a[4]; vel = a[2]; flags = a[5]
	elif a == b or b[0] <= a[0]:
		var ex := minf(maxf(t - a[0], 0.0), MAX_EXTRAPOLATE)
		var moving: bool = a[5] & PMsg.F_ALIVE != 0
		pos = a[1] + (a[2] * ex if moving else Vector3.ZERO)
		yaw = a[3]; pitch = a[4]; vel = a[2]; flags = a[5]
	else:
		var k := clampf((t - a[0]) / (b[0] - a[0]), 0.0, 1.0)
		pos = (a[1] as Vector3).lerp(b[1], k)
		vel = (a[2] as Vector3).lerp(b[2], k)
		yaw = lerp_angle(a[3], b[3], k); pitch = lerpf(a[4], b[4], k)
		flags = a[5]
	# Seated in a vehicle: the body is where the car is drawn (the snapshot position follows the car about 0.2 s late, 7 m at speed)
	var in_car := false
	if flags & PMsg.F_SEATED != 0 and Game.world != null and Game.world.vehicles != null:
		var sx: Variant = Game.world.vehicles.shown_seat_of(peer, (flags >> PMsg.SEAT_SHIFT) & PMsg.SEAT_MASK)
		if sx != null:
			var xf: Transform3D = sx
			var f := xf.basis * Vector3.FORWARD
			pos = xf.origin; yaw = atan2(-f.x, -f.z); in_car = true
	# When snapshots stall (a loaded server or network) the player is extrapolated up to MAX_EXTRAPOLATE ahead and then pulled back, or stands still and then catches up in one frame:
	# a jump of 2 m in 0.1 s on the screen (a displayed speed of 20 m/s, seen with tests/c_run.sh move on a loaded machine, on main as well). The drawn position now follows the
	# computed one at most as fast as the player's own speed plus 2.5 m/s, faster the farther behind it is; farther than SNAP away it jumps (a teleport; real ones call reset()).
	if _shown_valid and not in_car:
		var d := pos - _shown
		if d.length() < SNAP: pos = _shown + d.limit_length((vel.length() + 2.5 + maxf(d.length() - 1.0, 0.0) * 2.0) * dt)
	_shown = pos; _shown_valid = true
	position = pos
	if flags & PMsg.F_SEATED != 0 and Game.world != null and Game.world.vehicles != null: avatar.seat_drop = Game.world.vehicles.seat_drop_of(peer)
	avatar.steer_input = _steer_of_driven() if flags & PMsg.F_DRIVER != 0 else 0.0
	avatar.update_motion(dt, vel, yaw, pitch, flags)
	avatar.set_held((flags >> PMsg.HELD_SHIFT) & PMsg.HELD_MASK)
	_info_t -= dt
	if _info_t <= 0.0: _refresh_info()

## 0..1 from the mass of the prop this player holds (1 kg and less: 0, 500 kg and more: 1). Looked at every quarter second while a prop is held.
func _load_of_carried() -> float:
	if Game.world == null or Game.world.props == null: return 0.0
	for p: Prop in Game.world.props.props.values():
		if p.held_by == peer: return clampf(log(maxf(p.mass, 1.0)) / log(500.0), 0.0, 1.0)
	return 0.3

## -1..1 steering of the vehicle this player drives (the client view of VehicleManager: steer is the road wheels' angle in radians, 0.38 at most).
func _steer_of_driven() -> float:
	if Game.world == null or Game.world.vehicles == null: return 0.0
	var views: Variant = Game.world.vehicles.get("_views")
	if views is Dictionary:
		for k: Variant in views:
			var v: Variant = views[k]
			if v is Dictionary and int(v.get("driver", 0)) == peer:
				var pr := Game.world.props.get_prop(int(k))
				avatar.steer_bars = pr != null and str(pr.def.get("name", "")) == "Motorcycle"
				return clampf(float(v.get("steer", 0.0)) / 0.38, -1.0, 1.0)
	return 0.0

func _refresh_info() -> void:
	_info_t = 0.25
	var info: PlayerInfo = Game.players.get(peer)
	if info == null: return
	var cam := get_viewport().get_camera_3d()
	var dist := cam.global_position.distance_to(global_position) if cam else 0.0
	avatar.set_view(WardrobeHub.view(peer), WardrobeHub.detail_for(peer, dist))
	avatar.set_label(info.name, Palette.team(clampi(info.team, 0, 2)), Palette.team_icon(info.team) if Game.world != null and Game.world.mode.uses_teams() else "")
	avatar.set_disguise(info.disguise)
	avatar.carry_load = _load_of_carried() if flags & PMsg.F_CARRY != 0 else 0.0
	if info.health < _last_health and info.health > 0: avatar.hurt()
	_last_health = info.health
