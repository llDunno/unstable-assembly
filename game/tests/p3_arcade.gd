extends Node
## P3 arcade layer: pixel buffer, gfx functions of a chip, screen packets, control seat. Listen host.
## ./gd run -- --host --map=void --port=32600 --no-ui --no-save --test=res://tests/p3_arcade.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var lm: LogicManager

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p3_arcade"))
	await get_tree().process_frame
	w = Game.world; lm = w.logic
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 0))
	_buffer()
	_data()
	await _chip_draws()
	await _budget()
	await _seat()
	await _limit()
	T.finish(get_tree(), "p3_arcade")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _buffer() -> void:
	var b := PixelBuffer.new(32, 32)
	T.ok(not b.drawn and b.get_px(0, 0) == 5, "a new screen shows the idle card")
	b.clear(0); b.rect(2, 3, 4, 5, 8); b.text(10, 10, "HI 42", 7); b.line(0, 31, 31, 0, 10); b.disc(20, 20, 3, 12)
	T.ok(b.get_px(2, 3) == 8 and b.get_px(5, 7) == 8 and b.get_px(6, 8) == 0, "rect fills exactly its area")
	T.ok(b.get_px(31, 0) == 10 and b.get_px(20, 20) == 12, "line and disc draw")
	var lit := 0
	for y in 5: for x in 19: if b.get_px(10 + x, 10 + y) == 7: lit += 1
	T.ok(lit > 20, "text lights pixels (%d)" % lit)
	var b2 := PixelBuffer.new(32, 32)
	T.ok(b2.load_full(b.pack_full()) and b2.px == b.px, "a full packet restores the picture")
	var old := b.px.duplicate()
	b.rect(5, 5, 3, 3, 1); b.set_px(30, 30, 15)
	var d := b.delta_from(old)
	T.ok(d.size() > 0 and d.size() < 60, "the delta of a small change is small (%d bytes)" % d.size())
	var b3 := PixelBuffer.new(32, 32); b3.px = old.duplicate()
	T.ok(b3.apply_delta(d) and b3.px == b.px, "applying the delta gives the new picture")
	T.ok(not b3.apply_delta(PackedByteArray([1, 2, 200])), "a damaged delta is refused")
	b.rect(-5, -5, 100, 100, 3)
	T.ok(b.get_px(0, 0) == 3 and b.get_px(31, 31) == 3, "drawing is clipped, not refused")
	b.image(1, 1, 3, "1.2.3.456")
	T.ok(b.get_px(1, 1) == 1 and b.get_px(2, 1) == 3 and b.get_px(3, 1) == 2 and b.get_px(3, 3) == 6, "an image skips transparent characters")

func _data() -> void:
	for k in ["pixelscreen", "pixelscreen_big", "controlseat", "wheel", "gyro", "radar"]:
		T.ok(GadgetDefs.has_kind(k) and Registry.has_prop("gadget_" + k), "kind %s is known and has a prop" % k)
	T.ok(ArcadeKinds.size_of("pixelscreen_big") == Vector2i(64, 48), "the big screen is 64x48")
	T.ok(Registry.prop("gadget_controlseat").seats.size() == 1, "the control seat has a seat")
	var docs := McpDocs.gadgets()
	T.ok(docs.contains("Pixel screen") and docs.contains("Control seat") and docs.contains("Drive wheel") and docs.contains("Radar"), "the AI documentation lists the new gadgets")

func _spawn(id: String, pos: Vector3, yaw := 0.0) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(Vector3.UP, yaw), pos), 1, true)

func _wire(a: Prop, out: String, b: Prop, inn: String) -> void:
	var e := lm.add_wire(a.pid, out, b.pid, inn)
	T.ok(e == "", "wire %s.%s to %s.%s %s" % [a.pid, out, b.pid, inn, e])

const DRAW := """--@inputs Go
--@outputs Screen:string
local w, h = gfx.size()
gfx.clear(gfx.color.navy)
gfx.rect(4, 4, 8, 8, gfx.color.red)
gfx.text(2, h - 8, "SCORE 7", gfx.color.white)
state.n = (state.n or 0) + 1
function on_input(name, v)
  if v ~= 0 then gfx.pixel(31, 31, gfx.color.lime) end
end
"""

func _chip_draws() -> void:
	var scr := _spawn("gadget_pixelscreen", Vector3(2, 1, -4))
	var chip := _spawn("gadget_chip", Vector3(0, 0.1, -4))
	var btn := _spawn("gadget_toggle", Vector3(-1, 0.1, -4))
	var g: Gadget = lm.gadgets[chip.pid]
	T.ok(lm.arcade.picture(scr.pid) != null and not lm.arcade.picture(scr.pid).drawn, "the screen exists and is idle")
	T.ok(lm.upload_code(g, DRAW) == "", "the drawing chip uploads")
	T.ok(lm.arcade.canvas(scr.pid).drawn == false, "nothing is wired yet: the chip draws nowhere")
	_wire(chip, "Screen", scr, "Link")
	_wire(btn, "Out", chip, "Go")
	T.ok(lm.upload_code(g, DRAW) == "", "re-upload with the wire in place")
	var pic := lm.arcade.picture(scr.pid)
	T.ok(pic.get_px(5, 5) == 8 and pic.get_px(0, 20) == 1 and pic.drawn, "the chip drew on the wired screen")
	var sent0 := lm.arcade.bytes_sent
	await wait(0.5)
	T.ok(lm.arcade.bytes_sent > sent0, "the hub sent the picture (%d bytes)" % (lm.arcade.bytes_sent - sent0))
	T.ok(lm.arcade.screens[scr.pid].sent == pic.px, "what the clients show equals the picture")
	lm.set_out(lm.gadgets[btn.pid], "Out", 1.0)
	await wait(0.4)
	T.ok(pic.get_px(31, 31) == 11, "an input event draws a pixel")
	var sent1 := lm.arcade.bytes_sent
	await wait(0.4)
	T.ok(lm.arcade.bytes_sent == sent1 + 0 or lm.arcade.bytes_sent - sent1 < 20, "a still picture sends nothing")
	T.ok(lm.arcade.screens_of(chip.pid) == [scr.pid], "the chip is linked to one screen")

