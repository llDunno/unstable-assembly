class_name LocalController
extends CharacterBody3D
## The local player: Minecraft/Roblox style movement, first and third person camera, input routing to item
## handlers, and the state stream to the server (owner-authoritative, the server validates).
const COYOTE := 0.12
const JUMP_BUFFER := 0.12
const BOOM := 3.4
const AVATAR_MIN_BOOM := 0.8     ## the own body is drawn only once the third person camera is this far behind the eyes
const CLICK_BUFFER := 0.15      ## a click this close before the held item is ready is kept and acts when it is (POLISH item 7)
const LAND_DROP := 0.4          ## a fall of at least this many metres has a landing sound (item 52)
const LAND_V_SOFT := 4.0        ## impact speed (m/s) that plays the landing at its quietest (a 0.4 m fall) ...
const LAND_V_HARD := 18.0       ## ... and at its loudest
const DIP_V := 8.0              ## impact speed above which the camera dips (item 53): an ordinary jump (7.2) never does
const DIP_MAX := 0.07           ## deepest dip in metres, reached at LAND_V_HARD
const DIP_HZ := 4.0             ## the dip is a critically damped spring of this frequency: deepest after 40 ms, gone in about 0.25 s
const NEAR_BODY := 0.5          ## another body this close to the camera (horizontally; a body is 0.35 wide each side) is not drawn: the view is never inside a head
const STAND_NOTICE_GAP := 1.0   ## seconds between two "no room to stand" answers
signal landed(speed: float, drop: float)   ## the feet touched down after a fall of LAND_DROP or more (hook for sound and effects)
signal uncrouch_blocked                    ## the crouch key was let go under a ceiling: the body stays low

var pm: PlayerManager
var yaw := 0.0
var pitch := 0.0
var alive := false
var frozen := false
var noclip := false
var third := false
var _third_before_seat := false   ## the camera mode to give back when the player stands up
var crouching := false
var sprinting := false
var emote := 0                  ## Emotes id being played (cycled with the emote key; moving or shooting stops it)
var _carry_t := 0.0
var _carry := false
var in_water := false           ## the cell at chest height holds water (the swimming rules read this)
var underwater := false         ## the cell at the eyes holds water
var ground_grip := 1.0          ## traction of the block underfoot, 1 = full (ice 0.14), scales ground acceleration
var seat: Prop                  ## vehicle being driven, null on foot
var seat_pid := 0               ## replicated: prop id of the vehicle (the prop may arrive later)
var surf: SurfDriver            ## set by Slipstream: the surf simulation moves the player instead of _walk
var bot := {}                   ## scripted input (tests): move, jump, sprint, crouch, yaw, pitch, primary, secondary
var corr_echo := 0
var cam: Camera3D
var avatar: Avatar
var _look_t := 0.0
var kick := 0.0                 ## visual recoil, radians
var shake := 0.0                ## camera shake trauma 0..1 (1 is a big blast); the turn is trauma squared, see Comfort.shake_angles
var _shake_t := 0.0             ## clock of the shake noise, advances by the frame time so the shake looks the same at any frame rate
var height := PMsg.STAND_H
var radius := PMsg.RADIUS
var _col: CollisionShape3D
var _shape: CapsuleShape3D
var _prev := Vector3.ZERO
var _cur := Vector3.ZERO
var _eye_h := PMsg.STAND_H - 0.18
var _coyote := 0.0
var _jump_buf := 0.0
var _jump_prev := false
var _send_t := 0
var _boom_target := BOOM
var _boom := BOOM
var _item := ""
var _handler: ItemHandler
var _primary := false
var _secondary := false
var _aim_frame := -1
var _aim := {}
var _step := 0.0
var _was_floor := false
var _crouch_landed := false   ## crouched, and has landed at least once since: only repeated crouch-hopping sheds speed, never one crouch jump or a launch
var _last_vy := 0.0
var _disguise := ""
var _bounce_id := 0
var _fov := 80.0
var _air_peak := 0.0            ## highest point of the current fall
var _prewarm_t := 0.0           ## seconds until the own avatar is built while hidden
var _dip := 0.0                 ## camera drop from a landing, metres (negative = down), and its speed
var _dip_v := 0.0
var _stand_blocked := false
var _stand_notice_t := -9.0
var uncrouch_refused := 0       ## how often a stand-up was refused (tests)
var _wait := [0.0, 0.0]         ## per button: seconds a too early click may still wait for the item (0 = no click waiting)
var _wait_up := [false, false]  ## the button was let go while its click waited
var _boom_rate := 18.0          ## how fast the third person camera moves out (slower after dying)
var _fade: ColorRect            ## black veil of a respawn and the dim of a death, null on a dedicated server
var _fade_a := 0.0
var _fade_to := 0.0
var _fade_hold := 0.0
var _spawned := false
var _ride_off := Vector3.ZERO   ## drawn position minus the physics-interpolated one while riding (see _ride_offset)
var _seat_yaw := 0.0
var veh_cam := VehicleCam.new()  ## the driver's view eases behind the car (vehicles/vehicle_cam.gd)
var _grab_wait := 0.0
var hop := 0.0                  ## extra running speed from hopping (player/hop.gd), 0 while the host rule is off
var _hop_idle := 0.0
var _land_state := false         ## the feet touched down since the last state was sent: the next state goes out at once (a landing and the next jump are a frame apart, and a state only every second frame would often miss the ground contact, so the server's ground height would stay at the old level)
var ride: Platform              ## moving ground under the feet (player/platform.gd)
var climb: Climb                ## ladders, ropes and ledges (player/climb.gd)

