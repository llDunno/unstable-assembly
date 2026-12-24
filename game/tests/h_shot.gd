extends Node
## H screenshots: the clip menu, the editor (several cameras), a rendered frame. Run through ./gd shot (invisible desktop):
##   ./gd shot 150 -- --host --map=meadow --port=26120 --test=res://tests/h_shot.gd --out=h
var scene: HScene
var _out := "h"

func _ready() -> void:
	_out = str(Config.args.get("out", "h"))
	scene = HScene.new(); add_child(scene)
	scene.finished.connect(_go)
	get_tree().create_timer(140.0).timeout.connect(func() -> void: print("[test] FAIL timeout"); get_tree().quit(1))

func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../shot_%s_%s.png" % [_out, name])
	print("[h] shot ", name)

func _go() -> void:
	var hub := ReplayHub.instance
	if hub == null: print("[test] FAIL no hub"); get_tree().quit(1); return
	await get_tree().create_timer(5.0).timeout            # the toast and the highlight capture
	await _shot("live")
	hub.save_clip(20.0)
	await get_tree().create_timer(2.0).timeout
	hub.open_clips()
	await get_tree().create_timer(0.6).timeout
	await _shot("menu")
	var menu: ClipMenu = hub._menu
	var list := ClipStore.list()
	if list.is_empty(): print("[test] FAIL no clip saved"); get_tree().quit(1); return
	menu._edit(str(list[0].id))
	await get_tree().create_timer(5.0).timeout
	var ed: ClipEditor = menu._editor
	await _shot("editor")
	ed.spec.camera = "orbit"; ed.spec.orbit.center = [scene.tower.x, scene.tower.y + 1.0, scene.tower.z]
	ed._camera_ui(); ed._changed()
	ed._t = ed.timeline.t_in + 4.0; ed.preview.seek(ed._t)
	await get_tree().create_timer(2.0).timeout
	await _shot("editor_orbit")
	print("[test] PASS shots")
	get_tree().quit(0)
