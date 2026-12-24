class_name YardCrew
extends Node3D
## The Yard crew (docs/plans/LIFE.md step 1, a trial): four staff figures that stand about the Yard so it is not empty. They are drawn by each client and
## exist nowhere else: no body, no collision, no prop, no message, no entry in Game.players (so not in the player list, the chat, the scoreboard or the
## server's player count). Every figure is an Avatar (the body remote players use) in one uniform, with a "Yard crew" board over its head that looks
## nothing like a player name. They stand in one pose and wave once when the player comes within WAVE_R, then go back to it. The setting "yard_crew"
## (Video page) turns them all off; it takes effect at once.
const SETTING := "yard_crew"
const WAVE_R := 4.0               ## m: a player this close gets a wave
const WAVE_AGAIN_R := 7.0         ## m: a figure waves again only after the player has been farther than this
const WAVE_SECS := 2.6
const TAG_FROM := 60.0            ## m: the board is hidden beyond this distance
const TAG_NEAR := 6.0             ## m: closer than this the board shrinks with the distance (as the name plates do)
const YELLOW := Color(1.0, 0.82, 0.2)
const GROUND_SCAN := 4            ## blocks: how far below his spot a figure looks for ground; with none he is hidden (a crater, a cleared floor) until there is
const EASE_SPEED := 5.0           ## m/s: how fast a figure settles on a new floor
const FLOOR_EVERY := 0.25         ## s between two looks at the blocks under a figure
const NAVY := Color(0.07, 0.11, 0.2)

## The four places (Yard coordinates, x z): chosen in pictures from the spawn view (docs/plans/LIFE.md section 3, tests/rf_yard_crew.gd). `face` is a point to look at.
## pose = an id of Emotes.LIST. Kept free: the spawn ring, the toys, the BUILD HERE pad, the lessons board, the door, the catapult line, the ramp, the range.
const SPOTS := [
	{"at": Vector2(66.8, 49.0), "face": Vector2(64.0, 62.0), "pose": 6, "who": 0, "skew": 0.0},      # by the traffic light table, arms folded
	{"at": Vector2(60.5, 35.9), "face": Vector2(60.5, 30.0), "pose": 0, "who": 1, "skew": 1.3},      # standing by the north fence (the lean clip needs a rail to touch: there is none)
	{"at": Vector2(74.0, 37.0), "face": Vector2(75.6, 37.4), "pose": 8, "who": 2, "skew": 2.1},      # a pair at the north fence, talking
	{"at": Vector2(75.6, 37.4), "face": Vector2(74.0, 37.0), "pose": 8, "who": 3, "skew": 0.7},
]
## Four uniform bodies: same clothes, different faces.
const LOOKS := [
	{"body": 7, "skin": 3, "hair": 13, "hairstyle": "hair_crop", "face": "face_stern"},
	{"body": 8, "skin": 6, "hair": 12, "hairstyle": "hair_bun", "face": "face_neutral"},
	{"body": 7, "skin": 1, "hair": 16, "hairstyle": "hair_swept", "face": "face_grin"},
	{"body": 8, "skin": 2, "hair": 19, "hairstyle": "hair_ponytail", "face": "face_wry"},
]

class Figure extends RefCounted:
	var root: Node3D
	var avatar: Avatar
	var tag: Node3D
	var pose := 0
	var yaw0 := 0.0
	var yaw := 0.0
	var wave_left := 0.0
	var armed := true               ## false from a wave until the player has gone away again
	var at := Vector3.ZERO
	var skew := 0.0
	var view := {}
	var floor_y := 16.0             ## the top face of the block he stands on (read from the voxels)
	var free := true                ## false: his spot is filled or there is no ground within GROUND_SCAN blocks: he and his board are hidden

var ground := 16.0
var figures: Array[Figure] = []
var _next := 0
var _t := 0.0
var _detail_t := 0.0
var _floor_t := 0.0

static func enabled() -> bool:
	return bool(Config.setting(SETTING, true))

