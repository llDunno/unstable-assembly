class_name Pings
extends Node
## World member `world.ping`: the interface layer of a World. Players point at things: X puts a named marker at the aim
## point for 5 seconds that everyone (or the team) sees (docs/DEPTH.md items 265, 280). The server validates and rate limits
## (16 players must not spam), clients draw. Message ids 360-379 (IMsg). The same member also holds the other server
## parts of the layer, each in its own file: `edits` (block undo, 259), `horns` (249), `lights` (252), `limits` (per-source
## rate limits and distance caps, 280), `refuse` / `notify` (reasons instead of a beep, 261), and on a client the view
## (`InterfaceClient`). A dedicated server draws nothing and creates no client part.

signal ping_added(peer: int, pos: Vector3, label: String)  ## server and clients: a marker appeared
signal noticed(text: String, kind: int, pos: Vector3)        ## client: the server (or this client) told the player something

const TICK := 0.25

var world: World
var limits := SourceLimits.new()
var edits := EditHistory.new()
var horns := Horns.new()
var lights := Flashlights.new()
var headlights := Headlights.new()     ## vehicle headlights (vehicles/headlights.gd)
var journal := EditLog.new()                 ## every block change, for /rollback (comfort/edit_log.gd)
var clock := DayClock.new()                 ## the fixed hour of the day (comfort/day_clock.gd)
var noise := SoundEvents.new()          ## every sound has one loudness: creatures, captions, clips (comfort/sound_events.gd)
var client: InterfaceClient            ## null on a dedicated server
var marks: Array[Dictionary] = []      ## live markers {id, peer, pos, label, team, end}; the server's list, or the client's copy
var _next_id := 1
var _tick_t := 0.0

## Called once per World after every manager exists.
func setup(w: World) -> void:
	world = w
	Net.on_server(IMsg.PING_REQ, _sv_req, [Proto.V3], 3.0)
	Net.on_client(IMsg.PING_ADD, _cl_add)
	Net.on_client(IMsg.PING_DEL, _cl_del)
	Net.on_client(IMsg.NOTICE, func(d: Array): noticed.emit(str(d[0]), int(d[1]), d[2]))
	edits.setup(w); horns.setup(w); lights.setup(w); headlights.setup(w); noise.setup(w); clock.setup(w); journal.setup(w)
	if not Net.is_dedicated():
		client = InterfaceClient.new(); client.world = w; add_child(client)

func _now() -> float: return Time.get_ticks_msec() / 1000.0

# --- markers -----------------------------------------------------------------------------------------------

## Server: peer `peer` points at `pos` with a name (their own or the thing's). Validates the distance to the player,
## the rate (one per second, three markers alive) and the text. True when the marker was created and sent.
func add(peer: int, pos: Vector3, label: String) -> bool:
	var p: PlayerInfo = Game.players.get(peer)
	if not Net.is_server() or p == null or not p.alive or not p.ready or not pos.is_finite(): return false
	if world.players.eye(p).distance_to(pos) > IMsg.PING_RANGE: return false
	if not limits.take("ping", peer):
		refuse(peer, "Wait a moment before pinging again"); return false
	var mine := _marks_of(peer)
	while mine.size() >= IMsg.PING_MAX:
		var old: Dictionary = mine.pop_front()
		marks.erase(old)
		Net.broadcast(IMsg.PING_DEL, [int(old.id)])
	var m := {"id": _next_id, "peer": peer, "pos": pos, "label": IMsg.clean(label, 24), "team": p.team, "end": _now() + IMsg.PING_LIFE}
	_next_id += 1
	marks.append(m)
	var seers := _audience(p)
	for to: int in seers: Net.send(to, IMsg.PING_ADD, [m.id, peer, pos, m.label, p.team, 0.0])
	if Net.is_dedicated() or seers.has(Net.my_id()): ping_added.emit(peer, pos, str(m.label))   # a listen host hears only what its team sees
	return true

## Peers that see a marker of `p`: everybody, or the team in team modes.
func _audience(p: PlayerInfo) -> Array[int]:
	var out: Array[int] = []
	for o: PlayerInfo in Game.players.values():
		if not o.ready: continue
		if not team_sees(p.team, o): continue
		out.append(o.id)
	return out

## True when `viewer` may see a marker of team `team`: everybody in modes without teams, the team in team modes.
func team_sees(team: int, viewer: PlayerInfo) -> bool:
	return not world.mode.uses_teams() or team == 0 or viewer.team == team

## Client views: the markers the local player may see. A listen host holds the server's complete list, so views filter it.
func visible_marks() -> Array[Dictionary]:
	var me := Game.me()
	var out: Array[Dictionary] = []
	for m: Dictionary in marks: if me == null or team_sees(int(m.team), me): out.append(m)
	return out

