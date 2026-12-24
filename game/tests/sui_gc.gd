extends Node
## Script UI step 0: the two collector bugs the plan (docs/plans/SCRIPT_UI.md section 12) reported, checked by a run.
##  1. a function in a repeating timer lost the variables it captured from outside after a collection (g.timers is an Array of
##     Dictionaries, the collector did not look into them);
##  2. tables in an event that waited in the queue of a busy chip arrived empty (the collector ran before the queue did).
## ./gd run -- --server --map=void --port=35000 --no-save --test=res://tests/sui_gc.gd
const T := preload("res://tests/b_util.gd")
var w: World
var lm: LogicManager
var n := 0

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "sui_gc"))
	await get_tree().create_timer(1.0).timeout
	w = Game.world; lm = w.logic
	T.add_floor(w)
	var p := PlayerInfo.new(); p.id = 2; p.name = "Tester2"; p.ready = true; p.alive = true; p.position = Vector3(64, 1, 56); p.uid = "u2"
	Game.players[2] = p
	_timers()
	_queued()
	_nested()
	T.finish(get_tree(), "sui_gc")

func _chip(code: String) -> Gadget:
	n += 1
	var pr := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(60 + n * 2, 2.2, 65)), 2, true)
	var g: Gadget = lm.gadgets[pr.pid]
	var e := lm.upload_code(g, code)
	T.ok(e == "", "chip %d compiles: %s" % [n, e])
	return g

func _num(g: Gadget, k: String) -> Variant: return g.state_t.hash.get(k)

func _timers() -> void:
	var g := _chip("local base = {step = 3}\nlocal count = 0\ntimer('tick', 0.2, true, function() count = count + base.step; state.count = count end)\n")
	lm.clock += 0.5
	lm._run_timers()
	T.ok(g.state == Gadget.S_RUN, "the repeating timer ran after the collection that ends an upload (state %s, %s)" % [g.state_name(), g.err])
	T.ok(_num(g, "count") == 3.0, "it still saw its outside variables: count = %s" % [_num(g, "count")])
	g.vm.gc()
	lm.clock += 0.5
	lm._run_timers()
	T.ok(g.state == Gadget.S_RUN and _num(g, "count") == 6.0, "and after another collection: count = %s" % [_num(g, "count")])
	# a one-shot with a function that was never reached from anywhere else
	var h := _chip("local greet = {word = 'hi'}\ntimer('once', 0.1, false, function() state.said = greet.word end)\n")
	h.vm.gc()
	lm.clock += 0.3
	lm._run_timers()
	T.ok(h.state == Gadget.S_RUN and _num(h, "said") == "hi", "a one-shot timer function keeps its variables too: %s" % [_num(h, "said")])

func _queued() -> void:
	var g := _chip("function on_x(t) state.got = t.a end\nfunction on_y() state.y = (state.y or 0) + 1 end\n")
	var t := g.vm.new_table()
	t.hash["a"] = 7.0
	g.busy = true                                  # the chip's own code is on the stack: the next event waits in the queue
	lm.run_event(g, "on_x", [t], 0)
	g.busy = false
	T.ok(g.queued.size() == 1, "the event waits in the queue")
	g.vm.since_gc = 1000                           # the event that is run now ends with a collection
	lm.run_event(g, "on_y", [], 0)
	T.ok(g.state == Gadget.S_RUN and _num(g, "y") == 1.0, "the running event finished")
	T.ok(_num(g, "got") == 7.0, "the table in the queued event arrived with its content: got = %s" % [_num(g, "got")])
	T.ok(g.queued.is_empty(), "the queue is empty again")

## An event that is queued while another queued event runs, and a collection between them.
func _nested() -> void:
	var g := _chip("function on_a(t) state.a = t.v end\nfunction on_b(t) state.b = t.v end\nfunction on_c() state.c = 1 end\n")
	var ta := g.vm.new_table(); ta.hash["v"] = 1.0
	var tb := g.vm.new_table(); tb.hash["v"] = 2.0
	g.busy = true
	lm.run_event(g, "on_a", [ta], 0)
	lm.run_event(g, "on_b", [tb], 0)
	g.busy = false
	g.vm.since_gc = 1000
	lm.run_event(g, "on_c", [], 0)
	T.ok(_num(g, "a") == 1.0 and _num(g, "b") == 2.0 and _num(g, "c") == 1.0, "two queued events both arrive whole: a=%s b=%s c=%s" % [_num(g, "a"), _num(g, "b"), _num(g, "c")])
