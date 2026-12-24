extends Node
## Wave 5, item 2: the use prompt stays out of the driver's view and never covers the thing it names.
## ./gd run -- --host --map=void --port=34266 --no-ui --no-save --test=res://tests/w5_prompt.gd
const T := preload("res://tests/b_util.gd")
var w: World

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "w5_prompt"))
	await get_tree().process_frame
	w = Game.world
	_rules()
	await _live()
	T.finish(get_tree(), "w5_prompt")

## The placement rule on its own, over many screens and boxes.
func _rules() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var covered := 0; var off := 0; var on_cross := 0; var n := 0
	for screen: Vector2 in [Vector2(1920, 1080), Vector2(1280, 720), Vector2(2560, 1440)]:
		var mid := screen * 0.5
		var card := Vector2(screen.x * 0.14, screen.y * 0.085)
		for i in 400:
			var sz := Vector2(rng.randf_range(20, screen.x * 0.45), rng.randf_range(20, screen.y * 0.5))
			var thing := Rect2(mid - sz * 0.5 + Vector2(rng.randf_range(-0.2, 0.2) * screen.x, rng.randf_range(-0.2, 0.2) * screen.y), sz)
			var at := UsePrompt.place(card, screen, thing, "aimed")
			var r := Rect2(at, card)
			n += 1
			if r.intersects(thing): covered += 1
			if not Rect2(Vector2.ZERO, screen).encloses(r): off += 1
			if r.intersects(Rect2(mid - Vector2(20, 20), Vector2(40, 40))): on_cross += 1
	T.ok(covered == 0, "the card never covers the thing it names (%d of %d placements)" % [covered, n])
	T.ok(off == 0 and on_cross == 0, "it stays on the screen and off the crosshair (%d off screen, %d on the crosshair)" % [off, on_cross])
	var screen := Vector2(1920, 1080)
	var card := Vector2(260, 90)
	var at := UsePrompt.place(card, screen, Rect2(), "seated")
	var centre := Rect2(screen * 0.5 - screen * Vector2(0.2, 0.25), screen * Vector2(0.4, 0.5))
	T.ok(not Rect2(at, card).intersects(centre) and Rect2(Vector2.ZERO, screen).encloses(Rect2(at, card)), "a seated driver's prompt is out of the middle of the picture (at %s)" % at)
	at = UsePrompt.place(card, screen, Rect2(Vector2(100, 100), Vector2(1700, 880)), "aimed")
	T.ok(Rect2(Vector2.ZERO, screen).encloses(Rect2(at, card)), "a thing that fills the screen: the card still sits on the screen")

## With the real camera: aimed at a car, and sitting in it.
func _live() -> void:
	T.add_floor(w)
	var lc: LocalController = w.players.local
	var me: PlayerInfo = Game.players[1]
	var prompt: UsePrompt = w.verbs.prompt
	T.ok(prompt != null, "the prompt exists on this client")
	var car := w.props.spawn("vehicle_car_sedan", Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.0, -5.0)), 1)
	await wait(0.8)
	w.players.teleport(me, Transform3D(Basis(), Vector3(0, 0.05, 0)))
	lc.bot = {"yaw": 0.0, "pitch": -0.12}
	await wait(0.5)
	var cam := w.players.camera()
	cam.current = true
	await get_tree().physics_frame; await get_tree().physics_frame
	T.ok(str(prompt.hit.get("kind", "")) == "prop" and int(prompt.hit.get("ref", 0)) == car.pid, "the crosshair is on the car")
	var rect := prompt._thing_rect(lc)
	var vp := get_viewport().get_visible_rect().size
	T.ok(rect.size.x > 40 and rect.size.y > 20, "the car's screen rectangle is found (%s)" % rect)
	var card := Vector2(vp.x * 0.14, vp.y * 0.085)
	var at := UsePrompt.place(card, vp, rect, "aimed")
	T.ok(not Rect2(at, card).intersects(rect), "the card for the car stands beside it, not on it (card %s, car %s)" % [Rect2(at, card), rect])
	# sitting in it
	T.ok(w.vehicles.enter(me, car), "the player gets in")
	await wait(0.8)
	T.ok(lc.seat != null, "the local player sits")
	var lines := prompt._compose(lc)
	T.ok(lines.get("main", "") == "Get out" and prompt._kind_of(lines) == "seated", "the prompt of a driver reads Get out (%s)" % lines.get("main", ""))
	var spot := UsePrompt.place(card, vp, Rect2(), prompt._kind_of(lines))
	var driver := UsePrompt.screen_rect(cam, AABB(lc.global_position + Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.8, 1.0)))
	T.ok(not Rect2(spot, card).intersects(driver), "and it is clear of the driver's picture (card %s, driver %s)" % [Rect2(spot, card), driver])
	w.vehicles.exit(me)
