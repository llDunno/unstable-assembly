class_name Carry
extends Node
## Carrying small props by hand and turning what the physgun holds (docs/DEPTH.md items 246 and 247).
## Hold E on a prop up to 20 kg with any item out: it floats in front of you; release E to put it down (onto a container: into
## it), LMB throws it at 8 m/s. Hold R while the physgun holds a prop and move the mouse to turn it, Shift snaps to 45 degrees.
## Server: validation and the holding force. Client: the hold timer, the throw button and the mouse while turning.
const TURN_RATE := 30.0        ## client messages per second while turning
const TURN_GAIN := 11.0
const TURN_MAX := 14.0
const SNAP := PI / 4.0

class Hold extends RefCounted:
	var pid := 0
	var dist := 1.0

class Turn extends RefCounted:
	var target := Basis.IDENTITY
	var snap := false
	var live := true
	var settle := 0.5

var verbs: UseVerbs
var world: World
var held := {}              ## server: peer -> Hold
var _turn := {}             ## server: peer -> Turn
# client
var carrying := 0           ## prop id the local player carries (from the server)
var hold_progress := 0.0    ## 0..1 while E is held on something carryable
var _hold_pid := 0
var _hold_t := 0.0
var _hold_need := 0.0
var _tap_pending := false
var _e_down := false
var _after_throw := false
var _turn_acc := Vector2.ZERO
var _turn_t := 0.0
var _turn_tick := 0.0           ## radians turned since the last ratchet tick
var _turning := false

func _ready() -> void:
	verbs = get_parent() as UseVerbs
	world = verbs.world

# ===== server ====================================================================================

func carried_by(peer: int) -> int:
	var h: Hold = held.get(peer)
	return h.pid if h != null else 0

## Server: peer starts carrying `prop`. Returns "" or the reason it did not.
func start(p: PlayerInfo, prop: Prop) -> String:
	if not world.mode.can_use_verb(p, "carry", prop): return "Not in this mode"
	var why := why_not(p, prop)
	if why != "": return why
	release(p.id)
	world.tools.release(p.id)
	var h := Hold.new()
	h.pid = prop.pid
	h.dist = 1.0 + prop.radius() * 0.6
	var sp := world.players.server_player(p.id)
	if sp != null: prop.add_collision_exception_with(sp.proxy)
	held[p.id] = h
	prop.held_by = p.id; prop.held_kind = "hand"; prop.last_toucher = p.id; prop.sleeping = false
	Net.broadcast(PropNet.HELD, [prop.pid, p.id, Vector3.ZERO, "hand"])
	Net.send(p.id, UseVerbs.CARRY_STATE, [prop.pid])
	return ""

## The reason `prop` cannot be carried by `p`, "" when it can. Used by the server and the prompt (clients know the same facts).
func why_not(p: PlayerInfo, prop: Prop) -> String:
	if prop.def.get("vehicle", false) or prop.def.get("gadget", "") != "": return "Too big"
	if prop.mass > UseData.carry("max_mass") or maxf(prop.size.x, maxf(prop.size.y, prop.size.z)) > UseData.carry("max_size"): return "Too heavy"
	if not world.mode.can_use_tool(p, "physgun", prop): return "Not in this mode"   # a mode without tools has no hands either
	if prop.user_frozen: return "It is fixed in place"
	if prop.held_by != 0 and prop.held_by != p.id: return "Someone is holding it"
	if not world.props.may_modify(p, prop) and not UseKeys.is_key(prop.def_id): return "Not yours"   # a key may be passed on
	return ""

## Server: put it down gently, or throw it along the look direction.
func release(peer: int, throw := false) -> void:
	var h: Hold = held.get(peer)
	if h == null: return
	held.erase(peer)
	Net.send(peer, UseVerbs.CARRY_STATE, [0])
	var prop := world.props.get_prop(h.pid)
	if prop == null or not is_instance_valid(prop): return
	var sp0 := world.players.server_player(peer)
	if sp0 != null: prop.remove_collision_exception_with(sp0.proxy)
	prop.held_by = 0; prop.held_kind = ""; prop.impact_grace = 0.5
	Net.broadcast(PropNet.HELD, [h.pid, 0, Vector3.ZERO, ""])
	var p: PlayerInfo = Game.players.get(peer)
	prop.sleeping = false
	if throw and p != null:
		var sp := world.players.server_player(peer)
		var inherit := sp.vel * 0.5 if sp != null else Vector3.ZERO
		prop.linear_velocity = world.players.look(p) * UseData.carry("throw") + inherit
		prop.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
		prop.last_toucher = peer
		world.props.fx("punt", prop.global_position)
	else:
		prop.linear_velocity *= 0.3

