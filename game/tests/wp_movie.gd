extends Node
## A1: films must run the clouds at film speed. Run with the clip renderer's flags (a renderer is needed):
##   ./gd shot 120 --rule-scale=0.2 --write-movie <file>.avi --fixed-fps 60 --resolution 1280x720 -- --host --port=35044 --no-save --map=meadow --mode=sandbox --test=res://tests/wp_movie.gd
## 300 film frames are 5 s of film: the cloud clock must advance by about that, not by the wall time those frames took.
var n := 0
var film := 0.0
var c0 := 0.0
var t0 := 0

func _process(dt: float) -> void:
	if Game.world == null: return
	n += 1
	if n == 60: film = 0.0; c0 = CloudClock.seconds; t0 = Time.get_ticks_msec()
	if n > 60: film += dt
	if n == 360:
		var clk := CloudClock.seconds - c0; var wall := float(Time.get_ticks_msec() - t0) * 0.001
		print("[wp_movie] 300 film frames = %.2f s of film; cloud clock +%.2f s; wall time %.2f s" % [film, clk, wall])
		var ok := absf(clk - film) < 0.1
		print("[wp_movie] ", "PASS" if ok else "FAIL: the clouds do not follow film time")
		get_tree().quit(0 if ok else 1)
