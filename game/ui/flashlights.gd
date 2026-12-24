class_name Flashlights
extends RefCounted
## Flashlights (docs/DEPTH.md item 252): G toggles a spotlight that everybody sees. The server keeps who has one on,
## switches it off when the owner dies or leaves and tells late joiners. The light itself (and the visible beam) is drawn
## by the client part (InterfaceClient); a dedicated server only keeps the flags.
var world: World
var on := {}    ## peer -> true; server, and clients through FLASH_STATE (a listen host shares it)

func setup(w: World) -> void:
	world = w
	Net.on_server(IMsg.FLASH, _sv_flash, [Proto.B], 4.0)
	Net.on_client(IMsg.FLASH_STATE, func(d: Array): _put(int(d[0]), bool(d[1])))

## Client: switch my flashlight (the server confirms).
func request(want: bool) -> void:
	Net.to_server(IMsg.FLASH, [want])

func is_on(peer: int) -> bool: return on.has(peer)

func _put(peer: int, v: bool) -> void:
	if v: on[peer] = true
	else: on.erase(peer)

func _sv_flash(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.ready: return
	var want: bool = d[0] and p.alive
	if want == on.has(peer): return
	if not world.ping.limits.take("flash", peer): return
	_put(peer, want)
	Net.broadcast(IMsg.FLASH_STATE, [peer, want])

## Server, every 0.25 s: the dead carry no light.
func tick() -> void:
	for peer: int in on.keys():
		var p: PlayerInfo = Game.players.get(peer)
		if p == null or not p.alive: switch_off(peer)

func switch_off(peer: int) -> void:
	if on.erase(peer): Net.broadcast(IMsg.FLASH_STATE, [peer, false])

func sync_to(peer: int) -> void:
	for other: int in on.keys(): Net.send(peer, IMsg.FLASH_STATE, [other, true])

func player_left(peer: int) -> void:
	switch_off(peer)
