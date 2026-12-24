extends Node
## Team G2 (depth wave 2, interface and comfort items 254 255 257 263 264 267 268 270 271 273 275) on a listen host: settings, flash and
## shake scaling, palettes and icons, the sound table, captions, wall muffling, loudness events, the fixed hour, emotes, spectating,
## snapping, rows of blocks, rollback.
## ./gd run -- --host --map=void --port=32940 --no-ui --no-save --test=res://tests/g2_unit.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g2_unit"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	await wait(0.3)
	_settings()
	_palette_and_badges()
	_sound_table()
	await _captions()
	await _occlusion()
	await _noise()
	await _hour()
	await _emotes()
	await _spectate()
	_snap()
	await _rows()
	await _rollback()
	T.finish(get_tree(), "g2_unit")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func reset_settings() -> void:
	for k in ["ui_scale", "flash_level", "reduce_shake", "shake_level", "view_bob", "reduced_motion", "palette", "captions"]:
		if Config.settings.has_section_key("user", k): Config.settings.erase_section_key("user", k)

# --- 273 and the flashes and shakes ------------------------------------------------------------------------------------------

func _settings() -> void:
	reset_settings()
	T.ok(is_equal_approx(Comfort.flash(), 1.0) and is_equal_approx(Comfort.shake(), 1.0) and is_equal_approx(Comfort.ui_scale(), 1.0), "defaults: full flashes, shake on, 100% interface")
	Config.set_setting("flash_level", 40.0); Config.set_setting("reduce_shake", true); Config.set_setting("ui_scale", 150.0)
	T.ok(is_equal_approx(Comfort.flash(), 0.4) and Comfort.shake() == 0.0 and is_equal_approx(Comfort.ui_scale(), 1.5), "the three settings read back")
	Config.set_setting("ui_scale", 300.0)
	T.ok(is_equal_approx(Comfort.ui_scale(), 1.5), "the interface size is clamped to 150%")
	Config.set_setting("ui_scale", 50.0)
	T.ok(is_equal_approx(Comfort.ui_scale(), 0.75), "and to 75% below")
	Config.set_setting("ui_scale", 125.0)
	SettingsPanel.apply_video()
	T.ok(is_equal_approx(get_tree().root.content_scale_factor, 1.25), "apply_video puts the interface size on the window (content scale factor %.2f)" % get_tree().root.content_scale_factor)
	# an explosion light: full, dimmed, off
	var before := w.find_children("*", "OmniLight3D", true, false).size()
	Config.set_setting("flash_level", 100.0)
	Fx._flash(w, Vector3(0, 3, 0), Color.WHITE, 10.0, 5.0, 5.0)
	var lights := w.find_children("*", "OmniLight3D", true, false)
	T.ok(lights.size() == before + 1 and is_equal_approx((lights.back() as OmniLight3D).light_energy, 10.0), "a flash at 100% has its full energy")
	Config.set_setting("flash_level", 50.0)
	Fx._flash(w, Vector3(0, 3, 0), Color.WHITE, 10.0, 5.0, 5.0)
	lights = w.find_children("*", "OmniLight3D", true, false)
	T.ok(is_equal_approx((lights.back() as OmniLight3D).light_energy, 5.0), "at 50% half the energy")
	Config.set_setting("flash_level", 0.0)
	var n_before := w.find_children("*", "OmniLight3D", true, false).size()
	Fx._flash(w, Vector3(0, 3, 0), Color.WHITE, 10.0, 5.0, 5.0)
	T.ok(w.find_children("*", "OmniLight3D", true, false).size() == n_before, "at 0% no light is made at all")
	# the camera shake
	var l := w.players.local
	l.shake = 1.5
	Config.set_setting("reduce_shake", false)
	var shaken := false
	for i in 6:
		l._process(0.016)
		l.shake = 1.5
		var f := Basis.from_euler(Vector3(l.pitch + l.kick, l.yaw, 0.0))
		if not l.cam.global_transform.basis.is_equal_approx(f): shaken = true
	T.ok(shaken, "the camera shakes when it is allowed to")
	Config.set_setting("reduce_shake", true)
	l.shake = 1.5; l.kick = 0.0
	var steady := true
	for i in 6:
		l._process(0.016)
		l.shake = 1.5
		var f := Basis.from_euler(Vector3(l.pitch + l.kick, l.yaw, 0.0))
		if not l.cam.global_transform.basis.is_equal_approx(f): steady = false
	T.ok(steady, "with reduced shake the same shake value moves nothing")
	l.shake = 0.0
	# every flash and shake site asks Comfort (a new one that forgets would be found here)
	var sites := {"res://combat/fx.gd": 2, "res://gfx/gun_view.gd": 1, "res://sim/electric_view.gd": 1, "res://tools_game/tool_gun_anim.gd": 1, "res://voxel/block_fx.gd": 1,
		"res://voxel/block_cursor.gd": 1, "res://props/matter_fx.gd": 1, "res://player/local_controller.gd": 1, "res://ui/notice_view.gd": 1, "res://tools_game/tool_feedback.gd": 1, "res://combat/combat.gd": 1, "res://ui/hud.gd": 1, "res://combat/hit_marker.gd": 1}
	var all := true
	for path: String in sites:
		var src := FileAccess.get_file_as_string(path)
		if src.count("Comfort.") < int(sites[path]): all = false; print("[g2] ", path, " has ", src.count("Comfort."), " uses of Comfort, wanted ", sites[path])
	T.ok(all, "every existing flash and shake site reads Comfort")
	# the settings page builds
	var page := VBoxContainer.new(); add_child(page)
	ComfortPage.build(page)
	T.ok(page.get_child_count() >= 11, "the Comfort page builds its controls")
	var sp := SettingsPanel.new(); add_child(sp)
	T.ok(sp._chips.has("comfort") and sp._pages.has("comfort"), "the settings panel has the Comfort tab")
	page.queue_free(); sp.queue_free()
	reset_settings()
	SettingsPanel.apply_video()

