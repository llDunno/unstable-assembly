extends Node
## Safe start with real processes (driven by tests/pl0a_start.sh, isolated data folder, --start-guard):
##   --stage=hang    does nothing for a minute, so the shell script can kill it before it counts as "running"
##   --stage=quit    presses the menu's Quit one second after the start (the counter must be cleared by it)
##   --stage=check   reports whether this start is a safe one; --expect=safe|normal; waits for "running" and checks the counter was cleared
func _ready() -> void:
	var stage := str(Config.args.get("stage", "check"))
	print("[pl0a-guard] data folder ", OS.get_user_data_dir())
	if stage == "hang": print("[pl0a-guard] counted, now hanging"); return
	if stage == "quit":
		await get_tree().create_timer(1.0).timeout
		var cf0 := ConfigFile.new(); cf0.load(StartGuard.FILE)
		print("[pl0a-guard] counter before Quit: ", cf0.get_value("start", "pending", -1))
		get_tree().get_first_node_in_group("ui_root")._quit()
		return
	var want := str(Config.args.get("expect", "safe"))
	await get_tree().create_timer(0.5).timeout   # the menu sets its line one frame after it exists
	var ui := get_tree().get_first_node_in_group("ui_root")
	var ok := Quality.safe == (want == "safe")
	print("[pl0a-guard] ", "ok   " if ok else "FAIL ", "this start is %s (expected %s); level %d; notice: %s" % ["safe" if Quality.safe else "normal", want, Quality.level(), StartGuard.notice])
	var fails := 0 if ok else 1
	if want == "safe":
		var cf := ConfigFile.new(); cf.load(StartGuard.FILE)
		print("[pl0a-guard] counter while running: ", cf.get_value("start", "pending", -1))
		if ui != null:
			var shown: String = ui.main._notice.text if ui.main._notice != null else ""
			var ok2 := shown.containsn("safe graphics")
			print("[pl0a-guard] ", "ok   " if ok2 else "FAIL ", "the menu says so: ", shown)
			if not ok2: fails += 1
		if Config.args.has("safe-graphics") == false and not Quality.safe: fails += 1
	await get_tree().create_timer(StartGuard.RUN_SECONDS + 1.5).timeout
	var cf2 := ConfigFile.new(); cf2.load(StartGuard.FILE)
	var cleared := int(cf2.get_value("start", "pending", -1)) == 0
	print("[pl0a-guard] ", "ok   " if cleared else "FAIL ", "after running for a few seconds the counter is cleared (", cf2.get_value("start", "pending", -1), ")")
	if not cleared: fails += 1
	print("[pl0a-guard] ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(1 if fails else 0)
