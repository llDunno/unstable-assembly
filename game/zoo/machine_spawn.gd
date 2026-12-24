class_name MachineSpawn
extends RefCounted
## Server half of the Machines tab of the spawn menu (ui/machines_tab.gd): a player asks for one of the zoo's working machines in front of them. The
## server pastes the machine's blueprint as that player's own (so the usual limits, the mode's rules and undo apply, and the player may take it apart),
## starts its chips (they are the game's own code) and tells everybody through the ordinary prop messages. Message id 660 is the only one.
const SPAWN := 660        ## C->S [machine id, floor point in front of the player, yaw]
const REACH := 14.0       ## m from the eye to the floor point
const NEAREST := 3.5      ## the machine's middle is never closer to the player than this (a player in the way blocks a paste)
const NO_ROOM := "No room for that here: a wall or a hill is in the way. Step back, or look at open ground."
const SKIN := 0.15        ## m: a prop that only touches the ground or a wall still fits
var world: World
var _bucket := {}

func _init(w: World) -> void:
	world = w
	Net.on_server(SPAWN, _sv_spawn, [Proto.S, Proto.V3, Proto.F], 2.0)

## Client: asks for machine `id` where the player looks. Returns false when there is nowhere to put it.
static func request(id: String) -> bool:
	var w := Game.world
	if w == null or w.players == null or not ZooMachines.IDS.has(id): return false
	var aim: Dictionary = w.players.local_aim()
	if aim.is_empty(): return false
	var dir: Vector3 = aim.dir
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var pos: Vector3 = aim.from + dir * 6.0
	var hit: Dictionary = aim.get("hit", {})
	if not hit.is_empty() and float(hit.dist) < REACH: pos = hit.pos
	if (pos - aim.from).length() < NEAREST: pos = aim.from + flat * NEAREST
	Net.to_server(SPAWN, [id, pos, atan2(-flat.x, -flat.z)])
	return true

func _say(p: PlayerInfo, text: String, kind: int) -> void: Net.send(p.id, UseVerbs.MSG, [text, kind])

func _sv_spawn(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.ready or not p.alive or not ZooMachines.IDS.has(d[0]): return
	if not PropNet.take(_bucket, peer, 0.6, 2.0): _say(p, "Slow down a little.", 1); return
	if not is_finite(d[2]) or world.players.eye(p).distance_to(d[1]) > REACH + 2.0: _say(p, "Too far away.", 1); return
	spawn(peer, d[0], d[1], d[2])

## Server: pastes machine `id` for `peer` with its floor point near `pos`. Returns the paste result ({ok, text, pids, chips, cells}); the player is told either way.
func spawn(peer: int, id: String, pos: Vector3, yaw: float, bp := {}) -> Dictionary:
	var p: PlayerInfo = Game.players.get(peer)
	var at := _floor_under(pos)
	if bp.is_empty(): bp = ZooMachines.blueprint(id)
	if bp.is_empty(): return {"ok": false, "text": "no blueprint"}
	var r := {"ok": false, "text": NO_ROOM} if not _fits(bp, at, yaw) else Blueprint.paste(world, bp, peer, at, yaw, false)
	if not r.ok:
		if p != null: _say(p, str(r.text), 1); world.props.fx("error", p.position, Color.WHITE, peer)
		return r
	for pid: int in r.chips: world.logic.approve_chips(pid)
	world.props.push_undo(peer, {"k": "bp", "pids": r.pids, "cells": r.cells})
	world.props.fx("spawn", at)
	if p != null: _say(p, "%s: %s" % [ZooMachines.name_of(id), ZooMachines.first(id)], 2)
	return r

## The ground under a point: the highest solid within a few metres below it (the point itself when there is none).
func _floor_under(pos: Vector3) -> Vector3:
	var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.5, pos + Vector3.DOWN * 6.0, Layers.WORLD | Layers.PROPS))
	if hit.is_empty() or float(hit.normal.y) < 0.6: return pos
	return hit.position

## Whether the machine's props stand in free space at `at`: a paste into a wall would succeed and show nothing (the props sit inside solid blocks).
func _fits(bp: Dictionary, at: Vector3, yaw: float) -> bool:
	for e: Dictionary in bp.props:
		var half := Registry.prop_size(str(e.d)) * 0.5 - Vector3.ONE * SKIN
		if half.x <= 0.0 or half.y <= 0.0 or half.z <= 0.0: continue
		var box := Blueprint.prop_transform(e, at, yaw, false) * AABB(-half, half * 2.0)
		var lo := Vector3i(box.position.floor()); var hi := Vector3i(box.end.floor())
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					if world.voxels.is_solid(Vector3i(x, y, z)): return false
	return true
