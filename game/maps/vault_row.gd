extends MapDef
## Team V5. Vault Row: a wide concrete yard and two bedrock vaults facing the same way (red at the left, blue at the right), built for Heist Night
## (party/heist_layout.gd has every position). Each vault is 32 x 32 blocks, walls 24 high, a gate in the south wall, a core against the back wall, a glass balcony over
## the back wall for the defenders to watch from.
## Two versions of ONE map (polish wave 8): "vault_row" is the night, the default, "vault_row_day" is the same blocks, props and rules in the clear day. Only the light differs
## (`sky()`, the core glow in `build_decor`), so a vote, a late joiner, a dedicated server and the records need nothing but the map id; records are kept per map.
## The lamps are blocks in the shell and the yards, never in a cell a player may edit, and are the same at every gate: nobody gets a better lit way in.
const DAY_FILL := 6.5
const DAY_FILL_RANGE := 46.0
func is_day() -> bool: return id == "vault_row_day"
func is_variant() -> bool: return is_day()
## The night carries no word in its title (the mode is called "Heist Night": "Heist Night on Vault Row"), the day says so: "Heist Night on Vault Row (day)". Short, the record board writes "RECORDS - <TITLE>" on one line of a 4 m board.
func title() -> String: return "Vault Row (day)" if is_day() else "Vault Row"
## The board of records stands in the open between the yards (before: in the middle of the first team's spawns, which is the inside of a vault).
func board_spot() -> Vector3: return Vector3(64.0, float(HeistLayout.FLOOR_Y + 1), 70.0)
func description() -> String:
	return "Two bedrock vaults, one gate each. Build yours in the open air, then break into theirs, %s." % ("in the sun" if is_day() else "under the moon, by the light of the lamps")
func modes() -> Array: return ["heist"]
func sky() -> Dictionary:
	if is_day():
		return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 25, 0), "style": "sand", "far_y": 4.0, "hills": 2.0, "far_a": Color(0.5, 0.46, 0.4), "far_b": Color(0.38, 0.35, 0.31)})
	# the moon stands in the same direction as the day's sun, so the gates (the faces that matter) are lit from the same side in both versions
	return LightLook.of("night", {"sun_deg": Vector3(-44, 25, 0), "style": "sand", "far_y": 4.0, "hills": 2.0, "far_a": Color(0.22, 0.25, 0.38), "far_b": Color(0.15, 0.17, 0.28), "fog_begin": 120.0, "fog_end": 900.0})

func surface_y(_x: float, _z: float) -> float: return float(HeistLayout.FLOOR_Y + 1)

func spawns(team: int) -> Array:
	var out := []
	for k in 8: out.append(HeistLayout.defender_xf(1 if team <= 1 else 2, k))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"core_1": out.append(Vector3(HeistLayout.core_min(1)))
		"core_2": out.append(Vector3(HeistLayout.core_min(2)))
		"pickups": for i in 8: out.append(Vector3(10.0 + i * 15.0, float(HeistLayout.FLOOR_Y) + 1.5, 90.0))
		"drone_spawns": for i in 4: out.append(Vector3(20.0 + i * 30.0, 34.0, 90.0))
		"vehicles": for i in 2: out.append(Vector3(30.0 + i * 60.0, float(HeistLayout.FLOOR_Y) + 1.0, 100.0))
	return out

func build_decor(parent: Node3D) -> void:
	MapDress.place(parent, dress())
	if Net.is_dedicated(): return
	for team in [1, 2]:
		_core_glow(parent, team)
		_sign_text(parent, team)
		if is_day(): _day_fill(parent, team)
		else: _floods(parent, team)
		_wall_lamps(parent, team)

## Day only: the walls are 24 m high round a 30 m floor, so the sun reaches only a strip of it and the rest lay in shade, darker than the same floor by night under the floodlights.
## One soft light a vault, high over its middle, no shadows, on every quality level (it is one light and the Low form has none of the night's spot lights): the floor reads in the day
## as it does at night (tests/nx_views.gd, docs/polish/AFTER_BETA_4.md).
func _day_fill(parent: Node3D, team: int) -> void:
	var a := HeistLayout.vault_min(team)
	var l := OmniLight3D.new(); l.name = "DayFill%d" % team
	l.light_color = Color(1.0, 0.95, 0.86); l.omni_range = DAY_FILL_RANGE; l.omni_attenuation = 0.9; l.light_energy = DAY_FILL; l.shadow_enabled = false
	parent.add_child(l)
	l.position = Vector3(a.x + HeistLayout.SIZE * 0.5, float(HeistLayout.FLOOR_Y) + 15.0, a.z + HeistLayout.SIZE * 0.5)

