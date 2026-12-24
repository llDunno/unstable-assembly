extends Node
## Prints every clip of a body's library with its length and the ground speed its stance foot implies (metres per second at model scale 1).
## ./gd run -- --no-ui --no-save --test=res://../tools/characters/undead_probe.gd [--sex=f] [--only=Zombie,Walk] [--lib=undead]
func _ready() -> void:
	var sex := str(Config.args.get("sex", "m"))
	var only: PackedStringArray = str(Config.args.get("only", "")).split(",", false)
	var lib: AnimationLibrary = HumanChar.library(sex)
	if Config.args.has("lib"): lib = load("res://assets/humans/%s_anims_%s.res" % [Config.args.lib, sex])
	var d := HumanChar._body(sex)
	for n in lib.get_animation_list():
		if only.size() > 0:
			var ok := false
			for s in only: if String(n).contains(s): ok = true
			if not ok: continue
		var a := lib.get_animation(n)
		var r := UndeadRig.contact(d, a)
		print("%-28s len %.2f loop %d  foot speed %.2f m/s (planted %.0f%%, lowest ball %.3f, head top max %.3f)" % [n, a.length, a.loop_mode, r[0], r[2] * 100.0, r[1], r[3]])
	get_tree().quit()