func _ready() -> void:
	name = "LocalPlayer"
	collision_layer = 0 if Net.is_server() else Layers.PLAYERS   # a listen host's props already see its proxy
	collision_mask = Layers.WORLD | Layers.PROPS
	floor_max_angle = deg_to_rad(50.0); floor_snap_length = 0.3; max_slides = 6
	platform_floor_layers = 0; platform_wall_layers = 0; platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING   # the ride is Platform's: the engine's own would carry mirrors twice
	_shape = CapsuleShape3D.new(); _col = CollisionShape3D.new(); _col.shape = _shape; add_child(_col)
	_set_size(PMsg.STAND_H, PMsg.RADIUS)
	_bounce_id = Registry.block_id("bounce")
	cam = Camera3D.new(); cam.top_level = true; cam.near = 0.05; cam.far = 2500.0; add_child(cam)
	_fov = float(Config.setting("fov", 80))
	cam.fov = _fov; cam.current = true
	climb = Climb.new(self)
	ride = Platform.new(self)
	process_physics_priority = 10   # after the props, so the ground we stand on has already moved this step
	avatar = Avatar.new(); avatar.top_level = true; avatar.show_tag = false; add_child(avatar)
	avatar.visible = false
	Config.setting_changed.connect(func(k: String): if k == "fov": _fov = float(Config.setting("fov", 80)))
	_prev = global_position; _cur = global_position

func _set_size(h: float, r: float) -> void:
	height = h; radius = r
	_shape.radius = r; _shape.height = maxf(h, r * 2.0 + 0.01)
	_col.position.y = h * 0.5

func eye_pos() -> Vector3: return global_position + Vector3.UP * _eye_h
func look_dir() -> Vector3: return Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
func is_third() -> bool: return third or not alive or seat != null or _disguise != "" or emote != 0

## Spawn or server teleport: hard-set the body.
func place(pos: Vector3, yw: float, id: int, vel := Vector3.ZERO) -> void:
	if surf != null and surf.absorb(self, pos, yw, id, vel): return
	global_position = pos; velocity = vel; yaw = yw; corr_echo = id
	_prev = pos; _cur = pos; _air_peak = pos.y
	_coyote = 0.0; _jump_buf = 0.0; hop = 0.0
	climb.cancel(); ride.forget()

func respawn(pos: Vector3, yw: float, id: int) -> void:
	var was_dead := _spawned and not alive
	if not _spawned: _prewarm_t = 0.6   # the own look is built (about 0.1 s) while nothing happens, not in the first frame of the first death or third person
	_spawned = true
	alive = true; frozen = false; noclip = false; crouching = false; seat = null; pitch = 0.0
	_boom_rate = 18.0; _stand_blocked = false; _dip = 0.0; _dip_v = 0.0
	_col.disabled = false
	HoldToggle.reset()
	_set_size(PMsg.STAND_H, PMsg.RADIUS); _eye_h = PMsg.eye_height(PMsg.STAND_H)
	place(pos, yw, id)
	if was_dead: _veil(0.9, 0.0)   # the cut to the new place happens under a veil that lifts, not on a bright frame (item 63)

func die() -> void:
	alive = false; seat = null; _col.disabled = false; noclip = false
	_boom_rate = 40.0 if Comfort.reduced_motion() else 5.0   # the view eases out behind the body over about a second, and the world dims a little
	_fade_hold = 1.0; _veil(_fade_a, 0.3)
	climb.cancel()
	HoldToggle.reset()
	_release_buttons()

func set_noclip(on: bool) -> void:
	noclip = on; ride.forget()
	_col.disabled = on
	_air_peak = global_position.y   # a flight ends no fall
	if on and velocity.y < 0.0 and is_on_floor(): velocity.y = 0.0   # the speed carries into flight (item 50); only the push of the floor is dropped

func set_seat(s: Prop) -> void:
	var was_seated := seat != null
	seat = s; ride.forget()
	_col.disabled = s != null or noclip
	if s != null:
		if not was_seated: _third_before_seat = third   # sitting looks from behind; standing up gives the view back
		velocity = Vector3.ZERO; _release_buttons()
		yaw = _seat_basis_yaw(); third = true
	elif was_seated:
		third = _third_before_seat