# --- 271 ---------------------------------------------------------------------------------------------------------------------

func _palette_and_badges() -> void:
	reset_settings()
	T.ok(Palette.team(1).is_equal_approx(PlayerInfo.TEAM_COLORS[1]) and Palette.team(2).is_equal_approx(PlayerInfo.TEAM_COLORS[2]), "the standard palette keeps the team colours of before")
	var seen := {}
	for p in Palette.NAMES.size():
		Config.set_setting("palette", p)
		seen[Palette.team(1).to_html()] = true
		T.ok(Vector3(Palette.team(1).r, Palette.team(1).g, Palette.team(1).b).distance_to(Vector3(Palette.team(2).r, Palette.team(2).g, Palette.team(2).b)) > 0.5, "palette %d: the teams are far apart as colours" % p)
	T.ok(seen.size() == 3, "three palettes give three different team 1 colours")
	Config.set_setting("palette", 1)
	T.ok(not Palette.highlight(1).is_equal_approx(Palette.HIGHLIGHTS[0][1]) and Palette.state("hot").g > Palette.state("hot").b, "highlights and states follow the palette")
	for kind in ["bolt", "flame", "drop", "triangle", "square", "circle", "arrow"]:
		var im := Palette.texture(kind).get_image()
		var solid := 0
		for y in range(0, Palette.SIZE, 4): for x in range(0, Palette.SIZE, 4): if im.get_pixel(x, y).a > 0.5: solid += 1
		T.ok(solid > 15 and solid < 140, "the %s icon has a real shape (%d of 144 samples)" % [kind, solid])
	T.ok(Palette.team_icon(1) != Palette.team_icon(2) and Palette.team_icon(0) == "", "the two teams have two different shapes")
	# state badges
	var torch := U.prop(w, "dungeon_torch_lit", Vector3(6, 0.4, 6), 0.0)
	var crate := U.prop(w, "proto_box_a", Vector3(8, 0.3, 6), 0.0)
	w.matter.douse(crate, 30.0)
	T.ok(StateBadges.kinds_of_prop(w, torch).has("hot"), "a lit torch carries the hot badge")
	T.ok(StateBadges.kinds_of_prop(w, crate) == (["wet"] as Array[String]), "a soaked crate carries the wet badge: %s" % str(StateBadges.kinds_of_prop(w, crate)))
	T.ok(StateBadges.kinds_of_prop(w, U.prop(w, "proto_box_b", Vector3(10, 0.3, 6), 0.0)).is_empty(), "a plain crate carries none")
	var badges := StateBadges.new(); badges.world = w; add_child(badges)
	badges.show_kinds(["live", "hot", "wet"] as Array[String])
	T.ok(badges._row.get_child_count() == 3, "the badge row shows one chip per state")
	badges.queue_free()
	T.ok(InspectView.state_text(w, crate).contains("Wet"), "the inspect panel says Wet in words")
	reset_settings()

# --- 255 ---------------------------------------------------------------------------------------------------------------------

func _sound_table() -> void:
	T.ok(SoundTable.loudness("explode") > SoundTable.loudness("shoot") and SoundTable.loudness("shoot") > SoundTable.loudness("step") and SoundTable.loudness("step") > 0.0, "explosions carry further than shots, shots further than steps")
	T.ok(SoundTable.row("wood_hit_2") == SoundTable.row("hit") and SoundTable.caption("glass_break_1") == "Glass breaks" and SoundTable.caption("stone_break_3") == "Something breaks", "file names map to rows, glass has its own break")
	T.ok(SoundTable.row("splash_3").get("text") == "Splash" and SoundTable.row("nothing_at_all").is_empty() and SoundTable.loudness("nothing_at_all") == 0.0, "numbered names and unknown names")
	T.ok(SoundTable.is_flat("round_start") and not SoundTable.is_flat("explode"), "flat sounds are marked")
	var bad := []
	for k: String in SoundTable.rows():
		var r: Dictionary = SoundTable.rows()[k]
		if not (r.has("loud") and r.has("text")): bad.append(k)
	T.ok(bad.is_empty(), "every row has a loudness and a caption text: %s" % str(bad))
	var loud_sfx := 0
	for name: String in ["shoot", "explode", "impact", "break", "hurt", "death", "pickup", "round_start", "countdown"]: if SoundTable.rows().has(name): loud_sfx += 1
	T.ok(loud_sfx == 9, "the sounds of Sfx that matter are in the table")

# --- 270 ---------------------------------------------------------------------------------------------------------------------

