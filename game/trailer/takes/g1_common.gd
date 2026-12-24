extends RefCounted
## Shared helpers of the Yard shots (group 1): staged piles, the held car, simple tweens. Static functions only.
const G := 16.0

## Spawns a prop standing on `base` (its bottom at base.y) turned by yaw. Returns the Prop or null.
static func put(rig: TrailerRig, def: String, base: Vector3, yaw := 0.0, frozen := false) -> Prop:
	return rig.w.props.spawn(def, MapUtil.prop_xf(def, base, yaw), 0, frozen)

## Lighter crates and barrels so a pile really flies apart when something hits it (staging: the physics is the game's).
static func lighten(ps: Array[Prop], factor := 0.5) -> void:
	for p: Prop in ps: p.mass *= factor

## A pile of crates, barrels and pumpkins around `c` (floor level): three crate towers 2.4 m high, barrels round them, pumpkins on top. About 30 props.
static func pile(rig: TrailerRig, c: Vector3) -> Array[Prop]:
	var out: Array[Prop] = []
	var rng := RandomNumberGenerator.new(); rng.seed = 91
	var towers := [Vector3(-0.9, 0.0, 0.2), Vector3(0.5, 0.0, 0.7), Vector3(0.3, 0.0, -0.9)]
	for tw: Vector3 in towers:
		for k in 5:
			var p := put(rig, "kitchen_crate", c + tw + Vector3((rng.randf() - 0.5) * 0.12, k * 0.49, (rng.randf() - 0.5) * 0.12), rng.randf() * 1.5)
			if p != null: out.append(p)
		var q := put(rig, "halloween_pumpkin_orange", c + tw + Vector3(0.0, 5 * 0.49 + 0.02, 0.0), rng.randf() * 6.0)
		if q != null: out.append(q)
	for i in 8:      # barrels in a ring round the towers
		var a := float(i) / 8.0 * TAU + 0.3
		var p := put(rig, "dungeon_barrel_small" if i % 2 == 0 else "proto_barrel_a", c + Vector3(cos(a) * 2.0, 0.0, sin(a) * 1.7), rng.randf() * 3.0)
		if p != null: out.append(p)
	for i in 6:
		var p := put(rig, "kitchen_crate", c + Vector3((rng.randf() - 0.5) * 4.0, 0.0, (rng.randf() - 0.5) * 3.4), rng.randf() * 3.0)
		if p != null: out.append(p)
	return out

## Exponential smoothing step that also works when dt is 0 (settle frames): treats them as one 60 Hz frame.
static func smooth(cur: Vector3, goal: Vector3, dt: float, rate: float) -> Vector3:
	var d := dt if dt > 0.0 else 1.0 / 60.0
	return cur.lerp(goal, 1.0 - exp(-d * rate))


## A puppet takes a seat for real (the vehicle manager's own enter) and from then on follows it every frame: call seated_follow() from frame().
static func seat_puppet(pp: TrailerPuppet, prop: Prop, seat := 0) -> bool:
	pp.info.position = prop.global_position
	var ok := pp.world.vehicles.enter(pp.info, prop, seat)
	if ok: pp.seat_prop = prop; pp._route.clear()
	return ok

static func seated_follow(pp: TrailerPuppet, seat := 0) -> void:
	if pp.seat_prop == null or not is_instance_valid(pp.seat_prop): return
	var xf := pp.world.vehicles.seat_transform(pp.seat_prop, seat)
	pp.position = xf.origin; pp.pos = xf.origin
	var f := xf.basis * Vector3.FORWARD
	pp.yaw = atan2(-f.x, -f.z)
	pp.info.position = xf.origin
	pp.avatar.seat_drop = pp.world.vehicles.seat_drop_of(pp.info.id)

## Drive input of the driver, as the client's input message sends it: throttle -1..1, steer -1..1 (positive = left), bits.
static func drive(pp: TrailerPuppet, throttle: float, steer: float, handbrake := false) -> void:
	pp.world.vehicles._sv_input(pp.info.id, [throttle, steer, 1 if handbrake else 0])

## Places one block as `pp` would with the place button: the real server request (reach and mode checks included), the real sound and dust.
static func place_block(rig: TrailerRig, pp: TrailerPuppet, cell: Vector3i, block_key: String) -> void:
	var id := Registry.block_id(block_key)
	pp.info.position = pp.position
	rig.w.voxels._sv_block_req(pp.info.id, [cell, id])
	BlockFx.placed(rig.w, cell, id, false)

