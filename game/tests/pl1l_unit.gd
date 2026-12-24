extends Node
## Wave 6 part one: one light, one look, grown bodies (docs/DESIGN.md "One light"). No pictures; the picture measurement is tests/pl1l_light.gd.
##   APPDATA=<scratch folder> ./gd run -- --host --map=meadow --mode=sandbox --port=34282 --no-ui --no-save --test=res://tests/pl1l_unit.gd
## 1  every map names a look; at most one dusk and two nights (Arcade Plaza, Heist by night); the light of a map is the light of its look (a map cannot change it)
## 2  the day clock still works on top of the look (an hour dims the sun, "off" puts the look back exactly)
## 2b a roofed map whose lamps are off is dimmed in the whole room, not only at the lamp (Last Stand "Keep The Lights On")
## 2c the block shader's daylight cap belongs to the daylight looks (not the night), is set by the world's look, and the dark tiles (bedrock) are lifted
## 3  grown bodies are the only default: new players, bots, hidden players, the menu picker; the small characters stay selectable; saved outfits keep working
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "pl1l_unit"))
	await get_tree().process_frame
	_rule()
	await _clock()
	await _dim()
	_blocks()
	await _bodies()
	T.finish(get_tree(), "pl1l_unit")

func _rule() -> void:
	var ids: Array = Registry.MAPS.keys()
	var looks := {}
	for id: String in ids:
		var m := Registry.new_map(id).sky()
		var name := str(m.get("look", ""))
		T.ok(name in LightLook.NAMES, "%s names a look (%s)" % [id, name])
		looks[name] = looks.get(name, []) + [id]
		var base := LightLook.of(name)
		var same := true
		for k: String in LightLook.locked():
			if k == "sun_deg": continue
			if m.get(k) != base.get(k): same = false; print("[pl1l]   ", id, " differs in ", k)
		T.ok(same, "%s: sun, sky, ambient, fog, shadow and exposure are those of the look" % id)
		var el := LightLook.elevation(m); var r: Array = LightLook.ELEVATION[name]
		T.ok(el >= r[0] - 0.01 and el <= r[1] + 0.01, "%s: sun %.0f degrees up, inside %s of %s" % [id, el, r, name])
	T.ok((looks.get("dusk", []) as Array).size() <= 1, "at most one dusk map: %s" % [looks.get("dusk", [])])
	T.ok((looks.get("evening", []) as Array) == ["whisper_hall"] or (looks.get("evening", []) as Array).is_empty(), "at most one evening map, Whisper Hall: %s" % [looks.get("evening", [])])
	var nights: Array = looks.get("night", [])
	nights.sort()
	T.ok(nights == ["arcade_hall", "vault_row"], "the night: Arcade Plaza and Heist by night (Vault Row), nothing else: %s" % [nights])   # Vault Row by day is a clear day (wave 8)
	var day := 0
	for n: String in ["clear_day", "overcast", "indoor"]: day += (looks.get(n, []) as Array).size()
	T.ok(day >= ids.size() - 4, "daylight on nearly every map (all but the dusk, the evening and the two nights): %d of %d" % [day, ids.size()])
	# a map cannot dim the day
	var cheat := LightLook.of("clear_day", {"energy": 0.1, "exposure": 3.0, "ambient_energy": 0.0, "fog": Color.BLACK, "sun_deg": Vector3(-5, 90, 0), "style": "sand", "far_a": Color.RED})
	T.ok(is_equal_approx(cheat.energy, LightLook.CLEAR_DAY.energy) and is_equal_approx(cheat.exposure, 1.0) and cheat.fog == LightLook.CLEAR_DAY.fog, "a map cannot change the look's sun, exposure or fog")
	T.ok(LightLook.elevation(cheat) >= 38.0 and cheat.sun_deg.y == 90.0, "the sun keeps the map's azimuth and gets an elevation the look allows (%.0f)" % LightLook.elevation(cheat))
	T.ok(cheat.style == "sand" and cheat.far_a == Color.RED, "the land (style, far colours) is the map's own")
	# a map that names no look (old maps, carts) is the clear day
	var legacy := MapDef.new()
	T.ok(str(legacy.sky().get("look", "")) == "clear_day", "the base map is the clear day")