func _captions() -> void:
	var cam := Transform3D.IDENTITY   # looks along -Z
	T.ok(is_zero_approx(Captions.direction(cam, Vector3(0, 0, -5))), "a sound ahead points up")
	T.ok(is_equal_approx(Captions.direction(cam, Vector3(5, 0, 0)), PI / 2.0) and is_equal_approx(Captions.direction(cam, Vector3(-5, 0, 0)), -PI / 2.0), "right points right, left points left")
	T.ok(is_equal_approx(absf(Captions.direction(cam, Vector3(0, 0, 5))), PI), "behind points down")
	var turned := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)   # looks along -X
	T.ok(is_equal_approx(Captions.direction(turned, Vector3(0, 0, -5)), PI / 2.0), "turning the camera turns the arrow")
	T.ok(Captions.wanted("explode", Vector3(100, 0, 0), Vector3.ZERO) and not Captions.wanted("step", Vector3(100, 0, 0), Vector3.ZERO), "a far explosion is captioned, far steps are not")
	T.ok(Captions.wanted("round_start", null, Vector3.ZERO) and not Captions.wanted("shoot", null, Vector3.ZERO) and not Captions.wanted("place", Vector3(1, 0, 0), Vector3.ZERO), "flat sounds only when marked, silent rows never")
	var view: Captions = w.ping.client.captions
	T.ok(view != null, "the interface client has the captions view")
	Config.set_setting("captions", false)
	SoundTable.heard("explode", Vector3(0, 0, -10))
	T.ok(view.texts().is_empty(), "with captions off nothing is shown")
	Config.set_setting("captions", true)
	var camera := get_viewport().get_camera_3d()
	T.ok(camera != null, "there is a camera")
	var at: Vector3 = camera.global_position + camera.global_transform.basis * Vector3(0, 0, -20)
	SoundTable.heard("explode", at)
	SoundTable.heard("step", camera.global_position + Vector3(60, 0, 0))
	T.ok(view.texts() == (["Explosion"] as Array[String]), "with captions on the explosion shows, the far step does not: %s" % str(view.texts()))
	var line: Dictionary = view._lines["Explosion"]
	T.ok(absf(line.arrow.rotation) < 0.05 and line.far.text == "20 m", "the arrow points ahead and the distance is 20 m (%s, %.2f)" % [line.far.text, line.arrow.rotation])
	SoundTable.heard("explode", camera.global_position + camera.global_transform.basis * Vector3(15, 0, 0))
	T.ok(view.texts().size() == 1 and absf(view._lines["Explosion"].arrow.rotation - PI / 2.0) < 0.05, "the same sound again moves its line (right now)")
	Sfx.play("hurt")
	T.ok(view.texts().has("You are hurt"), "Sfx.play reports its sounds to the captions")
	Config.set_setting("captions", false)
	await wait(0.1)

# --- 254 ---------------------------------------------------------------------------------------------------------------------

func _occlusion() -> void:
	var occ: SoundOcclusion = Sfx.occlusion
	T.ok(occ != null and AudioServer.get_bus_index(SoundOcclusion.BUS) >= 0, "the occlusion node and its bus exist")
	var camera := get_viewport().get_camera_3d()
	var from := camera.global_position
	var voice := from + Vector3(12, 0, 0)
	T.ok(not occ.is_blocked(get_viewport().world_3d.direct_space_state, from, voice), "open air does not block")
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD; wall.collision_mask = 0; wall.set_meta("kind", "block")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(1, 8, 8); cs.shape = bs; wall.add_child(cs)
	w.add_child(wall); wall.global_position = from + Vector3(6, 0, 0)
	await wait(0.1)
	T.ok(occ.is_blocked(get_viewport().world_3d.direct_space_state, from, voice), "a wall in between blocks")
	T.ok(not occ.is_blocked(get_viewport().world_3d.direct_space_state, from, from + Vector3(0, 0, 12)), "a voice to the side of the wall is open")
	T.ok(not occ.is_blocked(get_viewport().world_3d.direct_space_state, from, from + Vector3(1.0, 0, 0)), "close voices are never blocked")
	var stream := load("res://assets/sounds/explode.wav") as AudioStream
	var p := AudioStreamPlayer3D.new(); p.stream = stream; p.bus = "SFX"; p.volume_db = -6.0; p.max_distance = 80.0
	add_child(p); p.global_position = voice; p.play()
	occ.add(p)
	await wait(0.9)
	T.ok(p.bus == SoundOcclusion.BUS and is_equal_approx(p.volume_db, -6.0 - SoundOcclusion.DROP_DB), "behind the wall the voice is on the muffled bus, 10 dB down (%s, %.1f dB)" % [p.bus, p.volume_db])
	wall.queue_free()
	await wait(0.9)
	T.ok(p.bus == "SFX" and is_equal_approx(p.volume_db, -6.0), "wall gone: back on SFX at its own volume (%s, %.1f dB)" % [p.bus, p.volume_db])
	T.ok(occ.rays > 0, "rays were cast: %d" % occ.rays)
	T.ok(AudioServer.get_bus_effect_count(AudioServer.get_bus_index(SoundOcclusion.BUS)) == 1, "the muffled bus has one low-pass filter")
	p.queue_free()

# --- 255 server --------------------------------------------------------------------------------------------------------------

