class_name EditHistory
extends RefCounted
## Server: undo for hand-made block edits (docs/DEPTH.md item 259). Remembers the last 64 edits each player made by hand
## (VoxelWorld.hand_edited: not explosions, not the simulation) and reverts the newest one whose cell still holds what that
## edit wrote. PropManager's undo asks first, so one key undoes blocks and props in the order they were made.
var world: World
var _log := {}   ## peer -> Array of {c: Vector3i, old: int, id: int, t: int, s: int}
var _stamp := {} ## cell -> counter that moves on every write to a cell some log entry remembers (so a cell re-made by someone else is not mine)
var _refs := {}  ## cell -> number of log entries that remember it

func setup(w: World) -> void:
	world = w
	if Net.is_server():
		world.voxels.hand_edited.connect(_on_edit)
		world.voxels.block_changed.connect(_on_changed)

func _on_changed(cell: Vector3i, _old: int, _new: int, _by: int) -> void:
	if _stamp.has(cell): _stamp[cell] = int(_stamp[cell]) + 1

func _on_edit(peer: int, cell: Vector3i, old: int, id: int) -> void:
	var l: Array = _log.get_or_add(peer, [])
	_stamp[cell] = int(_stamp.get(cell, 0)) + 1
	_refs[cell] = int(_refs.get(cell, 0)) + 1
	l.append({"c": cell, "old": old, "id": id, "t": Time.get_ticks_msec(), "s": _stamp[cell]})
	if l.size() > IMsg.EDIT_UNDO: _release(l.pop_front())

func _release(e: Dictionary) -> void:
	var cell: Vector3i = e.c
	var n := int(_refs.get(cell, 1)) - 1
	if n <= 0: _refs.erase(cell); _stamp.erase(cell)
	else: _refs[cell] = n

func count(peer: int) -> int:
	return (_log.get(peer, []) as Array).size()

## Time of the newest remembered edit of `peer` (msec ticks), -1 when there is none.
func newest(peer: int) -> int:
	var l: Array = _log.get(peer, [])
	return -1 if l.is_empty() else int((l.back() as Dictionary).t)

func forget(peer: int) -> void:
	for e: Dictionary in _log.get(peer, []): _release(e)
	_log.erase(peer)

## Reverts the newest edit of `peer` that is still valid and newer than `after` (a time from `newest`; -1 = any).
## Edits whose cell changed since are dropped. True when an edit was undone, or when the player was told why it cannot be.
func undo(peer: int, after := -1) -> bool:
	var p: PlayerInfo = Game.players.get(peer)
	var l: Array = _log.get(peer, [])
	if p == null or not p.alive: return false
	while not l.is_empty():
		var e: Dictionary = l.back()
		if int(e.t) <= after: return false
		var cell: Vector3i = e.c
		if world.voxels.get_block(cell) != int(e.id) or int(_stamp.get(cell, 0)) != int(e.s):
			_release(l.pop_back()); continue   # something else changed this cell since: not mine to revert
		var back: int = e.old
		if back != 0 and BlockTable.solid[back] == 1 and world.players.overlaps_player(AABB(Vector3(cell), Vector3.ONE)):
			world.ping.refuse(peer, "A player is in the way")
			return true
		if not world.mode.can_edit_block(p, cell, back):
			world.ping.refuse(peer, "%s does not allow that here" % world.mode.title())
			return true
		_release(l.pop_back())
		world.voxels.set_block_hand(cell, back, peer)
		var centre := Vector3(cell) + Vector3(0.5, 0.5, 0.5)
		world.props.fx("undo", centre, Color.WHITE, peer)
		world.ping.notify(peer, "Undid: %s" % _describe(int(e.id), back), centre)
		return true
	return false

static func _describe(id: int, back: int) -> String:
	if back == 0: return "placed %s" % Registry.block(id).name
	if id == 0: return "broke %s" % Registry.block(back).name
	return "changed %s" % Registry.block(back).name
