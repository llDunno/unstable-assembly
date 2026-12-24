extends Node
## Server cost test: many idle and busy chips, and one hostile chip, measured per logic step.
## Run: ./gd run -- --server --port=25603 --no-save --test=res://tests/f_perf.gd
var lm: LogicManager
var w: World

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[f_perf] TIMEOUT"); get_tree().quit(2))
	await get_tree().process_frame
	w = Game.world; lm = w.logic
	FFakes.install(w)
	w.factory.pause_unwatched = false
	var al := FFakes.player(7, "alice")
	lm.perm.chips = 500
	var fails := 0
	var chips: Array[Gadget] = []
	for i in 100:
		var p := FFakes.spawn(w, "gadget_chip", Vector3(10 + i % 10, 5, 10 + i / 10), al.id)
		var g: Gadget = lm.gadgets[p.pid]
		var e := lm.upload_code(g, "--@inputs A\n--@outputs Out\nstate.n = 0\nfunction on_tick(dt) state.n = state.n + 1 if state.n %% 20 == 0 then outputs.Out = state.n end end" % [])
		if e != "": print("upload: ", e); fails += 1
		chips.append(g)
	var t0 := Time.get_ticks_usec()
	for i in 100: lm.clock += 0.05; lm._step()
	var per_step := float(Time.get_ticks_usec() - t0) / 100.0
	print("[f_perf] 100 ticking chips: %.0f us per logic step (%.1f us per chip)" % [per_step, per_step / 100.0])
	if per_step > 12000.0: fails += 1; print("FAIL: 100 light chips cost too much")
	# one hostile chip among them
	var hp := FFakes.spawn(w, "gadget_chip", Vector3(30, 5, 30), al.id)
	var hg: Gadget = lm.gadgets[hp.pid]
	lm.upload_code(hg, "function on_tick() while true do end end")
	var worst := 0
	var t1 := Time.get_ticks_usec()
	lm.clock += 0.05; lm._step()
	worst = Time.get_ticks_usec() - t1
	print("[f_perf] first step with the hostile chip: %d us, chip is %s" % [worst, hg.state_name()])
	if hg.state != Gadget.S_ERROR: fails += 1; print("FAIL: hostile chip not halted")
	var t2 := Time.get_ticks_usec()
	for i in 100: lm.clock += 0.05; lm._step()
	var after := float(Time.get_ticks_usec() - t2) / 100.0
	print("[f_perf] steps after it was halted: %.0f us" % after)
	if after > per_step * 1.5 + 200.0: fails += 1; print("FAIL: halted chip still costs")
	# bare loop timing in the interpreter
	var vm := BLVm.new()
	vm.load_source("while true do end")
	vm.c.begin_event(20000, 1000)
	var t3 := Time.get_ticks_usec()
	vm.run_main()
	print("[f_perf] raw `while true do end` with 1 ms limit: %d us (%d ops)" % [Time.get_ticks_usec() - t3, vm.c.ops])
	if Time.get_ticks_usec() - t3 > 2500: fails += 1; print("FAIL: infinite loop took more than 2.5 ms")
	vm.dispose()
	var big := "local t = {}\n"
	for i in 400: big += "t[%d] = function(a, b) if a > b then return a - b else return b - a end end\n" % i
	var vm2 := BLVm.new()
	var t4 := Time.get_ticks_usec()
	var err := vm2.load_source(big)
	print("[f_perf] compile %d chars: %d us %s" % [big.length(), Time.get_ticks_usec() - t4, err])
	vm2.dispose()
	print("[f_perf] ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(fails)