func _noise() -> void:
	var ev := w.ping.noise
	var idle_far := w.npcs.spawn("walker", Vector3(60, 0.1, 0), {"idle": true})
	var idle_near := w.npcs.spawn("walker", Vector3(20, 0.1, 0), {"idle": true})
	T.ok(idle_far != null and idle_near != null and idle_far.idle and idle_near.idle, "two idle creatures stand about")
	var r := ev.emit("step", Vector3(0, 0, 0))
	T.ok(is_equal_approx(r, SoundTable.loudness("step")) and idle_near.idle, "steps (14 m) do not reach 20 m")
	r = ev.emit("shoot", Vector3(0, 0, 0))
	T.ok(is_equal_approx(r, SoundTable.loudness("shoot")) and not idle_near.idle and idle_far.idle, "a shot (60 m) wakes the near one, not the one at 60 m or more")
	ev.emit("explode", Vector3(-150, 0, 0))
	T.ok(idle_far.idle, "an explosion 210 m from it wakes nobody")
	ev.emit("explode", Vector3(40, 0, 0))
	T.ok(not idle_far.idle, "an explosion 20 m from the far one wakes it")
	T.ok(ev.emit("unknown_thing", Vector3.ZERO) == 0.0, "unknown sounds have no loudness")
	T.ok(ev.emit_radius("shoot", Vector3(0, 0, 0), 0.0) == 0.0, "zero reach does nothing")
	var n0 := ev.emitted
	ev.emit("impact", Vector3(5, 0, 5)); ev.emit("impact", Vector3(5, 0, 5))
	T.ok(ev.emitted == n0 + 1, "the same sound from the same place counts once per moment")
	# a hard prop impact and a hand break feed it by themselves
	U.prop(w, "proto_box_a", Vector3(-8, 6, -8), 0.0, false)
	var n1 := ev.emitted
	await wait(1.4)
	T.ok(ev.emitted > n1, "a falling crate hitting the floor makes a sound event (%d new)" % (ev.emitted - n1))
	var n2 := ev.emitted
	w.voxels.set_block(Vector3i(30, 0, 30), Registry.block_id("stone"), 1)
	w.voxels.hand_edited.emit(1, Vector3i(30, 0, 30), 0, Registry.block_id("stone"))
	T.ok(ev.emitted == n2 + 1, "a block placed by hand makes a sound event")
	# clip detection: a burst of loud events reports a moment
	ev._quiet_until = 0.0; ev.window.clear()
	var rs := w.get_node_or_null("ReplayServer") as ReplayServer   # round modes have one; the Sandbox gets one here
	var own := rs == null
	if own: rs = ReplayServer.new(); rs.name = "ReplayServer"; rs.world = w; rs.mode = w.mode; w.add_child(rs)
	rs.sent.clear(); rs._last.clear()
	for i in 4: ev.emit("explode", Vector3(40.0 * i, 0, 200))
	ev.tick(0.25)
	var got := false
	for s: Array in rs.sent: if s[1] == "loud": got = true
	T.ok(got, "four explosions in two seconds are reported as a loud moment for clips (%s, window %d, energy %.0f)" % [str(rs.sent), ev.window.size(), ev.energy()])
	if own: rs.queue_free()
	w.npcs.clear()

# --- 257 ---------------------------------------------------------------------------------------------------------------------

func _hour() -> void:
	T.ok(DayClock.daylight_at(12.0) > 0.99 and DayClock.daylight_at(0.0) < 0.01 and DayClock.daylight_at(23.0) < 0.01, "noon is bright, midnight and 23:00 are dark")
	T.ok(absf(DayClock.daylight_at(6.0) - 0.5) < 0.2 and absf(DayClock.daylight_at(18.0) - 0.5) < 0.2, "dawn and dusk are half light")
	T.ok(DayClock.daylight_at(9.0) > DayClock.daylight_at(6.5) and DayClock.daylight_at(3.0) <= DayClock.daylight_at(5.0), "the day gets brighter towards noon and in the small hours")
	var clock := w.ping.clock
	var gfx := w.get_node_or_null("Gfx") as GfxEnv
	T.ok(gfx != null, "the world has its sky")
	var day_energy := gfx.sun.light_energy
	var day_amb := gfx.env.ambient_light_color
	clock.set_hour(1.0)
	await wait(0.6)
	T.ok(is_equal_approx(clock.hour, 1.0) and gfx.sun.light_energy < 0.05 * day_energy and not gfx.env.ambient_light_color.is_equal_approx(day_amb), "hour 1: the sun is out and the ambient light is dark (sun %.3f of %.2f)" % [gfx.sun.light_energy, day_energy])
	T.ok(gfx.get_node_or_null("Moon") != null and (gfx.get_node("Moon") as DirectionalLight3D).light_energy > 0.2, "there is a moon")
	clock.set_hour(12.0)
	await wait(0.6)
	T.ok(gfx.sun.light_energy > 0.9 * day_energy, "hour 12: sunlight again (%.2f)" % gfx.sun.light_energy)
	clock.set_hour(-1.0)
	await wait(0.6)
	T.ok(is_equal_approx(gfx.sun.light_energy, day_energy) and gfx.env.ambient_light_color.is_equal_approx(day_amb) and gfx.get_node_or_null("Moon") == null, "off: the map's own sky is back exactly")
	T.ok(G2Commands.run("hour", me, PackedStringArray(["22"]), w)[1] and is_equal_approx(clock.hour, 22.0), "/hour 22 sets 22:00")
	T.ok(G2Commands.run("hour", me, PackedStringArray(["7:30"]), w)[1] and is_equal_approx(clock.hour, 7.5), "/hour 7:30")
	T.ok(not G2Commands.run("hour", me, PackedStringArray(["25"]), w)[1] and is_equal_approx(clock.hour, 7.5), "/hour 25 is refused")
	T.ok(str(G2Commands.run("hour", me, PackedStringArray(["7.5"]), w)[0]).contains("7:30"), "/hour 7.5 says 7:30")
	clock.set_hour(22.0)
	var again := DayClock.new(); again.setup(w)
	T.ok(is_equal_approx(again.hour, 22.0), "an hour set with /hour survives a restart of the world (a new clock starts at it)")
	G2Commands.run("hour", me, PackedStringArray(["off"]), w)
	T.ok(is_equal_approx(clock.hour, -1.0), "/hour off")
	var again2 := DayClock.new(); again2.setup(w)
	T.ok(is_equal_approx(again2.hour, -1.0), "and /hour off survives it too")
	DayClock.override = -2.0
	await wait(0.6)

