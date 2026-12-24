extends Node
## Screenshots of the comfort items. One scene per run:
## ./gd shot 80 -- --host --map=flatgrass --mode=sandbox --port=32936 --no-save --no-ui --scene=hud --test=res://tests/g2_shots.gd   (writes shot_g2_<scene>.png)
## scenes: settings, settings150, hud, night, rows, spectate, snap, palettes
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var scene := "hud"

func _ready() -> void:
	scene = str(Config.args.get("scene", "hud"))
	get_tree().create_timer(70.0).timeout.connect(func(): print("[g2_shots] timeout"); get_tree().quit(1))
	await get_tree().create_timer(2.0).timeout
	w = Game.world
	var l := w.players.local
	var feet := l.global_position
	l.bot = {"yaw": 0.0, "pitch": -0.12}
	call("_scene_" + scene, feet)
	await get_tree().create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_g2_%s.png" % scene)
	get_tree().quit(0)

func _ground(x: float, z: float) -> float:
	return float(w.voxels.height_at(floori(x), floori(z)))

func _scene_hud(feet: Vector3) -> void:
	Config.set_setting("captions", true)
	var f := Vector3(feet.x, 0, feet.z)
	for i in 3:   # props in front: a torch, a wet crate
		pass
	var torch := U.prop(w, "dungeon_torch_lit", Vector3(feet.x - 1.2, _ground(feet.x - 1.2, feet.z - 4.0) + 0.4, feet.z - 4.0), 0.0)
	var crate := U.prop(w, "proto_box_a", Vector3(feet.x + 0.4, _ground(feet.x, feet.z - 4.0) + 0.4, feet.z - 4.0), 0.0)
	w.matter.douse(crate, 30.0)
	# two team mates with their shape above the name
	var red := Avatar.new(); w.add_child(red); red.set_skin(0); red.global_position = Vector3(feet.x - 3.0, _ground(feet.x - 3.0, feet.z - 7.0), feet.z - 7.0)
	red.set_label("Rhea", Palette.team(1), Palette.team_icon(1)); red.rotation.y = 0.5
	var blue := Avatar.new(); w.add_child(blue); blue.set_skin(2); blue.global_position = Vector3(feet.x + 2.5, _ground(feet.x + 2.5, feet.z - 7.0), feet.z - 7.0)
	blue.set_label("Bo", Palette.team(2), Palette.team_icon(2)); blue.rotation.y = -0.4
	for a in [red, blue]: a.update_motion(0.016, Vector3.ZERO, a.rotation.y, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
	var cam := w.players.camera()
	var base: Vector3 = cam.global_position
	SoundTable.heard("explode", base + Vector3(30, 0, -20))
	SoundTable.heard("shoot", base + Vector3(-25, 0, 10))
	SoundTable.heard("step", base + Vector3(-4, 0, -6))
	SoundTable.heard("splash", base + Vector3(2, 0, 12))
	SoundTable.heard("hurt")
	w.ping.client.badges.set_process(false)
	w.ping.client.badges.show_kinds(["live", "hot", "wet"] as Array[String])
	w.ping.client.wheel.open()

func _scene_night(feet: Vector3) -> void:
	w.ping.clock.set_hour(22.5)
	U.prop(w, "dungeon_torch_lit", Vector3(feet.x - 1.5, _ground(feet.x - 1.5, feet.z - 5.0) + 0.4, feet.z - 5.0), 0.0)
	U.prop(w, "dungeon_torch_lit", Vector3(feet.x + 2.5, _ground(feet.x + 2.5, feet.z - 7.0) + 0.4, feet.z - 7.0), 0.0)
	U.prop(w, "furniture_lamp_standing", Vector3(feet.x + 0.5, _ground(feet.x, feet.z - 4.0) + 0.95, feet.z - 4.0), 0.0)
	w.matter.set_lit(U.prop(w, "furniture_lamp_standing", Vector3(feet.x - 3.5, _ground(feet.x - 3.5, feet.z - 9.0) + 0.95, feet.z - 9.0), 0.0), true)
	w.players.local.bot = {"yaw": 0.0, "pitch": 0.05}

func _scene_rows(feet: Vector3) -> void:
	var l := w.players.local
	var v := w.voxels
	var planks := Registry.block_id("planks")
	var h := w.handler_for("block:planks") as BlockHandler
	h.select("block:planks")
	var gy := floori(_ground(feet.x, feet.z - 4.0))
	var start := Vector3i(floori(feet.x) - 2, gy, floori(feet.z) - 4)
	var hit := func(cell: Vector3i) -> Dictionary: return {"kind": "block", "cell": cell + Vector3i.DOWN, "place": cell, "normal": Vector3.UP, "pos": Vector3(cell) + Vector3(0.5, 0.0, 0.5), "dist": 3.0}
	h.tick(0.016, hit.call(start))
	h.secondary(true)
	h.tick(0.016, hit.call(start + Vector3i(5, 0, 0)))
	# a finished row beside it
	for i in 6: v.set_block(start + Vector3i(i - 1, 0, -3), planks)
	l.bot = {"yaw": 0.0, "pitch": -0.35}
	_hold_row.call_deferred(h, hit.call(start + Vector3i(5, 0, 0)))

func _hold_row(h: BlockHandler, hit: Dictionary) -> void:
	for i in 200:
		h.tick(0.016, hit)
		await get_tree().process_frame

func _scene_spectate(feet: Vector3) -> void:
	var a := Avatar.new(); w.add_child(a); a.set_skin(1)
	a.global_position = Vector3(feet.x + 6.0, _ground(feet.x + 6.0, feet.z - 6.0), feet.z - 6.0)
	var p := U.fake(w, 9, a.global_position, 0.0); p.name = "Mira"
	var me := Game.me(); me.alive = false; w.players.local.alive = false
	w.players.local.bot = {"yaw": 0.6, "pitch": -0.25}
	# the controller does not move remote nodes here: park a plain node where the spectate camera looks for the peer
	var rp := RemotePlayer.new(9); w.players.add_child(rp); rp.global_position = a.global_position
	w.ping.client.spectate.target = 9

func _scene_snap(feet: Vector3) -> void:
	var gx := feet.x; var gz := feet.z - 2.6
	var gy := _ground(gx, gz)
	var a := U.prop(w, "proto_box_a", Vector3(gx, gy + 0.5, gz), 0.0)
	var size := Registry.prop_size("proto_box_a")
	var h := w.handler_for("prop:proto_box_a") as PropHandler
	h.select("prop:proto_box_a")
	h.snap_override = true
	# aim at the right face of the crate from the front right
	var from := Vector3(gx + 1.6, gy + 1.5, gz + 1.4)
	var target := Vector3(gx + size.x * 0.5, gy + 0.5, gz + 0.13)
	h.aim_override = {"from": from, "dir": target - from}
	w.players.local.bot = {"yaw": 0.0, "pitch": -0.45}
	_keep_snap.call_deferred(h)

func _keep_snap(h: PropHandler) -> void:
	for i in 200:
		h.tick(0.016, {})
		await get_tree().process_frame

func _scene_settings(_feet: Vector3) -> void: _settings(100.0)
func _scene_settings150(_feet: Vector3) -> void: _settings(150.0)

func _settings(pct: float) -> void:
	Config.set_setting("ui_scale", pct)
	Config.set_setting("palette", 1)
	SettingsPanel.apply_video()
	var layer := CanvasLayer.new(); layer.layer = 30; add_child(layer)
	var root := Control.new(); root.theme = BYTheme.build(); UIKit.full_rect(root); layer.add_child(root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.6); UIKit.full_rect(dim); root.add_child(dim)
	var sp := SettingsPanel.new(); root.add_child(sp)
	sp.visible = true
	sp._page("comfort")

func _scene_palettes(_feet: Vector3) -> void:
	var layer := CanvasLayer.new(); layer.layer = 30; add_child(layer)
	var root := Control.new(); root.theme = BYTheme.build(); UIKit.full_rect(root); layer.add_child(root)
	var bg := ColorRect.new(); bg.color = Color(0.12, 0.13, 0.16); UIKit.full_rect(bg); root.add_child(bg)
	var col := UIKit.vbox(26)
	col.position = Vector2(120, 80)
	root.add_child(col)
	for p in Palette.NAMES.size():
		Config.set_setting("palette", p)
		var row := UIKit.hbox(34)
		var l := UIKit.label(Palette.NAMES[p], 30); l.custom_minimum_size.x = 300
		row.add_child(l)
		for t: int in [1, 2]:
			var h := UIKit.hbox(8)
			h.add_child(Palette.icon(Palette.team_icon(t), Palette.team(t), 48))
			h.add_child(UIKit.label(PlayerInfo.TEAM_NAMES[t], 32, Palette.team(t)))
			row.add_child(h)
		for k: String in ["live", "hot", "wet"]:
			var h := UIKit.hbox(8)
			h.add_child(Palette.icon(StateBadges.ICONS[k], Palette.state(k), 48))
			h.add_child(UIKit.label(StateBadges.WORDS[k], 32, Palette.state(k)))
			row.add_child(h)
		col.add_child(row)
	Config.set_setting("palette", 0)

func _scene_captions(_feet: Vector3) -> void:
	Config.set_setting("captions", true)
	var base: Vector3 = w.players.camera().global_position
	SoundTable.heard("explode", base + Vector3(30, 0, 0))      # right
	SoundTable.heard("shoot", base + Vector3(-25, 0, 0))       # left
	SoundTable.heard("splash", base + Vector3(0, 0, 12))       # behind
	SoundTable.heard("ricochet", base + Vector3(-12, 0, -12))  # ahead left
	w.ping.client.badges.set_process(false)
	w.ping.client.badges.show_kinds(["live", "hot", "wet"] as Array[String])