func _clock() -> void:
	var w := Game.world
	var g := w.get_node_or_null("Gfx") as GfxEnv
	if g == null: T.ok(false, "no Gfx node (headless?)"); return
	var energy: float = g.sun.light_energy
	var amb: float = g.env.ambient_light_energy
	T.ok(is_equal_approx(energy, float(g.mood.energy)), "the sun of the world is the look's (%.2f)" % energy)
	w.ping.clock.set_hour(23.0)
	var t0 := Time.get_ticks_msec()
	while g.sun.light_energy >= energy * 0.5 and Time.get_ticks_msec() - t0 < 4000: await get_tree().process_frame
	T.ok(g.sun.light_energy < energy * 0.5, "hour 23 dims the sun (%.2f -> %.2f)" % [energy, g.sun.light_energy])
	w.ping.clock.set_hour(-1.0)
	t0 = Time.get_ticks_msec()
	while not is_equal_approx(g.sun.light_energy, energy) and Time.get_ticks_msec() - t0 < 4000: await get_tree().process_frame
	T.ok(is_equal_approx(g.sun.light_energy, energy) and is_equal_approx(g.env.ambient_light_energy, amb), "hour off puts the look back exactly (sun %.2f, ambient %.2f)" % [g.sun.light_energy, g.env.ambient_light_energy])
	var menu := LightLook.of("clear_day", {"cloud": 0.3, "fog_begin": 90.0, "fog_end": 2400.0})
	T.ok(menu.look == "clear_day" and is_equal_approx(menu.energy, LightLook.CLEAR_DAY.energy), "the 3D menu backdrop uses the clear day")

func _blocks() -> void:
	for n: String in LightLook.NAMES: T.ok(bool(LightLook.of(n).block_cap) == (n != "night"), "%s look: daylight cap on the blocks is %s" % [n, n != "night"])
	T.ok("block_cap" in LightLook.locked(), "a map cannot switch the block cap")
	var m: ShaderMaterial = BlockAtlas.materials()[0]
	T.ok(is_equal_approx(float(m.get_shader_parameter("day_cap")), 1.0), "this world (clear day) has the cap on (%s)" % m.get_shader_parameter("day_cap"))
	var names := BlockAtlas.tile_names()
	var tiles: Vector2 = m.get_shader_parameter("gain_tiles")
	T.ok(int(tiles.x) == names.find("bedrock") and int(tiles.y) == names.find("concrete") and tiles.x >= 0.0, "the shader knows the layers of bedrock and concrete (%s)" % tiles)
	T.ok(float(m.get_shader_parameter("bedrock_gain")) > 2.0, "bedrock (dark walls of Vault Row) is lifted (x%.1f)" % float(m.get_shader_parameter("bedrock_gain")))
	var tint: Vector3 = m.get_shader_parameter("ground_tint")
	T.ok(tint.x < 1.0 and tint.z < tint.x, "concrete ground is a little darker and warmer (%s); the shader applies it to faces that look up only" % tint)
	BlockAtlas.set_day_cap(false)
	T.ok(is_zero_approx(float(m.get_shader_parameter("day_cap"))), "the night look can switch the cap off")
	BlockAtlas.set_day_cap(true)

class FakeMode extends Node:
	var world: Node

func _dim() -> void:
	var g := Game.world.get_node_or_null("Gfx") as GfxEnv
	if g == null: return
	var amb := float(g.mood.ambient_energy)
	T.ok(is_equal_approx(g.env.ambient_light_energy, amb) and is_equal_approx(g.env.sdfgi_energy, 1.0), "a lit map has the look's ambient (%.2f)" % g.env.ambient_light_energy)
	g.set_dim(1.0)
	T.ok(is_equal_approx(g.env.ambient_light_energy, amb * LightLook.DEAD_AMBIENT) and is_equal_approx(g.env.sdfgi_energy, LightLook.DEAD_AMBIENT), "a dead map keeps %.0f%% of the ambient, sky bounce included (%.2f)" % [LightLook.DEAD_AMBIENT * 100.0, g.env.ambient_light_energy])
	Config.setting_changed.emit("quality")   # a quality change re-applies the environment: the dimming stays
	T.ok(is_equal_approx(g.env.sdfgi_energy, LightLook.DEAD_AMBIENT), "a quality change keeps a dead map dark")
	g.set_dim(0.0)
	T.ok(is_equal_approx(g.env.ambient_light_energy, amb) and is_equal_approx(g.env.sdfgi_energy, 1.0), "lit again: the look's ambient is back")
	# the grid view follows grid.dark, eases in and gives the light back when it goes away
	var fm := FakeMode.new(); fm.world = Game.world; add_child(fm)
	var v := V4GridView.new(); v.mode = fm; add_child(v)
	v._grid = {"dark": 1.0}
	v._process(0.5)
	T.ok(g.dim > 0.3 and g.dim < 0.5, "the view eases the dimming in (%.2f after 0.5 s)" % g.dim)
	v._process(5.0)
	T.ok(is_equal_approx(g.dim, 1.0), "all lamps off: fully dim (%.2f)" % g.dim)
	v._grid = {"dark": 0.25}; v._process(5.0)
	T.ok(is_equal_approx(g.dim, 0.25), "some lamps on: partly dim (%.2f)" % g.dim)
	v.queue_free(); await get_tree().process_frame
	T.ok(is_equal_approx(g.dim, 0.0), "leaving the mode gives the light back")
	fm.queue_free()