# --- 267 ---------------------------------------------------------------------------------------------------------------------

func _emotes() -> void:
	# one system: the wheel chooses among the human emotes, the id rides in the state flags (humans/emotes.gd)
	T.ok(EmoteAnims.count() == 6 and EmoteAnims.LIST.map(func(e): return e.id) == ["wave", "point", "cheer", "sit", "shrug", "lie"], "the classic bodies keep six emote poses")
	var names_ok := true
	for id in range(1, Emotes.COUNT + 1):
		names_ok = names_ok and Emotes.valid(id) and Emotes.name_of(id) != "" and Emotes.classic(id) < EmoteAnims.count()
	T.ok(names_ok and not Emotes.valid(0) and not Emotes.valid(Emotes.COUNT + 1) and Emotes.COUNT <= 15, "every emote of the wheel has a name and a classic pose (%d emotes, 4 bits)" % Emotes.COUNT)
	for need in ["wave", "point", "cheer", "sit", "shrug", "lie"]:
		var found := false
		for id in Emotes.LIST:
			var i: int = Emotes.classic(id)
			if i >= 0 and EmoteAnims.LIST[i].id == need: found = true
		T.ok(found, "the wheel reaches the old '%s' (as a human emote or its classic pose)" % need)
	T.ok(not InputMap.has_action("emote") or InputMap.action_get_events("emote")[0].physical_keycode == KEY_PERIOD, "the emote key is the period")
	T.ok(ExtraInput.KEYS.headlights == KEY_U and not InputSetup.KEYS.has("emote"), "U stays with the headlights, nothing cycles emotes")
	var ctl := w.players.local
	T.ok(ctl.can_emote(), "emotes are allowed in Sandbox")
	var wheel := EmoteWheel.new(); wheel.world = w; add_child(wheel)
	T.ok(wheel.buttons.size() == Emotes.COUNT + 1, "the wheel has a button for every emote and one to stop")
	wheel.choose(7)
	await wait(0.2)
	T.ok(ctl.emote == 7 and Emotes.of_flags(ctl.body_flags()) == 7, "choosing puts the emote in the state flags")
	T.ok(ctl.is_third(), "while emoting the camera is in third person")
	await wait(0.4)
	var sp: ServerPlayer = w.players._sp.get(1)
	T.ok(sp != null and Emotes.of_flags(sp.extra) == 7, "the server relays it")
	var av := Avatar.new(); av.show_tag = false; w.add_child(av); av.set_skin(0)
	await wait(0.2)
	var F := PMsg.F_ALIVE | PMsg.F_GROUND
	av.update_motion(0.05, Vector3.ZERO, 0.0, 0.0, F | (7 << PMsg.EMOTE_SHIFT))
	T.ok(av.emote_pose == "sit", "a classic body sits on the ground for emote 7")
	av.update_motion(0.05, Vector3.ZERO, 0.0, 0.0, F)
	T.ok(av.emote_pose == "", "and gets up when the id leaves the flags")
	av.update_motion(0.05, Vector3.ZERO, 0.0, 0.0, F | (Emotes.LIE << PMsg.EMOTE_SHIFT))
	T.ok(av.emote_pose == "lie", "emote lie down lies it on its back")
	av.update_motion(0.05, Vector3.ZERO, 0.0, 0.0, F | (14 << PMsg.EMOTE_SHIFT))
	T.ok(av.emote_pose == "" and av._tree != null and av._emote_anim.animation == "emote_cheer", "cheer plays the arm clip on a classic body")
	av.queue_free()
	ctl.velocity = Vector3(3, 0, 0)
	var f := ctl.body_flags()
	T.ok(ctl.emote == 0 and Emotes.of_flags(f) == 0, "moving stops it")
	ctl.velocity = Vector3.ZERO
	wheel.choose(5)
	await wait(0.1)
	T.ok(ctl.emote == 5, "dance")
	ctl._primary = false
	ctl.emote = 5
	ctl.alive = false
	ctl.body_flags()
	T.ok(ctl.emote == 0 and not ctl.can_emote(), "a dead player cannot emote")
	ctl.alive = true
	wheel.choose(0)
	T.ok(ctl.emote == 0, "Stop stops")
	wheel.queue_free()
	await wait(0.1)

# --- 268 ---------------------------------------------------------------------------------------------------------------------

