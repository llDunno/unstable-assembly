extends Node
## Review (N0): the host screen with the biggest form (Millrace on Frontier, a huge world, mode options) keeps Back and Start hosting on a 1280x720 screen:
## the form scrolls, the buttons do not. Before the fix the Start button sat below the window.
## ./gd run -- --host --map=void --port=33190 --no-ui --no-save --test=res://tests/n0_host_fit.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	get_tree().create_timer(30.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "n0_host_fit"))
	await get_tree().process_frame
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 600)]:
		var sv := SubViewport.new()
		sv.size = size
		add_child(sv)
		var h := HostDialog.new()
		sv.add_child(h)
		h.visible = true
		h._map.selected = h._maps.find("frontier"); h._fill_modes()
		h._mode.selected = h._modes.find("millrace"); h._describe()
		h._size.selected = WorldSize.ORDER.size() - 1; h._fill_size()
		for i in 6: await get_tree().process_frame
		var go := _find(h, "Start hosting")
		var back := _find(h, "Back")
		T.ok(go != null and back != null, "%s: both buttons exist" % [size])
		if go and back:
			var r := Rect2(Vector2.ZERO, Vector2(size))
			T.ok(r.encloses(go.get_global_rect()) and r.encloses(back.get_global_rect()), "%s: Start hosting %s and Back %s are on screen" % [size, go.get_global_rect(), back.get_global_rect()])
		T.ok(h._scroll.get_v_scroll_bar().max_value > h._scroll.size.y or h._form.get_combined_minimum_size().y <= h._scroll.size.y + 1.0, "%s: the form scrolls when it does not fit" % [size])
		sv.queue_free()
	T.finish(get_tree(), "n0_host_fit")

func _find(n: Node, text: String) -> Button:
	if n is Button and (n as Button).text == text: return n
	for c in n.get_children():
		var r := _find(c, text)
		if r: return r
	return null