## Night only: each floodlight post of a vault shines into it (a spot light with no shadows, aimed at the middle of the floor), so the walls and the floor read from every side. The moon alone
## leaves the walls on its far side black; these are the real light of the lamps you can see on the corners.
func _floods(parent: Node3D, team: int) -> void:
	if Quality.level() == 0: return   # Low: measured without them the walls are as readable (0 to 0.3 % near-black, docs/polish/next/party.md) and eight lights fewer are drawn
	var a := HeistLayout.vault_min(team)
	var mid := Vector3(a.x + HeistLayout.SIZE * 0.5, float(HeistLayout.FLOOR_Y) + 9.0, a.z + HeistLayout.SIZE * 0.5)
	for c: Vector3i in flood_posts(team):
		var l := SpotLight3D.new(); l.spot_angle = 58.0; l.spot_range = 56.0; l.spot_attenuation = 0.8; l.light_energy = 2.0; l.shadow_enabled = false
		l.light_color = Color(1.0, 0.88, 0.66)
		parent.add_child(l)
		l.look_at_from_position(Vector3(c) + Vector3(0.5, 0.95, 0.5), mid, Vector3.UP)

## "RED VAULT" / "BLUE VAULT" in the team colour on the white plate over each gate (text, lit by itself so it reads at night as well).
func _sign_text(parent: Node3D, team: int) -> void:
	var a := HeistLayout.vault_min(team)
	var lb := Label3D.new(); lb.name = "VaultSign%d" % team
	lb.text = "RED\nVAULT" if team == 1 else "BLUE\nVAULT"
	lb.font_size = 96; lb.pixel_size = 0.024; lb.outline_size = 0; lb.shaded = false; lb.double_sided = false; lb.line_spacing = -8.0
	var c := Palette.team(team); lb.modulate = c.darkened(0.5)
	parent.add_child(lb)
	lb.position = Vector3(float(HeistLayout.gate_x(team)) + 0.5, float(HeistLayout.FLOOR_Y + 1) + 15.5, float(a.z + HeistLayout.SIZE) + 0.1)
	lb.rotation = Vector3(0, 0, 0)

## Behind and beside the vaults: four soft lights a vault along the lamps of the piers, no shadows, the same for both teams, so the back of the compound is readable at night (it measured 39 % near-black).
func _wall_lamps(parent: Node3D, team: int) -> void:
	if is_day() or Quality.level() == 0: return
	var a := HeistLayout.vault_min(team)
	var o := a + Vector3i(HeistLayout.SIZE - 1, 0, HeistLayout.SIZE - 1)
	var y := float(HeistLayout.FLOOR_Y) + 13.5
	var spots := []
	for u in [8.5, 24.5]: spots.append(Vector3(a.x + u, y, a.z - 3.0))
	for u in [8.5, 24.5]: spots.append(Vector3(a.x - 3.0, y, a.z + u)); spots.append(Vector3(o.x + 4.0, y, a.z + u))
	for p: Vector3 in spots:
		var l := OmniLight3D.new(); l.light_color = Color(1.0, 0.86, 0.64); l.omni_range = 26.0; l.omni_attenuation = 1.0; l.light_energy = 1.6; l.shadow_enabled = false
		parent.add_child(l); l.position = p

