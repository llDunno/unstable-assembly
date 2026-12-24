extends Node
## Wave 8, party (docs/polish/next/party.md): Heist by night and by day, and the small fixes of Time Loop, Robot League and Arcade Plaza.
##   APPDATA=<scratch folder> ./gd run -- --host --map=vault_row --mode=heist --port=34535 --no-ui --no-save --test=res://tests/pl2p_unit.gd
## 1  two versions of one map: ids, titles, the night first (the default), the day is a variant (never drawn at random for another mode's vote)
## 2  the light: night names the night look, day names the clear day; layout, blocks and rules are the same: every block of the two worlds is equal
## 3  the lamps: the same set at every gate (translations of each other), none in a cell a player may edit, floodlights only by night
## 4  Time Loop: the first loop of the first room has its own hint with the bound key; Robot League: the audience sits on the top row; Arcade Plaza: every start faces the screens
const T := preload("res://tests/b_util.gd")
const VR := preload("res://maps/vault_row.gd")

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "pl2p_unit"))
	await get_tree().process_frame
	_maps()
	await _blocks()
	await _decor()
	_party()
	await _robots()
	T.finish(get_tree(), "pl2p_unit")

func _maps() -> void:
	var night := Registry.new_map("vault_row"); var day := Registry.new_map("vault_row_day")
	T.ok(Registry.MAPS.has("vault_row") and Registry.MAPS.has("vault_row_day"), "both versions are in the registry")
	T.ok(Registry.maps_for("heist") == ["vault_row", "vault_row_day"], "Heist offers the night first (the default), then the day: %s" % [Registry.maps_for("heist")])
	T.ok(Registry.modes_for("vault_row_day") == ["heist"] and Registry.modes_for("vault_row") == ["heist"], "both host the Heist only")
	T.ok(not night.is_variant() and day.is_variant(), "the day is the variant (a vote from another mode never picks it at random)")
	T.ok(night.title() != day.title() and day.title().contains("day") and not night.title().contains("ight"), "titles say which: %s / %s" % [night.title(), day.title()])
	var hm := Registry.new_mode("heist")
	T.ok("%s on %s" % [hm.title(), night.title()] == "Heist Night on Vault Row" and "%s on %s" % [hm.title(), day.title()] == "Heist Night on Vault Row (day)", "the vote labels do not repeat the word night: %s on %s / %s" % [hm.title(), night.title(), day.title()])
	var was_map := Game.map_id
	Game.map_id = "vault_row"; var b_night := hm.banner_title()
	Game.map_id = "vault_row_day"; var b_day := hm.banner_title()
	Game.map_id = was_map
	T.ok(b_night == "Heist Night" and b_day == "Heist" and hm.title() == "Heist Night", "the banner of the day map does not say night (%s / %s), the lists keep the mode's name (%s)" % [b_night, b_day, hm.title()])
	hm.free()
	T.ok(MxNight.random_maps("heist") == ["vault_row"], "a challenge night never draws the day version at random: %s" % [MxNight.random_maps("heist")])
	T.ok(str(night.sky().look) == "night" and str(day.sky().look) == "clear_day", "night names the night look, day the clear day")
	var ns := night.sky(); var ds := day.sky()
	T.ok(LightLook.elevation(ns) >= 25.0 and LightLook.elevation(ds) >= 38.0 and (ns.sun_deg as Vector3).y == (ds.sun_deg as Vector3).y, "the moon and the sun come from the same side (%.0f / %.0f degrees up)" % [LightLook.elevation(ns), LightLook.elevation(ds)])
	T.ok(ns.style == ds.style and ns.far_y == ds.far_y and ns.hills == ds.hills, "the land of the backdrop is the same")
	for t in 2: T.ok(night.spawns(t).size() == day.spawns(t).size(), "same spawns")

func _gen(id: String) -> VoxelWorld:
	var v := VoxelWorld.new(); add_child(v); v.setup(null)
	Registry.new_map(id).generate(v, 1234)
	v.finish_generation()
	return v