## Adds the crew to a Yard's decor (clients only: a dedicated server never calls this).
static func add_to(parent: Node3D, ground_y: float) -> YardCrew:
	var c := YardCrew.new(); c.name = "YardCrew"; c.ground = ground_y
	parent.add_child(c)
	return c

## The uniform: coverall, hi-vis vest and hard hat in colours no ready look of the wardrobe wears together (navy and orange under a white hat: the hat takes the outfit's main and second colours, 24 is the palette's white; its own c is not read).
static func look_of(i: int) -> Dictionary:
	var l: Dictionary = LOOKS[i % LOOKS.size()]
	return {"name": "Yard crew", "body": int(l.body), "colors": [int(l.skin), int(l.hair), 24, 24, 26, 63],
		"parts": {"face": str(l.face), "hair": str(l.hairstyle),
			"top": {"id": "top_boiler", "c": [50, 24, 26]}, "bottom": {"id": "bot_work", "c": [50, 31, 26]},
			"shoes": {"id": "shoe_work", "c": [31, 27, 29]}, "gloves": {"id": "glove_work", "c": [63, 31, 26]},
			"outerwear": {"id": "out_hivis", "c": [63, 26, 24]}},
		"acc": [{"id": "head_hardhat", "c": [24, 26, 29]}], "sliders": {}}

func _ready() -> void:
	Config.setting_changed.connect(func(k: String) -> void: if k == SETTING: _apply_switch())
	visible = enabled()
	set_process(visible)

func _apply_switch() -> void:
	visible = enabled()
	set_process(visible)

func _process(dt: float) -> void:
	_t += dt
	if _next < SPOTS.size():            # one body is built per 0.15 s, so the loading screen does not hitch
		if _t >= 0.15 * _next: _spawn(_next); _next += 1
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3(1.0e6, 0, 1.0e6)
	_detail_t -= dt
	var redetail := _detail_t <= 0.0
	if redetail: _detail_t = 0.5
	_floor_t -= dt
	var relook := _floor_t <= 0.0
	if relook: _floor_t = FLOOR_EVERY
	for f in figures:
		if relook: _look_down(f)
		if f.free and not f.root.visible: f.root.position.y = f.floor_y   # he comes back from hiding: at his floor at once, not sliding in
		f.root.visible = f.free
		if f.free and not is_equal_approx(f.root.position.y, f.floor_y):
			f.root.position.y = move_toward(f.root.position.y, f.floor_y, EASE_SPEED * dt)   # blasts and digging change what he stands on: he follows the ground
			f.at.y = f.root.position.y
		var d := Vector2(eye.x - f.at.x, eye.z - f.at.z)
		var dist := d.length()
		if dist > WAVE_AGAIN_R: f.armed = true
		if f.armed and dist < WAVE_R and f.wave_left <= 0.0 and absf(eye.y - f.at.y) < 4.0:
			f.armed = false; f.wave_left = WAVE_SECS
		var want_yaw := f.yaw0
		if f.wave_left > 0.0:
			f.wave_left -= dt
			want_yaw = atan2(-d.x, -d.y)    # turn to the player
			if dist > WAVE_R * 2.0: f.wave_left = 0.0
		f.yaw = lerp_angle(f.yaw, want_yaw, minf(1.0, dt * 4.0))
		var emote := Emotes.WAVE if f.wave_left > 0.0 else f.pose
		var flags := PMsg.F_ALIVE | PMsg.F_GROUND | (emote << PMsg.EMOTE_SHIFT)
		f.avatar.update_motion(dt, Vector3.ZERO, f.yaw, 0.0, flags)
		if redetail:
			var dd := 2 if dist > 35.0 else (1 if dist > 12.0 else 0)
			f.avatar.set_view(f.view, dd)
		_board(f, eye, dist)

