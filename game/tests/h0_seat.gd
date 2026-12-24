extends Node
## Height of the seated driver (head top and hands above the feet, drop 0) against the cabin of every vehicle (hull top minus seat height).
## ./gd run -- --no-ui --no-save --test=res://tests/h0_seat.gd
const DT := 1.0 / 60.0
var fails := 0
var tops := {}   ## head top of a seated body at drop 0, by body

func _ready() -> void:
	var root := Node3D.new(); add_child(root)
	for body in [7, 8]:
		var av := Avatar.new(); root.add_child(av); av.show_tag = false; av.manual_clock = true
		av.set_view({"outfit": Outfit.default_for(body), "key": "seat%d" % body, "team_color": Color(0, 0, 0, 0)}, 0)
		await get_tree().process_frame
		for f in 60: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, PMsg.F_GROUND | PMsg.F_ALIVE | PMsg.F_SEATED | PMsg.F_DRIVER)
		var sk: Skeleton3D = av._skel
		var head := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin
		var ht := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("wp_head_top")).origin
		var hl := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_l")).origin
		var hr := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_r")).origin
		var pel := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("pelvis")).origin
		print("[seat] body %d: drop %.2f head top %.2f, pelvis %.2f, hands (%.2f, %.2f, %.2f) and (%.2f, %.2f, %.2f) (x right, y up, z forward of the avatar, root at the feet)" % [body, av._motion._drop, ht.y, pel.y, hl.x, hl.y, hl.z, hr.x, hr.y, hr.z])
		tops[body] = ht.y + av._motion._drop
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
	for id: String in d:
		var v: Dictionary = d[id]
		var roof := -9.0
		for h: Array in v.hulls:
			for i in range(1, h.size(), 3): roof = maxf(roof, float(h[i]))
		var seat: Array = v.seat
		# the head of the driver, lowered by what the game lowers this vehicle's driver by, is under the roof of the cabin (the light bar and the taxi sign are not cabin)
		if id.begins_with("vehicle_car") or id.begins_with("vehicle_truck") or id.begins_with("vehicle_van"):
			var cabin := roof - float(seat[1])
			for k: String in VehicleManager.ROOF_SIGN: if id == k: cabin -= float(VehicleManager.ROOF_SIGN[k])
			var drop := VehicleManager.seat_drop_for(v)
			for body: int in tops:
				var head := float(tops[body]) - drop
				var ok := head <= cabin + 0.02 or drop >= 0.499
				if not ok: fails += 1
				print("[seat] %s %-26s body %d: head %.2f m above the feet in a cabin of %.2f m (drop %.2f)" % ["ok  " if ok else "FAIL", id, body, head, cabin, drop])
		print("[seat] %-26s seat y %.2f  hull top %.2f  cabin %.2f m above the feet  size.y %.2f" % [id, seat[1], roof, roof - float(seat[1]), (v.size as Array)[1]])
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)
