extends Node
## Server side of tests/pl0a_join.sh. --srv=kick : kicks every player 1.5 s after they joined, with --kick-text.
##                                      --srv=drop : cuts the connection of a player the moment they have been welcomed (the world is still loading for them).
func _ready() -> void:
	var mode := str(Config.args.get("srv", ""))
	Game.player_added.connect(func(p: PlayerInfo) -> void:
		if p.id == 1: return
		print("[pl0a-join-srv] ", p.name, " joined, mode ", mode)
		if mode == "drop": multiplayer.multiplayer_peer.disconnect_peer(p.id)
		elif mode == "kick":
			await get_tree().create_timer(1.5).timeout
			Net.kick(p.id, str(Config.args.get("kick-text", "Kicked by an admin"))))