func _blocks() -> void:
	var a := _gen("vault_row"); var b := _gen("vault_row_day")
	var diff := 0; var lamps := {1: [], 2: []}
	var lamp := Registry.block_id("lamp")
	# chunk by chunk: the cell bytes and the palette must be equal (a few hundred chunks; reading every cell in GDScript takes minutes)
	for i in a.count:
		var ca: VoxelWorld.Chunk = a._chunks[i]; var cb: VoxelWorld.Chunk = b._chunks[i]
		if ca == null or cb == null: if ca != cb: diff += 1
		elif ca.data != cb.data or ca.pal != cb.pal: diff += 1
	# the lamps: only chunks that hold one are read cell by cell
	for i in a.count:
		var ca: VoxelWorld.Chunk = a._chunks[i]
		if ca == null or ca.data.is_empty(): continue
		var local := lamp if ca.pal.is_empty() else ca.pal.find(lamp)
		if local < 0: continue
		var o := a.origin_of(i)
		var k := ca.data.find(local)
		while k >= 0:
			var c := o + Vector3i(k & 15, k >> 8, (k >> 4) & 15)
			lamps[1 if c.x < 64 else 2].append(c)
			k = ca.data.find(local, k + 1)
	T.ok(diff == 0, "every chunk of the night world is the chunk of the day world (%d of %d differ)" % [diff, a.count])
	var l1: Array = lamps[1]; var l2: Array = lamps[2]
	# the yards' own lamps are translations of each other; the four posts in the middle of the world belong to neither and mirror about its centre
	var off := HeistLayout.vault_min(2).x - HeistLayout.vault_min(1).x
	var own1 := l1.filter(func(c: Vector3i): return c.x < 50)
	var own2 := l2.filter(func(c: Vector3i): return c.x > 77)
	var shifted := {}
	for c: Vector3i in own1: shifted[c + Vector3i(off, 0, 0)] = true
	for c: Vector3i in own2: if not shifted.has(c): print("[pl2p]   no partner for ", c)
	T.ok(own1.size() >= 14 and own1.size() == own2.size() and own2.all(func(c: Vector3i): return shifted.has(c)), "the lamps of the two vaults are the same relative to each gate (%d and %d)" % [own1.size(), own2.size()])
	var mid1 := l1.filter(func(c: Vector3i): return c.x >= 50); var mid2 := l2.filter(func(c: Vector3i): return c.x <= 77)
	var mirrored := {}
	for c: Vector3i in mid1: mirrored[Vector3i(127 - c.x, c.y, c.z)] = true
	T.ok(mid1.size() == 2 and mid2.size() == 2 and mid2.all(func(c: Vector3i): return mirrored.has(c)), "the posts in the middle mirror about the centre of the world (%d, %d)" % [mid1.size(), mid2.size()])
	var editable := 0
	for c: Vector3i in l1 + l2:
		if HeistLayout.in_interior(1, c) or HeistLayout.in_interior(2, c): editable += 1
	T.ok(editable == 0, "no lamp stands in a cell a player may edit (%d)" % editable)
	var posts: Array = VR.flood_posts(1)
	T.ok(posts.size() == 4 and posts.all(func(c: Vector3i): return a.get_block(c) == lamp), "the four floodlight posts of a vault carry a lamp each")
	a.queue_free(); b.queue_free()
	await get_tree().process_frame

