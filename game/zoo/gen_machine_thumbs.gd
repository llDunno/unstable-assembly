extends Node
## Developer tool: renders data/thumbs/zoo_<id>.webp (192x144) for the Machines tab of the spawn menu, one picture of each zoo machine as a blueprint.
## Run: ./gd shot 120 -- --no-ui --no-save --test=res://zoo/gen_machine_thumbs.gd
func _ready() -> void: _render.call_deferred()

func _render() -> void:
	await get_tree().create_timer(1.0).timeout
	var done := 0
	for id: String in ZooMachines.IDS:
		var bp := ZooMachines.blueprint(id)
		bp.props = (bp.props as Array).filter(func(e: Dictionary) -> bool: return Vector2(e.x[0], e.x[2]).length() < 4.5)   # a far target or wall would make the machine a speck
		var img: Image = await BlueprintThumb.render(self, bp)
		if img == null: print("[w5_thumbs] no picture for ", id); continue
		img.save_webp("res://data/thumbs/zoo_%s.webp" % id, true, 0.92)
		done += 1
	print("[w5_thumbs] rendered ", done, " of ", ZooMachines.IDS.size())
	get_tree().quit(0)
