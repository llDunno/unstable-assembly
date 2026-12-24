extends Node
## Pictures and the flash measurement of polish wave A part two. One scene per run (set APPDATA to a scratch folder first):
## ./gd shot 90 --resolution 1920x1080 -- --host --map=flatgrass --mode=sandbox --port=34062 --no-save --no-ui --no-vsync --scene=page --pct=75 --tag=1080
##    scene=page   the Comfort page of the settings at interface size `pct` (--scroll=1: scrolled to the end); writes shot_pl_page_<pct>_<tag>[_end].png
##    scene=boom   an explosion twelve metres ahead at quality `--q` (0 low, 1 medium, 2 high); writes shot_pl_boom_<q>.png
##    scene=hud    the HUD with a few things on it at the interface size `pct` (writes shot_pl_hud_<pct>_<tag>.png)
##    scene=flash  six seconds of stacked explosions, hurt vignettes and a strobing lamp, every frame measured (--gate=0 turns the limiter off, --hour=22.5 is night)
const U := preload("res://tests/u_util.gd")
var w: World
var scene := "page"

func _ready() -> void:
	scene = str(Config.args.get("scene", "page"))
	get_tree().create_timer(85.0).timeout.connect(func(): print("[pl_shots] timeout"); get_tree().quit(1))
	await get_tree().create_timer(2.0).timeout
	w = Game.world
	print("[pl_shots] user data folder: ", OS.get_user_data_dir(), "  window ", DisplayServer.window_get_size(), "  viewport ", get_viewport().get_visible_rect().size)
	var l := w.players.local
	l.bot = {"yaw": 0.0, "pitch": -0.05}
	await call("_scene_" + scene)
	get_tree().quit(0)

func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_pl_%s.png" % name)
	print("[pl_shots] saved shot_pl_%s.png" % name)

func _ground(x: float, z: float) -> float:
	return float(w.voxels.height_at(floori(x), floori(z)))

func _scene_page() -> void:
	var pct := float(Config.args.get("pct", 100))
	Config.set_setting("ui_scale", pct)
	Config.set_setting("palette", 1)
	SettingsPanel.apply_video()
	var layer := CanvasLayer.new(); layer.layer = 30; add_child(layer)
	var root := Control.new(); root.theme = BYTheme.build(); UIKit.full_rect(root); layer.add_child(root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.6); UIKit.full_rect(dim); root.add_child(dim)
	var sp := SettingsPanel.new(); root.add_child(sp)
	sp.visible = true
	sp._page("comfort")
	var end := int(Config.args.get("scroll", 0)) == 1
	await get_tree().create_timer(1.0).timeout
	if end: (sp._pages["comfort"] as ScrollContainer).scroll_vertical = 100000
	await get_tree().create_timer(0.6).timeout
	await _save("page_%d_%s%s" % [int(pct), str(Config.args.get("tag", "x")), "_end" if end else ""])

func _scene_hud() -> void:
	var pct := float(Config.args.get("pct", 100))
	Config.set_setting("ui_scale", pct)
	SettingsPanel.apply_video()
	var layer := CanvasLayer.new(); add_child(layer)
	var hud := Hud.new(); layer.add_child(hud); hud.bind_world()
	var feet := w.players.local.global_position
	U.prop(w, "proto_box_a", Vector3(feet.x, _ground(feet.x, feet.z - 5.0) + 0.4, feet.z - 5.0), 0.0)
	Game.announce("Round 2 starts", Color(1, 0.85, 0.4), 6.0)
	hud.toasts.toast("Hold E to enter the vehicle", 6.0)
	w.combat.local_hurt.emit(20, Vector3(0, 0, 1))
	await get_tree().create_timer(0.5).timeout
	await _save("hud_%d_%s" % [int(pct), str(Config.args.get("tag", "x"))])

## The two screen shaders (water and burning) with the new uniforms, side by side with reduced motion off and on; and the kill marker.
func _scene_screen() -> void:
	var layer := CanvasLayer.new(); layer.layer = 5; add_child(layer)
	var half := get_viewport().get_visible_rect().size * Vector2(0.5, 1.0)
	for i in 2:
		var calm := i == 1
		for kind in ["underwater", "burn"]:
			var m := ShaderMaterial.new(); m.shader = load("res://sim/%s.gdshader" % ("underwater" if kind == "underwater" else "burn_overlay"))
			if kind == "underwater": m.set_shader_parameter("amount", 1.0); m.set_shader_parameter("depth", 0.4); m.set_shader_parameter("motion", 0.0 if calm else 1.0)
			else: m.set_shader_parameter("clock", 1.0); m.set_shader_parameter("level", 1.0 if not calm else 0.5)
			var r := ColorRect.new(); r.material = m; r.position = Vector2(half.x * i, 0 if kind == "underwater" else half.y * 0.5); r.size = Vector2(half.x, half.y * 0.5)
			layer.add_child(r)
	var hm := HitMarker.new(); add_child(hm); hm.flash(true); hm._alpha = 0.9
	hm.set_process(false); hm._box.queue_redraw()   # held still so that the picture shows the kill marker
	await get_tree().create_timer(0.3).timeout
	await _save("screen")

