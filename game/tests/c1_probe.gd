extends Node
## Debug: how many body triangles stay visible per region under the default outfit.
func _ready() -> void:
	var mf := HumanChar.manifest()
	for sex in ["m", "f"]:
		var d := HumanChar._body(sex)
		var hide := {}
		for id in str(Config.args.get("set", "top_tee,bot_work,shoe_trainers")).split(","):
			var hs: Dictionary = (mf[id].hide as Dictionary).get(sex, {})
			for r: String in hs:
				if not hide.has(r): hide[r] = []
				(hide[r] as Array).append_array(hs[r])
		var out := {}
		var total := 0
		for r: String in HumanChar.REGIONS:
			var one := {}
			if hide.has(r): one[r] = hide[r]
			var piece: Dictionary = (d.lods[0] as Dictionary).get("reg_" + r, {})
			var a := HumanChar._skin_arrays({"lods": [{"reg_" + r: piece}, {}, {}]}, sex, 0, one, "probe_%s_%s_%s" % [sex, r, Config.args.get("set", "x")])
			out[r] = (a.idx as PackedInt32Array).size() / 3
			total += out[r]
		print("[probe] ", sex, " visible skin ", total, " ", out)
	get_tree().quit()