## The core shines in its team colour: a light that fills the back of the vault and a thin column that stands above the walls, so the core is found from the yard and from across the
## map in both versions (strong by night). The column has no collision and never changes what is built.
func _core_glow(parent: Node3D, team: int) -> void:
	var col := Palette.team(team)
	var c := HeistLayout.core_center(team)
	var root := Node3D.new(); root.name = "CoreGlow%d" % team; root.position = c; parent.add_child(root)
	var l := OmniLight3D.new(); l.light_color = col.lerp(Color.WHITE, 0.25); l.omni_range = 18.0; l.omni_attenuation = 1.4; l.light_energy = 0.7 if is_day() else 2.0; l.shadow_enabled = false
	l.position = Vector3(0, 2.5, 3.0); root.add_child(l)
	# two pieces of one column: inside the vault up to the glass of the balcony, and above it, well over the defenders' heads: the column never stands in their sight. By night the upper piece is a beam, narrow at its foot, wide and high: it is seen from across the map
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col.r, col.g, col.b, 0.34 if is_day() else 0.4); m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.disable_receive_shadows = true
	var segs := [[c.y + 1.0, float(HeistLayout.DECK_Y) - 0.5, 0.18, 0.18], [float(HeistLayout.DECK_Y) + 4.0, 60.0, 0.9, 0.9]] if is_day() else [[c.y + 1.0, float(HeistLayout.DECK_Y) - 0.5, 0.18, 0.18], [float(HeistLayout.DECK_Y) + 9.0, 90.0, 0.7, 1.6]]   # (from, to, radius at the foot, at the top)
	for seg: Array in segs:
		var mi := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = seg[3]; cm.bottom_radius = seg[2]; cm.height = seg[1] - seg[0]; cm.radial_segments = 8; cm.rings = 1; cm.cap_top = false; cm.cap_bottom = false; mi.mesh = cm   # an open tube: a cap seen from the balcony was a flat disc over the defenders
		mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.position = Vector3(0, (seg[0] + seg[1]) * 0.5 - c.y, 0); root.add_child(mi)