func _decor() -> void:
	for id: String in ["vault_row", "vault_row_day"]:
		var holder := Node3D.new(); add_child(holder)
		Registry.new_map(id).build_decor(holder)
		var spots := 0; var omnis := 0; var beams := 0
		for n in holder.find_children("*", "", true, false):
			if n is SpotLight3D: spots += 1
			elif n is OmniLight3D: omnis += 1
			elif n is MeshInstance3D and (n as MeshInstance3D).mesh is CylinderMesh: beams += 1
		var night: bool = id == "vault_row"
		if Net.is_dedicated(): T.ok(spots + omnis + beams == 0, "%s: a dedicated server builds no lights" % id)
		else:
			T.ok(spots == (8 if night else 0), "%s: floodlights %d (8 by night, none by day)" % [id, spots])
			T.ok(omnis == (2 if night else 4) and beams == 4, "%s: one core light and a two-piece column per vault, and by day one fill light a vault over its floor (%d omni lights, %d tubes)" % [id, omnis, beams])
			var top := 0.0; var wide := 0.0; var capped := false; var low := 999.0
			for n in holder.find_children("*", "MeshInstance3D", true, false):
				var cm := (n as MeshInstance3D).mesh as CylinderMesh
				if cm != null: top = maxf(top, n.position.y + cm.height * 0.5 + (n.get_parent() as Node3D).position.y); wide = maxf(wide, cm.top_radius); low = minf(low, n.position.y - cm.height * 0.5 + (n.get_parent() as Node3D).position.y) if cm.top_radius > 0.4 else low; capped = capped or cm.cap_top or cm.cap_bottom
			T.ok((top >= 80.0 and wide >= 1.2 and low >= HeistLayout.DECK_Y + 8) if night else (top <= 50.0 and wide <= 0.6), "%s: the column of the core is a beam by night (to %.0f m, radius %.1f, its foot %.0f m, the balcony is at %d), a faint one by day" % [id, top, wide, low, HeistLayout.DECK_Y])
			T.ok(not capped, "%s: the column is an open tube (a cap over the balcony was a flat disc)" % id)
		holder.queue_free()
	# Low (and the compatibility renderer, which is always Low): no floodlights, the walls read the same without them (see party.md)
	Config.settings.set_value("user", "quality", 0)
	var low := Node3D.new(); add_child(low); Registry.new_map("vault_row").build_decor(low)
	T.ok(Net.is_dedicated() or low.find_children("*", "SpotLight3D", true, false).is_empty(), "vault_row on Low: no floodlights")
	Config.settings.set_value("user", "quality", 2); low.queue_free()
	await get_tree().process_frame

func _party() -> void:
	var r0 := TlRooms.room(0)
	T.ok(r0.has("hint1") and (str(r0.hint1) % "X").contains("(X ") , "Time Loop: the first loop of room 1 says what to do now and names the skip key")
	for i in TlRooms.count(): T.ok(str(TlRooms.room(i).hint) != "", "room %d has its hint" % (i + 1))
	var plate := TlRooms.plate_rect((r0.controls as Dictionary).values()[0])
	T.ok(str(((r0.controls as Dictionary).values()[0] as Dictionary).kind) == "plate" and not plate.intersects(TlRooms.exit_box(0)), "Time Loop: the first control of room 1 is a plate away from the exit (the HUD marks it in the first loop)")
	var rob := Registry.new_map("robot_arena")
	var top := true
	for xf: Transform3D in rob.spawns(0):
		var r := Vector2(xf.origin.x - RobotArena.CX, xf.origin.z - RobotArena.CZ).length()
		if r < 19.5 or r > 21.0 or xf.origin.y < RobotArena.G + RobotArena.GALLERY_TIERS: top = false
	T.ok(top, "Robot League: the spectators stand on the top row of the seats")
	var arc := Registry.new_map("arcade_hall")
	var facing := true
	for xf: Transform3D in arc.spawns(0):
		var fwd := -xf.basis.z
		if fwd.z < 0.9 or xf.origin.z > 40.0: facing = false
	T.ok(facing and arc.spawns(0).size() == 12, "Arcade Plaza: everybody starts north of the cabinets, looking at them")

## Robot League: the glass round the pit is one pane on its foot (2 m), and from the top row of the seats the whole platform, its near edge included, is over the rim.
func _robots() -> void:
	var w := _gen("robot_arena")
	var g := Registry.block_id("glass")
	T.ok(w.get_block(Vector3i(78, RobotArena.G + 1, 48)) == g and w.get_block(Vector3i(78, RobotArena.G + 2, 48)) == 0, "Robot League: the rim is one pane of glass on its foot, nothing above")
	var xf: Transform3D = Registry.new_map("robot_arena").spawns(0)[0]
	var eye := xf.origin.y + 1.6 - RobotArena.G
	var r := Vector2(xf.origin.x - RobotArena.CX, xf.origin.z - RobotArena.CZ).length()
	var y_at_rim := eye * (RobotArena.PIT_R + 1.8 - RobotArena.R) / (r - RobotArena.R)   # the sight line to the near edge of the platform, over the far side of the rim
	T.ok(y_at_rim >= 2.0, "and the near edge of the platform is in sight over it from the top row (the line is %.1f m up over a 2 m rim)" % y_at_rim)
	w.queue_free()
	await get_tree().process_frame
