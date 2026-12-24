extends Node
## Polish wave 4 (owner's beam addition): beams start at the tool in the hand, (the flash of other players' tool clicks is tests/pl2_flash.gd and pl2_flash_net.gd).
## Listen host, headless:
##   APPDATA=<fresh folder> ./gd run -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --out=<dir> --test=res://tests/pl2_beam.gd
## Prints beam.start_to_muzzle_cm (remote, standing and walking), beam.old_start_error_cm, writes values.beam.json.
var w: World
var values := {}
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl2beam] ", "ok   " if ok else "FAIL ", what)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[pl2beam] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl2beam] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	_run()

func _run() -> void:
	while Game.world == null or Game.world.players == null or Game.world.players.local == null or not Game.world.players.local.alive or Game.me() == null or not Game.me().ready: await get_tree().process_frame
	w = Game.world
	await get_tree().create_timer(1.0).timeout
	var beams: BeamFx = w.tools.beams
	check(beams != null and w.tools.feedback != null, "the beam node and the tool feedback exist")
	# a remote player holding a physgun, 6 m away
	var rp := w.players._remote(77)
	rp.avatar.set_view({"outfit": Outfit.default_for(7), "key": "pl2beam", "team_color": Color(0, 0, 0, 0)}, 0)
	var at: Vector3 = w.players.local.global_position + Vector3(4, 0, 4)
	rp.reset(at, 0.0)
	var F := PMsg.F_GROUND | PMsg.F_ALIVE | (12 << PMsg.HELD_SHIFT)   # the snapshot flags carry what is in the hand: 12 is the physgun
	for i in 20:
		rp.push(at, Vector3.ZERO, 0.0, 0.0, F)
		await get_tree().process_frame
	var av: Avatar = rp.avatar
	check(av._weapon != null and av._muzzle_bone >= 0, "the remote avatar holds a physgun model with a muzzle")
	if av._weapon == null: get_tree().quit(1); return
	# 1. the beam of another player starts at the tip of his tool, standing and walking
	var worst := 0.0; var old_err := 0.0
	for step in 40:
		var v := Vector3(0, 0, -3.0) if step >= 10 else Vector3.ZERO
		at += v * 0.05
		rp.push(at, v, 0.0, 0.0, F)
		await get_tree().process_frame
		var m := beams.muzzle_of(77, av.muzzle_global() + Vector3(0, 0, -3))
		worst = maxf(worst, m.distance_to(av.muzzle_global()))
		old_err = maxf(old_err, m.distance_to(rp.global_position + Vector3(0, 1.25, 0)))
	values["beam.start_to_muzzle_cm"] = snappedf(worst * 100.0, 0.1); values["beam.old_start_error_cm"] = snappedf(old_err * 100.0, 0.1)
	check(worst < 0.001, "BeamFx.muzzle_of(other player) is the avatar's muzzle (worst %.2f cm apart)" % (worst * 100.0))
	check(old_err > 0.04, "and not the old fixed point 1.25 m above the feet (the muzzle moves up to %.0f cm away from it)" % (old_err * 100.0))
	# 2. my own beam: first person from the view model, third person from the hand
	var l := w.players.local
	l.third = true
	await get_tree().create_timer(1.5).timeout   # the body is drawn (and BeamFx reads it) when the camera has left the head: not in the first frames
	check(beams.muzzle_of(Net.my_id(), l.global_position + Vector3(0, 1, -3)).distance_to(l.avatar.muzzle_global()) < 0.001, "own beam in third person starts at the tool in the hand")
	l.third = false
	await get_tree().create_timer(1.0).timeout
	var h := w.handler_for("tool:physgun") as ToolHandler
	if h != null: check(beams.muzzle_of(Net.my_id(), l.global_position + Vector3(0, 1, -3)).distance_to(h.muzzle_pos()) < 0.001, "own beam in first person starts at the view model")
	else: print("[pl2beam] note: no physgun handler, first person case not run")
	# 1b. a real beam on a held prop follows the moving hand in the same frame (no lag): compare where it started with where the hand ended up
	var prop := w.props.spawn("proto_box_a", Transform3D(Basis(), at + Vector3(0, 1.2, -2.5)), 1, true)
	prop.held_by = 77
	beams.set_hold(prop.pid, 77, "physgun")
	var lag := 0.0
	for step in 60:
		var v := Vector3(2.5 * sin(step * 0.15), 0, -3.0)
		at += v * 0.016
		rp.push(at, v, 0.0, 0.0, F)
		await get_tree().process_frame   # the signal comes before the nodes of the next frame run: the state is the end of the last one
		if step > 10 and beams._beams.has(prop.pid): lag = maxf(lag, (beams._beams[prop.pid].start as Vector3).distance_to(av.muzzle_global()))
	values["beam.lag_cm_walking"] = snappedf(lag * 100.0, 0.1)
	check(lag < 0.005, "a beam drawn on the walking remote player starts within %.2f cm of the hand at the end of the frame (limit 0.5 cm)" % (lag * 100.0))
	beams.clear(prop.pid); prop.held_by = 0
	var out := str(Config.args.get("out", ""))
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.beam.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
	print("[pl2beam] ", "ALL OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(0 if fails == 0 else 1)