func _spectate() -> void:
	var p2 := U.fake(w, 11, Vector3(10, 0.05, 10), 0.5)
	var p3 := U.fake(w, 12, Vector3(-10, 0.05, 10), 1.0)
	var p4 := U.fake(w, 13, Vector3(-10, 0.05, -10), 2.0)
	p4.alive = false
	var list := Spectate.targets_for(w, me)
	T.ok(list == ([11, 12] as Array[int]), "the living others can be watched, the dead one and I cannot: %s" % str(list))
	T.ok(Spectate.step(list, 11, 1) == 12 and Spectate.step(list, 12, 1) == 11 and Spectate.step(list, 11, -1) == 12 and Spectate.step(list, 99, 1) == 11, "next and previous wrap round")
	T.ok(Spectate.step([] as Array[int], 0, 1) == 0, "nobody to watch is 0")
	p3.disguise = "proto_box_a"
	T.ok(Spectate.targets_for(w, me) == ([11] as Array[int]), "a disguised hider cannot be watched")
	p3.disguise = ""
	var sp: Spectate = w.ping.client.spectate
	me.alive = true
	T.ok(not sp.active(), "alive players do not spectate")
	me.alive = false; w.players.local.alive = false
	T.ok(sp.active() and sp.can_fly(), "a dead player spectates; Sandbox allows the free camera")
	sp.target = 0
	await wait(0.3)
	T.ok(sp.target == 11, "the first target is picked: %d" % sp.target)
	var cam := w.players.local.cam
	var tn := w.players.node_of(11)
	var head: Vector3 = (tn.global_position if tn != null else p2.position) + Vector3.UP * 1.5
	T.ok(cam.global_position.distance_to(head) <= Spectate.DIST + 0.1 and cam.global_position.distance_to(head) > 0.3, "the camera orbits the target at about %.1f m (%.2f)" % [Spectate.DIST, cam.global_position.distance_to(head)])
	sp.free = true; sp._free_pos = Vector3(0, 20, 0)
	await wait(0.1)
	T.ok(cam.global_position.is_equal_approx(Vector3(0, 20, 0)), "the free camera sits where it was put")
	sp.free = false
	p2.alive = false; p3.alive = false
	await wait(0.2)
	T.ok(sp.target == 0 and not sp._bar.visible, "nobody left: the bar is gone and the default camera stays")
	me.alive = true; w.players.local.alive = true
	await wait(0.1)
	T.ok(not sp._bar.visible, "alive again: no bar")
	U.drop_fake(w, 11); U.drop_fake(w, 12); U.drop_fake(w, 13)
	var lz := Registry.new_mode("lastzone")
	T.ok(lz.spectates_itself() and not w.mode.spectates_itself(), "Last Zone keeps its own spectating, Sandbox does not")
	lz.free()

# --- 263 ---------------------------------------------------------------------------------------------------------------------

func _snap() -> void:
	T.ok(is_equal_approx(PropSnap.snap(0.37), 0.25) and is_equal_approx(PropSnap.snap(0.38), 0.5) and is_equal_approx(PropSnap.snap(-0.1), 0.0), "snap rounds to 0.25")
	var g := PropSnap.to_grid(Vector3(1.37, 0.52, 2.61), Vector3.UP)
	T.ok(is_equal_approx(g.x, 1.25) and is_equal_approx(g.z, 2.5) and is_equal_approx(g.y, 0.52), "on a floor x and z snap, the height that rests on it stays")
	g = PropSnap.to_grid(Vector3(1.37, 0.52, 2.61), Vector3.RIGHT)
	T.ok(is_equal_approx(g.x, 1.37) and is_equal_approx(g.y, 0.5) and is_equal_approx(g.z, 2.5), "on a wall facing +x, y and z snap")
	T.ok(is_equal_approx(PropSnap.half_extent(Vector3(2, 1, 4), 0.0).z, 2.0) and is_equal_approx(PropSnap.half_extent(Vector3(2, 1, 4), PI / 2.0).z, 1.0), "half extents turn with the yaw")
	var target := Transform3D(Basis(Vector3.UP, 0.0), Vector3(10, 0.5, 10))
	var f := PropSnap.to_face(target, Vector3(1, 1, 1), Vector3(2, 1, 1), 0.1, Vector3(10.5, 0.6, 10.13), Vector3.RIGHT)
	T.ok(not f.is_empty() and is_equal_approx(f.yaw, 0.0) and is_equal_approx(f.pos.z, 10.25), "a 2 m wide box lines up against the +x face on the grid (%s)" % str(f))
	T.ok(is_equal_approx(f.pos.x, 10.0 + 0.5 + 1.0), "flush: half of the target plus half of the ghost along the normal")
	var tf := Transform3D(Basis(Vector3.UP, 0.5), Vector3.ZERO)
	var f2 := PropSnap.to_face(tf, Vector3(1, 1, 1), Vector3(1, 1, 1), 0.9, Vector3(0.3, 0.5, 0.0), tf.basis * Vector3.RIGHT)
	T.ok(is_equal_approx(f2.yaw, 0.5), "the ghost takes the target's yaw within a quarter turn: %s" % str(f2.get("yaw")))
	var f3 := PropSnap.to_face(tf, Vector3(1, 1, 1), Vector3(1, 1, 1), 2.2, Vector3(0.3, 0.5, 0.0), tf.basis * Vector3.RIGHT)
	T.ok(is_equal_approx(f3.yaw, 0.5 + PI / 2.0), "a ghost turned 90 degrees keeps that quarter turn")
	T.ok(PropSnap.to_face(Transform3D(Basis(Vector3.RIGHT, 1.0), Vector3.ZERO), Vector3.ONE, Vector3.ONE, 0.0, Vector3.ZERO, Vector3.UP).is_empty(), "a tilted prop is only grid-snapped")
	# the handler: the ghost goes onto the grid while the key is held
	var h := w.handler_for("prop:proto_box_a") as PropHandler
	h.select("prop:proto_box_a")
	h.aim_override = {"from": Vector3(0.0, 4.0, 0.0), "dir": Vector3(0.1737, -1.0, 0.0831)}
	h.tick(0.016, {})
	var free_pos := h._pos
	T.ok(not is_equal_approx(fposmod(free_pos.x, 0.25), 0.0) or not is_equal_approx(fposmod(free_pos.z, 0.25), 0.0), "without the key the ghost sits where the ray lands (%s)" % str(free_pos))
	h.snap_override = true
	h.tick(0.016, {})
	T.ok(absf(h._pos.x / 0.25 - roundf(h._pos.x / 0.25)) < 0.001 and absf(h._pos.z / 0.25 - roundf(h._pos.z / 0.25)) < 0.001 and is_equal_approx(h._pos.y, free_pos.y), "holding snap puts x and z on the 0.25 grid and keeps the height (%s)" % str(h._pos))
	h.snap_override = false
	h.deselect()

