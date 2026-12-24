class_name DayClock
extends RefCounted
## It can be dark (docs/DEPTH.md item 257): the host fixes the hour of the day. `--hour=22`, `hour = 22` under [server] in
## server.cfg, or `/hour 22` / `/hour off` while running (admins). The server keeps the number and tells every client (late joiners
## too); each client sets the sun, the sky, the ambient light and the fog from it with the day and night blend of Deadlands
## (YDayNight). -1 = the map's own sky. A mode that runs a clock of its own (Deadlands) keeps it. No cycle: that is a moonshot.
## Member `world.ping.clock`.
var world: World
static var override := -2.0   ## the hour an admin set with /hour: outlives the world, so /restart, a new round or a map change keeps it (-2 = none set)
var hour := -1.0              ## server and clients: the fixed hour 0..24, -1 = the map's sky
var _applied := -2.0          ## client: the hour that is on screen
var _night: YDayNight
var _snap := {}               ## client: the map's own look, put back when the hour is switched off

func setup(w: World) -> void:
	world = w
	Net.on_client(G2Msg.HOUR, func(d: Array) -> void:
		if int(d[0]) == world.session: hour = float(d[1]))
	if Net.is_server(): hour = _clamp(float(Config.sv("hour", -1.0)) if override < -1.5 else override)

static func _clamp(h: float) -> float:
	return -1.0 if h < 0.0 else fposmod(h, 24.0)

## Server: set the hour (-1 = off) and tell everybody.
func set_hour(h: float) -> void:
	if not Net.is_server(): return
	hour = _clamp(h); override = hour
	Net.broadcast(G2Msg.HOUR, [world.session, hour], Proto.CH_CTRL)

func sync_to(peer: int) -> void:
	if hour >= 0.0: Net.send(peer, G2Msg.HOUR, [world.session, hour], Proto.CH_CTRL)

## Design seconds of Deadlands' cycle (YDayNight) for an hour of the day: dawn at 6, noon at 12, dusk at 18, dark in between.
static func design_time(h: float) -> float:
	var s: float
	if h >= 6.0 and h <= 18.0: s = 45.0 + (h - 6.0) * 56.25
	else: s = 720.0 + (h + 24.0 - 18.0 if h < 6.0 else h - 18.0) * 23.75
	return s - 70.0

## 0 dark, 1 full day at hour `h`.
static func daylight_at(h: float) -> float:
	return YDayNight.daylight(design_time(h))

## Client, every 0.25 s: puts the hour on the world's sky (as soon as it has one).
func tick() -> void:
	if Net.is_dedicated() or world == null or is_equal_approx(_applied, hour): return
	var gfx := world.get_node_or_null("Gfx") as GfxEnv
	if gfx == null: return
	if "daynight" in world.mode: _applied = hour; return   # the mode has its own clock
	if hour < 0.0: _restore(gfx)
	else:
		if _night == null:
			_night = YDayNight.new(); _night.name = "FixedHour"; world.add_child(_night)
			_snap = _snapshot(gfx)
			_night.attach(world)
		_night.set_time(design_time(hour))
	_applied = hour

func _snapshot(g: GfxEnv) -> Dictionary:
	var sm := g.sky_mat
	var s := {"rot": g.sun.rotation_degrees, "energy": g.sun.light_energy, "color": g.sun.light_color,
		"amb": g.env.ambient_light_color, "amb_e": g.env.ambient_light_energy, "fog": g.env.fog_light_color,
		"fog_b": g.env.fog_depth_begin, "sat": g.env.adjustment_saturation}
	for k: String in ["top_color", "horizon_color", "ground_color", "sun_color", "cloud_light", "cloud_shade"]: s[k] = sm.get_shader_parameter(k)
	return s

func _restore(g: GfxEnv) -> void:
	if _snap.is_empty(): return
	g.sun.rotation_degrees = _snap.rot; g.sun.light_energy = _snap.energy; g.sun.light_color = _snap.color
	g.env.ambient_light_color = _snap.amb; g.env.ambient_light_energy = _snap.amb_e; g.env.fog_light_color = _snap.fog
	g.env.fog_depth_begin = _snap.fog_b; g.env.adjustment_saturation = _snap.sat
	for k: String in ["top_color", "horizon_color", "ground_color", "sun_color", "cloud_light", "cloud_shade"]: g.sky_mat.set_shader_parameter(k, _snap[k])
	var moon := g.get_node_or_null("Moon")
	if moon != null: moon.queue_free()
	if _night != null: _night.queue_free(); _night = null; _snap = {}
