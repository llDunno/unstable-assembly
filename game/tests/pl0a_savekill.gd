extends Node
## A kill in the middle of a save must not cost the world (review of wave A: saves were written in place, a kill left 0-byte files).
## Driven by tests/pl0a_savekill.sh with an isolated data folder:
##   --stage=loop   hosts a world and saves it again and again, as fast as it can, until the shell script kills the process
##   --stage=check  loads that save the way Continue does and says whether it came back whole (also from the .bak copy)
const NAME := "kill_test"
var told: Array[String] = []

func _ready() -> void:
	if not "scratch" in OS.get_user_data_dir(): print("[savekill] FAIL not an isolated data folder"); get_tree().quit(1); return
	var port := int(Config.args.get("test-port", 34110))
	Game.services.world_kept.connect(func(t: String): told.append(t))
	if str(Config.args.get("stage", "loop")) == "loop":
		Game.services.want_quick = false
		Game.host_game("flatgrass", "sandbox", port)
		await get_tree().create_timer(0.3).timeout
		var n := 0
		print("[savekill] saving")
		while true:
			Game.world.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(60 + (n % 20), 3.0 + n / 20, 60)), 1, true)
			Game.services.save_world(NAME)
			n += 1
			if n % 50 == 0: print("[savekill] saves ", n)
			if n % 20 == 0: await get_tree().process_frame   # almost all the time is spent saving, as in a crash at the worst moment
	else:
		var base: String = Game.services.save_dir().path_join(NAME)
		var live_ok := true
		for ext in [".blocks", ".props", ".sig"]:
			if FileAccess.file_exists(base + ext) and FileAccess.get_file_as_bytes(base + ext).is_empty(): live_ok = false
		var tmp := FileAccess.file_exists(base + ".blocks.tmp") or FileAccess.file_exists(base + ".props.tmp")
		Game.services.queue_load(NAME)
		Game.host_game("flatgrass", "sandbox", port)
		await get_tree().create_timer(0.3).timeout
		var n := 0
		for p: Prop in Game.world.props.props.values(): if p.def_id == "kitchen_crate": n += 1
		var bad := told.any(func(t: String) -> bool: return t.contains("could not be read"))
		var recovered := told.any(func(t: String) -> bool: return t.contains("copy from the save before"))
		var saved := FileAccess.file_exists(base + ".blocks") or FileAccess.file_exists(base + ".blocks.bak")
		print("[savekill] RESULT live_files_whole=%s tmp_left=%s crates=%d recovered_from_bak=%s lost=%s saved_before=%s" % [live_ok, tmp, n, recovered, bad, saved])
		get_tree().quit(1 if (bad or not live_ok) else 0)
