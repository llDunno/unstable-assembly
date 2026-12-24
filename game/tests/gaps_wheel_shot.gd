extends Node
## Picture: the emote wheel over the game, the player dancing behind it in third person.
## ./gd shot 90 -- --host --map=meadow --port=33540 --no-save --test=res://tests/gaps_wheel_shot.gd   (writes shot_gaps_wheel.png; needs the interface, so no --no-ui)
func _ready() -> void:
	await get_tree().create_timer(6.0).timeout
	var w := Game.world
	var lc := w.players.local
	if lc != null: lc.set_emote(5)
	await get_tree().create_timer(2.0).timeout
	w.ping.client.wheel.open()
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_gaps_wheel.png")
	print("[gaps] wheel open ", w.ping.client.wheel.visible, " emote ", lc.emote if lc != null else -1)
	get_tree().quit(0)