## Frames round the gates, crates and bollards in the yards, a dashed guide from each yard to its gate, steel masts: the gates read from far away. Then the compound round them (after beta 4):
## a team-coloured stand-off line and name plate at each gate, cargo stacks in the four corners of the plaza and behind the vaults, planters and shrubs down the avenue, columns at its
## head. Everything is the same in both versions (the day and the night differ in light only); nothing solid stands in a yard, on the way from a yard to the avenue, or near a spawn
## or a tagged point (tests/pl1d_dress.gd).
func dress() -> Array:
	var out := []
	var f := float(HeistLayout.FLOOR_Y + 1)
	for team in [1, 2]:
		var a := HeistLayout.vault_min(team)
		var gz := float(a.z + HeistLayout.SIZE)     # outer face of the south wall
		var gx := float(HeistLayout.gate_x(team)) + 0.5
		var col := Palette.team(team)
		# the frame stands in front of the gate blocks and is scaled so that its inner opening is wider and higher than the 5 x 5 gate: it never narrows the way in (tests/pl1d_dress.gd checks it)
		out.append(["door_frame", Vector3(gx, f, gz + 0.3), 0.0, Vector3(2.1, 1.6, 1.0), {"tint": Color(0.36, 0.38, 0.42)}])
		out.append_array(MapDress.tile("dashes", Vector3(gx, f + 0.02, gz + 9.0), Vector3(gx, f + 0.02, gz + 2.5), 1.07, {}, true))
		for dx: float in [-12.0, 13.0]:
			out.append(["crate_a", Vector3(gx + dx, f, gz + 6.0), 0.3, 1.0, {"solid": true, "box": 0.9, "tint": Color(1.0, 0.74, 0.42)}])
			out.append(["crate_a", Vector3(gx + dx + 1.1, f, gz + 6.6), -0.2, 1.0, {"solid": true, "box": 0.9, "tint": Color(0.72, 0.95, 0.7)}])
			out.append(["crate_a", Vector3(gx + dx + 0.5, f + 1.0, gz + 6.2), 0.1, 1.0, {"air": true, "tint": Color(0.85, 0.88, 1.0)}])
			out.append(["barrel", Vector3(gx + dx - 1.0, f, gz + 7.4), 0.0, 1.0, {"solid": true}])
		# the name plate over the gate frame, in the team colour, on the wall (whose vault it is, readable from the whole plaza)
		out.append(["sign_plate", Vector3(gx, f + 15.5, gz + 0.02), 0.0, 13.0, {"pitch": PI * 0.5, "tint": col.lerp(Color.WHITE, 0.15), "air": true}])
		out.append(["sign_plate", Vector3(gx, f + 15.5, gz + 0.03), 0.0, 11.2, {"pitch": PI * 0.5, "tint": Color(0.93, 0.93, 0.9), "air": true}])
		# a stand-off line in the team colour round the yard, and a lane from the yard to the avenue
		out.append_array(_rect(gx - 8.0, gz + 11.0, gx + 8.0, gz + 20.0, f + 0.02, "line_white", {"tint": col}, 3.0))
		out.append_array(MapDress.tile("line_white", Vector3(gx, f + 0.02, gz + 20.0), Vector3(gx, f + 0.02, gz + 40.0), 4.0, {"tint": col}, false, 3.0))
		# cargo behind the vault: stacks of big crates, barrels, an air unit on the wall, in two groups (the space is out of the way of every route)
		var cx := float(a.x) + 16.0
		for k in 2:
			var sx := cx + (-10.0 if k == 0 else 7.0)
			out.append(["crate_a", Vector3(sx, f, 14.0), 0.1, 2.4, {"solid": true, "box": 0.95, "tint": Color(1.0, 0.74, 0.42)}])
			out.append(["crate_a", Vector3(sx + 2.7, f, 14.6), -0.15, 2.4, {"solid": true, "box": 0.95, "tint": Color(0.62, 0.78, 1.0)}])
			out.append(["crate_a", Vector3(sx + 1.2, f + 2.4, 14.3), 0.05, 2.4, {"air": true, "tint": Color(0.72, 0.95, 0.7)}])
			out.append(["barrel", Vector3(sx - 1.7, f, 15.0), 0.0, 1.5, {"solid": true}])
			out.append(["barrel", Vector3(sx - 1.9, f, 16.3), 0.0, 1.5, {"solid": true}])
		out.append(["ac_unit", Vector3(cx, f + 0.0, 19.4), 0.0, 2.5, {"solid": true, "box": 0.9}])
		out.append(["vent_big", Vector3(cx + 6.0, f + 0.02, 18.0), 0.0, 2.5, {}])
	# the four corners of the plaza: a cargo stack, barrels and a pair of planters (the plaza is wide, the corners are the part nobody crosses)
	for sx: float in [1.0, -1.0]:
		var bx := 12.0 if sx > 0.0 else 115.0
		out.append(["crate_a", Vector3(bx, f, 112.0), 0.1, 2.6, {"solid": true, "box": 0.95, "tint": Color(1.0, 0.74, 0.42)}])
		out.append(["crate_a", Vector3(bx + sx * 3.0, f, 113.0), -0.1, 2.6, {"solid": true, "box": 0.95, "tint": Color(0.62, 0.78, 1.0)}])
		out.append(["crate_a", Vector3(bx + sx * 1.4, f + 2.6, 112.4), 0.2, 2.6, {"air": true, "tint": Color(0.72, 0.95, 0.7)}])
		out.append(["barrel", Vector3(bx - sx * 2.6, f, 111.0), 0.0, 1.6, {"solid": true}])
		out.append(["barrel", Vector3(bx - sx * 2.7, f, 112.6), 0.0, 1.6, {"solid": true}])
		out.append(["barrel", Vector3(bx - sx * 1.4, f, 110.3), 0.0, 1.6, {"solid": true}])
		for z: float in [100.0, 118.0]:
			out.append(["planter", Vector3(bx + sx * 8.0, f, z), 0.0, 1.6, {"solid": true, "box": 0.95}])
			out.append(["shrub_b", Vector3(bx + sx * 8.0, f + 0.96, z), 0.4, 1.6, {"air": true}])
	# the avenue between the two yards: planters with shrubs down both sides, columns and a floor stripe at its head
	for z: float in [80.0, 98.0, 106.0, 114.0]:
		for dx: float in [-8.0, 8.0]:
			out.append(["planter", Vector3(64.0 + dx, f, z), 0.0, 1.6, {"solid": true, "box": 0.95}])
			out.append(["shrub_a" if int(z) % 16 == 4 else "shrub_c", Vector3(64.0 + dx, f + 0.96, z), z, 1.6, {"air": true}])
	for dx: float in [-9.5, 9.5]: out.append(["column_round", Vector3(64.0 + dx, f, 68.0), 0.0, 1.0, {"solid": true}])
	out.append_array(MapDress.tile("line_straight", Vector3(64.0 - 5.0, f + 0.02, 94.0), Vector3(64.0 + 5.0, f + 0.02, 94.0), 4.0, {}, false, 3.0))
	out.append_array(_rect(52.0, 60.0, 76.0, 74.0, f + 0.02, "line_straight", {}, 3.0))
	return out

