extends Node
## Wave 3 (sound) with a world: an enemy's footsteps are louder than a friend's (a mode with teams), footsteps are the recorded files of the
## ground, the kill sound is played by the hit-confirm handler and the hit sound is not, the machine and vehicle listeners run without errors.
## ./gd run -- --host --map=void --mode=hideseek --port=34247 --no-ui --no-save --test=res://tests/snd_wave3_world.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var _heard: Array[String] = []   ## every sound the captions were told about (SoundTable.bus)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "snd_wave3_world"))
	await get_tree().process_frame
	SoundTable.bus.heard.connect(func(n: String, _p: Variant, _s: float) -> void: _heard.append(n))
	await wait(1.5)
	w = Game.world
	T.add_floor(w)
	var cam := Camera3D.new(); cam.current = true; w.add_child(cam); cam.global_position = Vector3(0, 2, 0)
	await _steps()
	await _kill()
	await _listeners()
	await _seat()
	_left_seated()
	await _drive()
	await _other_driver()
	await _turn_ticks()
	await _belt()
	await _machines()
	T.finish(get_tree(), "snd_wave3_world")

func _volume_of_last_step(f: Footsteps, pos: Vector3) -> float:
	f.step(pos)
	var best := -999.0
	for p: AudioStreamPlayer3D in MatSound._players:
		if p.playing and p.global_position.is_equal_approx(pos): best = p.volume_db
	return best

func _steps() -> void:
	T.ok(w.mode.uses_teams(), "this mode has teams (%s)" % w.mode.get_class())
	var me := Game.me()
	me.team = 1
	var foe := PlayerInfo.new(); foe.id = 77; foe.team = 2; Game.players[77] = foe
	var friend := PlayerInfo.new(); friend.id = 78; friend.team = 1; Game.players[78] = friend
	var res := {}
	for peer in [77, 78]:
		var base := w.players.local.global_position + Vector3(3, 0, 0)
		var rp := RemotePlayer.new(peer); w.players.add_child(rp); rp.position = base
		var f := Footsteps.new(); f.world = w; f.voices = w.ping.client.voices; rp.add_child(f)
		var sum := 0.0; var n := 0
		for i in 24:
			await wait(0.07)
			MatSound._last.clear()
			var db := _volume_of_last_step(f, base + Vector3(i * 0.01, 0.0, 0))
			if db > -900.0: sum += db; n += 1
		res[peer] = sum / maxf(n, 1.0)
		res[peer * 1000] = n
		rp.queue_free()
	var diff: float = res[77] - res[78]
	T.ok(res[77000] >= 4 and res[78000] >= 4 and diff > 1.0 and diff < 4.5, "an enemy's steps are louder than a friend's by %.1f dB (mean of %d and %d steps: %.1f against %.1f dB)" % [diff, res[77000], res[78000], res[77], res[78]])
	Game.players.erase(77); Game.players.erase(78)
	var f := Footsteps.new(); f.world = w; f.voices = w.ping.client.voices; w.players.local.add_child(f)
	var file := MatSound.play_family("step", "metal", Vector3(3, 0, 3))
	T.ok(file.begins_with("metal_step_") and ResourceLoader.exists(MatSound.DIR + file + ".wav"), "a step is one of the recorded files of the ground (%s)" % file)
	f.queue_free()

func _kill() -> void:
	await wait(0.2)
	Sfx._last.erase("hit"); Sfx._last.erase("kill")
	w.combat._cl_hit_confirm([false, 10])
	var hit_ms: int = Sfx._last.get("hit", -1); var kill_after_hit: int = Sfx._last.get("kill", -1)
	await wait(0.2)
	w.combat._cl_hit_confirm([true, 10])
	var kill_ms: int = Sfx._last.get("kill", -1)
	T.ok(hit_ms > 0 and kill_after_hit < 0 and kill_ms > 0, "the hit-confirm handler plays the hit sound for a hit and the kill chime for a kill")