## A wall of blocks from x0..x1 (cells), rows y0..y1 at z, in `key`, set directly (the part that was built before the film starts).
static func wall(rig: TrailerRig, x0: int, x1: int, y0: int, y1: int, z: int, key: String, skip_from_row := 99, skip_from_x := 0) -> void:
	var id := Registry.block_id(key)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if y - y0 >= skip_from_row and x >= skip_from_x: continue
			rig.w.voxels.set_block(Vector3i(x, y, z), id)


## The Yard's sign boards are a dark board with Label3D text on both sides. The rig hides the text (no text in the trailer); this hides the bare board
## with it, and its posts, so no blank brown boards stand in the picture.
static func hide_signs(rig: TrailerRig) -> int:
	var n := 0
	for l: Node in rig.get_tree().root.find_children("*", "Label3D", true, false):
		var holder := l.get_parent() as Node3D
		if holder == null or holder.get_class() != "Node3D" or not holder.visible: continue
		var boxes := 0
		for c: Node in holder.get_children(): if c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh: boxes += 1
		if boxes >= 3:
			holder.visible = false; n += 1
	for b: Node in rig.get_tree().root.find_children("RecordBoard", "Node3D", true, false):     # the record board at the spawn is a text board too
		b.queue_free(); n += 1       # it shows itself again once it has settled, so it is taken out
	return n

## Moves what the puppet holds in the physgun beam to the world point `target` (call every frame; the physgun's own spring follows).
static func hold_to(pp: TrailerPuppet, target: Vector3) -> void:
	var e := pp.eye()
	pp.aim_hold((target - e).normalized(), clampf(e.distance_to(target), 1.3, 14.0))

## The weld tool, as two clicks: first on `a` (at world point pa), then on `b` (at pb). Both real requests. Returns true when a constraint came of it.
static func weld(rig: TrailerRig, pp: TrailerPuppet, a: Prop, pa: Vector3, b: Prop, pb: Vector3) -> bool:
	var before: int = rig.w.constraints.cons.size()
	pp.info.position = pp.position
	rig.w.tools._sv_req(pp.info.id, ["weld", "primary", a.pid, pa, Vector3.UP, 0.0])
	rig.w.tools._sv_req(pp.info.id, ["weld", "primary", b.pid, pb, Vector3.UP, 0.0])
	return rig.w.constraints.cons.size() > before

## The Machine Zoo's sofa car, built the same way but with the control seat turned the way the sofa faces and the four wheels set to "reverse"
## (a setting every wheel has), so that W drives the sofa forward, cushions first. Pasted at `origin`, turned by `yaw` (the sofa faces local +Z).
## Returns {body, seat} props.
static func sofa_car(rig: TrailerRig, origin: Vector3, yaw: float) -> Dictionary:
	var b := ZooBuilder.new()
	b.add("body", "furniture_couch", Vector3(0, 0.75, 0), {})
	for sp: Array in [[-1.1, -0.4, "w1"], [1.1, -0.4, "w2"], [-1.1, 0.4, "w3"], [1.1, 0.4, "w4"]]:
		b.add(sp[2], "gadget_wheel", Vector3(sp[0], 0.3, sp[1]), {"cfg": {"reverse": 1.0}})
		b.hinge(sp[2], "body", Vector3(sp[0], 0.3, sp[1]), Vector3.RIGHT)
	b.top_prop("seat", "gadget_controlseat", "body", 0.0, 0.2, {"yaw": 0.0})
	b.weld("seat", "body")
	for w in ["w1", "w2", "w3", "w4"]:
		b.wire("seat", "Y", w, "Drive"); b.wire("seat", "X", w, "Steer"); b.wire("seat", "Brake", w, "Brake")
	var res := Blueprint.paste(rig.w, b.build("Sofa car"), 0, origin, yaw, false)
	for pid: int in res.chips: rig.w.logic.approve_chips(pid)
	return {"body": rig.w.props.get_prop(res.pids[b.tags["body"]]), "seat": rig.w.props.get_prop(res.pids[b.tags["seat"]]), "all": res.pids}
