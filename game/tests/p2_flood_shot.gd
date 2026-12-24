extends Node
## Team P2: pictures of the flood: the valley from the cliffs, a raft on its boatyard, the four rafts afloat, the basin, the lighthouse and
## the player's view with the HUD. Writes shot_p2_flood_*.png next to the game folder.
## ./gd shot 120 -- --host --map=tidewater --mode=flood --port=32553 --no-save --test=res://tests/p2_flood_shot.gd
var w: World
var m: FloodMode
var me: PlayerInfo
var cam: Camera3D
var keep: Timer

func _ready() -> void:
	await get_tree().create_timer(3.0).timeout
	w = Game.world; m = w.mode as FloodMode; me = Game.me()
	m.solo = true
	cam = Camera3D.new(); cam.fov = 62.0; cam.far = 600.0; w.add_child(cam)
	keep = Timer.new(); keep.wait_time = 0.4; keep.autostart = true; add_child(keep)
	keep.timeout.connect(func(): m._air.clear(); m._cold.clear(); me.health = 100)
	await _scenes()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_p2_flood_%s.png" % name_)

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from; cam.look_at(at, Vector3.UP); cam.current = true

## The player waits on top of the lighthouse island, dry, out of every picture.
func _park() -> void:
	var lc := w.players.local
	var at := Vector3(68.5, 31.6, 63.5)
	me.position = at; w.players.server_player(1).reset_motion(at)
	lc.place(at, 0.0, lc.corr_echo)

func _inward(pad: Vector3) -> Vector3: return (Vector3(64, pad.y, 64) - pad).normalized()

## A raft of nine welded pallets with barrels, a crate stack and a thruster on the boatyard `pad`.
func _raft(pad: Vector3, owner_id: int, tint: int) -> Array:
	var inward := _inward(pad)
	var side := Vector3(-inward.z, 0, inward.x)
	var yaw := atan2(inward.x, inward.z)
	var base := pad + inward * 1.5
	var pallets: Array[Prop] = []
	for i in 3:
		for j in 3:
			var pr := w.props.spawn("proto_pallet_small", Transform3D(Basis(Vector3.UP, yaw), base + side * (j - 1) * 1.6 + inward * (i - 1) * 1.6 + Vector3(0, 0.3, 0)), owner_id)
			pr.set_tint(tint); pallets.append(pr)
	await wait(1.0)
	for i in pallets.size():
		for k in [1, 3]:
			if i + k < pallets.size() and (k == 3 or i % 3 != 2):
				w.constraints.add("weld", pallets[i].pid, pallets[i + k].pid, {"pos": (pallets[i].global_position + pallets[i + k].global_position) * 0.5}, owner_id)
	for d: Array in [[-1.6, 1.6], [1.6, 1.6], [0.0, -1.7]]:
		var bx := base + side * float(d[0]) + inward * float(d[1]) + Vector3(0, 0.95, 0)
		var b := w.props.spawn("proto_barrel_a", Transform3D(Basis(), bx), owner_id)
		w.constraints.add("weld", b.pid, pallets[4].pid, {"pos": bx}, owner_id)
	var stack := w.props.spawn("dungeon_crates_stacked", Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 1.2, 0)), owner_id)
	w.constraints.add("weld", stack.pid, pallets[4].pid, {"pos": base + Vector3(0, 0.6, 0)}, owner_id)
	return pallets

func _scenes() -> void:
	m.force_phase(GameMode.Phase.BUILD)
	await wait(0.5)
	var pad := m.pads[m.crew_of(me)]
	var pads: Array[Vector3] = m.pads
	await _raft(pad, 1, 1)
	for i in 4:
		if pads[i] != pad: await _raft(pads[i], 0, 2 + i)
	_park()
	# 1 the valley from above the southern cliffs
	look(Vector3(28, 54, 122), Vector3(64, 14, 56))
	await wait(0.4); await snap("valley")
	# 2 the boatyard with the raft, seen from the inside of the basin
	var inward := _inward(pad)
	look(pad + inward * 9.5 + Vector3(-inward.z, 0, inward.x) * 3.0 + Vector3(0, 4.0, 0), pad + Vector3(0, 0.8, 0) - inward * 1.0)
	await wait(0.3); await snap("boatyard")
	# 3 the sea comes in
	_park()
	m.force_phase(GameMode.Phase.PLAY)
	m.round_stage_t = 21.0; m.stage = 3
	m.sea.rise_to(12, 0.5)
	m.push_state()
	await wait(9.0)
	_park()
	var rp := m._raft_spot(m.crew_of(me), pad + Vector3(0, 12, 0))
	look(rp + Vector3(5.5, 3.2, 6.5), rp)
	await wait(0.3); await snap("afloat")
	# 4 the whole basin with the rafts afloat, sea at 15
	m.sea.rise_to(15, 0.3)
	await wait(10.0)
	look(Vector3(64, 38, 12), Vector3(64, 14, 70))
	await snap("basin")
	look(Vector3(103, 26, 34), Vector3(64, 32, 64))
	await snap("lighthouse")
	# 5 the player's view standing on the raft, with the HUD
	cam.current = false
	rp = m._raft_spot(m.crew_of(me), pad + Vector3(0, 17, 0))
	var lc := w.players.local
	me.position = rp + Vector3(0, 0.3, 0); w.players.server_player(1).reset_motion(me.position)
	lc.place(me.position, atan2(-inward.x, -inward.z), lc.corr_echo)
	lc.bot = {"yaw": atan2(-inward.x, -inward.z), "pitch": -0.15}
	m.stage = 4; m.round_stage_t = 17.0; m.push_state()
	await wait(2.0)
	await snap("hud")
