extends Node
## Polish wave 4 (team block), gate item 34 (a refused edit is never silent) and the facts behind items 30 to 32, 35 and 38.
## Listen host, headless, with the interface (the notice view plays the refusal sound):
##   APPDATA=<fresh folder> ./gd run -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --out=<dir> --test=res://tests/pl2_block.gd
## Every cause of a refusal is driven the way a click does it (the handler with a made-up aim, or the raw request the server sees) and must give
## a reason in WORDS, a LOOK (the notice carries the cell: the notice view flashes that block) and a SOUND (the error sound played).
## Writes <dir>/values.block.json: block.refusal.<cause>.words|look|sound = 1 or 0 and block.refusal.silent = the number of causes that lacked one.
class Strict extends GameMode:   ## a mode that allows no building
	func can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false

class Digger extends GameMode:   ## a mode where a hand break takes time (hold the click)
	func dig_scale() -> float: return 1.0

var w: World
var h: BlockHandler
var v: VoxelWorld
var local: LocalController
var notes: Array = []   # [text, kind, pos]
var values := {}
var fails := 0
var silent := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl2b] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func() -> void: print("[pl2b] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl2b] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	_run()

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _hit(cell: Vector3i, place: Vector3i, dist: float) -> Dictionary:
	return {"kind": "block", "cell": cell, "place": place, "normal": Vector3(place - cell), "dist": dist, "pos": Vector3(cell) + Vector3(0.5, 0.5, 0.5)}

## Runs `act`, then reports whether words (a notice containing `text`), a look (that notice names a cell) and a sound (the error sound) came.
func _case(cause: String, text: String, act: Callable) -> void:
	notes.clear()
	h._error_cool = 0.0
	var snd0 := int(Sfx._last.get("error", -100000))
	await _frames(2)   # the sound throttle of 35 ms and a fresh frame
	await get_tree().create_timer(0.06).timeout
	snd0 = int(Sfx._last.get("error", -100000))
	await act.call()
	await _frames(6)
	var words := false; var look := false
	for n: Array in notes:
		if str(n[0]).contains(text):
			words = true
			if (n[2] as Vector3) != Vector3.ZERO: look = true
	var sound := int(Sfx._last.get("error", -100000)) > snd0
	var key := "block.refusal.%s." % cause
	values[key + "words"] = 1 if words else 0; values[key + "look"] = 1 if look else 0; values[key + "sound"] = 1 if sound else 0
	if not (words and look and sound): silent += 1
	check(words and look and sound, "%s: words %s, look %s, sound %s (%s)" % [cause, words, look, sound, str(notes.map(func(n: Array) -> String: return str(n[0])))])

func _run() -> void:
	await _until(func() -> bool: return Game.world != null and Game.world.players != null and Game.world.players.local != null and Game.world.players.local.alive and Game.me() != null and Game.me().ready, 40.0)
	w = Game.world; v = w.voxels; local = w.players.local
	for x in w.handlers: if x is BlockHandler: h = x
	check(h != null and h.cursor != null, "the block handler is there")
	if h == null: get_tree().quit(1); return
	await get_tree().create_timer(1.0).timeout
	w.ping.noticed.connect(func(t: String, k: int, p: Vector3) -> void: notes.append([t, k, p]))
	var stone := Registry.block_id("stone"); var planks := Registry.block_id("planks"); var bedrock := Registry.block_id("bedrock")
	var feet := Vector3i((local.global_position + Vector3(0.0, 0.5, 0.0)).floor())   # the cell the body stands in
	var gy := v.height_at(feet.x, feet.z)
	v.set_block(Vector3i(0, gy, 0), Registry.block_id("stone"), 0)
	h.select("block:stone")
	# a stone block and a bedrock block to aim at, two metres in front
	var A := Vector3i(feet.x + 3, gy, feet.z); var B := Vector3i(feet.x + 3, gy, feet.z + 3)
	v.set_block(A, stone, 0); v.set_block(Vector3i(A.x, gy + 1, A.z), stone, 0); v.set_block(B, bedrock, 0)
	await _frames(5)
	# --- what the click itself says (client checks) -------------------------------------------------------------
	await _case("place_too_far", "Too far away", func() -> void: h._aim = _hit(Vector3i(feet.x + 12, gy, feet.z), Vector3i(feet.x + 12, gy + 1, feet.z), 9.0); h.secondary(true); h.secondary(false))
	await _case("break_too_far", "Too far away", func() -> void: h._aim = _hit(Vector3i(feet.x + 12, gy, feet.z), Vector3i(feet.x + 12, gy + 1, feet.z), 9.0); h.primary(true); h.primary(false))
	await _case("place_occupied", "already there", func() -> void: h._aim = _hit(A, Vector3i(A.x, gy + 1, A.z), 3.0); h.secondary(true); h.secondary(false))
	await _case("place_in_player", "standing there", func() -> void: h._aim = _hit(Vector3i(feet.x, gy - 1, feet.z), feet, 1.5); h.secondary(true); h.secondary(false))
	await _case("place_outside_world", "edge of the world", func() -> void: h._aim = _hit(Vector3i(0, gy, 0), Vector3i(-1, gy, 0), 3.0); h.secondary(true); h.secondary(false))
	h.select("block:bedrock")
	await _case("place_hidden_block", "cannot be placed by hand", func() -> void: h._aim = _hit(A, Vector3i(A.x, gy + 2, A.z), 3.0); h.secondary(true); h.secondary(false))
	h.select("block:stone")
	await _case("break_protected", "cannot be broken", func() -> void: h._aim = _hit(B, Vector3i(B.x, gy + 1, B.z), 3.5); h.primary(true); h.primary(false))
	# the click held on that protected block for 3 s (a beat every 0.2 s): the line and its sound come once per ERROR_GAP, not on every beat
	notes.clear(); h._error_cool = 0.0
	await get_tree().create_timer(0.06).timeout
	h._aim = _hit(B, Vector3i(B.x, gy + 1, B.z), 3.5)
	for i in 15:
		h._break(); h._error_cool -= BlockHandler.REPEAT
	var held_n := notes.filter(func(n: Array) -> bool: return str(n[0]).contains("cannot be broken")).size()
	values["block.refusal.held_notices_3s"] = held_n
	check(held_n >= 1 and held_n <= 6, "a protected block held for 3 s: %d notice(s) (once per %.1f s, so 5 at most, not 15)" % [held_n, BlockHandler.ERROR_GAP])
	# a row laid while walking away: the cells beyond reach say "Too far away" once for the row (not "Something is in the way" per cell)
	Game.select(Game.hotbar.find("block:stone"))   # the Yard's loadout puts the physgun in hand at the start (ui/first_hint.gd); the row is drained by the handler of the item in hand
	await _frames(3)
	notes.clear(); h._error_cool = 0.0
	var row_n := 0
	for i in 21: h._queue.append(Vector3i(feet.x + i, gy, feet.z - 2)); row_n += 1
	h._said = false; h._drip = 0.0
	await get_tree().create_timer(row_n * BlockHandler.DRIP + 1.0).timeout
	var far_notes := notes.filter(func(n: Array) -> bool: return str(n[0]).contains("Too far away")).size()
	var way_notes := notes.filter(func(n: Array) -> bool: return str(n[0]).contains("in the way")).size()
	var placed_n := 0
	for i in 21: if v.get_block(Vector3i(feet.x + i, gy, feet.z - 2)) == stone: placed_n += 1
	values["block.row.far_notices"] = far_notes; values["block.row.cells_placed"] = placed_n
	check(far_notes == 1 and way_notes == 0 and notes.size() == 1, "a row walked away from: %d notice(s) in all, %d 'too far' and %d 'in the way' (want exactly one, 'Too far away'); %d of 21 cells placed" % [notes.size(), far_notes, way_notes, placed_n])
	check(placed_n >= 3 and placed_n < 21, "the cells within reach were placed, the ones beyond were not (%d)" % placed_n)
	# --- what the server answers (the raw request; a modified client or a mode rule gets the same) -----------------
	var far := Vector3i(feet.x + 25, gy, feet.z)
	v.set_block(far, stone, 0)
	await _case("server_break_too_far", "Too far away", func() -> void: v.request_block(far, 0); h.cursor.requested(far, 0))
	await _case("server_place_too_far", "Too far away", func() -> void: var c := Vector3i(far.x, gy + 1, far.z); v.request_block(c, stone); h.cursor.requested(c, stone))
	await _case("server_break_protected", "cannot be broken", func() -> void: v.request_block(B, 0); h.cursor.requested(B, 0))
	await _case("server_place_occupied", "Something is already there", func() -> void: v.request_block(A, planks); h.cursor.requested(A, planks))
	await _case("server_place_in_player", "in the way", func() -> void: v.request_block(feet, stone); h.cursor.requested(feet, stone))
	await _case("server_break_nothing", "Nothing to break", func() -> void: var c := Vector3i(feet.x + 2, gy + 5, feet.z); Net.to_server(Proto.BLOCK_REQ, [c, 0], Proto.CH_WORLD))
	await _case("server_outside_world", "edge of the world", func() -> void: Net.to_server(Proto.BLOCK_REQ, [Vector3i(-4, gy, 5), stone], Proto.CH_WORLD))
	var real_mode := w.mode
	var strict := Strict.new(); strict.world = w; w.mode = strict
	await _case("server_mode_denies_building", "does not allow building", func() -> void: var c := Vector3i(feet.x + 2, gy, feet.z + 2); v.request_block(c, stone); h.cursor.requested(c, stone))
	var digger := Digger.new(); digger.world = w; w.mode = digger
	await _case("server_dig_needs_hold", "Hold the click", func() -> void: v.request_block(A, 0); h.cursor.requested(A, 0))
	w.mode = real_mode
	check(h.cursor._refused.has(far), "the cursor remembers the refused cell (the ghost shows the cannot look there)")
	values["block.refusal.silent"] = silent
	check(silent == 0, "no refusal without words, look and sound (%d lacked one)" % silent)
	# --- item 38: the ghost steps aside when hurt or sprinting -------------------------------------------------
	await get_tree().create_timer(0.5).timeout
	check(is_equal_approx(h.cursor.aside(), 1.0), "the ghost is fully there at rest (%.2f)" % h.cursor.aside())
	w.combat.local_hurt.emit(10, Vector3.ZERO)
	await get_tree().create_timer(0.5).timeout
	var hurt_aside := h.cursor.aside()
	check(hurt_aside <= BlockCursor.ASIDE_MIN + 0.01, "after a hit the ghost steps aside (%.2f)" % hurt_aside)
	await get_tree().create_timer(BlockCursor.HURT_ASIDE + 1.0).timeout
	check(h.cursor.aside() > 0.9, "and comes back after %.0f s (%.2f)" % [BlockCursor.HURT_ASIDE, h.cursor.aside()])
	local.bot = {"move": Vector2(0.0, -1.0), "sprint": true, "yaw": local.yaw}
	await get_tree().create_timer(0.8).timeout
	var sprint_aside := h.cursor.aside()
	local.bot = {}
	check(local.sprinting or sprint_aside < 1.0, "sprinting: ghost steps aside (%.2f)" % sprint_aside)
	values["block.ghost.aside_hurt"] = snappedf(hurt_aside, 0.01); values["block.ghost.aside_sprint"] = snappedf(sprint_aside, 0.01)
	# --- item 30 and 35 facts: the hand cube of glass is not a white block, shells last under 150 ms -----------------
	var glass := Registry.block_id("glass")
	var hm := BlockFx.hand_material(glass) as ShaderMaterial
	check(hm != null and hm != BlockFx.world_material(glass) and float(hm.get_shader_parameter("alpha")) < 1.0, "a held glass cube uses the see-through look, not the chunk's blended material")
	check(BlockFx.hand_material(stone) == BlockFx.world_material(stone), "a held stone cube is the world's own material")
	values["block.pop_ms"] = int(BlockFx.PLACE_POP * 1000.0); values["block.break_flash_ms"] = int(BlockFx.BREAK_FLASH * 1000.0)
	check(BlockFx.PLACE_POP < 0.15 and BlockFx.BREAK_FLASH < 0.2, "the place pop lasts %d ms (limit 150), the break flash %d ms" % [int(BlockFx.PLACE_POP * 1000.0), int(BlockFx.BREAK_FLASH * 1000.0)])
	# a placed and a broken block leave pooled shells that are gone (and back in the pool) a moment later
	var before := get_tree().root.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.visible and n.has_meta("fxkind")).size()
	BlockFx.placed(w, A + Vector3i(0, 3, 0), stone, false)
	BlockFx.broken(w, A + Vector3i(0, 3, 0), stone, false)
	await _frames(2)
	var during := get_tree().root.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.visible and n.has_meta("fxkind")).size()
	await get_tree().create_timer(0.9).timeout
	var after := get_tree().root.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.visible and n.has_meta("fxkind")).size()
	check(during > before and after == before, "pop shells: %d visible before, %d during, %d after (all returned to the pool)" % [before, during, after])
	var out := str(Config.args.get("out", ""))
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.block.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
	print("[pl2b] ", "ALL OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(0 if fails == 0 else 1)