## The four sides of a floor rectangle as lines `w` times wider than the piece.
func _rect(x0: float, z0: float, x1: float, z1: float, y: float, piece: String, opts: Dictionary, w: float) -> Array:
	var out := []
	for e: Array in [[x0, z0, x1, z0], [x1, z0, x1, z1], [x1, z1, x0, z1], [x0, z1, x0, z0]]:
		out.append_array(MapDress.tile(piece, Vector3(e[0], y, e[1]), Vector3(e[2], y, e[3]), 4.0, opts, false, w))
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	var f := HeistLayout.FLOOR_Y
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, f - 1, 127, "stone")
	_floor_zones(v, f)
	for team in [1, 2]:
		var a := HeistLayout.vault_min(team)
		var o := a + Vector3i(HeistLayout.SIZE - 1, 0, HeistLayout.SIZE - 1)
		var trim := "red" if team == 1 else "blue"
		MapUtil.fill(v, a.x, f, a.z, o.x, f, o.z, "concrete")
		MapUtil.fill(v, a.x + 1, f, a.z + 1, o.x - 1, f, o.z - 1, "concrete")
		# the walls, the rim in the team colour and the gate
		MapUtil.fill(v, a.x, f + 1, a.z, o.x, HeistLayout.WALL_TOP, a.z, "bedrock")
		MapUtil.fill(v, a.x, f + 1, o.z, o.x, HeistLayout.WALL_TOP, o.z, "bedrock")
		MapUtil.fill(v, a.x, f + 1, a.z, a.x, HeistLayout.WALL_TOP, o.z, "bedrock")
		MapUtil.fill(v, o.x, f + 1, a.z, o.x, HeistLayout.WALL_TOP, o.z, "bedrock")
		MapUtil.fill(v, a.x, HeistLayout.WALL_TOP, a.z, o.x, HeistLayout.WALL_TOP, a.z, trim); MapUtil.fill(v, a.x, HeistLayout.WALL_TOP, o.z, o.x, HeistLayout.WALL_TOP, o.z, trim)
		MapUtil.fill(v, a.x, HeistLayout.WALL_TOP, a.z, a.x, HeistLayout.WALL_TOP, o.z, trim); MapUtil.fill(v, o.x, HeistLayout.WALL_TOP, a.z, o.x, HeistLayout.WALL_TOP, o.z, trim)
		var gx := HeistLayout.gate_x(team)
		MapUtil.fill(v, gx - 2, f + 1, o.z, gx + 2, f + HeistLayout.GATE_H, o.z, "air")
		MapUtil.fill(v, gx - 3, f + 1, o.z, gx - 3, f + HeistLayout.GATE_H + 1, o.z, "yellow"); MapUtil.fill(v, gx + 3, f + 1, o.z, gx + 3, f + HeistLayout.GATE_H + 1, o.z, "yellow")
		MapUtil.fill(v, gx - 3, f + HeistLayout.GATE_H + 1, o.z, gx + 3, f + HeistLayout.GATE_H + 1, o.z, "yellow")
		# the core on its pedestal
		var k := HeistLayout.core_min(team)
		MapUtil.fill(v, k.x - 2, f, k.z - 2, k.x + 3, f, k.z + 3, "obsidian")
		MapUtil.fill(v, k.x, k.y, k.z, k.x + 1, k.y + 1, k.z + 1, HeistLayout.core_key(team))
		# the balcony over the back wall (glass floor: look straight down into the vault)
		var bx := a.x + HeistLayout.SIZE / 2 - 5
		MapUtil.fill(v, bx, HeistLayout.DECK_Y, a.z, bx + 10, HeistLayout.DECK_Y, a.z + 7, "glass")
		MapUtil.fill(v, bx, HeistLayout.DECK_Y, a.z, bx + 10, HeistLayout.DECK_Y, a.z, "metal")
		MapUtil.fill(v, bx, HeistLayout.DECK_Y, a.z + 7, bx + 10, HeistLayout.DECK_Y, a.z + 7, "orange")
		MapUtil.fill(v, bx, HeistLayout.DECK_Y, a.z, bx, HeistLayout.DECK_Y, a.z + 7, "orange"); MapUtil.fill(v, bx + 10, HeistLayout.DECK_Y, a.z, bx + 10, HeistLayout.DECK_Y, a.z + 7, "orange")
		MapUtil.fill(v, bx, HeistLayout.DECK_Y + 1, a.z + 7, bx + 10, HeistLayout.DECK_Y + 1, a.z + 7, "orange")   # a low rail on the open side (it was black: the dark band along the top of every look down from the balcony)
		for dx in [0, 10]: MapUtil.fill(v, bx + dx, HeistLayout.DECK_Y + 1, a.z + 7, bx + dx, HeistLayout.DECK_Y + 3, a.z + 7, "metal")
		# the yard in front of the gate
		MapUtil.fill(v, gx - 6, f, o.z + 1, gx + 7, f, o.z + 9, "black")
		MapUtil.fill(v, gx - 6, f, o.z + 1, gx + 7, f, o.z + 1, "yellow")
		MapUtil.fill(v, gx - 6, f, o.z + 9, gx + 7, f, o.z + 9, trim)
		for dx in [-6, 7]: MapUtil.fill(v, gx + dx, f + 1, o.z + 9, gx + dx, f + 4, o.z + 9, "metal"); v.gen_set(Vector3i(gx + dx, f + 5, o.z + 9), MapUtil.b("lamp"))
		_floor_ring(v, team)
		_lamps(v, team)
		_facade(v, team)
		_mast(v, team)
	# the way between the two yards: two posts either side of the middle, mirrored about the centre of the world
	for z in [62, 82]:
		for x in [62, 65]: MapUtil.fill(v, x, f + 1, z, x, f + 4, z, "metal"); v.gen_set(Vector3i(x, f + 5, z), MapUtil.b("lamp"))
	if MapDress.enabled():
		MapDress.hall(v, f, 10)
		_skyline(v, f)

