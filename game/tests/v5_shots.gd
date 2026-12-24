extends Node
## Team V5: pictures of the three party modes (rendered on the invisible desktop). Writes shot_v5_<scene>_*.png next to the game folder.
## ./gd shot 90 -- --host --map=echo_works --mode=timeloop --port=33738 --no-save --test=res://tests/v5_shots.gd --scene=timeloop
## ./gd shot 90 -- --host --map=whisper_hall --mode=telephone --port=33738 --no-save --test=res://tests/v5_shots.gd --scene=telephone
## ./gd shot 90 -- --host --map=vault_row --mode=heist --port=33738 --no-save --test=res://tests/v5_shots.gd --scene=heist
var w: World
var me: PlayerInfo
var cam: Camera3D
var scene := ""

func _ready() -> void:
	scene = str(Config.args.get("scene", ""))
	await get_tree().create_timer(3.0).timeout
	w = Game.world; me = Game.me()
	match scene:
		"timeloop": await _timeloop()
		"telephone": await _telephone()
		"heist": await _heist()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_v5_%s_%s.png" % [scene, name_])

func look(from: Vector3, at: Vector3) -> void:
	if cam == null:
		cam = Camera3D.new(); cam.fov = 62.0; cam.far = 600.0; w.add_child(cam)
	cam.global_position = from; cam.look_at(at, Vector3.UP); cam.current = true

## Back to the player's own camera.
func pov() -> void:
	if cam != null: cam.queue_free(); cam = null
	await get_tree().process_frame

## The local player stands at `at`, looking towards `to`.
func stand(p: PlayerInfo, at: Vector3, to: Vector3) -> void:
	w.players.teleport(p, MapUtil.face(at, to))

# --- Time Loop ---------------------------------------------------------------------------------------------------------
func _walk(m: TimeLoopMode, room: int, path: Array, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		me.position = TlRooms.world_pos(room, TlRooms.path_pos(path, t))
		m.tick(0.05); t += 0.05

func _timeloop() -> void:
	var m := w.mode as TimeLoopMode
	m.force_phase(GameMode.Phase.PLAY)
	await wait(0.6)
	look(Vector3(64, 118, 70), Vector3(64, 0, 62))
	await wait(0.5); await snap("overview")
	# room 4, Three Doors: three earlier runs are ghosts, the plates and doors are lit
	m.enter_room(3)
	var sol: Array = TlRooms.room(3).solution[0]
	for k in 3:
		_walk(m, 3, sol[k], TlRooms.LOOP_SECONDS)
		await wait(0.1)
	# the fourth loop: the live player walks to the first door while the ghosts stand on their plates
	_walk(m, 3, sol[3], 6.0)
	m.push_state()
	await wait(0.8)
	me.position = TlRooms.world_pos(3, Vector2(13.0, 8.5))
	stand(me, me.position, TlRooms.world_pos(3, Vector2(13.0, 24.0)))
	await wait(0.6)
	look(TlRooms.world_pos(3, Vector2(24.5, 4.0)) + Vector3(0, 7, 0), TlRooms.world_pos(3, Vector2(8.0, 16.0)))
	await wait(0.4); await snap("room_three_doors")
	# the player's own view with the HUD
	await pov()
	await wait(0.6); await snap("hud")
	m.enter_room(5)
	var br: Array = TlRooms.room(5).solution[0]
	for k in 2:
		_walk(m, 5, br[k], TlRooms.LOOP_SECONDS)
		await wait(0.1)
	_walk(m, 5, br[2], 8.0)
	m.push_state()
	await wait(0.8)
	look(TlRooms.world_pos(5, Vector2(24.0, 1.5)) + Vector3(0, 9, 0), TlRooms.world_pos(5, Vector2(10.0, 15.0)))
	await wait(0.4); await snap("room_bridges")
	await pov()
	await wait(0.6); await snap("hud_bridges")
	m.enter_room(7)
	await wait(0.5)
	look(TlRooms.world_pos(7, Vector2(13.5, -6.0)) + Vector3(0, 14, 0), TlRooms.world_pos(7, Vector2(13.5, 17.0)))
	await wait(0.4); await snap("room_vault")

# --- Build Telephone -------------------------------------------------------------------------------------------------------
func _bot(id: int, nm: String) -> PlayerInfo:
	var p := PlayerInfo.new(); p.id = id; p.name = nm; p.alias = nm.to_lower(); p.ready = true; p.alive = true; Game.players[id] = p
	w.mode.joined(p)
	return p

func _house(o: Vector3i, seed_: int) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = seed_
	var keys := ["planks", "brick", "red", "yellow", "white", "blue"]
	var h := 3 + seed_ % 3
	for y in h: for x in range(2, 9): for z in range(2, 8):
		if x in [2, 8] or z in [2, 7] or y == h - 1: w.voxels.set_block(o + Vector3i(x, y, z), Registry.block_id(keys[(x + y + seed_) % keys.size()]))
	for k in 4: w.voxels.set_block(o + Vector3i(4 + k % 2, h + k, 4), Registry.block_id("yellow"))
	w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(o.x + 11, 6, o.z + 5)), 1, false)