func _resolve_seat() -> void:
	if seat_pid == 0 and seat != null: set_seat(null)
	elif seat_pid != 0 and seat == null:
		var prop := pm.world.props.get_prop(seat_pid)
		if prop != null: set_seat(prop)

func _seat_basis_yaw() -> float:
	if seat == null or pm.world.vehicles == null: return yaw
	var f := pm.world.vehicles.seat_transform(seat, pm.world.vehicles.my_seat()).basis * Vector3.FORWARD
	return atan2(-f.x, -f.z)

# --- input ----------------------------------------------------------------------
func _unhandled_input(e: InputEvent) -> void:
	if not bot.is_empty() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	if e is InputEventMouseMotion:
		if pm.world.verbs.carry.consume_look(e.relative): return   # hold R with the physgun: the mouse turns the prop
		var k := float(Config.setting("sensitivity", 0.25)) * 0.6 * PI / 180.0
		var inv := -1.0 if Config.setting("invert_y", false) else 1.0
		yaw = wrapf(yaw - e.relative.x * k, -PI, PI)
		pitch = clampf(pitch - e.relative.y * k * inv, -1.5, 1.5)
		return
	if e.is_action_pressed("camera") and alive and seat == null and _disguise == "": third = not third
	elif e.is_action_pressed("noclip") and alive and seat == null: toggle_noclip()
	elif e.is_action_pressed("use") and alive:
		if climb.use_pressed(): return   # E on a rope hangs you on it, E on the rope lets go
		if not (pm.world.items != null and pm.world.items.is_aiming_loot()): pm.world.verbs.use_pressed()   # E picks up loot first
	elif e.is_action_released("use"): pm.world.verbs.use_released()
	elif e.is_action_pressed("reload") and _handler: _handler.reload(true)
	elif e.is_action_released("reload") and _handler: _handler.reload(false)
	elif e.is_action_pressed("wheel_up"): _wheel(-1)
	elif e.is_action_pressed("wheel_down"): _wheel(1)
	else:
		for i in 9:
			if e.is_action_pressed("slot_%d" % (i + 1)): Game.select(i)

func _wheel(dir: int) -> void:
	if _handler and _handler.wheel(-dir): return
	Game.select(Game.selected + dir)

## E: tells the server where the crosshair is now, then that E was pressed (a turn and a press 50 ms later must not be judged by the view of 100 ms ago).
func send_use() -> void:
	Net.to_server(PMsg.USE_AIM, [yaw, pitch])
	Net.to_server(PMsg.USE)

func set_emote(id: int) -> void:
	emote = id if Emotes.valid(id) and can_emote() else 0

## May the wheel open and an emote play now? Alive, on foot and not disguised, flying or in a seat, and the mode allows the verb.
func can_emote() -> bool:
	if not alive or seat != null or noclip or _disguise != "": return false
	var me := Game.me()
	return me != null and pm.world.mode.can_use_verb(me, "emote", null)

## True while the player holds a prop with the physgun or gravity gun.
func carrying() -> bool:
	if Time.get_ticks_msec() / 1000.0 - _carry_t > 0.25:
		_carry_t = Time.get_ticks_msec() / 1000.0
		_carry = false
		var props := pm.world.props
		if props != null:
			for pr: Prop in props.props.values():
				if is_instance_valid(pr) and pr.held_by == Net.my_id(): _carry = true; break
	return _carry

## The PMsg flags of the own body (sent to the server and given to the avatar).
func body_flags() -> int:
	var f := PMsg.F_ALIVE if alive else 0
	if (is_on_floor() and not noclip) or seat != null: f |= PMsg.F_GROUND
	if crouching: f |= PMsg.F_CROUCH
	if sprinting: f |= PMsg.F_SPRINT
	if noclip: f |= PMsg.F_NOCLIP
	if seat != null:
		f |= PMsg.F_SEATED
		var my_seat: int = pm.world.vehicles.my_seat()
		if Seats.is_floor(seat.def_id, my_seat): f |= PMsg.F_SIT_FLOOR
		if Seats.is_lie(seat.def_id, my_seat): f |= PMsg.F_LIE
		if my_seat == 0 and Registry.prop(seat.def_id).get("vehicle", false): f |= PMsg.F_DRIVER
	elif in_water: f |= PMsg.F_SWIM
	if climb.active() and seat == null:
		f |= PMsg.F_CLIMB
		if climb.mode == Climb.MANTLE: f |= PMsg.F_MANTLE
	if surf != null and surf.active: f |= PMsg.F_SURF
	if emote != 0 and (Vector2(velocity.x, velocity.z).length() > 0.6 or not is_on_floor() or not alive or seat != null or climb.active()): emote = 0
	if emote != 0: f |= emote << PMsg.EMOTE_SHIFT
	if carrying(): f |= PMsg.F_CARRY
	return f