## Client: ask the server for a marker at `pos` (the server checks it against what the player really sees).
func request(pos: Vector3) -> void:
	Net.to_server(IMsg.PING_REQ, [pos])

func _sv_req(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var sp: ServerPlayer = world.players.server_player(peer)
	if p == null or sp == null or not p.alive: return
	var pos: Vector3 = d[0]
	var eye := world.players.eye(p)
	var dist := eye.distance_to(pos)
	if dist < 1.0 or dist > IMsg.PING_RANGE: return
	# The marker must sit on something the player could see from their eye: the first thing along that ray.
	var hit := world.aim(eye, pos - eye, dist + 1.0, Layers.ALL_SOLID, [sp.proxy.get_rid()])
	if hit.is_empty() or (hit.pos as Vector3).distance_to(pos) > 2.5:
		refuse(peer, "Nothing to point at there"); return
	add(peer, (hit.pos as Vector3) + (hit.normal as Vector3) * 0.05, label_of(hit))

## The name of the thing a World.aim() hit found: the prop's, the block's, the player's, or "Here".
func label_of(hit: Dictionary) -> String:
	match str(hit.get("kind", "")):
		"prop":
			var prop: Prop = world.props.get_prop(int(hit.ref))
			return str(prop.def.get("name", prop.def_id)) if prop != null else "Prop"
		"block": return Registry.block(world.voxels.get_block(hit.cell)).name
		"player":
			var o: PlayerInfo = Game.players.get(int(hit.ref))
			if o != null and o.disguise != "": return str(Registry.props.get(o.disguise, {}).get("name", o.disguise))   # a hider reads as the prop
			return o.name if o != null else "Player"
	return "Here"

func _cl_add(d: Array) -> void:
	if Net.is_server(): return
	var m := {"id": int(d[0]), "peer": int(d[1]), "pos": d[2], "label": str(d[3]), "team": int(d[4]), "end": _now() + IMsg.PING_LIFE - float(d[5])}
	marks.append(m)
	ping_added.emit(int(d[1]), d[2], str(d[3]))

func _cl_del(d: Array) -> void:
	if Net.is_server(): return
	for m: Dictionary in marks: if int(m.id) == int(d[0]): marks.erase(m); return

func _marks_of(peer: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in marks: if int(m.peer) == peer: out.append(m)
	return out

## Server: state a late joiner needs (markers still alive). Called after the props were sent.
func sync_to(peer: int) -> void:
	var to: PlayerInfo = Game.players.get(peer)
	for m: Dictionary in marks:
		var from: PlayerInfo = Game.players.get(int(m.peer))
		if from != null and to != null and world.mode.uses_teams() and from.team != 0 and to.team != from.team: continue
		Net.send(peer, IMsg.PING_ADD, [m.id, m.peer, m.pos, m.label, m.team, IMsg.PING_LIFE - (float(m.end) - _now())])
	lights.sync_to(peer)
	headlights.sync_to(peer)
	clock.sync_to(peer)

## Server: a player left; their markers vanish and their budget is dropped.
func player_left(peer: int) -> void:
	for m: Dictionary in _marks_of(peer):
		marks.erase(m)
		Net.broadcast(IMsg.PING_DEL, [int(m.id)])
	limits.forget(peer)
	edits.forget(peer)
	lights.player_left(peer)
	horns.player_left(peer)

# --- notices -------------------------------------------------------------------------------------------------

## Server: tell `peer` why a request was refused, in words (replaces the error beep). The client shows it under the
## crosshair and plays the error sound.
func refuse(peer: int, text: String) -> void:
	notify(peer, text, Vector3.ZERO, IMsg.NOTE_REFUSE)

## Server: a short message to one player; `pos` (a cell centre) is flashed in the world when it is not Vector3.ZERO.
func notify(peer: int, text: String, pos := Vector3.ZERO, kind := IMsg.NOTE_INFO) -> void:
	if not Net.is_server(): return
	Net.send(peer, IMsg.NOTICE, [text, kind, pos])

## Client or listen host: show a notice that no server message caused (a check the client did itself).
func local_notice(text: String, kind := IMsg.NOTE_REFUSE, pos := Vector3.ZERO) -> void:
	noticed.emit(text, kind, pos)

## Server: send `msg` to every player who is inside the distance cap of `kind` from `pos` (docs item 280).
func send_near(kind: String, pos: Vector3, msg: int, data: Array) -> void:
	for p: PlayerInfo in Game.players.values():
		if p.ready and limits.in_range(kind, pos, p.position): Net.send(p.id, msg, data)

# --- server tick ---------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_tick_t += dt
	if _tick_t < TICK: return
	_tick_t = 0.0
	var now := _now()
	for m: Dictionary in marks.duplicate(): if now >= float(m.end): marks.erase(m)
	clock.tick()
	if not Net.is_server(): return
	horns.tick()
	lights.tick()
	headlights.tick()
	noise.tick(TICK)
	journal.prune()
