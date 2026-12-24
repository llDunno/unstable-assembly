extends Node
## Material sounds and clatter (items 205, 256): every family has its step, hit, break and scrape files and they load;
## the family follows the material; heavy things pick low hits; a dropped barrel and a sliding crate are heard by a client
## that only sees their poses (no sound message exists); nothing plays far from the camera.
## ./gd run -- --host --map=void --port=27214 --no-ui --no-save --test=res://tests/t_sound.gd
const T := preload("res://tests/b_util.gd")
var w: World
var cam: Camera3D

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "t_sound"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 40))
	cam = Camera3D.new(); cam.current = true; w.add_child(cam)
	cam.global_position = Vector3(0, 2.0, 6.0); cam.look_at(Vector3(0, 0.5, 0), Vector3.UP)
	_files()
	_choice()
	await _clatter()
	T.finish(get_tree(), "t_sound")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _files() -> void:
	var fams := ["wood", "soft", "metal", "glass", "stone", "dirt", "plastic", "liquid"]
	var missing := []
	for f in fams:
		for k in [["hit", 4], ["step", 3], ["break", 3], ["scrape", 1]]:
			for i in range(1, int(k[1]) + 1):
				var path := "%s%s_%s_%d.wav" % [MatSound.DIR, f, k[0], i]
				if not ResourceLoader.exists(path) or load(path) == null: missing.append(path)
	for n in ["splash_1", "splash_4", "fire_loop", "crackle_1", "crackle_4", "ignite_1", "ignite_2", "douse_1", "douse_2", "cook_1", "ricochet_1", "ricochet_3"]:
		if not ResourceLoader.exists(MatSound.DIR + n + ".wav"): missing.append(n)
	T.ok(missing.is_empty(), "8 families x 11 files and the specials all exist and load %s" % [missing])
	var used := {}
	for i in Materials.names.size(): used[Materials.sound[i]] = true
	T.ok(used.keys().all(func(k): return k in fams), "every material's sound family has files (%s)" % [used.keys()])
	var loop := load(MatSound.DIR + "wood_scrape_1.wav") as AudioStreamWAV
	T.ok(loop != null and loop.get_length() > 1.0 and loop.get_length() < 2.0, "scrapes are loopable one-second beds (%.2f s)" % loop.get_length())

func _choice() -> void:
	T.ok(MatSound.family(Materials.id_of("metal")) == "metal" and MatSound.family(Materials.id_of("ice")) == "glass" and MatSound.family(Materials.id_of("sand")) == "dirt" and MatSound.family(Materials.id_of("cloth")) == "soft", "family follows the material")
	var heavy := {}; var light := {}
	for i in 60:
		heavy[MatSound.play("hit", Materials.id_of("stone"), Vector3(0, 0, 0), 1.0, 2000.0)] = true
		light[MatSound.play("hit", Materials.id_of("stone"), Vector3(0, 0, 0), 1.0, 0.6)] = true
		MatSound._last.clear()
	T.ok(heavy.has("stone_hit_1") and not light.has("stone_hit_1") and light.has("stone_hit_4"), "heavy props sound low (%s), light ones high (%s)" % [heavy.keys(), light.keys()])
	T.ok(MatSound.play("hit", 0, Vector3.ZERO, 0.0) == "" and MatSound.play("nonsense", 0, Vector3.ZERO) == "", "silence and unknown kinds play nothing")

func _clatter() -> void:
	var c := w.matter.view._clatter
	T.ok(c != null, "the clatter tracker exists on a client")
	var before := MatSound.played
	var barrel := w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(0, 3.0, 0)), 1)
	await wait(1.6)
	var hit := MatSound.played - before
	T.ok(hit >= 1 and hit <= 8, "a barrel dropped on the floor is heard (%d sounds)" % hit)
	await wait(1.0)
	before = MatSound.played
	await wait(1.0)
	T.ok(MatSound.played == before, "and a barrel at rest is silent")
	var crate := w.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(-2, 0.3, 0)), 1)
	await wait(0.8)
	crate.linear_velocity = Vector3(4.0, 0, 0)
	var peak := 0
	for i in 20:
		await wait(0.05)
		peak = maxi(peak, MatSound.loop_count())
	T.ok(peak >= 1, "a crate sliding over the floor scrapes (%d loops)" % peak)
	await wait(3.0)
	T.ok(MatSound.loop_count() == 0, "and the scrape stops when it stops")
	var far := w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(120, 3.0, 0)), 1)
	before = MatSound.played
	await wait(1.6)
	T.ok(MatSound.played == before, "a fall 120 m away makes no sound")
	for p in [barrel, crate, far]: w.props.remove(p.pid)