func toggle_noclip() -> void:
	var me := Game.me()
	if me == null or not pm.world.mode.can_noclip(me): return
	set_noclip(not noclip)
	Net.to_server(PMsg.NOCLIP, [noclip])

func _inputs() -> Dictionary:
	if not bot.is_empty(): return bot
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return {}
	var move := Input.get_vector("left", "right", "forward", "back")
	return {"move": move, "jump": Input.is_action_pressed("jump"),
		"sprint": HoldToggle.apply("sprint", Input.is_action_pressed("sprint"), move.y < -0.1, 0.4),
		"crouch": HoldToggle.apply("crouch", Input.is_action_pressed("crouch")),
		"primary": _grab_input(Input.is_action_pressed("primary")), "secondary": Input.is_action_pressed("secondary")}

## The primary button as the held item wants it: with the option "toggle_grab" the Physgun holds on one click and lets go
## on the next (and lets go by itself when the server never granted the grab).
func _grab_input(raw: bool) -> bool:
	if Game.item() != "tool:physgun": HoldToggle.clear("grab"); return raw
	var on := HoldToggle.apply("grab", raw)
	if on and HoldToggle.is_toggle("grab") and pm.world.tools.local_hold == 0:
		_grab_wait += get_physics_process_delta_time()
		if _grab_wait > 0.5: HoldToggle.clear("grab"); _grab_wait = 0.0; return false
	else: _grab_wait = 0.0
	return on

# --- simulation -----------------------------------------------------------------
func _physics_process(dt: float) -> void:
	var inp := _inputs()
	if inp.has("yaw"): yaw = inp.yaw
	if inp.has("pitch"): pitch = inp.pitch
	_sync_disguise()
	_resolve_seat()
	if seat != null: _drive_seat(dt)
	elif not alive: _dead_step(dt)
	elif surf != null and surf.active: surf.step(self, dt, inp)
	elif noclip: _fly(dt, inp)
	elif _ground_missing(): velocity = Vector3.ZERO   # a streamed world: do not fall into ground that has no collision yet (the guard of the streamer only looks every 0.25 s)
	else: _walk(dt, inp)
	_prev = _cur; _cur = global_position
	_boom_target = _compute_boom()
	_route(inp, dt)
	_send_t += 1
	if (_send_t >= 2 or _land_state) and alive and seat == null:
		_send_t = 0; _land_state = false
		_send_state()

func _ground_missing() -> bool:
	if not Proto.large or pm.world == null or pm.world.voxels == null or pm.world.voxels.streamer == null: return false
	return pm.world.voxels.streamer.ground_missing(global_position)

