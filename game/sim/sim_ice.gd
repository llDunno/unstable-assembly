class_name SimIce
extends RefCounted
## Ice melts. Ice is slippery for props too: an awake prop with ice under it gets a slick material (a quarter of the friction of its
## own material, the same bounce) until it leaves the ice (the player's grip on ice comes from BlockTable.grip). Looked
## at five times a second, only for awake props. The material is derived from the prop's current `mat` every time, so a
## prop that was swapped on the ice gets the slick version of its new material and its own material back afterwards.
const EVERY := 0.2
const SLICK := 0.25
const FREEZE_EVERY := 1.0   ## seconds between two rounds of looking at water sources on a cold map
const FREEZE_LOOKS := 32    ## water sources looked at per round
const FREEZE_CHANCE := 0.5  ## per look of a source that touches ice or snow with no heat near
const FREEZE_HEAT := 3.0    ## a burning cell or a flame this close (blocks) keeps water liquid
const MELT_CHANCE := 0.12   ## per look of a flame or burning cell at a block that melts (Materials.melts is water)
var sim: CellSim
var _ice := 0
var _water := 0
var _slick := {}         ## Materials id -> slick PhysicsMaterial
var _on := {}            ## pid -> true for props that were given a slick material
var _t := 0.0
var _ft := 0.0
var _fcursor := 0
var _snow := 0

func _init(s: CellSim) -> void:
	sim = s
	_ice = Registry.block_id("ice")
	_water = Registry.block_id("water")
	_snow = Registry.block_id("snow")

## The slick material for props made of `mat`.
func slick_for(mat: int) -> PhysicsMaterial:
	if not _slick.has(mat):
		var pm := PhysicsMaterial.new()
		pm.friction = Materials.friction[mat] * SLICK; pm.bounce = Materials.bounce[mat]
		_slick[mat] = pm
	return _slick[mat]

## Server: heat reaches the block at `cell` (a burning neighbour, a flame prop) for the instigator `by` of a fire that
## started at `origin`. Ice and snow turn into a water source with a chance per look; the host rules and the
## instigator's rights and budget apply as for fire. True when the block melted.
func heat(cell: Vector3i, by: int, origin: Vector3i) -> bool:
	var v := sim.world.voxels
	var id := v.get_block(cell)
	if id == 0 or Materials.melts[BlockTable.mat[id]] != Materials.water or sim.frozen: return false
	if sim.rng.randf() >= MELT_CHANCE: return false
	if not sim.may("fire", by, cell, origin) or not sim.spend(by): return false
	return v.set_block(cell, _water, sim.instigator(by))

## Server, cold maps only (MapDef.cold): water refreezes (DEPTH 224). A water source that touches ice or snow turns to ice with a
## chance per look unless a flame or burning cell is within FREEZE_HEAT blocks; flowing water drains once its source froze.
## Rights, the water rule and the instigator budget are the map's. Looks at FREEZE_LOOKS sources per second, rotating.
func freeze_round() -> int:
	var w := sim.world
	if w.map == null or not w.map.cold() or sim.frozen or sim.level("water") == "off": return 0
	var keys: Array = sim.water.source_cells()
	if keys.is_empty(): return 0
	var done := 0
	for i in mini(FREEZE_LOOKS, keys.size()):
		_fcursor = (_fcursor + 1) % keys.size()
		var c: Vector3i = keys[_fcursor]
		if sim.water.is_source(c) and freeze_look(c): done += 1
	return done

## One look at the water source `cell`. True when it froze.
func freeze_look(cell: Vector3i) -> bool:
	var v := sim.world.voxels
	if v.get_block(cell) != _water or not _cold_contact(cell): return false
	if sim.rng.randf() >= FREEZE_CHANCE or _hot(cell) or not sim.spend(0): return false
	return v.set_block(cell, _ice, 0)

func _cold_contact(cell: Vector3i) -> bool:
	var v := sim.world.voxels
	for d: Vector3i in SimFire.DIRS:
		var id := v.get_block(cell + d)
		if id == _ice or id == _snow: return true
	return false

func _hot(cell: Vector3i) -> bool:
	var r := int(FREEZE_HEAT)
	for c: Vector3i in sim.fire.cells:
		if absi(c.x - cell.x) <= r and absi(c.y - cell.y) <= r and absi(c.z - cell.z) <= r: return true
	return sim.world.matter != null and sim.world.matter.heat_at(Vector3(cell) + Vector3.ONE * 0.5, FREEZE_HEAT)

func tick() -> void:
	_ft += CellSim.TICK
	if _ft >= FREEZE_EVERY:
		_ft = 0.0
		freeze_round()
	_t += CellSim.TICK
	if _t < EVERY: return
	_t = 0.0
	var v := sim.world.voxels
	var props := sim.world.props
	for pid: int in props.awake_ids():
		var p: Prop = props.props.get(pid)
		if p == null or not is_instance_valid(p): continue
		var under := Vector3i((p.global_position - Vector3(0.0, p.size.y * 0.5 + 0.1, 0.0)).floor())
		if v.get_block(under) == _ice:
			var want := slick_for(p.mat)
			if p.physics_material_override != want: p.physics_material_override = want
			_on[pid] = true
		elif _on.has(pid):
			p.physics_material_override = Prop._material_for(p.mat)
			_on.erase(pid)
	for pid: int in _on.keys():
		if not props.props.has(pid): _on.erase(pid)