## Server: E released. Dropped onto a container in reach, the prop goes inside; anywhere else it lands.
func drop(p: PlayerInfo) -> void:
	var h: Hold = held.get(p.id)
	if h == null: return
	var prop := world.props.get_prop(h.pid)
	if prop != null:
		var sp := world.players.server_player(p.id)
		var ex: Array[RID] = [prop.get_rid()]
		if sp != null: ex.append(sp.proxy.get_rid())
		var hit := world.aim(world.players.eye(p), world.players.look(p), UseData.reach() + 1.0, Layers.WORLD | Layers.PROPS, ex)
		if hit.get("kind", "") == "prop":
			var box := world.props.get_prop(int(hit.ref))
			if box != null and UseKeys.is_key(prop.def_id) and verbs.key_turn(p, prop, box):
				release(p.id); return
			if box != null and UseData.container(box.def_id) != "" and verbs.can_open(p, box):
				var why := boxes_put(p, box, prop)
				if why == "": return
				Net.send(p.id, UseVerbs.MSG, [why, 1])
	release(p.id)

func boxes_put(p: PlayerInfo, box: Prop, item: Prop) -> String:
	return verbs.boxes.put(p, box, item)

## Server: a prop is going away.
func forget(pid: int) -> void:
	for peer: int in held.keys():
		if (held[peer] as Hold).pid == pid:
			held.erase(peer); Net.send(peer, UseVerbs.CARRY_STATE, [0])

func player_left(peer: int) -> void:
	release(peer); _turn.erase(peer)

## Server: a TURN message. bits: 1 = R is down, 2 = Shift is down.
func sv_turn(p: PlayerInfo, d: Array) -> void:
	var peer := p.id
	var live: bool = int(d[2]) & 1 != 0
	var snap: bool = int(d[2]) & 2 != 0
	var hold: ToolServer.Hold = world.tools.held.get(peer)
	if hold == null or hold.kind != "physgun":
		_turn.erase(peer); return
	var prop := world.props.get_prop(hold.pid)
	if prop == null: _turn.erase(peer); return
	var t: Turn = _turn.get(peer)
	if t == null:
		if not live: return
		t = Turn.new(); t.target = prop.global_transform.basis.orthonormalized(); _turn[peer] = t
	t.live = live; t.snap = snap; t.settle = 0.5
	var yaw: float = clampf(d[0], -0.6, 0.6); var pitch: float = clampf(d[1], -0.6, 0.6)
	var right := Basis(Vector3.UP, p.yaw) * Vector3.RIGHT
	t.target = (Basis(right, pitch) * Basis(Vector3.UP, yaw) * t.target).orthonormalized()

static func snapped_basis(b: Basis) -> Basis:
	var e := b.get_euler()
	return Basis.from_euler(Vector3(snappedf(e.x, SNAP), snappedf(e.y, SNAP), snappedf(e.z, SNAP)))

func _physics_process(dt: float) -> void:
	if Net.is_server(): _server_step(dt)
	if not Net.is_dedicated(): _client_step(dt)