func _walk(dt: float, inp: Dictionary) -> void:
	var move: Vector2 = inp.get("move", Vector2.ZERO)
	if frozen: move = Vector2.ZERO
	_read_cells()
	ride.carry(dt)
	if not PMsg.hop_on or frozen: hop = 0.0
	if climb.step(inp, dt): hop = 0.0; ride.forget(); _update_crouch(false); _was_floor = false; _last_vy = 0.0; _air_peak = global_position.y; return
	if Swim.step(self, inp, dt): hop = 0.0; ride.forget(); _update_crouch(false); _was_floor = false; _air_peak = global_position.y; return   # water and ropes break a fall
	if Swim.wading(pm.world, global_position, false): move *= Swim.WADE_SLOWDOWN
	var on_floor := is_on_floor()
	_update_crouch(inp.get("crouch", false) and _disguise == "" and not frozen)
	sprinting = inp.get("sprint", false) and move.y < -0.1 and not crouching
	if crouching: hop = 0.0
	else: _crouch_landed = false
	var speed := (PMsg.CROUCH_SPEED if crouching else (PMsg.SPRINT if sprinting else PMsg.WALK)) * PMsg.speed_scale + hop
	var wish := (Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, move.y)).limit_length(1.0) * speed
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	if on_floor:
		hv = hv.move_toward(wish, (60.0 if wish != Vector3.ZERO else 45.0) * ground_grip * PMsg.grip_scale * dt)
	elif wish != Vector3.ZERO:
		if hop > 0.0 and Hop.turned(hv, wish):   # a hard turn in the air ends the streak, and the extra speed goes with it
			hv = hv.normalized() * maxf(hv.length() - hop, 0.0); hop = 0.0
			speed = (PMsg.SPRINT if sprinting else PMsg.WALK) * PMsg.speed_scale
		var old := hv.length()
		var wd := wish.normalized()
		hv += wd * clampf(speed - hv.dot(wd), 0.0, 28.0 * dt)
		if hv.length() > maxf(speed, old): hv = hv.normalized() * maxf(speed, old)
	if _crouch_landed and not on_floor and hv.length() > speed: hv = hv.move_toward(hv.normalized() * speed, Hop.CROUCH_BLEED * dt)   # crouching in the air sheds the speed that the server no longer allows (hop speed or sprint)
	velocity.x = hv.x; velocity.z = hv.z
	velocity.y = maxf(velocity.y - PMsg.GRAVITY * PMsg.gravity_scale * dt, -50.0)
	if on_floor: _coyote = COYOTE
	else: _coyote -= dt
	var jump: bool = inp.get("jump", false) and not frozen
	if jump and (not _jump_prev or on_floor): _jump_buf = JUMP_BUFFER
	_jump_prev = jump
	_jump_buf -= dt
	var took_off := false
	if _jump_buf > 0.0 and _coyote > 0.0 and PMsg.jump_scale > 0.0:
		velocity.y = PMsg.JUMP_SPEED * PMsg.jump_scale; _jump_buf = 0.0; _coyote = 0.0
		Sfx.play("jump")
		took_off = true
		if PMsg.hop_on: hop = Hop.take_off(hop, hv, wish, jump, crouching)
	if on_floor and hop > 0.0:
		var g := Hop.on_ground(hop, _hop_idle, took_off, dt)
		hop = g[0]; _hop_idle = g[1]
	elif took_off or not on_floor: _hop_idle = 0.0
	floor_snap_length = 0.3 if velocity.y <= 0.0 else 0.0
	var before := velocity.y
	var speed_in := Vector2(velocity.x, velocity.z).length()
	move_and_slide()
	if hop > 0.0 and Hop.hit_wall(speed_in, Vector2(velocity.x, velocity.z).length()): hop = 0.0
	ride.update(dt)
	if is_on_floor():
		if not _was_floor: _land(-before); _land_state = true; _crouch_landed = crouching
		_air_peak = global_position.y
		if _bounce_id != 0 and pm.world.voxels.get_block(Vector3i(floori(global_position.x), floori(global_position.y - 0.1), floori(global_position.z))) == _bounce_id:
			velocity.y = PMsg.BOUNCE_SPEED; Sfx.play("jump")
		_step += Vector2(velocity.x, velocity.z).length() * dt   # the step sounds are Footsteps' (player/footsteps.gd)
		if _step > (1.5 if sprinting else 2.0):
			_step = 0.0
			if sprinting: _dust(0.5)
	if not is_on_floor(): _air_peak = maxf(_air_peak, global_position.y)
	_was_floor = is_on_floor()
	_last_vy = before

## Loudness of a landing at `v` m/s: -14 dB for a hop, 0 dB for a hard fall.
static func land_db(v: float) -> float:
	return lerpf(-14.0, 0.0, clampf((v - LAND_V_SOFT) / (LAND_V_HARD - LAND_V_SOFT), 0.0, 1.0))

## The feet touched down at `v` m/s. Every fall of LAND_DROP or more is heard, quiet for a hop and full for a hard one; only hard ones also
## dip the camera (a spring that goes down in about 30 ms and is back in a quarter second). Comfort.bob() is the switch of the dip.
func _land(v: float) -> void:
	var drop := _air_peak - global_position.y
	_air_peak = global_position.y
	if drop < LAND_DROP or v < 1.0: return
	Sfx.play("land", null, land_db(v))
	if v > 6.0: _dust(clampf(v / 8.0, 0.6, 4.0))
	if v > DIP_V and Comfort.bob() > 0.0:
		var depth := DIP_MAX * clampf((v - DIP_V) / (LAND_V_HARD - DIP_V), 0.0, 1.0)
		_dip_v = -depth * TAU * DIP_HZ * exp(1.0)   # the start speed that makes the deepest point of the spring exactly `depth`
	landed.emit(v, drop)

## Reads the blocks around the body: traction underfoot and water at chest and eye height.
func _read_cells() -> void:
	var v := pm.world.voxels
	var p := global_position
	var below := v.get_block(Vector3i(floori(p.x), floori(p.y - 0.1), floori(p.z)))
	ground_grip = BlockTable.grip[below]
	in_water = Swim.swimming(pm.world, p, in_water and not is_on_floor(), height)
	underwater = v.is_fluid(Vector3i(floori(p.x), floori(p.y + _eye_h), floori(p.z)))

## Dust puff at the feet in the colour of the block below.
func _dust(amount: float) -> void:
	var w := pm.world
	var c := Vector3i(floori(global_position.x), floori(global_position.y - 0.1), floori(global_position.z))
	var id := w.voxels.get_block(c)
	var col := Color(0.55, 0.52, 0.47) if BlockTable.solid[id] == 0 else Color(Registry.block(id).color)
	Fx.dust(w, global_position, col, int(3 + 3 * amount), 0.3 + 0.12 * amount, 0.6 + 0.4 * amount, 0.3)