## The first solid block below the figure's spot (his feet and head cells must be free). Client only: reads the world's own blocks, sends nothing.
func _look_down(f: Figure) -> void:
	var w: World = Game.world
	if w == null or w.voxels == null: return
	var cx := floori(f.at.x); var cz := floori(f.at.z); var top := int(ground)
	if w.voxels.get_block(Vector3i(cx, top, cz)) != 0 or w.voxels.get_block(Vector3i(cx, top + 1, cz)) != 0:
		f.free = false; return
	for k in range(1, GROUND_SCAN + 1):
		if w.voxels.get_block(Vector3i(cx, top - k, cz)) != 0:
			f.floor_y = float(top - k + 1); f.free = true; return
	f.free = false

static func view_of(i: int) -> Dictionary:
	return {"outfit": WardrobeSource.from_x1(look_of(i)), "team_color": Color(0, 0, 0, 0), "key": "yard_crew_%d" % i}

func _spawn(i: int) -> void:
	var s: Dictionary = SPOTS[i]
	var f := Figure.new()
	f.at = Vector3(s.at.x, ground, s.at.y)
	f.skew = float(s.skew)
	f.pose = int(s.pose)
	f.root = Node3D.new(); f.root.name = "Crew%d" % i
	f.root.position = f.at
	add_child(f.root)
	f.avatar = Avatar.new(); f.avatar.show_tag = false
	f.root.add_child(f.avatar)
	figures.append(f)
	_look_down(f); f.root.visible = f.free; f.root.position.y = f.floor_y
	var to: Vector2 = (s.face as Vector2) - (s.at as Vector2)
	f.yaw0 = atan2(-to.x, -to.y); f.yaw = f.yaw0
	f.view = view_of(i)
	f.avatar.set_view(f.view, 1)
	f.avatar.manual_clock = true       # every update advances the clip by the dt given: the four start at different points of their loops
	f.avatar.update_motion(f.skew, Vector3.ZERO, f.yaw0, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND | (f.pose << PMsg.EMOTE_SHIFT))
	f.avatar.manual_clock = false
	f.tag = _make_board()
	f.root.add_child(f.tag)

## A small dark board with a yellow rim and the words YARD CREW: a sign, where a player's name is plain coloured text. The board is sized from the real width of the
## text (the text was as wide as the board, and its first letter vanished over the yellow rim at a distance).
const TAG_TEXT := "YARD CREW"
const TAG_PIXEL := 0.0036
const TAG_FONT_SIZE := 48
static func tag_text_width() -> float:
	var font := BYTheme.font(BYTheme.FONT_BODY_BOLD)
	return font.get_string_size(TAG_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT_SIZE).x * TAG_PIXEL

func _make_board() -> Node3D:
	var n := Node3D.new()
	n.position.y = 2.12
	var tw := tag_text_width()
	var bw := tw * 1.3 + 0.1         ## the dark board: a clear margin each side of the text
	var rim := MeshInstance3D.new(); var rq := QuadMesh.new(); rq.size = Vector2(bw + 0.06, 0.27); rim.mesh = rq
	var rm := StandardMaterial3D.new(); rm.albedo_color = YELLOW; rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; rm.no_depth_test = true; rm.render_priority = 3
	rim.material_override = rm; n.add_child(rim)
	var back := MeshInstance3D.new(); var bq := QuadMesh.new(); bq.size = Vector2(bw, 0.21); back.mesh = bq
	var bm := StandardMaterial3D.new(); bm.albedo_color = NAVY; bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; bm.no_depth_test = true; bm.render_priority = 4
	back.material_override = bm; n.add_child(back)
	var l := Label3D.new(); l.text = TAG_TEXT; l.font = BYTheme.font(BYTheme.FONT_BODY_BOLD); l.font_size = TAG_FONT_SIZE; l.pixel_size = TAG_PIXEL
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.render_priority = 5; l.shaded = false; l.double_sided = true
	l.modulate = YELLOW; l.outline_size = 0
	n.add_child(l)
	return n

func _board(f: Figure, eye: Vector3, dist: float) -> void:
	if f.tag == null: return
	f.tag.visible = dist < TAG_FROM and dist > 0.8
	f.tag.scale = Vector3.ONE * clampf(dist / TAG_NEAR, 0.25, 1.0)