func _budget() -> void:
	var scr := _spawn("gadget_pixelscreen", Vector3(4, 1, -4))
	var chip := _spawn("gadget_chip", Vector3(3, 0.1, -4))
	var g: Gadget = lm.gadgets[chip.pid]
	var code := "--@outputs Screen:string\nfor i = 1, 200000 do gfx.rect(0, 0, 32, 32, i % 16) end\n"
	lm.upload_code(g, "--@outputs Screen:string\n")
	_wire(chip, "Screen", scr, "Link")
	var e := lm.upload_code(g, code)
	T.ok(e != "", "endless full-screen fills are stopped: %s" % e)
	T.ok(lm.upload_code(g, "--@outputs Screen:string\nfor i = 1, 8 do gfx.rect(0, 0, 32, 32, i) end\n") == "", "a few fills are fine")

func _seat() -> void:
	var seat := _spawn("gadget_controlseat", Vector3(0, 0.5, 3), PI)
	var chip := _spawn("gadget_chip", Vector3(2, 0.1, 3))
	var gs: Gadget = lm.gadgets[seat.pid]
	var gc: Gadget = lm.gadgets[chip.pid]
	T.ok(lm.upload_code(gc, "--@inputs X Y Jump Fire Alt Seated Player:string\n--@outputs Out\nfunction on_input(n, v) outputs.Out = inputs.X * 10 + inputs.Y + inputs.Jump * 100 + inputs.Fire * 1000 end\n") == "", "the seat chip uploads")
	for k in ["X", "Y", "Jump", "Fire", "Alt", "Seated"]: _wire(seat, k, chip, k)
	_wire(seat, "Player", chip, "Player")
	await wait(0.2)
	var me: PlayerInfo = Game.players[1]
	me.position = Vector3(0, 0.05, 2.0)
	lm.arcade.set_process(false)   # the host's own key reader would send "nothing pressed" over the test's input
	T.ok(w.vehicles.enter(me, seat), "the player sits on the control seat")
	await wait(0.4)
	T.ok(float(gs.outs.Seated) == 1.0 and str(gs.outs.Player) == me.name, "Seated and Player follow the sitter")
	Net.to_server(ArcadeHub.SEAT_IN, [1.0, -0.5, 3, 0.0, 0.0])
	await wait(0.2)
	T.ok(float(gs.outs.X) == 1.0 and float(gs.outs.Y) == -0.5 and float(gs.outs.Jump) == 1.0 and float(gs.outs.Fire) == 1.0 and float(gs.outs.Alt) == 0.0, "keys arrive as outputs")
	await wait(0.2)
	T.ok(float(gc.inputs_t.hash.get("X", 0.0)) == 1.0 and float(gc.outs.get("Out", 0.0)) == 1000.0 + 100.0 + 10.0 - 0.5, "the wired chip reads them (%s)" % [gc.outs.get("Out")])
	await wait(ArcadeHub.SEAT_HOLD + 0.4)
	T.ok(float(gs.outs.X) == 0.0 and float(gs.outs.Fire) == 0.0, "keys read as released when the input stops")
	w.vehicles.exit(me)
	await wait(0.4)
	T.ok(float(gs.outs.Seated) == 0.0 and str(gs.outs.Player) == "", "standing up clears the seat")
	Net.to_server(ArcadeHub.SEAT_IN, [1.0, 1.0, 1, 0.0, 0.0])
	await wait(0.2)
	T.ok(float(gs.outs.X) == 0.0, "input from a player who is not sitting is ignored")

func _limit() -> void:
	var n0 := lm.arcade.screens.size()
	for i in ArcadeHub.MAX_SCREENS + 3 - n0: _spawn("gadget_pixelscreen", Vector3(-20 + (i % 10) * 2, 1, -20 - i / 10 * 2))
	var live := 0
	for pid: int in lm.arcade.screens: if lm.arcade.screens[pid].live: live += 1
	T.ok(live == ArcadeHub.MAX_SCREENS, "at most %d screens are live (%d)" % [ArcadeHub.MAX_SCREENS, live])
	var dark: Array[int] = []
	for pid: int in lm.arcade.screens: if not lm.arcade.screens[pid].live: dark.append(pid)
	T.ok(dark.size() == 3, "three screens stayed dark (%d)" % dark.size())
	var live_pids: Array[int] = []
	for pid: int in lm.arcade.screens: if lm.arcade.screens[pid].live: live_pids.append(pid)
	for i in 2: w.props.remove(live_pids[i])
	var live2 := lm.arcade.live_count()
	T.ok(live2 == ArcadeHub.MAX_SCREENS and lm.arcade.screens.size() == ArcadeHub.MAX_SCREENS + 1, "removing two live screens lights two dark ones (live %d, dark %d)" % [live2, lm.arcade.screens.size() - live2])