func _update_crouch(want: bool) -> void:
	if _disguise != "": return
	if want and not crouching:
		crouching = true; _set_size(PMsg.CROUCH_H, PMsg.RADIUS)
	elif not want and crouching:
		if not test_move(global_transform, Vector3.UP * (PMsg.STAND_H - PMsg.CROUCH_H)):
			crouching = false; _set_size(PMsg.STAND_H, PMsg.RADIUS); _stand_blocked = false
		elif not _stand_blocked:
			_stand_blocked = true; _refuse_stand()   # once per let-go, not every frame while the ceiling is there
	if want: _stand_blocked = false

## The crouch key was let go under a ceiling (item 56): a soft "no" and the reason in words. The body stays low and stands up by itself when there is room.
func _refuse_stand() -> void:
	uncrouch_refused += 1
	uncrouch_blocked.emit()
	var now := Time.get_ticks_msec() / 1000.0
	if now - _stand_notice_t < STAND_NOTICE_GAP: return
	_stand_notice_t = now
	Sfx.play("error", null, -9.0)
	if pm != null and pm.world != null and pm.world.ping != null: pm.world.ping.local_notice("No room to stand up")

func _fly(dt: float, inp: Dictionary) -> void:
	var move: Vector2 = inp.get("move", Vector2.ZERO)
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var up := (1.0 if inp.get("jump", false) else 0.0) - (1.0 if inp.get("crouch", false) else 0.0)
	var wish := (b * Vector3(move.x, 0.0, move.y) + Vector3.UP * up).limit_length(1.0)
	wish *= PMsg.NOCLIP_SPEED * (2.0 if inp.get("sprint", false) else 1.0)
	if frozen: wish = Vector3.ZERO
	# quick to answer, soft to stop: about 0.6 s of glide after letting go
	var k := 9.0 if wish.length_squared() > velocity.length_squared() * 0.5 else 4.5
	velocity = velocity.lerp(wish, 1.0 - exp(-k * dt))
	if wish == Vector3.ZERO and velocity.length() < 0.05: velocity = Vector3.ZERO
	global_position += velocity * dt
	sprinting = false

func _dead_step(dt: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 12.0 * dt); velocity.z = move_toward(velocity.z, 0.0, 12.0 * dt)
	velocity.y = maxf(velocity.y - PMsg.GRAVITY * dt, -50.0)
	move_and_slide()

func _drive_seat(_dt: float) -> void:
	if not is_instance_valid(seat): set_seat(null); return
	var xf := pm.world.vehicles.seat_transform(seat, pm.world.vehicles.my_seat())
	global_position = xf.origin
	_seat_yaw = atan2(-(xf.basis * Vector3.FORWARD).x, -(xf.basis * Vector3.FORWARD).z)

func _sync_disguise() -> void:
	var me := Game.me()
	var d := me.disguise if me else ""
	if d == _disguise: return
	_disguise = d
	avatar.set_disguise(d)
	if d == "":
		_set_size(PMsg.CROUCH_H if crouching else PMsg.STAND_H, PMsg.RADIUS)
	else:
		var dims := PlayerManager.disguise_dims(d)
		_set_size(dims.x, dims.y)
		crouching = false

func _send_state() -> void:
	var f := body_flags() & (PMsg.F_GROUND | PMsg.F_CROUCH | PMsg.F_SPRINT | PMsg.F_SURF | PMsg.F_CLIMB | PMsg.F_MANTLE | (15 << PMsg.EMOTE_SHIFT)) | PMsg.F_ALIVE
	f |= _held_kind() << PMsg.HELD_SHIFT
	var v := velocity.limit_length(60.0)
	Net.to_server(PMsg.STATE, [global_position, v, yaw, pitch, f, corr_echo], Proto.CH_INPUT)

func _held_kind() -> int: return Avatar.held_for_item(Game.item())

# --- item routing ---------------------------------------------------------------
func _route(inp: Dictionary, dt: float) -> void:
	var item := Game.item()
	if item != _item:
		if _handler: _handler.deselect()
		_item = item
		_wait = [0.0, 0.0]; _wait_up = [false, false]   # a click never carries over to another item
		_handler = pm.world.handler_for(item) if item != "" else null
		if _handler: _handler.select(item)
	if _handler == null: return
	var usable := alive and seat == null and not frozen and not pm.world.verbs.carry.active()
	var p: bool = inp.get("primary", false) and usable
	var s: bool = inp.get("secondary", false) and usable
	if (p or s) and emote != 0: emote = 0   # shooting, swinging or using the held item ends an emote
	if p != _primary: _primary = p; _click(0, p)
	if s != _secondary: _secondary = s; _click(1, s)
	if usable: _handler.tick(dt, aim().hit)
	_click_flush(dt, usable)

