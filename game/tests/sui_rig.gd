extends Node
## Shared set-up of the script UI server tests (sui_unit, sui_clean, sui_swap, sui_abuse): a dedicated server world, three ready players (2 an admin, so
## the chips of player 2 are trusted), and the hub's messages caught in `msgs` instead of being sent ([peer, message id, data]).
const T := preload("res://tests/b_util.gd")
var w: World
var lm: LogicManager
var hub: ScriptUiHub
var msgs: Array = []
var n := 0

func rig(label: String, seconds := 60.0) -> void:
	get_tree().create_timer(seconds).timeout.connect(func(): T.ok(false, label + " timeout"); T.finish(get_tree(), label))
	await get_tree().create_timer(1.0).timeout
	w = Game.world; lm = w.logic; hub = lm.sui
	T.add_floor(w)
	w.factory.pause_unwatched = false   # the fake players have no eyes: the game API would not run for a chip nobody is near
	for id in [2, 3, 4]:
		var p := PlayerInfo.new(); p.id = id; p.name = "Tester%d" % id; p.ready = true; p.alive = true; p.position = Vector3(64, 1, 56); p.uid = "u%d" % id; p.bound = true
		Game.players[id] = p
	Game.players[2].admin = true
	hub.sink = func(peer: int, msg: int, data: Array) -> void: msgs.append([peer, msg, data])

## A chip of player `owner`, running `code` (when given). An error from the upload is returned in `last_error`.
var last_error := ""
func chip(code := "", owner := 2) -> Gadget:
	n += 1
	var pr := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(60 + n * 2, 2.2, 65)), owner, true)
	var g: Gadget = lm.gadgets[pr.pid]
	g.author_name = "Tester%d" % owner
	last_error = ""
	if code != "":
		last_error = lm.upload_code(g, code)
	return g

func flush(times := 1) -> void:
	for i in times: hub.tick(0.11)

func take() -> Array:
	var m := msgs
	msgs = []
	return m

## The messages with this id to this peer (-1: anyone) among `list` (default: what was caught so far).
func of(msg: int, peer := -1, list: Array = []) -> Array:
	var out: Array = []
	for m: Array in (list if not list.is_empty() else msgs):
		if m[1] == msg and (peer < 0 or m[0] == peer): out.append(m)
	return out

func player(g: Gadget, peer: int) -> BLTable: return LogicApi.player_table(g.vm, Game.players[peer])

func call_event(g: Gadget, name: String, args: Array = []) -> void: lm.run_event(g, name, args, 0)

func state(g: Gadget, k: String) -> Variant: return g.state_t.hash.get(k)

func panel_of(g: Gadget, id: String) -> ScriptUiHub.SuiPanel: return hub.panel_of(g, id)

func has_text(list: Array, what: String) -> bool:
	for m: Array in list: if what in str(m[2]): return true
	return false