## The fixtures of one vault, the same relative to every gate (the layouts of the two teams are translations of each other): two lamps over the gate, a second and a third pair of
## posts along the way out, a lamp on each rail post of the balcony and a floodlight post on each corner of the wall top (build_decor gives the four posts of a vault their light at night).
## Every one stands outside the cells a player may edit, so nobody can switch a lamp off.
func _lamps(v: VoxelWorld, team: int) -> void:
	var f := HeistLayout.FLOOR_Y
	var a := HeistLayout.vault_min(team)
	var o := a + Vector3i(HeistLayout.SIZE - 1, 0, HeistLayout.SIZE - 1)
	var gx := HeistLayout.gate_x(team)
	var lamp := MapUtil.b("lamp")
	for dx in [-3, 3]: v.gen_set(Vector3i(gx + dx, f + HeistLayout.GATE_H + 3, o.z), lamp)
	for dz in [18, 27]:
		for dx in [-6, 7]: MapUtil.fill(v, gx + dx, f + 1, o.z + dz, gx + dx, f + 4, o.z + dz, "metal"); v.gen_set(Vector3i(gx + dx, f + 5, o.z + dz), lamp)
	var bx := a.x + HeistLayout.SIZE / 2 - 5
	for dx in [0, 10]: v.gen_set(Vector3i(bx + dx, HeistLayout.DECK_Y + 4, a.z + 7), lamp)
	for c: Vector3i in flood_posts(team):
		MapUtil.fill(v, c.x, HeistLayout.WALL_TOP + 1, c.z, c.x, c.y - 1, c.z, "metal"); v.gen_set(c, lamp)

## The four floodlight lamps of a vault, on the corners of the wall top.
static func flood_posts(team: int) -> Array[Vector3i]:
	var a := HeistLayout.vault_min(team)
	var o := a + Vector3i(HeistLayout.SIZE - 1, 0, HeistLayout.SIZE - 1)
	var y := HeistLayout.WALL_TOP + 3
	return [Vector3i(a.x, y, a.z), Vector3i(o.x, y, a.z), Vector3i(a.x, y, o.z), Vector3i(o.x, y, o.z)]

## The plaza floor in zones, not a chessboard: one calm concrete base with thin expansion joints, a paved avenue down the middle, an asphalt road from each yard to a cross road, kerbs along them.
func _floor_zones(v: VoxelWorld, f: int) -> void:
	MapUtil.fill(v, 0, f, 0, 127, f, 127, "concrete")
	for j in [16, 32, 48, 80, 96, 112]:
		MapUtil.fill(v, j, f, 0, j, f, 127, "stone"); MapUtil.fill(v, 0, f, j, 127, f, j, "stone")
	MapUtil.fill(v, 54, f, 56, 73, f, 127, "cobble")                       # the paved avenue
	MapUtil.fill(v, 53, f, 56, 53, f, 127, "metal"); MapUtil.fill(v, 74, f, 56, 74, f, 127, "metal")   # its kerbs
	for team in [1, 2]:
		var gx := HeistLayout.gate_x(team)
		var o := HeistLayout.vault_min(team).z + HeistLayout.SIZE - 1
		MapUtil.fill(v, gx - 4, f, o + 10, gx - 4, f, 91, "stone"); MapUtil.fill(v, gx + 5, f, o + 10, gx + 5, f, 91, "stone")
		MapUtil.fill(v, gx - 3, f, o + 10, gx + 4, f, 91, "black")      # the road to the cross road
	MapUtil.fill(v, 22, f, 84, 105, f, 91, "black")                      # the cross road
	MapUtil.fill(v, 22, f, 83, 105, f, 83, "stone"); MapUtil.fill(v, 22, f, 92, 105, f, 92, "stone")
	MapUtil.fill(v, 54, f, 84, 73, f, 91, "black")
	for x in range(55, 73, 4): MapUtil.fill(v, x, f, 85, x + 1, f, 90, "white")   # a crossing where the avenue meets the road