## A button edge. A press that comes up to CLICK_BUFFER seconds before the item is ready (a gun between two shots, the gravity gun's
## punt window, the edit throttle of blocks) is kept and acts the moment the item is ready: one click, one action, never two.
func _click(b: int, down: bool) -> void:
	if down:
		var w := _handler.ready_in(b)
		if w > 0.0 and w <= CLICK_BUFFER:
			_wait[b] = CLICK_BUFFER; _wait_up[b] = false
			return
		_wait[b] = 0.0
	elif _wait[b] > 0.0:
		_wait_up[b] = true   # the press has not reached the item yet: its release waits with it
		return
	_click_send(b, down)

func _click_send(b: int, down: bool) -> void:
	if b == 0: _handler.primary(down)
	else: _handler.secondary(down)

## After the item's own tick: deliver the waiting clicks that are ready now (or have waited out their window).
func _click_flush(dt: float, usable: bool) -> void:
	for b in 2:
		if _wait[b] <= 0.0: continue
		if not usable: _wait[b] = 0.0; _wait_up[b] = false; continue
		_wait[b] -= dt
		if _handler.ready_in(b) > 0.0 and _wait[b] > 0.0: continue
		_wait[b] = 0.0
		_click_send(b, true)
		if _wait_up[b]: _wait_up[b] = false; _click_send(b, false)

func _release_buttons() -> void:
	_wait = [0.0, 0.0]; _wait_up = [false, false]
	if _handler:
		if _primary: _handler.primary(false)
		if _secondary: _handler.secondary(false)
	_primary = false; _secondary = false

func exclude_rids() -> Array[RID]:
	var out: Array[RID] = [get_rid()]
	var proxy := pm.body_rid(Net.my_id())
	if proxy.is_valid(): out.append(proxy)
	return out

## {from, dir, hit}: ray from the eye along the view direction, which passes through the screen centre.
func aim() -> Dictionary:
	var f := Engine.get_physics_frames()
	if f != _aim_frame:
		_aim_frame = f
		var from := eye_pos(); var dir := look_dir()
		_aim = {"from": from, "dir": dir, "hit": pm.world.aim(from, dir, 60.0, Layers.ALL_SOLID, exclude_rids())}
	return _aim

# --- camera and avatar --------------------------------------------------------------
func _compute_boom() -> float:
	if not is_third(): return 0.0
	var dist := BOOM + (1.4 if seat != null or not alive else 0.0)
	var back := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.BACK
	var q := PhysicsRayQueryParameters3D.create(eye_pos(), eye_pos() + back * (dist + 0.3), Layers.WORLD | Layers.PROPS, exclude_rids())
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return dist if h.is_empty() else maxf(0.0, eye_pos().distance_to(h.position) - 0.3)

func _process(dt: float) -> void:
	if seat != null and pm.world.vehicles.my_seat() == 0 and Registry.prop(seat.def_id).get("vehicle", false): yaw = veh_cam.step(yaw, _seat_yaw, pm.world.vehicles.my_speed(), dt)
	var pos := _prev.lerp(_cur, Engine.get_physics_interpolation_fraction())
	pos += _ride_offset(pos, dt)
	_eye_h = move_toward(_eye_h, PMsg.eye_height(height), dt * 4.0)
	var third_now := is_third()
	_boom = minf(_boom_target, move_toward(_boom, _boom_target, minf(dt, 0.05) * _boom_rate)) if third_now else 0.0   # a slow frame (the first look at the own body) never jumps the view
	if _dip != 0.0 or _dip_v != 0.0:   # the landing dip: an exact critically damped spring, so it is the same at any frame rate
		var w := TAU * DIP_HZ
		var e := exp(-w * dt); var j := _dip_v + w * _dip
		_dip = (_dip + j * dt) * e; _dip_v = (_dip_v - w * j * dt) * e
		if absf(_dip) < 0.0002 and absf(_dip_v) < 0.002: _dip = 0.0; _dip_v = 0.0
	if _fade != null and (_fade_a != _fade_to or _fade_a > 0.0): _fade_step(dt)
	kick = move_toward(kick, 0.0, dt * (0.35 + absf(kick) * 9.0))
	shake = move_toward(minf(shake, 1.0), 0.0, dt * 1.2)
	_shake_t += dt
	var look := Basis.from_euler(Vector3(pitch + kick, yaw, 0.0))
	var eye := pos + Vector3.UP * (_eye_h + (_dip if not third_now else 0.0))
	var xf := Transform3D(look, eye + look * Vector3(0.0, 0.0, _boom))
	if shake > 0.0 and Comfort.shake() > 0.0:
		xf.basis = xf.basis * Basis.from_euler(Comfort.shake_angles(_shake_t, shake) * Comfort.shake())
	cam.global_transform = xf
	hide_near_bodies(xf.origin)
	var target_fov := _fov + ((((6.0 if sprinting else 0.0) + hop * 1.2) if not third_now else 0.0) + (10.0 if noclip and velocity.length() > 20.0 else 0.0)) * Comfort.fov_kick()
	cam.fov = lerpf(cam.fov, target_fov, minf(dt * 8.0, 1.0))
	avatar.visible = (third_now and _boom >= AVATAR_MIN_BOOM) or _disguise != ""   # not while the lens is still inside the head: dying must not start with the back of a head filling the view
	var me := Game.me()
	_look_t -= dt
	if _prewarm_t > 0.0:
		_prewarm_t -= dt
		if _prewarm_t <= 0.0 and me != null and avatar.look_key == "": avatar.set_view(WardrobeHub.view(me.id), 0)
	if me != null and avatar.visible and (_look_t <= 0.0 or avatar.look_key == ""):
		_look_t = 0.3
		avatar.set_view(WardrobeHub.view(me.id), 0)
	if avatar.visible:
		var flags := body_flags()
		avatar.set_held(_held_kind())
		avatar.carry_load = BodyLoad.carry(pm.world, flags); avatar.steer_input = BodyLoad.steer(pm.world, avatar, flags)   # the hands carry and steer as on another player's body
		avatar.global_position = pos
		if flags & PMsg.F_SEATED != 0 and Game.world != null and Game.world.vehicles != null: avatar.seat_drop = Game.world.vehicles.seat_drop_of(Net.my_id())
		avatar.update_motion(dt, Vector3(0.0, climb.vy, 0.0) if flags & PMsg.F_CLIMB != 0 else velocity, _seat_yaw if seat != null else yaw, pitch, flags)

