class_name SimTools
extends RefCounted
## The two hand tools of the simulation. "tool:bucket": LMB pours a water source where you aim (on a pool it makes the
## water deeper, on burning blocks it just douses), RMB scoops water up. "tool:flint" (Fire Starter): LMB lights the
## block, prop or player you aim at, RMB snuffs flames. The client sends where the camera looks (CellSim.TOOL_REQ);
## the server validates everything: alive, mode, reach, rate, rule and the player's rights.

const TOOLS := ["bucket", "flint"]
const COOLDOWN := 0.12
const SNUFF_RADIUS := 1.6

var sim: CellSim
var _cool := {}          ## peer -> time of the last use

func _init(s: CellSim) -> void:
	sim = s

## Client: hand the two tools to the item router, ahead of the generic "tool:" handler.
func install_client() -> void:
	if not Net.is_client(): return
	var h := SimToolHandler.new()
	h.sim = sim
	sim.world.add_handler(h)
	sim.world.handlers.erase(h); sim.world.handlers.push_front(h)

# --- server --------------------------------------------------------------------------------------

func sv_request(peer: int, d: Array) -> void:
	var w := sim.world
	var p: PlayerInfo = Game.players.get(peer)
	var tool: String = d[0]; var action: String = d[1]
	if p == null or not p.alive or p.vehicle != 0 or not tool in TOOLS or not action in ["primary", "secondary"]: return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_cool.get(peer, -9.0)) < COOLDOWN: return
	_cool[peer] = now
	if not w.mode.can_use_tool(p, tool, null) or sim.frozen or not _holds(p, tool):
		_deny(peer); return
	var dir: Vector3 = d[3]
	if dir.length() < 0.5: return
	dir = dir.normalized()
	var eye := w.players.eye(p)
	var from: Vector3 = d[2]
	if from.distance_to(eye) > 1.5: from = eye
	var ok := false
	match tool:
		"bucket": ok = _bucket(peer, from, dir, action == "primary")
		"flint": ok = _flint(peer, from, dir, action == "primary")
	if not ok: _deny(peer)

## A mode that hands out a loadout decides which items exist: the tool must be in it. Modes without one (Sandbox) let
## everybody take the tools from the spawn menu.
func _holds(p: PlayerInfo, tool: String) -> bool:
	var items: Array = sim.world.mode.get_loadout(p)
	return items.is_empty() or ("tool:" + tool) in items

## A player left: forget their cooldown.
func player_left(peer: int) -> void:
	_cool.erase(peer)

func _deny(peer: int) -> void:
	Net.send(peer, CellSim.WATER_FX, [Vector3i.ZERO, CellSim.WFX_DENY], Proto.CH_CTRL)

func _fx(cell: Vector3i, kind: int) -> void:
	Net.broadcast(CellSim.WATER_FX, [cell, kind], Proto.CH_CTRL)

## First solid cell along the ray and the cell in front of it; `fluid` is the first water cell before the solid one.
func trace(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var v := sim.world.voxels
	var cell := Vector3i(from.floor())
	var step := Vector3i(int(signf(dir.x)), int(signf(dir.y)), int(signf(dir.z)))
	var t_max := Vector3.ZERO
	var t_delta := Vector3.ZERO
	for i in 3:
		if dir[i] == 0.0: t_max[i] = INF; t_delta[i] = INF
		else:
			var next := float(cell[i] + (1 if step[i] > 0 else 0))
			t_max[i] = (next - from[i]) / dir[i]; t_delta[i] = absf(1.0 / dir[i])
	var prev := cell
	var fluid := Vector3i(-1, -1, -1)
	var t := 0.0
	while t <= reach:
		if not v.in_bounds(cell): break
		if BlockTable.solid[v.get_block(cell)] == 1: return {"solid": cell, "prev": prev, "fluid": fluid, "t": t}
		if fluid.x < 0 and BlockTable.fluid[v.get_block(cell)] == 1: fluid = cell
		prev = cell
		var axis := 0
		if t_max.y < t_max[axis]: axis = 1
		if t_max.z < t_max[axis]: axis = 2
		t = t_max[axis]
		t_max[axis] += t_delta[axis]
		cell[axis] += step[axis]
	return {"fluid": fluid, "t": reach}

func _bucket(peer: int, from: Vector3, dir: Vector3, pour: bool) -> bool:
	var w := sim.world
	var tr := trace(from, dir, VoxelWorld.REACH)
	if not pour:
		var f: Vector3i = tr.fluid
		if f.x < 0 or not sim.water.scoop(f, peer): return false
		_fx(f, CellSim.WFX_SCOOP)
		return true
	var hit := w.aim(from, dir, VoxelWorld.REACH, Layers.WORLD | Layers.PROPS, [w.players.body_rid(peer)])
	if hit.get("kind", "") == "prop":
		var prop: Prop = w.props.get_prop(int(hit.ref))
		if prop != null: w.matter.douse(prop, 30.0)
		_fx(Vector3i(hit.pos.floor()), CellSim.WFX_STEAM)
		return prop != null
	if not tr.has("solid"): return false
	var solid: Vector3i = tr.solid
	if sim.fire.cells.has(solid):
		sim.fire.douse_area(Vector3(solid) + Vector3.ONE * 0.5, SNUFF_RADIUS)
		_fx(solid, CellSim.WFX_STEAM)
		return true
	var target: Vector3i = tr.prev
	var up := 0
	while sim.world.voxels.is_fluid(target) and up < 6:
		target += Vector3i.UP; up += 1
	if not sim.pour(target, peer): return false
	_fx(target, CellSim.WFX_POUR)
	return true

func _flint(peer: int, from: Vector3, dir: Vector3, light: bool) -> bool:
	var w := sim.world
	var hit := w.aim(from, dir, 4.5 if light else VoxelWorld.REACH, Layers.ALL_SOLID, [w.players.body_rid(peer)])
	if hit.is_empty(): return false
	var pos: Vector3 = hit.pos
	if not light:
		sim.fire.douse_area(pos, SNUFF_RADIUS, SimFire.OUT_SMOTHER)
		return true
	_fx(Vector3i(pos.floor()), CellSim.WFX_SPARK)
	match hit.kind:
		"prop":
			var prop: Prop = w.props.get_prop(int(hit.ref))
			return prop != null and w.matter.ignite(prop, peer)
		"player":
			return sim.fire.start_burning(int(hit.ref), peer)
		"block":
			return sim.fire.ignite(hit.cell, peer, hit.cell)
	return false