func _listeners() -> void:
	# the listeners of the Sfx autoload run every frame with a world: let them, with a belt in sight, and see that nothing breaks
	var kids := []
	for c in Sfx.get_children(): if c is VehicleSound or c is MachineSound or c is UseSound: kids.append(c.get_class())
	T.ok(kids.size() == 3, "the vehicle, machine and use listeners are alive (%d)" % kids.size())
	await wait(1.0)
	T.ok(Sfx.loop_count() == 0, "and quiet when there is nothing to hear (%d loops)" % Sfx.loop_count())

## Leaving a session (leave, kick, lost connection) while seated: the listener meets a world that is gone. It used to look up the seat in it every
## frame (a script error per frame until the next session); now it forgets the seat and says nothing.
func _left_seated() -> void:
	var us := UseSound.new(); us._hooked = true; us._seat = 77
	var keep := Game.world
	Game.world = null
	us._process(0.016); us._process(0.016)
	Game.world = keep
	T.ok(us._seat == 0, "no world while seated: the use sound forgets the seat instead of looking it up (%d)" % us._seat)
	us.free()

## Sitting down on a chair knocks (a sound of its own material); getting up too. A vehicle seat has its door instead.
func _seat() -> void:
	var chair := U.prop(w, "furniture_chair_a", Vector3(0, 0.6, -3), 0.0, true)
	await wait(0.5)
	var lc := w.players.local
	var before := MatSound.played
	lc.seat_pid = chair.pid
	await wait(0.2)
	var sat := MatSound.played
	lc.seat_pid = 0
	await wait(0.2)
	var stood := MatSound.played
	T.ok(sat > before and stood > sat, "a chair knocks when somebody sits down and when he gets up (%d, %d sounds)" % [sat - before, stood - sat])
	var car := U.prop(w, "vehicle_car_sedan", Vector3(4, 1.3, -3), 0.0, true)
	await wait(0.5)
	Sfx._last.erase("veh_enter")
	lc.seat_pid = car.pid
	await wait(0.2)
	lc.seat_pid = 0
	T.ok(Sfx._last.has("veh_enter"), "a vehicle seat has its door")

## A driven car has two engine loops and a tyre loop that climb with speed; leaving stops them with the engine running down.
func _drive() -> void:
	var me := Game.me()
	var lc := w.players.local
	var pos := lc.global_position + Vector3(0, 0, -4)
	var car := U.prop(w, "vehicle_car_sedan", pos + Vector3(0, 0.9, 0), 0.0, false)
	await wait(1.0)
	var vm := w.vehicles
	me.position = car.global_position + Vector3(2, 0, 0)
	var entered := vm.enter(me, car)
	await wait(0.8)
	var key := "eng_%d_lo" % car.pid
	var idle_pitch := 0.0
	if Sfx.has_loop(key): idle_pitch = (Sfx._loops[key] as Node).pitch_scale
	var fast_pitch := 0.0; var speed := 0.0
	for i in 60:
		vm._sv_input(me.id, [1.0, 0.0, 0])
		await wait(0.1)
		if Sfx.has_loop(key): fast_pitch = maxf(fast_pitch, (Sfx._loops[key] as Node).pitch_scale)
		speed = maxf(speed, absf(float((vm._views.get(car.pid, {}) as Dictionary).get("speed", 0.0))))
	var loops := [Sfx.has_loop(key), Sfx.has_loop("eng_%d_hi" % car.pid), Sfx.has_loop("eng_%d_ty" % car.pid)]
	T.ok(entered and speed > 1.0 and loops[0] and loops[1], "driving: the two engine loops play (%s, speed %.1f m/s)" % [loops, speed])
	T.ok(fast_pitch > idle_pitch * 1.2 and idle_pitch > 0.0, "the engine pitch climbs with speed (idle %.2f, up to %.2f)" % [idle_pitch, fast_pitch])
	Sfx._last.erase("engine_stop")
	vm.exit(me)
	await wait(0.6)
	T.ok(not Sfx.has_loop(key) and not Sfx.has_loop("eng_%d_hi" % car.pid) and Sfx._last.has("engine_stop"), "leaving stops the loops and plays the engine running down (%d loops left)" % Sfx.loop_count())

