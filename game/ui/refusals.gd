class_name Refusals
extends RefCounted
## Why a request was refused (docs/DEPTH.md item 261), in words a player understands. The checks repeat the order of
## the real validation (voxel_world `_may_edit`, prop_manager `_sv_spawn`) and only run after the server already said no,
## so they cost nothing on the normal path and cannot disagree about the outcome: they only name the reason.

## Server: the reason the edit of `cell` to block id `id` (0 = break) by player `p` was refused.
static func block(world: World, p: PlayerInfo, cell: Vector3i, id: int, cur: int) -> String:
	if not BlockTable.valid(id): return "Unknown block"
	if id == 0:
		if cur == 0: return "Nothing to break there"
		if BlockTable.protected_[cur] == 1: return "%s cannot be broken" % Registry.block(cur).name
		if BlockTable.hidden[cur] == 1: return "That cannot be broken by hand"
		if world.verbs != null and not world.verbs.dig.allows(p.id, cell, cur): return "Hold the click to dig it"
	else:
		if id == cur: return "That block is already there"
		if BlockTable.hidden[id] == 1: return "That block cannot be placed by hand"
		if not (cur == 0 or BlockTable.fluid[cur] == 1): return "Something is already there"
	var eye := world.players.eye(p)
	if eye.distance_to(eye.clamp(Vector3(cell), Vector3(cell) + Vector3.ONE)) > VoxelWorld.REACH: return "Too far away"
	if id != 0 and BlockTable.solid[id] == 1 and world.players.overlaps_player(AABB(Vector3(cell), Vector3.ONE)): return "A player is in the way"
	if not world.mode.can_edit_block(p, cell, id): return "%s does not allow building there" % world.mode.title()
	return "Not allowed"

## Server: the reason a prop spawn by `p` was refused. `why` is the check that failed: "rate", "range", "limit", "total",
## "mode", "player".
static func spawn(world: World, p: PlayerInfo, why: String) -> String:
	match why:
		"rate": return "Slow down: too many props at once"
		"range": return "Too far away to place that"
		"limit": return "Your prop limit is full (%d of %d)" % [world.props.count_for(p.id), world.mode.max_props()]
		"total": return "The server is full of props (%d)" % int(Config.sv("max_props_total", 400))
		"mode":
			var named := str(world.mode.call("refusal", p)) if world.mode.has_method("refusal") else ""
			return named if named != "" else "%s does not allow that prop" % world.mode.title()
		"player": return "A player is in the way"
	return "Cannot place that"

## Server: the words for a tool request that ToolServer refused (`why` is its short code).
## `p` and `tool` (who asked, which tool) let the "mode" sentence tell "no tool works here" from "this one is not allowed now".
static func tool(world: World, why: String, p: PlayerInfo = null, tool_id := "") -> String:
	match why:
		"gone": return "That prop is gone"
		"range": return "Too far away"
		"mode": return tool_mode(world.mode, p, tool_id)
		"owner": return "That belongs to another player"
		"held": return "Someone else is holding that"
		"heavy": return "Too heavy to lift"
		"same": return "Pick a different prop for the other end"
		"limit": return "Limit reached: remove one first"
		"frozen": return "That prop is frozen: thaw it with the Physgun first"
		"reach": return "Too far for the Gravity Gun: get closer"
	return "Not allowed"

## Some modes allow a few tools (physgun only; the gravity gun on a gravity rung; the physgun on your turn), so "switched off" would be wrong
## whenever another tool still works. A mode can name its own reason with tool_refusal(p, tool).
static func tool_mode(m: GameMode, p: PlayerInfo, tool_id: String) -> String:
	if p != null and m.has_method("tool_refusal"):
		var named := str(m.call("tool_refusal", p, tool_id))
		if named != "": return named
	if p == null or not Registry.TOOLS.has(tool_id): return "Tools are not available in %s" % m.title()
	var ok: Array = []
	for t: String in Registry.TOOLS:
		if t != tool_id and m.can_use_tool(p, t, null): ok.append(Registry.TOOLS[t])
	if ok.is_empty(): return "Tools are not available in %s right now" % m.title()
	return "%s is not allowed in %s right now (allowed: %s)" % [Registry.TOOLS[tool_id], m.title(), ", ".join(ok)]