func _bodies() -> void:
	WardrobeStore.reset()
	Config.settings.set_value("user", "outfit", "")
	Config.settings.set_value("user", "skin", -1)
	T.ok(WardrobeStore.current().body == HumanChar.FIRST, "a new player wears the man (body %d)" % WardrobeStore.current().body)
	T.ok(WardrobeHub.mine().body >= HumanChar.FIRST, "the look in use of a new player is a grown body")
	var all_human := true
	for peer in [1, 2, 3, 5, 3001, 3002, 3003, 4242]:
		if not (WardrobeHub.view(peer).outfit as Outfit).body >= HumanChar.FIRST: all_human = false
		if WardrobeHub.default_look(peer).body < HumanChar.FIRST: all_human = false
	T.ok(all_human, "players and bots without a look of their own are drawn as grown bodies")
	var av := Avatar.new(); av.show_tag = false; add_child(av)
	av.set_view(WardrobeHub.view(77), 0)
	T.ok(av._human and av.skin >= HumanChar.FIRST, "an avatar built from the default view is a human body (skin %d)" % av.skin)
	av.queue_free()
	# the menu picker: grown bodies first, the small characters still there, the worn body is shown
	var order := SkinPicker.ORDER
	T.ok(order[0] == HumanChar.FIRST and order[1] == HumanChar.FIRST + 1, "the picker starts with Man and Woman")
	var seen := {}
	for b in order: seen[b] = true
	T.ok(seen.size() == Wardrobe.BODY_NAMES.size(), "every body, the small characters too, can be picked (%d)" % seen.size())
	var p := SkinPicker.new(true); add_child(p)
	T.ok(p._name.text == "Man" and p.index == 0, "the menu preview of a new player shows the man (%s)" % p._name.text)
	p._step(1)
	T.ok(WardrobeHub.mine().body == HumanChar.FIRST + 1 and p._name.text == "Woman", "next shows and wears the woman")
	# a second picker (the Settings one) and a change made elsewhere (the Wardrobe wears through WardrobeHub): both follow
	var p2 := SkinPicker.new(false); add_child(p2)
	T.ok(p2._name.text == "Woman", "a picker made later shows the worn Woman (%s)" % p2._name.text)
	WardrobeHub._last_sent = -10.0   # the change cooldown is not under test
	p._step(-1)
	await get_tree().process_frame; await get_tree().process_frame
	T.ok(p._name.text == "Man" and p2._name.text == "Man" and p2.index == 0, "stepping in one picker moves the other (%s, %s)" % [p._name.text, p2._name.text])
	var wo := WardrobeHub.mine().copy(); wo.set_body(HumanChar.FIRST + 1)
	WardrobeHub._last_sent = -10.0
	WardrobeHub.wear(wo)   # as the Wardrobe screen does
	await get_tree().process_frame; await get_tree().process_frame
	T.ok(p._name.text == "Woman" and p2._name.text == "Woman", "a change made in the Wardrobe reaches both pickers (%s, %s)" % [p._name.text, p2._name.text])
	p2.queue_free()
	for i in 7:   # Woman, Build A, Build B, Knight, Barbarian, Mage, Rogue
		WardrobeHub._last_sent = -10.0; p._step(1)
	await get_tree().create_timer(0.1).timeout
	T.ok(WardrobeHub.mine().body in range(0, 5), "walking on reaches the small characters (body %d)" % WardrobeHub.mine().body)
	# a saved outfit of a small character keeps working
	var knight := Outfit.default_for(0)
	Config.settings.set_value("user", "outfit", knight.to_text())
	WardrobeHub.my_bytes = PackedByteArray()
	T.ok(WardrobeStore.current().body == 0 and WardrobeHub.mine().body == 0, "a saved Knight outfit is still the Knight")
	p.queue_free()
	Config.settings.set_value("user", "outfit", ""); WardrobeHub.my_bytes = PackedByteArray()