func _telephone() -> void:
	var m := w.mode as TelephoneMode
	var ps: Array[PlayerInfo] = [me, _bot(41, "Ada"), _bot(42, "Bram"), _bot(43, "Cleo")]
	m.force_phase(GameMode.Phase.PLAY)
	await wait(0.6)
	look(Vector3(64, 70, 66), Vector3(64, 0, 62))
	await wait(0.5); await snap("hall")
	stand(me, TeleLayout.home_xf(m.plot_of(1)).origin, TeleLayout.plot_center(m.plot_of(1)))
	for k in ps.size(): _house(TeleLayout.plot_min(m.plot_of(ps[k].id)), 3 + k)
	await pov()
	await wait(0.8)
	await snap("build_hud")
	for p: PlayerInfo in ps: m._sv_done(p.id, [w.session])
	await wait(0.9)
	await snap("name_step")
	for p: PlayerInfo in ps: m._sv_submit(p.id, [w.session, m.step, "a small house %d" % p.id, -1])
	await wait(0.3)
	# the reveal: the second item with a build on the stage
	while m.stage != "reveal": m.time_up()
	m.time_up()
	await wait(1.2)
	look(Vector3(64, 14, 40), Vector3(64, 9, 64))
	await wait(0.4); await snap("reveal_stage")
	await pov()
	await wait(0.4); await snap("reveal_hud")

# --- Heist Night --------------------------------------------------------------------------------------------------------------
func _heist() -> void:
	var m := w.mode as HeistMode
	var mates: Array[PlayerInfo] = [_bot(41, "Ada"), _bot(42, "Bram"), _bot(43, "Cleo")]
	m.force_phase(GameMode.Phase.BUILD)
	await wait(0.6)
	look(Vector3(64, 96, 120), Vector3(64, 8, 60))
	await wait(0.5); await snap("row")
	# red's vault: a wall with a door, a pit, a lamp and a plate, built through the same calls the tools use
	var a := HeistLayout.interior_min(1)
	for x in range(a.x + 3, a.x + 27):
		for y in 4: w.voxels.set_block(Vector3i(x, a.y + y, a.z + 14), Registry.block_id("concrete"))
	for x in range(a.x + 12, a.x + 17): for y in 4: w.voxels.set_block(Vector3i(x, a.y + y, a.z + 14), 0)
	w.props.spawn("gadget_door", Transform3D(Basis(), Vector3(a.x + 14.5, a.y + 1.6, a.z + 14.5)), 1, true)
	w.props.spawn("gadget_plate", Transform3D(Basis(), Vector3(a.x + 8, a.y + 0.1, a.z + 22)), 1, true)
	w.props.spawn("gadget_lamp", Transform3D(Basis(), Vector3(a.x + 20, a.y + 3, a.z + 22)), 1, true)
	for k in 4: w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(a.x + 22 + k % 2, a.y + 0.6 + k / 2 * 1.1, a.z + 8)), 1, false)
	stand(me, HeistLayout.defender_xf(me.team, 0).origin, Vector3(a.x + 15, 6, a.z + 8))
	await wait(0.8)
	look(Vector3(a.x + 14, a.y + 9, a.z + 29), Vector3(a.x + 15, a.y + 1, a.z + 8))
	await wait(0.4); await snap("vault_inside")
	await pov()
	await wait(0.4); await snap("build_hud")
	m.force_phase(GameMode.Phase.PLAY)
	await wait(1.0)
	var t := m.target()
	look(HeistLayout.attacker_xf(t, 0).origin + Vector3(8, 6, 12), Vector3(HeistLayout.gate_x(t), 8, HeistLayout.vault_min(t).z + 28))
	await wait(0.4); await snap("gate")
	await pov()
	await wait(0.4); await snap("attack_hud")
	# the balcony: the defenders look down at the vault
	var d := HeistLayout.deck_xf(t, 0).origin
	look(d + Vector3(0, 1.0, 1.5), Vector3(d.x, 5, d.z + 12))
	await wait(0.4); await snap("balcony")
