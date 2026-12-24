extends RoundMode
## OWNER E. Sandbox: no rounds, no damage (unless server.cfg sandbox_damage), noclip and everything allowed.
## The loadout is given on the first spawn only; later respawns keep the player's own hotbar. In the Yard slot 4 holds a grenade instead of glass (the Yard shows the
## wrecking, docs/finish/README.md section 1); a round without ammo lets it be thrown again and again. Every other map keeps the glass.
func title() -> String: return "Sandbox"
func description() -> String: return "Build anything. The spawn menu has props, tools and machines."
func has_rounds() -> bool: return false
func weapons_free() -> bool: return true
func setup_client() -> void: SurfLab.attach(world)   ## the Ramp Editor (modes/s_lab_*.gd) lives in every Sandbox
## The Yard and the lessons say the next thing in their own panel (the Yard: a line of help, then the three jobs, whose hint names the spawn menu key; a lesson: its three tasks): no banner line on top.
func start() -> void: objective = "" if world != null and (world.map is Yard or world.map is LessonMap) else "Press {spawn_menu} for the spawn menu: props, tools and machines."
func rule_can_damage(_att: PlayerInfo, _vic: PlayerInfo) -> bool: return Config.sv("sandbox_damage", false)
func rule_can_noclip(_p: PlayerInfo) -> bool: return true
func rule_respawn_delay(_p: PlayerInfo) -> float: return 1.0
func rule_loadout(p: PlayerInfo) -> Array:
	if p.meta.get("sandbox_loadout", false): return []
	p.meta["sandbox_loadout"] = true
	return ["block:grass", "block:planks", "block:stone", "weapon:grenade" if world != null and world.map is Yard else "block:glass", "tool:physgun", "tool:gravgun", "tool:weld", "tool:remover", "weapon:blaster"]

## Sitting on a bed makes it your respawn point (docs/DEPTH.md item 235); it is forgotten when the bed is gone.
func on_seated(p: PlayerInfo, prop: Prop) -> void:
	if "bed" not in prop.def_id.split("_") or p.meta.get("bed", 0) == prop.pid: return
	p.meta["bed"] = prop.pid
	world.ping.notify(p.id, "Respawn point: this bed", prop.global_position)

func pick_spawn(p: PlayerInfo) -> Transform3D:
	var bed: Prop = world.props.get_prop(int(p.meta.get("bed", 0)))
	if bed != null and is_instance_valid(bed) and bed.is_inside_tree():
		return Transform3D(Basis(Vector3.UP, p.yaw), bed.global_position + Vector3.UP * (bed.size.y * 0.5 + 0.25))
	p.meta.erase("bed")
	return super.pick_spawn(p)