## A ring of metal round the floor inside the vault, with the team colour at the foot of the wall (the floor is under the build space, nothing a player may edit).
func _floor_ring(v: VoxelWorld, team: int) -> void:
	var f := HeistLayout.FLOOR_Y
	var a := HeistLayout.vault_min(team)
	var o := a + Vector3i(HeistLayout.SIZE - 1, 0, HeistLayout.SIZE - 1)
	var trim := "red" if team == 1 else "blue"
	for e: Array in [[a.x + 1, a.z + 1, o.x - 1, a.z + 1], [a.x + 1, o.z - 1, o.x - 1, o.z - 1], [a.x + 1, a.z + 1, a.x + 1, o.z - 1], [o.x - 1, a.z + 1, o.x - 1, o.z - 1]]:
		MapUtil.fill(v, e[0], f, e[1], e[2], f, e[3], trim)
	for e: Array in [[a.x + 2, a.z + 2, o.x - 2, a.z + 2], [a.x + 2, o.z - 2, o.x - 2, o.z - 2], [a.x + 2, a.z + 2, a.x + 2, o.z - 2], [o.x - 2, a.z + 2, o.x - 2, o.z - 2]]:
		MapUtil.fill(v, e[0], f, e[1], e[2], f, e[3], "metal")
	var gx := HeistLayout.gate_x(team)
	MapUtil.fill(v, gx - 2, f, o.z - 2, gx + 2, f, o.z - 1, "concrete")   # the way in stays plain

## One block of cladding on the outside of a vault wall (outside every cell a player may edit and outside the bedrock shell, which stays whole): plinth, concrete body with brick panels,
## metal piers every eight blocks, a team-colour band, a cornice, lamps on the piers. The same on both vaults. `face`: 0 back (z low), 1 front (gate side), 2 west, 3 east.
func _cl(v: VoxelWorld, team: int, face: int, u0: int, u1: int, k: int, y0: int, y1: int, key: String) -> void:
	var a := HeistLayout.vault_min(team)
	var o := a + Vector3i(HeistLayout.SIZE - 1, 0, HeistLayout.SIZE - 1)
	match face:
		0: MapUtil.fill(v, a.x + u0, y0, a.z - 1 - k, a.x + u1, y1, a.z - 1 - k, key)
		1: MapUtil.fill(v, a.x + u0, y0, o.z + 1 + k, a.x + u1, y1, o.z + 1 + k, key)
		2: MapUtil.fill(v, a.x - 1 - k, y0, a.z + u0, a.x - 1 - k, y1, a.z + u1, key)
		3: MapUtil.fill(v, o.x + 1 + k, y0, a.z + u0, o.x + 1 + k, y1, a.z + u1, key)