func _rows() -> void:
	var row := BlockLine.cells(Vector3i(2, 3, 4), Vector3i(7, 3, 5))
	T.ok(row.size() == 6 and row[0] == Vector3i(2, 3, 4) and row[5] == Vector3i(7, 3, 4), "a row follows the longer direction (x here) and includes the end: %s" % str(row))
	T.ok(BlockLine.cells(Vector3i(0, 0, 0), Vector3i(0, 0, -3)).back() == Vector3i(0, 0, -3) and BlockLine.cells(Vector3i(5, 5, 5), Vector3i(5, 5, 5)).size() == 1, "downwards and backwards, and one cell is one cell")
	T.ok(BlockLine.cells(Vector3i(0, 0, 0), Vector3i(100, 0, 0)).size() == BlockLine.MAX, "a row is at most %d" % BlockLine.MAX)
	# the handler: floor of stone, the host stands in the middle, drags a row of planks along x
	var v := w.voxels
	var stone := Registry.block_id("stone"); var planks := Registry.block_id("planks")
	for x in range(0, 17): for z in range(0, 17): v.set_block(Vector3i(x, 0, z), stone)
	await wait(0.4)
	w.players.local.bot = {"yaw": 0.0, "pitch": 0.0}
	U.aim_at(w, me, Vector3(8.5, 1.0, 8.5), Vector3(10.5, 1.0, 11.5))
	await wait(0.2)
	var h := w.handler_for("block:planks") as BlockHandler
	h.select("block:planks")
	var hit := func(cell: Vector3i) -> Dictionary: return {"kind": "block", "cell": cell + Vector3i.DOWN, "place": cell, "normal": Vector3.UP, "pos": Vector3(cell) + Vector3(0.5, 0.0, 0.5), "dist": 2.0}
	h.tick(0.016, hit.call(Vector3i(6, 1, 11)))
	h.secondary(true)
	T.ok(h._line_on and h._row.size() == 1, "pressing starts a row of one at the aimed cell")
	h.tick(0.016, hit.call(Vector3i(10, 1, 11)))
	T.ok(h._row.size() == 5 and h._line.visible, "dragging along the floor makes a row of 5 and shows it")
	T.ok(v.get_block(Vector3i(8, 1, 11)) == 0, "nothing is placed while the button is down")
	v.set_block(Vector3i(9, 1, 11), stone)   # something is in the way
	h.tick(0.016, hit.call(Vector3i(10, 1, 11)))
	T.ok(h._row.size() == 3, "the row stops in front of the block in the way (%d)" % h._row.size())
	v.set_block(Vector3i(9, 1, 11), 0)
	h.tick(0.016, hit.call(Vector3i(10, 1, 11)))
	T.ok(h._row.size() == 5, "and grows again when it is gone")
	h.secondary(false)
	T.ok(not h._line_on and h._queue.size() == 5 and not h._line.visible, "letting go queues the five cells and hides the preview")
	for i in 40:
		h.tick(0.016, hit.call(Vector3i(10, 1, 11)))
		await wait(0.04)
	var placed := 0
	for x in range(1, 6): if v.get_block(Vector3i(x + 5, 1, 11)) == planks: placed += 1
	T.ok(placed == 5, "the row of planks stands: %d of 5" % placed)
	# a click without dragging is one block
	h.tick(0.016, hit.call(Vector3i(13, 1, 11)))
	h.secondary(true); h.secondary(false)
	for i in 12:
		h.tick(0.016, hit.call(Vector3i(13, 1, 11)))
		await wait(0.04)
	T.ok(v.get_block(Vector3i(13, 1, 11)) == planks and v.get_block(Vector3i(14, 1, 11)) == 0, "a plain click places one block (%d at -2, %d at -1; queue %d, line_on %s)" % [v.get_block(Vector3i(13, 1, 11)), v.get_block(Vector3i(14, 1, 11)), h._queue.size(), h._line_on])
	# a row that leaves the reach is cut
	h.tick(0.016, hit.call(Vector3i(6, 1, 12)))
	h.secondary(true)
	h.tick(0.016, hit.call(Vector3i(25, 1, 12)))
	T.ok(h._row.size() < 19 and h._row.size() >= 5, "cells beyond reach are not part of the row (%d of 20)" % h._row.size())
	h.deselect()
	T.ok(not h._line_on and h._queue.is_empty(), "putting the item away drops the row")
	w.players.local.bot = {}