## A car somebody else drives: as a passenger its engine is flat and stays with me; when I get out it is the car's again, positional, and
## follows it; a running car coming into range again makes no door and no starter (only a driver getting in does).
func _other_driver() -> void:
	var lc := w.players.local
	var cam := lc.cam   # the listener
	var home := lc.global_position
	var vm := w.vehicles
	var foe := PlayerInfo.new(); foe.id = 77; foe.alive = true; Game.players[77] = foe
	var car := U.prop(w, "vehicle_car_sedan", home + Vector3(9, 0.9, 0), 0.0, false)
	await wait(1.0)
	foe.position = car.global_position + Vector3(2, 0, 0)
	Sfx._last.erase("veh_enter"); Sfx._last.erase("engine_start")
	var entered := vm.enter(foe, car)
	await wait(1.4)
	var key := "eng_%d_lo" % car.pid
	var lp: Node = Sfx._loops.get(key)
	T.ok(entered and lp is AudioStreamPlayer3D and Sfx._last.has("veh_enter") and Sfx._last.has("engine_start"), "somebody else gets in: a door and the starter at the car, then a positional engine (%s)" % [lp])
	T.ok(_heard.has("engine") and _heard.has("engine_start") and _heard.has("veh_enter"), "and the captions are told: Engine, Engine starts, Car door (%s)" % [_heard.filter(func(n: String) -> bool: return n.begins_with("engine") or n.begins_with("veh"))])
	vm._my_pid = car.pid   # I sit down beside him
	for i in 25:
		vm._sv_input(77, [1.0, 0.0, 0])
		await wait(0.1)
	lp = Sfx._loops.get(key)
	var d := car.global_position.distance_to(cam.global_position)
	T.ok(lp is AudioStreamPlayer and not (lp is AudioStreamPlayer3D) and lp.volume_db > -22.0, "as a passenger the engine is flat and as loud as ever although the car is %.0f m from the camera (%s, %.1f dB)" % [d, lp, lp.volume_db if lp != null else 0.0])
	var flat_lp := lp
	vm._my_pid = 0   # I get out; he drives on
	for i in 8:
		vm._sv_input(77, [1.0, 0.0, 0])
		await wait(0.1)
	lp = Sfx._loops.get(key)
	var near: bool = lp != flat_lp and lp is AudioStreamPlayer3D and (lp as Node3D).global_position.distance_to(car.global_position) < 3.0
	T.ok(near, "out of the car, its engine is positional again and stays with the car (%s)" % [lp])
	# out of range and back: no door, no starter
	w.players.teleport(Game.me(), Transform3D(Basis.IDENTITY, car.global_position + Vector3(0, 0.5, 100)))
	await wait(0.6)
	var gone := not Sfx.has_loop(key)
	Sfx._last.erase("veh_enter"); Sfx._last.erase("engine_start")
	w.players.teleport(Game.me(), Transform3D(Basis.IDENTITY, car.global_position + Vector3(0, 0.5, 8)))
	for i in 6:
		vm._sv_input(77, [1.0, 0.0, 0])
		await wait(0.1)
	T.ok(gone and Sfx.has_loop(key) and not Sfx._last.has("veh_enter") and not Sfx._last.has("engine_start"), "a running car that comes into range again hums at once, without a door or a starter (left range: %s)" % gone)
	# the driver's horn: the recorded horn as a loop that rides with the car and stops with the key
	var hk := "horn_%d" % car.pid
	w.ping.horns.playing[car.pid] = true
	await wait(0.4)
	var hp: Node = Sfx._loops.get(hk)
	var stream_ok: bool = hp != null and ((hp as AudioStreamPlayer3D).stream as AudioStreamWAV).data == (load("res://assets/sounds/horn_loop.wav") as AudioStreamWAV).data and (hp as AudioStreamPlayer3D).playing
	var rode: bool = hp != null and (hp as Node3D).global_position.distance_to(car.global_position) < 2.0
	w.ping.horns.playing.erase(car.pid)
	await wait(0.5)
	T.ok(stream_ok and rode and not Sfx.has_loop(hk) and not w.ping.client._horns.has(car.pid), "the horn is the recorded two-tone loop at the car while the key is down, and it is gone when it comes up")
	vm.exit(foe)
	Game.players.erase(77)
	await wait(0.6)
	w.players.teleport(Game.me(), Transform3D(Basis.IDENTITY, home))
	T.ok(not Sfx.has_loop(key), "and it stops when its driver leaves")

