class_name ArcadeHub
extends Node
## OWNER P3. Everything the arcade layer needs from a World, as a child of the LogicManager (`world.logic.arcade`).
## Server: the picture of every pixel screen (a chip draws into it through the gfx functions of ArcadeApi), sent to the
## clients ten times a second as the runs of pixels that changed; the control seats, which turn a seated player's keys into
## outputs a chip can read. Client: the pictures, the seat input sender and the screen views.
## Messages 510-512. Every server message carries world.session, so a late one never lands in the next world.
const PX_FULL := 510     ## S->C [session, pid, width, height, nibbles]
const PX_DELTA := 511    ## S->C [session, pid, runs]
const SEAT_IN := 512     ## C->S [x, y, buttons, look yaw, look pitch] while seated on a control seat (bit 1 jump, 2 fire, 4 alt, 8 boost, 16 brake; the look is in degrees from the seat's front)
const HZ := 10.0
const MAX_SCREENS := 24          ## screens that may be driven in one world; more stay on the idle card
const BYTES_PER_TICK := 6000     ## picture bytes sent per tenth of a second, over all screens
const CPU_US := 1500             ## microseconds a flush may use before it leaves the rest of the screens to the next tenth of a second
const SYNC_PER_TICK := 3         ## pictures sent to a joining player per tenth of a second
const SEAT_HOLD := 0.6           ## seconds without input before a seat's keys read as released

signal screen_changed(pid: int)  ## a picture changed (server: after the send; client: after a packet)

class Screen extends RefCounted:
	var buf: PixelBuffer
	var sent := PackedByteArray()      ## what the clients show
	var live := true
	var owner := 0
	var kind := ""

var world: World
var lm: LogicManager
var screens := {}                    ## pid -> Screen (server) ; pid -> PixelBuffer lives in `pics` on a remote client
var pics := {}                       ## client: pid -> PixelBuffer
var seat_pids: Array[int] = []       ## server: control seats
var bytes_sent := 0                  ## server: total picture bytes broadcast (tests and the net overlay read it)
var _acc := 0.0
var _cursor := 0
var _seat := {}                      ## pid -> {peer, last}
var _sync := {}                      ## peer -> Array of pids still to send
var _sv := false
var _views := {}
var _my_in: Array = []
var _my_axis := Vector2.ZERO   ## the keys eased into a stick: a key takes 0.2 s to go from 0 to 1, so wired wheels do not lurch
var _in_t := 0.0
var _in_t_sent_dt := 0.033
var _in_sent := -9.0

func setup(manager: LogicManager) -> void:
	lm = manager; world = manager.world
	_sv = Net.is_server()
	Net.on_server(SEAT_IN, _sv_seat_in, [Proto.F, Proto.F, Proto.I, Proto.F, Proto.F], 40.0)
	Net.on_client(PX_FULL, _cl_full)
	Net.on_client(PX_DELTA, _cl_delta)
	world.props.prop_added.connect(_prop_added)
	world.props.prop_removed.connect(_prop_removed)
	for p: Prop in world.props.props.values(): _prop_added(p)

func _kind(p: Prop) -> String: return str(p.def.get("gadget", ""))

func _prop_added(p: Prop) -> void:
	var k := _kind(p)
	if ArcadeKinds.is_screen(k):
		if _sv:
			var s := Screen.new()
			var sz := ArcadeKinds.size_of(k)
			s.buf = PixelBuffer.new(sz.x, sz.y); s.kind = k; s.owner = p.owner_peer
			s.live = live_count() < MAX_SCREENS
			screens[p.pid] = s
			if not s.live and p.owner_peer > 0: world.ping.notify(p.owner_peer, "Only %d pixel screens work at once in this world; this one stays dark." % MAX_SCREENS)
		if Net.is_client() and not Net.is_dedicated():
			var v := ArcadeScreenView.new(); v.name = "ArcadeScreen"
			p.add_child(v); v.setup(self, p, k); _views[p.pid] = v
	elif k == ArcadeKinds.SEAT and _sv:
		seat_pids.append(p.pid)

func live_count() -> int:
	var n := 0
	for s: Screen in screens.values(): if s.live: n += 1
	return n

## A dark screen comes up as soon as there is room (oldest first), and its owner is told.
func _promote_dark() -> void:
	for pid: int in screens:
		if live_count() >= MAX_SCREENS: return
		var s: Screen = screens[pid]
		if s.live: continue
		s.live = true; s.buf.dirty = true
		if s.owner > 0 and world.ping != null: world.ping.notify(s.owner, "There is room again: one of your pixel screens works now.")