# --- 275 ---------------------------------------------------------------------------------------------------------------------

func _rollback() -> void:
	var j := w.ping.journal
	var v := w.voxels
	var stone := Registry.block_id("stone"); var planks := Registry.block_id("planks"); var sand := Registry.block_id("sand")
	var a := U.fake(w, 21, Vector3(40, 0.05, 40)); a.name = "Arson"
	var b := U.fake(w, 22, Vector3(44, 0.05, 40)); b.name = "Builder"
	# A builds ten stone blocks by hand; B builds over three of them
	var hand := func(peer: int, cell: Vector3i, id: int) -> void:
		var old := v.get_block(cell)
		v.set_block(cell, id, peer)
		v.hand_edited.emit(peer, cell, old, id)
	for x in 10: hand.call(21, Vector3i(40 + x, 0, 50), stone)
	for x in 3: hand.call(22, Vector3i(40 + x, 0, 50), planks)
	hand.call(22, Vector3i(40, 0, 52), planks)
	T.ok(j.entries.size() >= 14, "the journal wrote down the edits: %d" % j.entries.size())
	T.ok(j.peer_of("arson") == 21 and j.peer_of("21") == 21 and j.peer_of("Buil") == 22 and j.peer_of("nobody") == 0, "players are found by name, prefix and number")
	var plan := j.plan(21, 5.0)
	T.ok(plan.cells.size() == 7 and int(plan.blocked) == 3, "rollback of A: 7 cells to put back, 3 changed since by B (%d / %d)" % [plan.cells.size(), plan.blocked])
	T.ok(v.get_block(Vector3i(45, 0, 50)) == stone, "planning changes nothing")
	var pb := j.plan(22, 5.0)
	T.ok(pb.cells.size() == 4, "rollback of B: its 3 over-builds and 1 more: %d" % pb.cells.size())
	j.rollback(21, 5.0)
	var res: Array = await j.done
	T.ok(res[0] == 7 and res[1] == 3, "done: 7 restored, 3 skipped (%s)" % str(res))
	var left := 0
	for x in range(3, 10): if v.get_block(Vector3i(40 + x, 0, 50)) == stone: left += 1
	T.ok(left == 0 and v.get_block(Vector3i(40, 0, 50)) == planks and v.get_block(Vector3i(42, 0, 50)) == planks and v.get_block(Vector3i(43, 0, 50)) == 0, "A's blocks are gone, B's three stay where B built over A")
	# players who left can still be rolled back, by name
	Game.players.erase(22)
	T.ok(j.peer_of("builder") == 22 and j.name_of(22) == "Builder", "a player who left is still found by name")
	j.rollback(22, 5.0)
	await j.done
	T.ok(v.get_block(Vector3i(40, 0, 50)) == stone and v.get_block(Vector3i(40, 0, 52)) == 0, "B's blocks are put back after B left (what stood there before B: A's stone, or nothing)")
	# the window: edits older than the minutes asked for stay
	hand.call(21, Vector3i(60, 0, 60), stone)
	j.time_shift += 600.0
	hand.call(21, Vector3i(61, 0, 60), stone)
	var p10 := j.plan(21, 5.0)
	T.ok(p10.cells.size() == 1 and p10.cells[0][0] == Vector3i(61, 0, 60), "only the last five minutes: the old stone stays")
	j.prune()
	T.ok(j.plan(21, 30.0).cells.size() == 2, "the older one is still inside the half hour")
	j.time_shift += 1500.0
	j.prune()
	T.ok(j.entries.size() < 3, "after half an hour the journal forgets")
	# the simulation: sand falls, the sim rollback puts it back
	var top := Vector3i(70, 8, 70)
	for x in range(68, 73): for z in range(68, 73): v.set_block(Vector3i(x, 0, z), stone)
	v.set_block(top, sand)
	w.sim.advance(3.0)
	T.ok(v.get_block(top) == 0 and v.get_block(Vector3i(70, 1, 70)) == sand, "the sand fell to the floor")
	var ps := j.plan("sim", 5.0)
	T.ok(ps.cells.size() == 2, "the plan for the simulation holds the fall (2 cells: %d)" % ps.cells.size())
	j.rollback("sim", 5.0)
	await j.done
	T.ok(v.get_block(top) == sand and v.get_block(Vector3i(70, 1, 70)) == 0, "the sand is back where it started")
	# commands
	var r := G2Commands.run("rollback", me, PackedStringArray(["nobody", "5"]), w)
	T.ok(not r[1], "an unknown player gives a message: %s" % r[0])
	hand.call(21, Vector3i(80, 0, 80), stone)
	r = G2Commands.run("rollback", me, PackedStringArray(["arson", "10"]), w)
	T.ok(r[1] and r[2] and str(r[0]).contains("1 blocks of Arson"), "/rollback arson 10 announces itself: %s" % r[0])
	await j.done
	T.ok(v.get_block(Vector3i(80, 0, 80)) == 0, "and does it")
	r = G2Commands.run("rollback", me, PackedStringArray([]), w)
	T.ok(not r[1], "no arguments: usage")
	U.drop_fake(w, 21)
