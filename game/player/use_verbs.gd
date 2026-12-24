class_name UseVerbs
extends Node
## World member `world.verbs`. What E does on the thing under the crosshair: sit, open, eat, swing, toggle, carry, lock
## (docs/DEPTH.md items 202, 234-239, 246-248, 279). A verb is data on the prop (data/use.json, seats in Seats, state rows in
## data/states.json); the server resolves the aimed prop to its verbs, checks reach, ownership, locks and the mode, and does
## the first one. Clients resolve the same list from replicated state to print the crosshair prompt (ui/use_prompt.gd).
## Message ids 340-359 (DepthMsg).
##
## E order on the server (PlayerManager._sv_use): leave the vehicle you sit in, logic gadgets (`world.logic.on_use`), verbs
## (`on_use` here), enter a vehicle or seat (`world.vehicles.enter`), the mode (`world.mode.on_use`).
const STATE := 340        ## S->C [pid, bits]: LOCKED, OPEN (door or window), VIEWED (somebody looks inside)
const OCC := 341          ## S->C [pid, [peer per seat]]: who sits where
const MSG := 342          ## S->C [text, kind]: kind 0 plain, 1 refused, 2 good
const DOOR := 343         ## S->C [pid, angle, closed transform, moving, start/stop event]
const CONT_VIEW := 344    ## S->C [pid, label, stacks, used volume, capacity, max stacks, mass, locked]
const CONT_CLOSE := 345   ## S->C [pid]
const CONT_TAKE := 346    ## C->S [pid, stack index, count]
const CONT_STORE := 347   ## C->S [pid, prop pid]
const CONT_END := 348     ## C->S [pid]: the panel closed
const CARRY_REQ := 349    ## C->S [pid]: hold E on a prop
const CARRY_DROP := 350   ## C->S []: E released
const CARRY_THROW := 351  ## C->S []: LMB while carrying
const TURN := 352         ## C->S [yaw delta, pitch delta, bits]: hold R with the physgun; bit 1 = R down, bit 2 = Shift
const CARRY_STATE := 353  ## S->C [pid or 0]: what you carry
const LOCKED := 1
const OPEN := 2
const VIEWED := 4
const OCC_EVERY := 0.2

var world: World
var doors: UseDoors
var boxes: UseContainers
var carry: Carry
var dig: Dig
var text: PropText
var prompt: UsePrompt                 ## client
var panel: ContainerPanel             ## client
var st := {}                          ## pid -> bits (server writes, clients mirror)
var occ_cl := {}                      ## client: pid -> Array of peers per seat
var _occ_sent := {}                   ## server: pid -> Array last sent
var _occ_t := 0.0
var _swim: Swim.SwimFx
var _pending_owner := {}              ## server: pid -> uid of the player who owned a loaded door or container

## Called once per World after every manager exists.
func setup(w: World) -> void:
	world = w
	Seats.install()
	doors = UseDoors.new(self)
	boxes = UseContainers.new(self)
	dig = Dig.new(); dig.setup(w)
	if text != null: text.queue_free()
	text = PropText.new(); text.name = "Text"; add_child(text); text.setup(w)
	if carry != null: carry.queue_free()
	carry = Carry.new(); carry.name = "Carry"; add_child(carry)
	Net.on_server(CONT_TAKE, _sv_take, [Proto.I, Proto.I, Proto.I], 14.0)
	Net.on_server(CONT_STORE, _sv_store, [Proto.I, Proto.I], 14.0)
	Net.on_server(CONT_END, _sv_end, [Proto.I], 10.0)
	Net.on_server(CARRY_REQ, _sv_carry, [Proto.I], 5.0)
	Net.on_server(CARRY_DROP, _sv_drop, [], 8.0)
	Net.on_server(CARRY_THROW, _sv_throw, [], 5.0)
	Net.on_server(TURN, _sv_turn, [Proto.F, Proto.F, Proto.I], 45.0)
	Net.on_client(STATE, _cl_state)
	Net.on_client(OCC, func(d: Array): occ_cl[d[0]] = d[1])
	Net.on_client(MSG, _cl_msg)
	Net.on_client(DOOR, func(d: Array): doors.client_apply(d))
	Net.on_client(CONT_VIEW, _cl_view)
	Net.on_client(CONT_CLOSE, func(d: Array): if panel != null and panel.pid == d[0]: panel.force_close())
	Net.on_client(CARRY_STATE, func(d: Array): carry.carrying = d[0])
	w.props.prop_removed.connect(_on_prop_removed)
	if not Net.is_dedicated():
		prompt = UsePrompt.new(); prompt.verbs = self; prompt.world = w; prompt.name = "Prompt"; add_child(prompt)
		panel = ContainerPanel.new(); panel.world = w; panel.name = "Panel"; add_child(panel)
		_swim = Swim.SwimFx.new(); _swim.world = w; _swim.name = "SwimFx"; add_child(_swim)