func _prop_removed(p: Prop) -> void:
	var was_live: bool = screens.has(p.pid) and (screens[p.pid] as Screen).live
	screens.erase(p.pid); pics.erase(p.pid); _views.erase(p.pid); seat_pids.erase(p.pid); _seat.erase(p.pid)
	for peer in _sync: _sync[peer].erase(p.pid)
	if _sv and was_live: _promote_dark()

## The picture of a screen on this peer (the server's own, or the copy a client holds); null when unknown.
func picture(pid: int) -> PixelBuffer:
	if _sv:
		var s: Screen = screens.get(pid)
		return s.buf if s != null else null
	return pics.get(pid)

## Server: the buffer a chip draws into (null while the screen is dark because the world has too many).
func canvas(pid: int) -> PixelBuffer:
	var s: Screen = screens.get(pid)
	return s.buf if s != null and s.live else null

## Server: the pixel screens a chip is wired to, in the order the wires were made.
func screens_of(chip_pid: int) -> Array[int]:
	var out: Array[int] = []
	for w: Array in lm._out_wires.get(chip_pid, []):
		if screens.has(w[2]) and str(w[3]) == "Link" and w[2] not in out: out.append(w[2])
	return out

# --- server: pictures ---------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if not _sv: return
	_acc += dt
	if _acc < 1.0 / HZ: return
	_acc = 0.0
	_flush()
	_sync_step()
	_poll_seats()

func _flush() -> void:
	var pids := screens.keys()
	if pids.is_empty(): return
	var budget := BYTES_PER_TICK
	var deadline := Time.get_ticks_usec() + CPU_US
	var n := pids.size()
	for i in n:
		var pid: int = pids[(i + _cursor) % n]
		var s: Screen = screens[pid]
		if not s.buf.dirty or not s.live: continue
		if i > 0 and Time.get_ticks_usec() > deadline: _cursor = (i + _cursor) % n; return   # the rest next tick
		var packet := PackedByteArray()
		var have := s.sent.size() == s.buf.px.size()
		if have: packet = s.buf.delta_from(s.sent)
		var full_size := (s.buf.px.size() + 1) / 2
		var use_full := not have or packet.size() > full_size * 6 / 10
		if not use_full and packet.is_empty():
			s.buf.dirty = false; continue
		var cost := full_size if use_full else packet.size()
		if cost > budget and i > 0: _cursor = (i + _cursor) % n; return
		budget -= cost
		bytes_sent += cost
		if use_full: Net.broadcast(PX_FULL, [world.session, pid, s.buf.w, s.buf.h, s.buf.pack_full()])
		else: Net.broadcast(PX_DELTA, [world.session, pid, packet])
		s.sent = s.buf.px.duplicate(); s.buf.dirty = false
		screen_changed.emit(pid)
	_cursor = 0

## A joining player gets what the others see, a few pictures at a time.
func sync_to(peer: int) -> void:
	if not _sv: return
	var list: Array = []
	for pid: int in screens: if (screens[pid] as Screen).sent.size() > 0: list.append(pid)
	_sync[peer] = list

func _sync_step() -> void:
	for peer: int in _sync.keys():
		var list: Array = _sync[peer]
		var n := 0
		while n < SYNC_PER_TICK and not list.is_empty():
			var pid: int = list.pop_front()
			var s: Screen = screens.get(pid)
			if s == null: continue
			var tmp := PixelBuffer.new(s.buf.w, s.buf.h); tmp.px = s.sent.duplicate()
			Net.send(peer, PX_FULL, [world.session, pid, tmp.w, tmp.h, tmp.pack_full()])
			n += 1
		if list.is_empty(): _sync.erase(peer)

func player_left(peer: int) -> void:
	_sync.erase(peer)

# --- server: control seats ------------------------------------------------------------------------
func _poll_seats() -> void:
	var now := lm.clock
	for pid in seat_pids:
		var g: Gadget = lm.gadgets.get(pid)
		var prop := world.props.get_prop(pid)
		if g == null or prop == null: continue
		var peer := world.vehicles.occupant(prop, 0)
		var st: Dictionary = _seat.get(pid, {"peer": 0, "last": 0.0})
		if peer != int(st.peer):
			st = {"peer": peer, "last": now}; _seat[pid] = st
			_zero_seat(g)
			lm.set_out(g, "Seated", 1.0 if peer != 0 else 0.0)
			var pl: PlayerInfo = Game.players.get(peer)
			lm.set_out(g, "Player", pl.name if pl != null else "")
			if pl != null: world.ping.notify(peer, "Control seat: WASD or arrows move, Space jumps, mouse buttons fire. E leaves.")
		elif peer != 0 and now - float(st.last) > SEAT_HOLD:
			_zero_seat(g)