func _scene_boom() -> void:
	var q := int(Config.args.get("q", 2))
	Config.set_setting("quality", q)
	var feet := w.players.local.global_position
	var p := Vector3(feet.x, 0, feet.z - 12.0)
	p.y = _ground(p.x, p.z) + 0.1
	for i in 5:
		U.prop(w, "proto_box_a", Vector3(p.x - 2.5 + i * 1.3, _ground(p.x, p.z - 3.0) + 0.4, p.z - 3.0), 0.0)
	w.ping.clock.set_hour(float(Config.args.get("hour", 17.5)))
	Fx.explosion(w, feet + Vector3(0, 0.1, 40.0), 4.0)   # a first one behind the camera: shaders and textures are made now, not during the picture
	await get_tree().create_timer(2.5).timeout
	var t0 := Time.get_ticks_msec()
	Fx.explosion(w, p, 4.0)
	var el := 0.0
	while el < 0.11:   # the same moment of the explosion at every quality: the frame at 0.11 s, when its light is at its brightest
		await RenderingServer.frame_post_draw
		el = (Time.get_ticks_msec() - t0) / 1000.0
	print("[pl_shots] quality %s: %.3f s after the explosion, live effect lights %d, additive sprites and particles drawn" % [Quality.NAMES[q], el, Fx.live_lights()])
	await _save("boom_%d" % q)

# --- the flash measurement ----------------------------------------------------------------------------------------------------------

static func _lin(c: float) -> float:
	return c / 12.92 if c <= 0.03928 else pow((c + 0.055) / 1.055, 2.4)

func _grid() -> PackedFloat32Array:
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	var out := PackedFloat32Array(); out.resize(32 * 18)
	for y in 18: for x in 32:
		var c := img.get_pixel(x, y)
		out[y * 32 + x] = 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b)
	return out

## Peaks of a luminance curve that rise and fall by at least `thr` (hysteresis): the flashes. Returns their times.
static func _peaks(ts: Array, ys: Array, thr: float) -> Array:
	var out := []
	var dir := 0
	var ext := float(ys[0]); var ext_t := float(ts[0])
	for i in ys.size():
		var m: float = ys[i]
		if dir >= 0:
			if m > ext: ext = m; ext_t = ts[i]
			elif ext - m >= thr: out.append(ext_t); dir = -1; ext = m
		else:
			if m < ext: ext = m
			elif m - ext >= thr: dir = 1; ext = m; ext_t = ts[i]
	return out

static func _max_per_second(times: Array) -> int:
	var best := 0
	for i in times.size():
		var n := 0
		for j in range(i, times.size()): if float(times[j]) - float(times[i]) < 1.0: n += 1
		best = maxi(best, n)
	return best

func _scene_flash() -> void:
	Comfort.gate_off = int(Config.args.get("gate", 1)) == 0
	w.ping.clock.set_hour(float(Config.args.get("hour", 22.5)))
	var layer := CanvasLayer.new(); add_child(layer)
	var hud := Hud.new(); layer.add_child(hud); hud.bind_world()
	var l := w.players.local
	var cam := w.players.camera()
	var lamp := U.prop(w, "gadget_lamp", Vector3(l.global_position.x + 1.5, _ground(l.global_position.x, l.global_position.z - 4.0) + 0.5, l.global_position.z - 4.0), 0.0)
	var lm: LogicManager = w.logic
	await get_tree().create_timer(1.5).timeout
	var ts := []; var mean := []; var rises := []
	var prev := _grid()
	var t0 := Time.get_ticks_msec() / 1000.0
	var next_boom := 0.0; var next_hurt := 0.0; var next_lamp := 0.0
	var lamp_on := false
	var booms := 0; var hurts := 0; var toggles := 0
	var area_rise := 0.0
	var saved := false
	while true:
		var t := Time.get_ticks_msec() / 1000.0 - t0
		if t > 6.0: break
		if t >= next_boom:
			next_boom += 0.08; booms += 1
			Fx.explosion(w, cam.global_position + cam.global_transform.basis * Vector3(randf_range(-2, 2), -0.5, -randf_range(5, 8)), 3.0)
		if t >= next_hurt:
			next_hurt += 0.12; hurts += 1
			w.combat.local_hurt.emit(25, Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))
		if t >= next_lamp:
			next_lamp += 0.05; toggles += 1
			lamp_on = not lamp_on
			lm.vis[lamp.pid] = [1.0 if lamp_on else 0.0, Vector3(1.0, 0.95, 0.8)]
			lm.vis_changed.emit(lamp.pid)
		await RenderingServer.frame_post_draw
		var g := _grid()
		var s := 0.0; var up := 0
		for i in g.size():
			s += g[i]
			if g[i] - prev[i] >= 0.1: up += 1
		ts.append(t); mean.append(s / g.size())
		if float(up) / g.size() >= 0.25: rises.append(t)
		prev = g
		if not saved and t > 3.0:
			saved = true
			get_viewport().get_texture().get_image().save_png("res://../shot_pl_flash_%s.png" % ("gate" if not Comfort.gate_off else "nogate"))
	var fps := float(ts.size()) / 6.0
	var distinct := []   # rise frames closer than 0.1 s are one flash
	for r: float in rises: if distinct.is_empty() or r - float(distinct.back()) > 0.1: distinct.append(r)
	var mn := 9.0; var mx := 0.0
	for m: float in mean: mn = minf(mn, m); mx = maxf(mx, m)
	print("[pl_shots] flash run: gate %s, hour %.1f, %d frames (%.0f fps), %d explosions, %d hurts, %d lamp switches in 6 s" % ["off" if Comfort.gate_off else "on", float(Config.args.get("hour", 22.5)), ts.size(), fps, booms, hurts, toggles])
	print("[pl_shots] mean luminance of the frame: lowest %.3f, highest %.3f" % [mn, mx])
	for thr: float in [0.01, 0.02, 0.05]:
		var pk := _peaks(ts, mean, thr)
		print("[pl_shots] peaks of the mean luminance of at least %.2f: %d in 6 s, at most %d in any second" % [thr, pk.size(), _max_per_second(pk)])
	print("[pl_shots] WCAG style (10 %% luminance step over a quarter of the screen): %d flashes in 6 s, at most %d in any second" % [distinct.size(), _max_per_second(distinct)])
	Comfort.gate_off = false
