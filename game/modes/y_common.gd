class_name YCommon
extends RefCounted
## OWNER Y. Pieces both Deadlands and Last Zone use: plank building paid from the inventory, toggling doors, the hotbar that
## follows the inventory (plus planks), prop impact noise for zombies, gliding drops and direct "zone" damage.
const WOOD := "planks"
const MAX_BUILD_Y := 44
var mode: RoundMode
var placed := {}                  ## Vector3i -> true: blocks players built (they may take them back)
var doors := {}                   ## lower cell Vector3i -> true
var _hb := {}                     ## peer -> last hotbar list
var _hb_t := 0.0
var _noise_t := 0.0
var _vel := {}                    ## prop id -> last speed
var glide := {}                   ## peer -> true while the player glides

func _init(m: RoundMode) -> void:
	mode = m

func w() -> World: return mode.world

## A mode that leaves the tree must not keep receiving messages: swap its client handlers for nothing.
static func release_handlers(ids: Array) -> void:
	for id: int in ids: Net.on_client(id, YCommon._nothing)

static func _nothing(_d: Array) -> void: pass

# --- doors ---------------------------------------------------------------------------------------------------------
func load_doors(closed: bool) -> void:
	doors.clear()
	for p: Vector3 in mode.world.map.points("doors"): doors[Vector3i(p)] = true
	if closed: for c: Vector3i in doors: _set_door(c, true)

func _set_door(c: Vector3i, closed: bool) -> void:
	var id := Registry.block_id(YMsg.DOOR) if closed else 0
	for y in 2:
		var cell := c + Vector3i(0, y, 0)
		var cur := w().voxels.get_block(cell)
		if cur == 0 or cur == Registry.block_id(YMsg.DOOR): w().voxels.set_block(cell, id, 0)

func door_at(cell: Vector3i) -> Vector3i:
	for c: Vector3i in [cell, cell + Vector3i.DOWN]:
		if doors.has(c): return c
	return Vector3i(-1, -1, -1)

## E on a door block: opens or closes it. Returns true when handled.
func use_door(hit: Dictionary) -> bool:
	if hit.get("kind", "") != "block": return false
	var c := door_at(hit.cell)
	if c.y < 0: return false
	var closed := w().voxels.get_block(c) == 0
	if closed:   # a door never closes on somebody standing in it
		var mid := Vector3(c) + Vector3(0.5, 0.0, 0.5)
		for q: PlayerInfo in mode.members():
			if q.alive and Vector2(q.position.x - mid.x, q.position.z - mid.z).length() < 0.9 and q.position.y > mid.y - 1.0 and q.position.y < mid.y + 2.0: return true
	_set_door(c, closed)
	if Net.is_server(): w().npcs.noise(Vector3(c) + Vector3(0.5, 1, 0.5), 8.0)
	mode._sfx("toggle", 0, Vector3(c) + Vector3(0.5, 1, 0.5))
	return true

