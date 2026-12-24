extends Node
## V1 exhibit stand: the panel is built from the chip's input ports, visitors operate the machine through it, the server limits them. Listen host.
## ./gd run -- --host --map=void --port=33601 --no-ui --no-save --test=res://tests/v1_exhibit.gd
const T := preload("res://tests/b_util.gd")
const CODE := """--@inputs Speed Go Name:string
--@outputs Count Shown:string
state.n = 0
function on_input(name, v)
  if name == "Go" and v ~= 0 then
    state.n = state.n + 1
    outputs.Count = state.n
  end
  if name == "Name" then outputs.Shown = v end
  if name == "Speed" then outputs.Count = v * 10 end
end
"""
var w: World
var lm: LogicManager
var hub: ExhibitHub
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v1_exhibit"))
	await get_tree().process_frame
	w = Game.world; lm = w.logic; hub = lm.exhibit
	T.add_floor(w)
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	if w.players.get("local") is Node: w.players.local.process_mode = Node.PROCESS_MODE_DISABLED
	me = T.player(1, Vector3(0, 0.05, 3))
	await _run()
	T.finish(get_tree(), "v1_exhibit")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func spawn(id: String, pos: Vector3) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(), pos), 1, false)

func _run() -> void:
	var chip := spawn("gadget_chip", Vector3(2, 0.1, 0))
	var stand := spawn("gadget_exhibit", Vector3(0, 0.55, 0))
	var gc: Gadget = lm.gadgets[chip.pid]
	var gs: Gadget = lm.gadgets[stand.pid]
	T.ok(lm.upload_code(gc, CODE) == "", "the machine's chip uploads")
	T.ok(lm.on_use(me, {"kind": "prop", "ref": stand.pid}), "E on an unwired stand is handled (it says what is missing)")
	T.ok(hub.panel != null and not hub.panel.visible, "...and opens no panel")
	T.ok(lm.add_wire(chip.pid, "Count", stand.pid, "Link") == "", "wire Count to the stand's Link")
	T.ok(hub.chip_of(stand.pid) == gc, "the stand finds its chip through the wire")
	T.ok(lm.on_use(me, {"kind": "prop", "ref": stand.pid}), "E on the wired stand opens the panel")
	await wait(0.2)
	T.ok(hub.panel.visible and hub.panel._in_names == ["Speed", "Go", "Name"], "the panel has one row per input port: %s" % [hub.panel._in_names])
	T.ok(Engine.has_meta("ui_modal") and Engine.get_meta("ui_modal"), "the panel is modal (it takes the mouse)")
	# fine steps inside 0..1, and the panel fits a 375 px portrait screen
	T.ok(ExhibitPanel.step_for(0.6, 1.0) == 0.1 and ExhibitPanel.step_for(1.0, -1.0) == 0.1 and ExhibitPanel.step_for(1.0, 1.0) == 1.0 and ExhibitPanel.step_for(5.0, -1.0) == 1.0, "the - and + steps are 0.1 inside 0..1")
	hub.panel._fields["Speed"].text = "0.6"; hub.panel._step("Speed", 1.0)
	T.ok(hub.panel._fields["Speed"].text == "0.7", "+ on 0.6 gives 0.7 (%s)" % hub.panel._fields["Speed"].text)
	T.ok(hub.panel._root.get_child(1).get_combined_minimum_size().x <= 375.0, "the panel's minimum width fits a portrait phone (%.0f px)" % hub.panel._root.get_child(1).get_combined_minimum_size().x)
	hub.send_set(stand.pid, "Speed", "3", false)
	await wait(0.15)
	T.ok(float(gc.ins.Speed) == 3.0 and float(gc.outs.Count) == 30.0, "setting Speed reaches the chip, which answers (Count %s)" % gc.outs.Count)
	hub.send_set(stand.pid, "Go", "1", true)
	await wait(0.2)
	T.ok(float(gc.ins.Go) == 1.0 and float(gc.outs.Count) == 1.0, "Press sets Go to 1 (Count %s)" % gc.outs.Count)
	await wait(0.6)
	T.ok(float(gc.ins.Go) == 0.0, "...and lets it go again after %.1f s" % ExhibitHub.PULSE)
	hub.send_set(stand.pid, "Name", "Hello visitors", false)
	await wait(0.15)
	T.ok(str(gc.outs.Shown) == "Hello visitors", "a text input arrives as text")
	hub.send_set(stand.pid, "Speed", "9999999999", false)
	await wait(0.15)
	T.ok(float(gc.ins.Speed) == ExhibitHub.NUM_LIMIT, "numbers are clamped (%s)" % gc.ins.Speed)
	hub.send_set(stand.pid, "Nonsense", "1", false)
	T.ok(hub.refused >= 1, "an input the chip does not have is refused")
	await wait(0.5)
	T.ok(not hub.panel._outs.text.is_empty() and hub.panel._outs.text.contains("Count"), "the panel shows the outputs: %s" % hub.panel._outs.text)
	# spam: 60 changes in one frame
	var before := hub.refused
	var seen := 0
	for i in 60:
		hub.send_set(stand.pid, "Speed", str(i), false)
	await wait(0.2)
	T.ok(hub.refused - before >= 20, "spamming is cut off by the rate limit (%d of 60 refused)" % (hub.refused - before))
	await wait(1.6)
	# reach and viewing
	me.position = Vector3(0, 0.05, 30)
	before = hub.refused
	hub.send_set(stand.pid, "Speed", "1", false)
	T.ok(hub.refused == before + 1, "a visitor out of reach is refused")
	await wait(0.6)
	T.ok(not hub.panel.visible, "walking away closes the panel")
	me.position = Vector3(0, 0.05, 3)
	before = hub.refused
	hub.send_set(stand.pid, "Speed", "2", false)
	T.ok(hub.refused == before + 1, "someone who has not opened the panel cannot set anything")
	# a chip without ports
	lm.upload_code(gc, "--@outputs Count\nfunction on_tick(dt) end\n")
	lm.on_use(me, {"kind": "prop", "ref": stand.pid})
	await wait(0.2)
	T.ok(hub.panel.visible and hub.panel._in_names.is_empty(), "a machine without inputs still opens a (watch only) panel")
	hub.panel.close_panel()
	T.ok(not hub.panel.visible and not (hub._viewers.has(stand.pid)), "Close ends the visit")
	# the machine disappears under an open panel: the panel closes instead of going stale
	lm.on_use(me, {"kind": "prop", "ref": stand.pid})
	await wait(0.2)
	T.ok(hub.panel.visible, "the panel is open again")
	w.props.remove(stand.pid)
	await wait(0.6)
	T.ok(not hub.panel.visible and not Engine.get_meta("ui_modal", false), "removing the stand closes the panel for its visitor")
	# the panel is freed (map change, host quits) while open: the modal flag does not stay set
	var stand2 := spawn("gadget_exhibit", Vector3(0, 0.55, 0))
	lm.add_wire(chip.pid, "Count", stand2.pid, "Link")
	lm.on_use(me, {"kind": "prop", "ref": stand2.pid})
	await wait(0.2)
	T.ok(hub.panel.visible and Engine.get_meta("ui_modal", false), "open again on a new stand")
	hub.panel.free()
	T.ok(not Engine.get_meta("ui_modal", false), "freeing an open panel clears the modal flag")