# ===== resolving the verbs of a prop (server and client) =====================================

## The verbs of `prop` for player `me`, best first. Each: {verb, label, noun, dim, why, hold}. `dist` is how far the
## crosshair point is from the eye. A dim verb is shown greyed with the reason and refuses when used.
func verbs_of(prop: Prop, me: PlayerInfo, dist: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if prop == null or me == null or prop.held_by != 0 and prop.held_by != me.id: return out
	var id := prop.def_id
	var bits: int = st.get(prop.pid, 0)
	var noun := str(prop.def.get("name", ""))
	var reach := UseData.reach()
	var cl := UseData.container(id)
	if cl != "" and dist <= UseData.cont_num("reach"):
		var v := {"verb": "open", "label": "Open", "noun": noun, "dim": false, "why": "", "hold": false}
		if bits & LOCKED != 0 and not owns(me, prop): v.dim = true; v.why = UseKeys.locked_text(prop)
		elif bits & VIEWED != 0 and not _viewing_me(prop, me): v.dim = true; v.why = "Someone is using it"
		out.append(v)
	if UseData.is_door(id) and dist <= reach:
		var v := {"verb": "door", "label": "Close" if bits & OPEN != 0 else "Open", "noun": noun, "dim": false, "why": "", "hold": false}
		if bits & LOCKED != 0 and not owns(me, prop): v.dim = true; v.why = UseKeys.locked_text(prop)
		out.append(v)
	var row := PropState.next(id, "use")
	if PropMatter.usable(id) and dist <= reach and food_heal(id) == UseData.NOT_FOOD:
		var v := {"verb": "toggle", "label": UseData.toggle_label(id, row.to) if not row.is_empty() else _switch_label(prop), "noun": noun, "dim": false, "why": "", "hold": false}
		if not world.props.may_modify(me, prop): v.dim = true; v.why = "Not yours"
		out.append(v)
	if food_heal(id) != UseData.NOT_FOOD and dist <= reach:
		var heal := food_heal(id)
		var v := {"verb": "eat", "label": "Eat", "noun": "%s   %s%d HP" % [noun, "+" if heal >= 0 else "", heal], "dim": false, "why": "", "hold": false}
		if not world.props.may_modify(me, prop): v.dim = true; v.why = "Not yours"
		out.append(v)
	var seats := Seats.count_of(id)
	if seats > 0 and dist <= (5.6 if prop.def.get("vehicle", false) else UseData.num("seat_reach", 4.2)):
		var free := false
		for i in seats: if not seat_taken(prop, i): free = true
		var label := "Sit"
		if prop.def.get("vehicle", false): label = "Drive" if not seat_taken(prop, 0) else "Ride"
		var v := {"verb": "sit", "label": label, "noun": noun, "dim": not free, "why": "Seat taken" if seats == 1 else "Full", "hold": false}
		out.append(v)
	if PropText.kind_of(id) != "" and dist <= PropText.REACH:
		var writes := world.props.may_modify(me, prop)
		out.append({"verb": "write", "label": "Write" if writes else "Read", "noun": noun, "dim": false, "why": "", "hold": false})
	if dist <= UseData.carry("reach") and carry.why_not(me, prop) == "" and seats <= 1:
		out.append({"verb": "carry", "label": "Carry", "noun": noun, "dim": false, "why": "", "hold": true})
	var allowed: Array[Dictionary] = []
	for v in out: if world.mode.can_use_verb(me, v.verb, prop): allowed.append(v)   # a mode may forbid verbs
	return allowed

func food_heal(id: String) -> int:
	return UseData.food(id)

func seat_taken(prop: Prop, seat: int) -> bool:
	if Net.is_server(): return world.vehicles.occupant(prop, seat) != 0
	var o: Array = occ_cl.get(prop.pid, [])
	return seat < o.size() and int(o[seat]) != 0

func _viewing_me(prop: Prop, me: PlayerInfo) -> bool:
	return boxes.viewer.get(prop.pid, 0) == me.id if Net.is_server() else false

## True when `p` may lock and unlock `prop`: the owner or an admin; anybody may lock a thing nobody owns (it becomes theirs).
func owns(p: PlayerInfo, prop: Prop) -> bool:
	return prop.owner_peer == p.id or p.admin or (prop.owner_peer == 0 and st.get(prop.pid, 0) & LOCKED == 0)

func lockable(prop: Prop) -> bool:
	return UseData.is_door(prop.def_id) or UseData.container(prop.def_id) != ""

## Both sides: what the prompt shows for the thing under the crosshair: {verb, label, key, noun, dim, why, extra: [{label, hold}]} or {}.
func verb_for(hit: Dictionary) -> Dictionary:
	if hit.get("kind", "") != "prop" or world == null: return {}
	var me := Game.me()
	var prop := world.props.get_prop(int(hit.ref))
	if prop == null or me == null or not me.alive: return {}
	var list := verbs_of(prop, me, float(hit.get("dist", 99.0)))
	if list.is_empty(): return {}
	var main: Dictionary = {}
	var extra: Array[Dictionary] = []
	for v in list:
		if v.hold: extra.append({"label": v.label, "hold": true})
		elif main.is_empty(): main = v.duplicate()
	if main.is_empty():
		main = list[0].duplicate(); extra.clear()
		main.label = "Carry"; main.hold = true; main.noun = list[0].noun
	if lockable(prop) and owns(me, prop):
		extra.append({"label": "Unlock" if st.get(prop.pid, 0) & LOCKED != 0 else "Lock", "hold": false, "key_text": "%s+%s" % [UsePrompt.key_text("crouch"), UsePrompt.key_text("use")]})
	main.key = "use"; main.extra = extra
	if main.get("hold", false): main.label = "Hold to carry"
	return main

# ===== E on the server ======================================================================

## Server: `p` let go of a carried `key` aimed at `lock`: a key of the lock's colour turns it. False when it does not fit.
func key_turn(p: PlayerInfo, key: Prop, lock: Prop) -> bool:
	if not lockable(lock) or not UseKeys.fits(key, lock): return false
	_toggle_lock(p, lock, true)
	return true

## Server: peer `p` pressed E and `hit` is World.aim() from their eye ({} for nothing). True = handled, the E order
## stops here.
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if not Net.is_server() or hit.get("kind", "") != "prop": return false
	var prop := world.props.get_prop(int(hit.ref))
	if prop == null or not is_instance_valid(prop): return false
	var dist: float = hit.get("dist", 99.0)
	var sp := world.players.server_player(p.id)
	if sp != null and sp.crouch and lockable(prop):
		_toggle_lock(p, prop); return true
	for v in verbs_of(prop, p, dist):
		if v.hold: continue
		if v.dim: _msg(p, v.why, 1); return true
		return _do(p, prop, v.verb, hit)
	return false

func _do(p: PlayerInfo, prop: Prop, verb: String, hit: Dictionary) -> bool:
	carry.release(p.id)
	match verb:
		"open":
			var why := boxes.open(p, prop)
			if why != "": _msg(p, why, 1)
			return true
		"door":
			var why := doors.toggle(p, prop)
			if why != "": _msg(p, why, 1)
			return true
		"toggle": return _toggle(p, hit)
		"eat": return _eat(p, prop)
		"sit": return _sit(p, prop, hit)
		"write": text.open(p, prop); return true
	return false

## E on a lamp, candle, stove or any prop with a `use` row: PropMatter does it (rights, the fire rule, a use rate).
func _toggle(p: PlayerInfo, hit: Dictionary) -> bool:
	if not world.matter.on_use(p, hit): _msg(p, "Nothing happens", 1)
	return true

## The label of a switch that flips a flag instead of swapping to a sibling.
func _switch_label(prop: Prop) -> String:
	var lit := world.matter.is_lit(prop)
	var kind: String = PropState.fixture(prop.def_id).get("kind", "lamp")
	if kind == "tap": return "Turn off" if lit else "Turn on"
	if kind == "lamp": return "Switch off" if lit else "Switch on"
	return "Put out" if lit else "Light"

func _eat(p: PlayerInfo, prop: Prop) -> bool:
	var heal := food_heal(prop.def_id)
	var at := prop.global_position
	var before := p.health
	if heal >= 0: world.combat.heal(p, heal)
	else: world.combat.damage(p, -heal, null, "food")   # the mode decides whether burnt food hurts (not in the sandbox)
	var row := PropState.next(prop.def_id, "use")
	if not world.factory.crate_of(prop.pid).is_empty(): world.factory.take_from_crate(prop.pid, 1)   # a crate of food gives one portion
	elif not row.is_empty() and world.props.swap(prop.pid, row.to) != null: pass
	else: world.props.remove(prop.pid)
	world.props.fx("pickup", at)
	var gained := p.health - before
	if heal >= 0: _msg(p, "+%d HP" % gained if gained > 0 else "Yum", 2)
	else: _msg(p, "Burnt! %d HP" % gained if gained < 0 else "Burnt, yuck", 1)
	return true

func _sit(p: PlayerInfo, prop: Prop, hit: Dictionary) -> bool:
	var vm := world.vehicles
	var seat := Seats.nearest_free(vm, prop, hit.get("pos", prop.global_position), func(i: int) -> bool: return vm.occupant(prop, i) != 0)
	if vm.drivable(prop) and vm.occupant(prop, 0) == 0: seat = 0   # the first to press E drives, wherever on the car the crosshair was (door, hood, boot, roof); the others ride
	if seat < 0: _msg(p, "Seat taken", 1); return true
	if not vm.enter(p, prop, seat): _msg(p, "Cannot sit there", 1)
	elif world.mode.has_method("on_seated"): world.mode.call("on_seated", p, prop)   # Sandbox: a bed becomes the respawn point
	return true

func _toggle_lock(p: PlayerInfo, prop: Prop, with_key := false) -> void:
	if not with_key and not owns(p, prop): _msg(p, "Only the owner can lock it", 1); return
	if not world.mode.can_use_verb(p, "lock", prop): _msg(p, "Not in this mode", 1); return
	var on: bool = st.get(prop.pid, 0) & LOCKED == 0
	if on and prop.owner_peer == 0: world.props.give_to(prop, p.id)
	set_bit(prop.pid, LOCKED, on)
	Sfx.play("click")
	world.props.fx("click", prop.global_position)
	_msg(p, ("Locked" if on else "Unlocked") + (" with the key" if with_key else ""), 0)
	if on and boxes.viewer.get(prop.pid, 0) != 0 and boxes.viewer[prop.pid] != p.id: boxes.close(boxes.viewer[prop.pid], true)

func can_open(p: PlayerInfo, prop: Prop) -> bool:
	return st.get(prop.pid, 0) & LOCKED == 0 or owns(p, prop)

func _msg(p: PlayerInfo, text: String, kind: int) -> void:
	Net.send(p.id, MSG, [text, kind])

# ===== state ===============================================================================

## Server: set or clear a state bit of a prop and tell everybody.
func set_bit(pid: int, bit: int, on: bool) -> void:
	var now: int = st.get(pid, 0)
	var next := (now | bit) if on else (now & ~bit)
	if next == now: return
	if next == 0: st.erase(pid)
	else: st[pid] = next
	if Net.is_server(): Net.broadcast(STATE, [pid, next])

func _cl_state(d: Array) -> void:
	if Net.is_server(): return
	if int(d[1]) == 0: st.erase(d[0])
	else: st[d[0]] = int(d[1])

func _cl_msg(d: Array) -> void:
	if prompt != null: prompt.flash(KeyNames.apply(str(d[0])), int(d[1]))   # the server sends {use}; each player reads their own key

func _cl_view(d: Array) -> void:
	if panel != null: panel.show_contents(int(d[0]), [d[1], d[2], d[3], d[4], d[5], d[6], st.get(int(d[0]), 0) & LOCKED != 0])

func _on_prop_removed(prop: Prop) -> void:
	doors.erase(prop.pid)
	st.erase(prop.pid); occ_cl.erase(prop.pid); _pending_owner.erase(prop.pid)
	if Net.is_server():
		boxes.removed(prop)
		carry.forget(prop.pid)

# ===== requests from clients ==================================================================

func _sv_take(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p != null and p.alive: boxes.take(p, d[0], d[1], d[2])

func _sv_store(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive: return
	var why := boxes.store(p, d[0], d[1])
	if why != "": _msg(p, why, 1)

func _sv_end(peer: int, _d: Array) -> void:
	boxes.close(peer)

func _sv_drop(peer: int, _d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p != null: carry.drop(p)

func _sv_throw(peer: int, _d: Array) -> void:
	carry.release(peer, true)

func _sv_turn(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p != null and p.alive: carry.sv_turn(p, d)

func _sv_carry(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or p.vehicle != 0: return
	var prop := world.props.get_prop(d[0])
	if prop == null: return
	if world.players.eye(p).distance_to(prop.global_position) > UseData.carry("reach") + prop.radius() + 0.8: return
	var why := carry.start(p, prop)
	if why != "": _msg(p, why, 1)

## Client: E went down. Taps are sent when E comes up, so that holding E can carry instead.
func use_pressed() -> void:
	var me := Game.me()
	if carry.carrying != 0: return
	var lc: LocalController = world.players.local
	if lc != null and lc.seat != null: lc.send_use(); return
	var hold_pid := 0
	var hit: Dictionary = prompt.hit if prompt != null else {}
	if hit.get("kind", "") == "prop" and me != null:
		var prop := world.props.get_prop(int(hit.ref))
		if prop != null:
			for v in verbs_of(prop, me, float(hit.get("dist", 99.0))):
				if v.hold and not v.dim: hold_pid = prop.pid
	if hold_pid == 0:
		if lc != null: lc.send_use()
		else: Net.to_server(PMsg.USE)
		return
	carry.e_down(hold_pid, true)

## Client: E went up.
func use_released() -> void:
	if carry.e_up():
		var lc: LocalController = world.players.local
		if lc != null: lc.send_use()
		else: Net.to_server(PMsg.USE)

# ===== late joiners, leaving, saving ==========================================================

## Server: state a late joiner needs (locks, open doors and windows, who sits where). Called after the props were sent.
func sync_to(peer: int) -> void:
	for pid: int in st: Net.send(peer, STATE, [pid, st[pid]])
	for pid: int in _occ_sent: if not (_occ_sent[pid] as Array).is_empty(): Net.send(peer, OCC, [pid, _occ_sent[pid]])
	doors.sync_to(peer)
	text.sync_to(peer)
	var joined: PlayerInfo = Game.players.get(peer)
	if joined != null: _claim_loaded(joined)

## Server: a loaded door or container goes back to its saved owner as soon as that player is in the game.
func _claim_loaded(p: PlayerInfo) -> void:
	for pid: int in _pending_owner.keys():
		if p.uid == "" or _pending_owner[pid] != p.uid: continue
		_pending_owner.erase(pid)
		var prop := world.props.get_prop(pid)
		if prop != null and prop.owner_peer == 0: world.props.give_to(prop, p.id)

## Server: a player left; release what they hold (a seat, an open container, a carried prop).
func player_left(peer: int) -> void:
	boxes.close(peer)
	carry.player_left(peer)
	dig.player_left(peer)

## Server: the part of a prop's state that a save keeps: {door, box, locked}.
func prop_save(pid: int) -> Dictionary:
	var out := {}
	var door := doors.save(pid)
	if not door.is_empty(): out.door = door
	var stacks := boxes.save(pid)
	if not stacks.is_empty(): out.box = stacks
	if st.get(pid, 0) & LOCKED != 0: out.locked = true
	var written := text.prop_save(pid)
	if written != "": out.text = written
	var prop := world.props.get_prop(pid)
	if prop != null and lockable(prop):   # a peer id means nothing next session: keep the identity of the owner
		var owner: PlayerInfo = Game.players.get(prop.owner_peer)
		if owner != null and owner.uid != "": out.owner_uid = owner.uid
		elif _pending_owner.has(pid): out.owner_uid = _pending_owner[pid]
	return out

## Server: after the prop `pid` was spawned from a save.
func prop_load(pid: int, d: Dictionary) -> void:
	if d.is_empty(): return
	if d.has("door"): doors.load_state(pid, d.door)
	if d.has("box"): boxes.load_state(pid, d.box)
	if d.get("locked", false): set_bit(pid, LOCKED, true)
	if d.has("text"): text.prop_load(pid, str(d.text))
	if str(d.get("owner_uid", "")) != "":
		_pending_owner[pid] = str(d.owner_uid)
		for who: PlayerInfo in Game.players.values(): _claim_loaded(who)

# ===== server tick ============================================================================

func _physics_process(dt: float) -> void:
	if world == null or not Net.is_server(): return
	doors.step(dt)
	boxes.tick()
	_occ_t += dt
	if _occ_t >= OCC_EVERY:
		_occ_t = 0.0
		_occupancy()

## Server: broadcasts changes of who sits in which seat.
func _occupancy() -> void:
	var now := {}
	for p: PlayerInfo in Game.players.values():
		if p.vehicle == 0: continue
		var prop := world.props.get_prop(p.vehicle)
		if prop == null: continue
		var n := Seats.count_of(prop.def_id)
		var a: Array = now.get_or_add(p.vehicle, [])
		while a.size() < n: a.append(0)
		if p.seat >= 0 and p.seat < n: a[p.seat] = p.id
	for pid: int in now:
		if _occ_sent.get(pid, []) != now[pid]:
			_occ_sent[pid] = now[pid]
			Net.broadcast(OCC, [pid, now[pid]])
	for pid: int in _occ_sent.keys():
		if not now.has(pid):
			if not (_occ_sent[pid] as Array).is_empty(): Net.broadcast(OCC, [pid, []])
			_occ_sent.erase(pid)