func _server_step(dt: float) -> void:
	for peer: int in held.keys():
		var h: Hold = held[peer]
		var p: PlayerInfo = Game.players.get(peer)
		var prop := world.props.get_prop(h.pid)
		if p == null or not p.alive or p.vehicle != 0 or prop == null or prop.held_by != peer:
			release(peer); continue
		var eye := world.players.eye(p)
		if eye.distance_to(prop.global_position) > UseData.carry("reach") + prop.radius() + 1.2:
			release(peer); continue
		var right := Basis(Vector3.UP, p.yaw) * Vector3.RIGHT
		var target := eye + world.players.look(p) * h.dist + right * 0.34 + Vector3.DOWN * 0.5   # held low on the right, clear of the crosshair
		var v := (target - prop.global_position) * UseData.carry("gain")
		prop.linear_velocity = v.limit_length(20.0)
		prop.angular_velocity *= 0.85
		prop.sleeping = false
	for peer: int in _turn.keys():
		var t: Turn = _turn[peer]
		var hold: ToolServer.Hold = world.tools.held.get(peer)
		var prop: Prop = world.props.get_prop(hold.pid) if hold != null else null
		if prop == null: _turn.erase(peer); continue
		if not t.live:
			t.settle -= dt
			if t.settle <= 0.0: _turn.erase(peer); continue
		var want := snapped_basis(t.target) if t.snap else t.target
		var q := (want * prop.global_transform.basis.orthonormalized().inverse()).get_rotation_quaternion()
		var ang := q.get_angle()
		if ang > PI: ang -= TAU
		var w := q.get_axis() * ang * TURN_GAIN if q.length() > 0.5 else Vector3.ZERO
		prop.angular_velocity = w.limit_length(TURN_MAX)

# ===== client ====================================================================================

## True while the local player carries something or a throw is still being released: weapons stay quiet.
func active() -> bool:
	return carrying != 0 or _after_throw

## The turning mode of the physgun: R is held while the physgun holds a prop.
func is_turning() -> bool: return _turning

## LocalController calls this with every mouse movement; true = it was used for turning, the camera stays.
func consume_look(rel: Vector2) -> bool:
	if not _turning: return false
	var k := float(Config.setting("sensitivity", 0.25)) * 0.6 * PI / 180.0 * 1.5
	_turn_acc += Vector2(-rel.x * k, -rel.y * k * (-1.0 if Config.setting("invert_y", false) else 1.0))
	_turn_tick += (absf(rel.x) + absf(rel.y)) * k
	if _turn_tick > 0.26: _turn_tick = 0.0; Sfx.play("rotate", null, -4.0, 1.1)   # a tick about every 15 degrees of turning
	return true

## Client: E went down. `hold_pid` is a carryable prop under the crosshair (0 when none), `tap` whether E also has a tap verb there.
func e_down(hold_pid: int, tap: bool) -> void:
	_e_down = true; _hold_pid = hold_pid; _hold_t = 0.0; _tap_pending = tap; hold_progress = 0.0
	_hold_need = UseData.carry("hold_time")

## Client: E went up. Returns true when a pending tap should now be sent.
func e_up() -> bool:
	_e_down = false; hold_progress = 0.0
	var tap := _tap_pending
	_tap_pending = false; _hold_pid = 0
	if carrying != 0:
		Net.to_server(UseVerbs.CARRY_DROP)
		return false
	return tap

func _client_step(dt: float) -> void:
	var live := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Game.world == world
	if _e_down and _hold_pid != 0 and carrying == 0:
		_hold_t += dt
		hold_progress = clampf(_hold_t / _hold_need, 0.0, 1.0)
		if _hold_t >= _hold_need:
			Net.to_server(UseVerbs.CARRY_REQ, [_hold_pid])
			_hold_pid = 0; _tap_pending = false; hold_progress = 0.0
	if carrying != 0 and live and Input.is_action_just_pressed("primary"):
		Net.to_server(UseVerbs.CARRY_THROW)
		_after_throw = true
	if _after_throw and carrying == 0 and not Input.is_action_pressed("primary"): _after_throw = false
	# physgun turning
	var item := Game.item()
	var want := live and item == "tool:physgun" and world.tools.local_hold != 0 and carrying == 0 and Input.is_action_pressed("reload")
	if want != _turning:
		_turning = want
		if not want: _flush_turn(2 if Input.is_action_pressed("sprint") else 0)
	if _turning:
		_turn_t += dt
		if _turn_t >= 1.0 / TURN_RATE:
			_turn_t = 0.0
			_flush_turn(1 | (2 if Input.is_action_pressed("sprint") else 0))

func _flush_turn(bits: int) -> void:
	Net.to_server(UseVerbs.TURN, [_turn_acc.x, _turn_acc.y, bits])
	_turn_acc = Vector2.ZERO