func _facade(v: VoxelWorld, team: int) -> void:
	var f := HeistLayout.FLOOR_Y
	var top := HeistLayout.WALL_TOP
	var band := "red" if team == 1 else "blue"
	var gx := HeistLayout.gate_x(team) - HeistLayout.vault_min(team).x   # local column of the gate
	for face in 4:
		var u0 := -1 if face < 2 else 0
		var u1 := HeistLayout.SIZE if face < 2 else HeistLayout.SIZE - 1
		for u in range(u0, u1 + 1):
			var uc := clampi(u, 0, HeistLayout.SIZE - 1)
			if face == 1 and u >= gx - 6 and u <= gx + 7: continue   # the gate zone: frame, sign, canopy
			var pier := (uc % 8) < 2 or uc >= 30 or u < 0 or u > HeistLayout.SIZE - 1
			_cl(v, team, face, u, u, 0, f + 1, f + 2, "stone")
			_cl(v, team, face, u, u, 0, f + 3, top - 2, "metal" if pier else "concrete")
			if pier:
				_cl(v, team, face, u, u, 1, f + 1, top - 1, "metal")
				if uc % 8 == 0 and face != 1: _cl(v, team, face, u, u, 1, f + 13, f + 13, "lamp")
			else:
				if (uc % 8) in [3, 4, 5, 6]: _cl(v, team, face, u, u, 0, f + 6, f + 14, "stone")
				_cl(v, team, face, u, u, 0, f + 17, f + 18, band)
			_cl(v, team, face, u, u, 0, top - 1, top - 1, "metal")
	# the gate: a deep canopy over the way in with hazard stripes and two lamps under it (the 5 x 5 opening below stays clear)
	var o := HeistLayout.vault_min(team) + Vector3i(HeistLayout.SIZE - 1, 0, HeistLayout.SIZE - 1)
	var g := HeistLayout.gate_x(team)
	MapUtil.fill(v, g - 4, f + 8, o.z + 1, g + 4, f + 8, o.z + 3, "metal")
	MapUtil.fill(v, g - 4, f + 8, o.z + 3, g + 4, f + 8, o.z + 3, "yellow")
	for dx in [-3, 3]: v.gen_set(Vector3i(g + dx, f + 7, o.z + 2), MapUtil.b("lamp"))

## A flag on a mast over the middle of the front wall in the team colour: a solid landmark in the day, when the beam is a thin thread.
func _mast(v: VoxelWorld, team: int) -> void:
	var o := HeistLayout.vault_min(team) + Vector3i(HeistLayout.SIZE - 1, 0, HeistLayout.SIZE - 1)
	var g := HeistLayout.gate_x(team)
	var top := HeistLayout.WALL_TOP
	MapUtil.fill(v, g, top + 1, o.z, g, top + 16, o.z, "metal")
	MapUtil.fill(v, g + 1, top + 11, o.z, g + 6, top + 15, o.z, "red" if team == 1 else "blue")
	v.gen_set(Vector3i(g, top + 17, o.z), MapUtil.b("lamp"))

## Warehouse fronts of different heights along three edges of the compound (and a tower in two corners) in front of the low hall wall: the skyline has shapes, the plaza has a place.
## Five blocks deep at the rim, clear of every spawn, pickup and prop. The pattern is written for half an edge and mirrored, so the map stays symmetric.
func _skyline(v: VoxelWorld, f: int) -> void:
	var segs := [[0, 11, 14, "brick"], [12, 25, 11, "concrete"], [26, 37, 17, "stone"], [38, 49, 12, "brick"], [50, 63, 15, "concrete"]]
	for side in 4:
		for sg: Array in segs:
			for mir in 2:
				var t0: int = sg[0]; var t1: int = sg[1]
				if mir == 1: var n0 := 127 - t1; t1 = 127 - t0; t0 = n0
				_building(v, side, t0, t1, 5, sg[2], sg[3], f)
	for t in [0, 123]:
		MapDress._run(v, 1, t, t + 4, 0, 4, f + 1, f + 34, "metal")
		MapDress._run(v, 1, t, t + 4, 0, 4, f + 30, f + 31, "black")
		MapDress._run(v, 1, t, t + 4, 0, 4, f + 35, f + 35, "stone")
		MapDress._run(v, 1, t + 2, t + 2, 2, 2, f + 36, f + 40, "metal")
		v.gen_set(Vector3i(t + 2, f + 41, 125), MapUtil.b("lamp"))

func _building(v: VoxelWorld, side: int, t0: int, t1: int, depth: int, h: int, wall: String, f: int) -> void:
	MapDress._run(v, side, t0, t1, 0, depth - 1, f + 1, f + h, wall)
	MapDress._run(v, side, t0, t1, depth - 1, depth - 1, f + 1, f + 5, "black")
	MapDress._run(v, side, t0, t1, depth - 1, depth - 1, f + h - 4, f + h - 3, "black")   # the window band
	MapDress._run(v, side, t0, t1, 0, depth - 1, f + h + 1, f + h + 1, "stone")           # the roof edge
	MapDress._run(v, side, t0, t0, 0, depth, f + 1, f + h, "metal"); MapDress._run(v, side, t1, t1, 0, depth, f + 1, f + h, "metal")
	var mid := (t0 + t1) / 2
	MapDress._run(v, side, mid - 2, mid + 2, depth - 1, depth - 1, f + 1, f + 5, "metal")   # the roll-up door
	MapDress._run(v, side, mid - 2, mid + 2, depth - 1, depth - 1, f + 6, f + 6, "yellow")