func _zero_seat(g: Gadget) -> void:
	for k in ["X", "Y", "Jump", "Fire", "Alt", "Boost", "Brake", "Yaw", "Pitch"]: lm.set_out(g, k, 0.0)

func _sv_seat_in(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or p.vehicle == 0 or p.vehicle not in seat_pids: return
	var g: Gadget = lm.gadgets.get(p.vehicle)
	if g == null: return
	var st: Dictionary = _seat.get(p.vehicle, {})
	if int(st.get("peer", 0)) != peer: return     # the poll has not noticed the sitter yet
	st["last"] = lm.clock
	var bits: int = d[2]
	lm.set_out(g, "X", snappedf(clampf(d[0], -1.0, 1.0), 0.01))
	lm.set_out(g, "Y", snappedf(clampf(d[1], -1.0, 1.0), 0.01))
	lm.set_out(g, "Jump", 1.0 if bits & 1 != 0 else 0.0)
	lm.set_out(g, "Fire", 1.0 if bits & 2 != 0 else 0.0)
	lm.set_out(g, "Alt", 1.0 if bits & 4 != 0 else 0.0)
	lm.set_out(g, "Boost", 1.0 if bits & 8 != 0 else 0.0)
	lm.set_out(g, "Brake", 1.0 if bits & 16 != 0 else 0.0)
	lm.set_out(g, "Yaw", snappedf(clampf(wrapf(d[3], -180.0, 180.0), -180.0, 180.0), 0.5))
	lm.set_out(g, "Pitch", snappedf(clampf(d[4], -89.0, 89.0), 0.5))

# --- client ------------------------------------------------------------------------------------------------
func _cl_full(d: Array) -> void:
	if Net.is_server() or d[0] != world.session: return
	var w := clampi(int(d[2]), 1, 128); var h := clampi(int(d[3]), 1, 128)
	var b: PixelBuffer = pics.get(d[1])
	if b == null or b.w != w or b.h != h: b = PixelBuffer.new(w, h); pics[d[1]] = b
	if b.load_full(d[4]): screen_changed.emit(d[1])

func _cl_delta(d: Array) -> void:
	if Net.is_server() or d[0] != world.session: return
	var b: PixelBuffer = pics.get(d[1])
	if b != null and b.apply_delta(d[2]): screen_changed.emit(d[1])

func _process(dt: float) -> void:
	if world == null or not Net.is_client() or Net.is_dedicated(): return
	var pid := world.vehicles.my_pid()
	var prop := world.props.get_prop(pid) if pid != 0 else null
	if prop == null or _kind(prop) != ArcadeKinds.SEAT: return
	_in_t += dt
	if _in_t < 1.0 / 30.0: return
	_in_t_sent_dt = _in_t
	_in_t = 0.0
	var live := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var want := Vector2(Input.get_axis("left", "right"), Input.get_axis("back", "forward")) if live else Vector2.ZERO
	# Easing only helps wheels: a seat that is not part of a machine (an arcade cabinet) sends the raw keys, so a game reads them without lag.
	if world.constraints != null and world.constraints._adj.get(pid, []).is_empty(): _my_axis = want
	else: _my_axis = _my_axis.move_toward(want, 5.0 * _in_t_sent_dt)
	var x := snappedf(_my_axis.x, 0.01)
	var y := snappedf(_my_axis.y, 0.01)
	var bits := 0
	if live and Input.is_action_pressed("jump"): bits |= 1
	if live and Input.is_action_pressed("primary"): bits |= 2
	if live and Input.is_action_pressed("secondary"): bits |= 4
	if live and Input.is_action_pressed("sprint"): bits |= 8
	if live and Input.is_action_pressed("crouch"): bits |= 16
	var look := _look_of(prop)
	var now := Time.get_ticks_msec() / 1000.0
	var sig: Array = [x, y, bits, snappedf(look.x, 0.5), snappedf(look.y, 0.5)]
	if sig == _my_in and now - _in_sent < 0.25: return
	_my_in = sig; _in_sent = now
	Net.to_server(SEAT_IN, sig, Proto.CH_INPUT)

## Where the driver looks, in degrees from the seat's front (yaw: positive to the right) and above the horizon (pitch).
func _look_of(prop: Prop) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return Vector2.ZERO
	var f := -cam.global_basis.z
	var front := -world.vehicles.seat_transform(prop, world.vehicles.my_seat()).basis.z
	var flat := Vector3(f.x, 0.0, f.z)
	var yaw := 0.0
	if flat.length() > 0.01: yaw = -rad_to_deg(Vector3(front.x, 0.0, front.z).signed_angle_to(flat, Vector3.UP))
	return Vector2(yaw, rad_to_deg(asin(clampf(f.y, -1.0, 1.0))))
