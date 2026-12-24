extends Node
## The Blueprint box draws no empty surface: a selection whose props are gone (a contraption another player or the physics wrecked) used to
## open a line surface with no vertex every frame ("No vertices were added", 177 lines in an int_soak on Town).
##   ./gd run -- --host --map=town --port=34524 --no-save --test=res://tests/p2y_blueprint.gd      (needs a window-less listen host with the interface)
var fails := 0

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void: print("[p2y-bp] FAIL timeout"); get_tree().quit(1))
	while Game.world == null or Game.world.share == null or Game.world.share.client == null or Game.world.share.client.handler == null: await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var w: World = Game.world
	var sc: BuildShareClient = w.share.client
	var h: BlueprintHandler = sc.handler
	h._build_lines()
	var p := w.props.spawn("kitchen_crate", Transform3D(Basis(), Game.me().position + Vector3(0, 2, -3)), 1)
	sc.selected[p.pid] = true
	h._refresh_lines(Vector3i(-1, -1, -1))
	var mesh := (h._lines.mesh as ImmediateMesh)
	check(mesh.get_surface_count() == 1, "a selected prop that exists is drawn (%d surface)" % mesh.get_surface_count())
	var pid := p.pid
	w.props.remove(pid)
	await get_tree().process_frame
	sc.selected[pid] = true   # the selection still names it
	h._refresh_lines(Vector3i(-1, -1, -1))
	check(mesh.get_surface_count() == 0, "a selection of props that are gone draws nothing (%d surfaces)" % mesh.get_surface_count())
	print("[p2y-bp] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[p2y-bp] ", "ok   " if ok else "FAIL ", what)