## Holding R with the physgun and moving the mouse turns the prop with a ratchet tick every ~15 degrees; with R up the mouse looks around and is silent.
func _turn_ticks() -> void:
	var carry := w.verbs.carry
	var ticks := 0; var last: int = -1
	for i in 40:
		carry._turning = true   # (Carry._process puts it back to what the R key says every frame)
		carry.consume_look(Vector2(12, 0))
		await wait(0.05)
		var now: int = Sfx._last.get("rotate", -1)
		if now != last: ticks += 1; last = now
	var quiet := 0
	for i in 10:
		carry.consume_look(Vector2(12, 0)); await wait(0.05)
		var now: int = Sfx._last.get("rotate", -1)
		if now != last: quiet += 1; last = now
	T.ok(ticks >= 4 and ticks <= 12 and quiet == 0, "turning a held prop ticks about every 15 degrees (%d ticks for 480 px of mouse) and is silent when R is up (%d)" % [ticks, quiet])

## A belt with moving items near the player hums; when nothing moves it is quiet.
func _belt() -> void:
	var base := Vector3i((w.players.local.global_position + Vector3(0, 0, -6)).floor())
	var sim := w.factory.sim
	for i in 24: sim.set_belt(base + Vector3i(i - 12, 0, 0), 1, 0)
	for i in 6: sim.insert(base + Vector3i(i - 12, 0, 0), 1, 0.5)
	await wait(1.4)
	var on := Sfx.has_loop("m_belt")
	sim.clear()
	await wait(1.2)
	T.ok(on and not Sfx.has_loop("m_belt"), "a belt with moving items hums (%s) and is quiet once it is gone" % on)

## Working machines hum, at most four at once (the nearest), none beyond the reach or while idle. The machine views are stand-ins: the listener
## only reads kind, prop and the replicated "working" port.
func _machines() -> void:
	var cl: FactoryClient = w.factory.view
	var home := w.players.local.global_position
	var kinds := ["drill", "press", "generator", "waterwheel", "smelter", "mill", "foundry"]
	var dists := [3.0, 5.0, 7.0, 9.0, 11.0, 13.0, 40.0]
	var pids := []
	for i in kinds.size():
		var pr := U.prop(w, "proto_box_a", home + Vector3(dists[i], 0.4, 0.0), 0.0, true)
		var mv := MachineView.new(); mv.prop = pr; mv.kind = kinds[i]; w.add_child(mv); mv.set_process(false)
		cl._views[pr.pid] = mv
		w.logic.vis[pr.pid] = [0.0, 0.0, 0.0, 0.0, 1.0]
		pids.append(pr.pid)
	await wait(1.0)
	var on := []
	for i in kinds.size(): if Sfx.has_loop("m_p%d" % pids[i]): on.append(i)
	T.ok(on == [0, 1, 2, 3], "seven working machines: the four nearest hum, the rest and the one 40 m away do not (voices on: %s)" % [on])
	T.ok(_heard.has("machine"), "and the captions are told about the machines: Machine running")
	w.logic.vis[pids[0]] = [0.0, 0.0, 0.0, 0.0, 0.0]   # the nearest stops working: it falls silent, the next one takes its place
	await wait(1.0)
	on = []
	for i in kinds.size(): if Sfx.has_loop("m_p%d" % pids[i]): on.append(i)
	T.ok(on == [1, 2, 3, 4], "an idle machine is silent and the next nearest takes the voice (voices on: %s)" % [on])
	for pid: int in pids: cl._views.erase(pid); w.logic.vis.erase(pid)
	await wait(1.0)
	T.ok(Sfx.loop_count() == 0, "and when they are gone the loops end (%d left)" % Sfx.loop_count())
