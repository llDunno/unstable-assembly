extends Node
## Regressions of the final review: a chip upload that starts with a part other than the first used to read a missing key on the
## server (found by tests/int_grief.sh), and standing up from a seat gives the camera back to the mode it had before sitting.
## ./gd run -- --host --map=void --port=27219 --no-ui --no-save --test=res://tests/int_review.gd
const T := preload("res://tests/b_util.gd")
var w: World

func _ready() -> void:
	get_tree().create_timer(30.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "int_review"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	await get_tree().create_timer(0.5).timeout
	_upload()
	_camera()
	T.finish(get_tree(), "int_review")

## A CODE_PART that is not the first of an upload and has no upload before it is dropped quietly; a later honest upload still works.
func _upload() -> void:
	var lm := w.logic
	lm._sv_code_part(1, [999, 5, 3, PackedByteArray([1, 2, 3])])
	T.ok(not lm._uploads.has(1), "a stray middle part starts nothing")
	lm._sv_code_part(1, [999, 0, 3, PackedByteArray([1])])
	T.ok(lm._uploads.has(1) and lm._uploads[1].parts.size() == 1, "a first part does")
	lm._sv_code_part(1, [999, 7, 3, PackedByteArray([1])])
	T.ok(not lm._uploads.has(1), "a part out of order ends it")
	lm._sv_code_part(1, [999, 0, 500, PackedByteArray([1])])
	T.ok(not lm._uploads.has(1), "so does a count above the limit")

func _camera() -> void:
	var l := w.players.local
	var chair := w.props.spawn("furniture_chair_a", Transform3D(Basis(), Vector3(3, 0.5, 3)), 1, false)
	l.third = false
	l.set_seat(chair)
	T.ok(l.is_third(), "seated: seen from behind")
	l.set_seat(null)
	T.ok(not l.is_third() and not l.third, "standing up: first person again")
	l.third = true
	l.set_seat(chair)
	l.set_seat(null)
	T.ok(l.third, "a player who chose third person keeps it")
	l.third = false
	w.props.remove(chair.pid)
