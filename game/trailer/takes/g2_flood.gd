class_name G2Flood
extends RefCounted
## Group 2 helper: the Flood boatyards (D2, D3). The same raft the flood test pictures build (nine welded pallets, barrels, a crate stack), real
## welds, one per pad. Everything is awaited on the rig's simulation clock.
static func inward(pad: Vector3) -> Vector3: return (Vector3(64, pad.y, 64) - pad).normalized()

static func raft(rig: TrailerRig, pad: Vector3, owner_id: int, tint: int, with_stack := true, barrels := true) -> Array:
	var w := rig.w
	var inw := inward(pad)
	var side := Vector3(-inw.z, 0, inw.x)
	var yaw := atan2(inw.x, inw.z)
	var base := pad + inw * 1.5
	var pallets: Array[Prop] = []
	for i in 3:
		for j in 3:
			var pr := w.props.spawn("proto_pallet_small", Transform3D(Basis(Vector3.UP, yaw), base + side * (j - 1) * 1.6 + inw * (i - 1) * 1.6 + Vector3(0, 0.3, 0)), owner_id)
			pr.set_tint(tint); pallets.append(pr)
	await rig.wait(1.0)
	for i in pallets.size():
		for k in [1, 3]:
			if i + k < pallets.size() and (k == 3 or i % 3 != 2):
				w.constraints.add("weld", pallets[i].pid, pallets[i + k].pid, {"pos": (pallets[i].global_position + pallets[i + k].global_position) * 0.5}, owner_id)
	for d: Array in ([[-1.6, 1.6], [1.6, 1.6], [0.0, -1.7]] if barrels else []):
		var bx := base + side * float(d[0]) + inw * float(d[1]) + Vector3(0, 0.95, 0)
		var b := w.props.spawn("proto_barrel_a", Transform3D(Basis(), bx), owner_id)
		w.constraints.add("weld", b.pid, pallets[4].pid, {"pos": bx}, owner_id)
	if not with_stack: return pallets
	var stack := w.props.spawn("dungeon_crates_stacked", Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 1.2, 0)), owner_id)
	w.constraints.add("weld", stack.pid, pallets[4].pid, {"pos": base + Vector3(0, 0.6, 0)}, owner_id)
	return pallets
