class_name TrailerPuppet
extends RemotePlayer
## Film rig: a scripted player. It is the game's own RemotePlayer (the real human character with the real animation tree, held
## tool model and beam anchor) with the network buffer taken out: the rig tells it where to be, at the movie's fixed frame time,
## so nothing depends on the wall clock. On the server side it is a PlayerInfo in Game.players (not ready, so no snapshot or
## scoreboard code ever sees it) which the real tool code (ToolServer) accepts as a holder: grab() and throw() are the real calls.
##   var a := rig.puppet(1, Vector3(64, 16, 80), PI, 3)      # id slot, feet position, yaw (0 faces -z), outfit preset
##   a.hold("physgun"); a.walk([Vector3(...), ...], 1.4)
const HELD := ["", "blaster", "repeater", "shotgun", "smg", "rifle", "marksman", "launcher", "grenade", "knife", "bat", "axe", "physgun", "gravgun", "toolgun"]
var info: PlayerInfo
var world: World
var look_pitch := 0.0
var outfit: Outfit
var vel_now := Vector3.ZERO
var flags_now := PMsg.F_GROUND | PMsg.F_ALIVE
var held_name := ""
var seat_prop: Prop = null
var _route: Array = []
var _speed := 1.4
var _hold_dir := Vector3.ZERO
var _hold_dist := 4.0
var _holding := false
var _look_at := Vector3.INF
var _wait := 0.0
var _clip_time := 0.0

func _init(p: int) -> void:
	super(p); name = "Puppet%d" % p

## Creates the puppet in the world; `slot` 1.. makes the player id 7000 + slot. `preset` picks the outfit (HumanChar.presets()).
static func create(w: World, slot: int, feet: Vector3, yaw: float, preset := -1) -> TrailerPuppet:
	var pid := 7000 + slot
	var p := PlayerInfo.new()
	p.id = pid; p.name = "Crew %d" % slot; p.alive = true; p.ready = false; p.health = 100; p.position = feet; p.yaw = yaw
	Game.players[pid] = p
	var pp := TrailerPuppet.new(pid)
	pp.info = p; pp.world = w
	var presets := HumanChar.presets()
	var o := WardrobeSource.from_x1(presets[(preset if preset >= 0 else slot * 3) % presets.size()] as Dictionary)
	pp.outfit = o if o != null else Outfit.default_for(HumanChar.FIRST)
	w.players.add_child(pp)
	w.players._remotes[pid] = pp
	pp.position = feet; pp.pos = feet; pp.yaw = yaw
	pp.avatar.show_tag = false
	return pp

func _ready() -> void:
	avatar = Avatar.new(); add_child(avatar)
	avatar.show_tag = false
	_refresh_info()

func _refresh_info() -> void:
	_info_t = 99999.0
	avatar.set_view({"outfit": outfit, "team_color": Color(0, 0, 0, 0), "key": "puppet%d" % peer}, 0)

# --- scripting calls -------------------------------------------------------------------------------
func hold(item: String) -> void:
	held_name = item
	var i := HELD.find(item)
	avatar.set_held(maxi(i, 0))
	flags_now = (flags_now & ~(PMsg.HELD_MASK << PMsg.HELD_SHIFT)) | (maxi(i, 0) << PMsg.HELD_SHIFT)

func put_away() -> void: hold("")

## Walks along the points at `speed` m/s (about 1.4 walk, 3 jog, 5.5 run), facing the way it goes, then stands.
func walk(points: Array, speed := 1.4) -> void:
	_route = points.duplicate(); _speed = speed

func stand_at(feet: Vector3, yaw_: float) -> void:
	_route.clear(); position = feet; pos = feet; yaw = yaw_; vel_now = Vector3.ZERO; _sync()

func face(target: Vector3) -> void: _look_at = target
func face_free() -> void: _look_at = Vector3.INF

func eye() -> Vector3: return position + Vector3.UP * PlayerManager.EYE

## Sits in the seat `seat` of a vehicle prop (the real seat code: the body follows the seat).
func sit(prop: Prop, seat := 0) -> bool:
	return world.vehicles.enter(info, prop, seat)

# --- the real physgun -----------------------------------------------------------------------------------
## Grabs `prop` with the physgun, the way a client request does. The prop is then held at `dist` metres along `dir` from the eye.
func grab(prop: Prop, dir: Vector3, dist: float) -> void:
	hold("physgun")
	info.position = position
	_hold_dir = dir.normalized(); _hold_dist = dist
	world.tools._sv_aim(info.id, [_hold_dir, _hold_dist])
	world.tools._sv_req(info.id, ["physgun", "primary", prop.pid, prop.global_position, Vector3.UP, 0.0])
	_holding = world.tools.holding(info.id) == prop.pid

func is_holding() -> bool: return _holding and world.tools.holding(info.id) != 0

## Where the held prop is aimed from now on (call every frame to sweep; the physgun follows with its own spring).
func aim_hold(dir: Vector3, dist: float) -> void: _hold_dir = dir.normalized(); _hold_dist = dist

## Lets go of the prop. With `velocity` the prop leaves at exactly that velocity (the throw is staged, the release is the real one).
func release(velocity := Vector3.INF) -> void:
	var pid := world.tools.holding(info.id)
	world.tools.release(info.id)
	_holding = false
	if pid != 0 and velocity != Vector3.INF:
		var pr := world.props.get_prop(pid)
		if pr != null: pr.linear_velocity = velocity
	avatar.shoot()

# --- per frame -----------------------------------------------------------------------------------------------
func _sync() -> void:
	info.position = position; info.yaw = yaw; info.pitch = look_pitch

func _physics_process(_dt: float) -> void:
	if _holding and world.tools.holding(info.id) != 0:
		world.tools._sv_aim(info.id, [_hold_dir, _hold_dist])
		look_pitch = clampf(asin(clampf(_hold_dir.y, -1.0, 1.0)), -1.4, 1.4)
		var flat := Vector2(_hold_dir.x, _hold_dir.z)
		if flat.length() > 0.05: yaw = atan2(-flat.x, -flat.y)
	_sync()

func _process(dt: float) -> void:
	var move := Vector3.ZERO
	if not _route.is_empty():
		var goal: Vector3 = _route[0]
		var d := goal - position; d.y = 0.0
		if d.length() < _speed * dt * 1.01:
			position = Vector3(goal.x, position.y, goal.z); _route.pop_front()
		else:
			move = d.normalized() * _speed
			position += move * dt
			if _look_at == Vector3.INF and not _holding: yaw = lerp_angle(yaw, atan2(-move.x, -move.z), minf(dt * 10.0, 1.0))
	if _look_at != Vector3.INF:
		var l := _look_at - position
		yaw = lerp_angle(yaw, atan2(-l.x, -l.z), minf(dt * 8.0, 1.0))
	pos = position
	vel_now = move
	var fl := (flags_now & ~(PMsg.F_SPRINT | PMsg.F_GROUND)) | PMsg.F_GROUND
	if move.length() > 4.0: fl |= PMsg.F_SPRINT
	if seat_prop != null: fl |= PMsg.F_SEATED
	avatar.update_motion(dt, vel_now, yaw, look_pitch, fl)
	avatar.set_held(maxi(HELD.find(held_name), 0))
	_sync()
