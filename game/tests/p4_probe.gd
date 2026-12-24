extends Node
## Probe: cuts the 256-cell tower, prints every body once a second. ./gd run -- --host --map=flatgrass --port=32654 --no-ui --no-save --test=res://tests/p4_probe.gd
const G := 16
func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): get_tree().quit(1))
	await get_tree().create_timer(2.0).timeout
	var w := Game.world; var v := w.voxels
	Config.set_rule("debris", "on")
	var brick := Registry.block_id("brick")
	for x in range(50, 56): for y in range(G, G + 12): for z in range(50, 56):
		if x == 50 or x == 55 or z == 50 or z == 55 or y == G + 11: v.set_block(Vector3i(x, y, z), brick)
	await get_tree().create_timer(0.5).timeout
	for x in range(50, 56): for y in range(G, G + 4): for z in range(50, 56): v.set_block(Vector3i(x, y, z), 0)
	for i in 14:
		await get_tree().create_timer(1.0).timeout
		var s := "t=%d bodies=%d" % [i, w.debris.bodies.size()]
		for b: DebrisBody in w.debris.bodies.values():
			s += "\n   id %d cells %d pos %s sleeping %s v %.2f av %.2f still %.1f age %.1f" % [b.did, b.cells, str(b.global_position.snappedf(0.1)), b.sleeping, b.linear_velocity.length(), b.angular_velocity.length(), b.still, b.age]
		print(s)
	print(w.debris.stats)
	get_tree().quit(0)