# --- building: planks only, paid for and refunded ----------------------------------------------------------------------
func can_edit(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	if cell.y > MAX_BUILD_Y or cell.y < 1: return false
	if id == 0:
		if not placed.has(cell): return false
		placed.erase(cell)
		w().items.give(p, "mat:plank", 1)
		return true
	if id != Registry.block_id(WOOD) or w().items.count_of(p, "mat:plank") < 1: return false
	if w().voxels.get_block(cell) != 0: return false
	var c := Vector3(cell) + Vector3(0.5, 0.0, 0.5)
	for q: PlayerInfo in mode.members():
		if q.alive and absf(q.position.x - c.x) < 0.7 and absf(q.position.z - c.z) < 0.7 and q.position.y < cell.y + 1.0 and q.position.y + 1.8 > cell.y: return false
	if not w().items.take(p, "mat:plank", 1): return false
	placed[cell] = true
	return true

func block_changed(cell: Vector3i, new_id: int) -> void:
	if new_id == 0: placed.erase(cell)

# --- hotbar -------------------------------------------------------------------------------------------------------------------
## Takes the hotbar away from ItemManager (which lists weapons, tools and usable items) so that planks can be added.
func adopt(p: PlayerInfo) -> void:
	w().items.manage_hotbar(p, false)
	_hb.erase(p.id)

func sync_hotbars(dt: float) -> void:
	_hb_t -= dt
	if _hb_t > 0.0: return
	_hb_t = 0.25
	for p: PlayerInfo in mode.members():
		if not p.alive: continue
		var list: Array = w().items.hotbar_items(p)
		if w().items.count_of(p, "mat:plank") > 0:
			if list.size() >= 9: list.resize(8)
			list.append("block:" + WOOD)
		if _hb.get(p.id, []) != list:
			_hb[p.id] = list
			Game.set_loadout(p, list)

func forget(peer: int) -> void:
	_hb.erase(peer); glide.erase(peer)

# --- noise: hard prop impacts wake zombies ------------------------------------------------------------------------------------
func noise_tick(dt: float) -> void:
	if w().impacts != null: return   # ImpactBreaks hears every hard prop impact now (moonshot 134)
	_noise_t -= dt
	if _noise_t > 0.0: return
	_noise_t = 0.15
	var seen := {}
	for pr: Prop in w().props.props.values():
		if not is_instance_valid(pr) or pr.sleeping or pr.freeze: continue
		var sp := pr.linear_velocity.length()
		var last: float = _vel.get(pr.pid, sp)
		seen[pr.pid] = sp
		if last - sp > 6.0 and pr.mass > 8.0: w().npcs.noise(pr.global_position, clampf(14.0 + pr.mass * 0.05, 14.0, 40.0))
	_vel = seen

# --- gliding drops ------------------------------------------------------------------------------------------------------------------
## Puts the player in the sky at `from`, moving towards `toward` with a glider that keeps the fall slow and cancels fall damage.
func start_glide(p: PlayerInfo, from: Vector3, toward: Vector3) -> void:
	var look := (toward - from) * Vector3(1, 0, 1)
	var xf := Transform3D(Basis.looking_at(look if look.length() > 0.1 else Vector3.FORWARD, Vector3.UP), from)
	w().players.teleport(p, xf)
	glide[p.id] = true
	p.meta["glide_at"] = Time.get_ticks_msec() / 1000.0
	var dir := look.normalized() if look.length() > 0.1 else Vector3.FORWARD
	w().players.impulse(p, dir * YMsg.GLIDE_PUSH)

func glide_tick() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for peer: int in glide.keys():
		var p: PlayerInfo = Game.players.get(peer)
		var sp: ServerPlayer = w().players.server_player(peer)
		if p == null or sp == null or not p.alive: glide.erase(peer); continue
		sp.bonus = maxf(sp.bonus, 30.0)
		sp.boost_until = now + 0.5
		sp.boost_rise = 80.0
		var landed: bool = sp.grounded and now - float(p.meta.get("glide_at", now)) > 1.0
		if landed: glide.erase(peer); p.meta["safe_until"] = now + 2.5; continue
		# one correction per state packet from the client: its velocity is stale in between
		if sp.last_t > float(p.meta.get("glide_seen", -1.0)):
			p.meta["glide_seen"] = sp.last_t
			if sp.vel.y < -YMsg.GLIDE_FALL: w().players.impulse(p, Vector3(0, minf(14.0, -sp.vel.y - YMsg.GLIDE_FALL + 0.5), 0))

func fall_safe(p: PlayerInfo) -> bool:
	return glide.has(p.id) or Time.get_ticks_msec() / 1000.0 < float(p.meta.get("safe_until", 0.0))

# --- direct damage that armor does not soak (the zone) --------------------------------------------------------------------------------
func hurt(p: PlayerInfo, amount: int, cause: String) -> void:
	if not Net.is_server() or not p.alive or amount <= 0: return
	p.health = maxi(0, p.health - amount)
	Net.send(p.id, PMsg.DAMAGE, [amount, Vector3.ZERO])
	if p.health <= 0: w().players.kill(p, null, cause)
	else: Game.push_info(p)
