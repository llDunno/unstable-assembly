extends Node
## Review findings after beta 4 (docs/polish/AFTER_BETA_4.md, "Review round 2"). No pictures.
##   APPDATA=<scratch folder> ./gd run -- --host --map=meadow --mode=sandbox --port=35080 --no-ui --no-save --test=res://tests/nx_minor.gd
## 1  every mode that always refuses spawning says so (GameMode.allows_spawning), so the first-run "Q spawn menu" toast is never shown there
## 2  Whisper Hall: every prop stands on the floor or on another prop (no lamp or book set in the air above a cabinet)
## 3  Machine Zoo plot signs: letter size, line breaks
const T := preload("res://tests/b_util.gd")
const MZ := preload("res://maps/machine_zoo.gd")

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "nx_minor"))
	await get_tree().process_frame
	_spawning()
	_whisper_props()
	_zoo_signs()
	T.finish(get_tree(), "nx_minor")

func _spawning() -> void:
	var dummy := PlayerInfo.new(); dummy.id = 9001; dummy.team = 1
	var re := RegEx.new(); re.compile("(?m)^func rule_can_spawn_prop\\([^)]*\\) -> bool:\\s*return false\\s*$")
	var refusing := []
	for id: String in Registry.MODES:
		var path: String = Registry.MODES[id]
		var m := Registry.new_mode(id)
		var always_false := re.search((load(path) as GDScript).source_code) != null   # a mode whose rule is a plain `return false` never lets anybody spawn
		if always_false: refusing.append(id)
		T.ok(not always_false or not m.allows_spawning(), "%s: a rule that always refuses spawning is announced by allows_spawning() == false" % id)
		if not m.allows_spawning(): T.ok(not m.rule_can_spawn_prop(dummy, "crate", Vector3.ZERO), "%s: allows_spawning() false and the rule refuses" % id)
		T.ok(Registry.new_mode(id).allows_spawning(null) == m.allows_spawning(null), "%s: allows_spawning(null) is stable" % id)
	for id: String in ["slipstream", "skystack", "brawl", "laststand", "lastzone", "deadlands", "gungame", "prophunt", "traitor"]:
		T.ok(id in refusing, "%s is found as refusing by the source scan" % id)
	T.ok(Registry.new_mode("sandbox").allows_spawning(), "the sandbox allows spawning")
	var hs := Registry.new_mode("hideseek")
	var seeker := PlayerInfo.new(); seeker.team = 2
	T.ok(hs.allows_spawning(dummy) and not hs.allows_spawning(seeker), "Hide and Seek: hiders may build, seekers never")

## Bottom and top of a prop of the Whisper Hall list, and whether it rests on the floor or on something.
func _whisper_props() -> void:
	var m := Registry.new_map("whisper_hall")
	var rows: Array = m.initial_props()
	var vw := VoxelWorld.new(); add_child(vw); vw.setup(null)   # the terraces and their benches: a prop may rest on a block of the map as well
	m.generate(vw, 1234); vw.finish_generation()
	var floor_y := float(TeleLayout.FLOOR_Y + 1)
	var floating := []
	for i in rows.size():
		var xf: Transform3D = rows[i].xf; var sz := Registry.prop_size(rows[i].id)
		var bottom := xf.origin.y - sz.y * 0.5
		if absf(bottom - floor_y) < 0.06: continue
		var held := false
		if vw.get_block(Vector3i(floori(xf.origin.x), floori(bottom - 0.1), floori(xf.origin.z))) != 0 and absf(bottom - roundf(bottom)) < 0.06: held = true   # on the top face of a block
		for j in rows.size():
			if j == i: continue
			var o: Transform3D = rows[j].xf; var os := Registry.prop_size(rows[j].id)
			var top := o.origin.y + os.y * 0.5
			var local := o.basis.inverse() * (xf.origin - o.origin)   # in the frame of the prop below
			if absf(bottom - top) < 0.06 and absf(local.x) < os.x * 0.5 and absf(local.z) < os.z * 0.5: held = true; break
		if not held: floating.append("%s at %s (bottom %.2f)" % [rows[i].id, xf.origin, bottom - floor_y])
	vw.queue_free()
	T.ok(floating.is_empty(), "Whisper Hall: %d props, none in the air: %s" % [rows.size(), floating.slice(0, 4)])
	var cabinets := rows.filter(func(r: Dictionary) -> bool: return str(r.id).begins_with("furniture_cabinet"))
	T.ok(cabinets.size() == 6, "six cabinets (%d)" % cabinets.size())

## Machine Zoo plot signs: the letters are as big as the common signs of beta 4 had them, no board is wider than 10 m or wider than the plot spacing, no note leaves one word alone on its last line.
func _zoo_signs() -> void:
	T.ok(MZ.TEXT_PX >= 0.0085 - 0.0001, "plot sign letters are at least the size of beta 4's common signs (%.4f)" % MZ.TEXT_PX)
	var alone := []; var widest := 0
	var notes := []
	for id: String in ZooMachines.IDS: notes.append([ZooMachines.title(id), ZooMachines.note(id)])
	for id: String in ZooBlocks.IDS: notes.append([ZooBlocks.title(id), ZooBlocks.note(id)])
	for e: Array in notes:
		var lines: PackedStringArray = MZ.note_lines(e[1]).split("\n")
		for l in lines: widest = maxi(widest, l.length())
		if lines.size() > 1 and not lines[-1].contains(" "): alone.append("%s: %s" % [e[0], lines[-1]])
	T.ok(alone.is_empty(), "%d plot notes: none ends with a single word on its own line: %s" % [notes.size(), alone])
	var w := widest * 48.0 * 0.5 * MZ.TEXT_PX / 0.9 + 0.9
	T.ok(w <= 10.0 and w <= ZooWorld.DX, "the widest board is %.1f m (at most 10 m and the plot spacing %.1f m)" % [w, ZooWorld.DX])