## While the body rides something that is posed every drawn frame (a lift or a truck bed it stands on, the seat of a car) it is drawn on that
## thing's pose of this frame, not between two physics poses, which would trail it by up to a step. The offset eases in and out, so stepping
## on, jumping off or sitting down never makes the view jump.
func _ride_offset(pos: Vector3, dt: float) -> Vector3:
	var target: Variant = null
	if seat != null and is_instance_valid(seat) and seat.is_inside_tree() and pm.world.vehicles != null:
		var at := pm.world.vehicles.seat_transform(seat, pm.world.vehicles.my_seat()).origin
		target = seat.shown_xf() * (seat.global_transform.affine_inverse() * at)   # on the picture of the seat's prop (the host's bodies are drawn interpolated)
	elif alive and ride.prop != null and not noclip:
		target = ride.draw_pos(Engine.get_physics_interpolation_fraction())
	if target != null:
		var d: Vector3 = (target as Vector3) - pos
		_ride_off = _ride_off.lerp(d, minf(dt * 30.0, 1.0)) if d.length() < 2.0 else Vector3.ZERO
	elif _ride_off != Vector3.ZERO:
		_ride_off *= exp(-dt * 14.0)
		if _ride_off.length_squared() < 1.0e-6: _ride_off = Vector3.ZERO
	return _ride_off

## Other bodies are not drawn while the camera is inside or right next to them: players pass through each other (Slipstream runners all
## start on one pad), and the first picture of a run must not be somebody's hair. Also used by the free spectator camera.
func hide_near_bodies(from: Vector3) -> void:
	if pm == null: return
	for r: RemotePlayer in pm._remotes.values():
		if r.avatar == null or not r.visible: continue
		var d := from - r.global_position
		var near := Vector2(d.x, d.z).length() < NEAR_BODY and d.y > -0.4 and d.y < 2.2
		if near == r.avatar.visible: r.avatar.visible = not near

## The black veil: `a` now, easing to `to`. Respawn starts it dark and lets it lift; death dims the world a little. Reduced motion makes it a short plain fade.
func _veil(a: float, to: float) -> void:
	if Net.is_dedicated(): return
	if _fade == null:
		var layer := CanvasLayer.new(); layer.layer = 5   # under the interface (8 and up), over the world
		_fade = ColorRect.new(); _fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE; _fade.color = Color(0.02, 0.02, 0.03, 0.0)
		layer.add_child(_fade); add_child(layer)
	_fade_a = a; _fade_to = to
	_fade.color.a = a

func _fade_step(dt: float) -> void:
	if _fade == null: return
	if _fade_to > 0.0 and _fade_a >= _fade_to:   # the death dim is held for a moment, then lets go (a spectator gets a clear view)
		_fade_hold -= dt
		if _fade_hold <= 0.0: _fade_to = 0.0
	var calm := Comfort.reduced_motion()
	var rate := 0.35 if _fade_to > _fade_a else (0.6 + _fade_a * 1.8) * (2.0 if calm else 1.0)   # lifting: about 0.7 s from 0.9
	_fade_a = move_toward(_fade_a, _fade_to, dt * rate)
	_fade.color.a = _fade_a

func apply_impulse(v: Vector3) -> void:
	velocity += v
	if v.y > 0.5: _coyote = 0.0
