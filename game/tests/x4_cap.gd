extends Node
## A hostile server cannot make a client keep unlimited fetched items or looks of made-up players.
##   ./gd run -- --no-ui --no-save --test=res://tests/x4_cap.gd
const C := preload("res://tests/x2_util.gd")
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	var store: ItemStore = Game.share.store
	var first := ""
	for i in ItemStore.MAX_CACHED + 60:
		var r := ItemCodec.from_variant(WardrobeItem.sanitize(C.sample_item("Cap %d" % i, "head_top", 0.5 + float(i % 100) * 0.003 + float(i / 100) * 0.0004)))
		if i == 0: first = r.id
		if not r.ok and i < 3: print("[test] reason ", r.reason)
		if r.ok: store.cache_item(r)
	_check(store.cache.size() <= ItemStore.MAX_CACHED, "the cache holds at most %d items (%d)" % [ItemStore.MAX_CACHED, store.cache.size()])
	_check(not store.cache.has(first), "the oldest one was dropped")
	var o := Outfit.default_for(1)
	var n0 := WardrobeHub.looks.size()
	for peer in WardrobeHub.MAX_LOOKS + 100: WardrobeHub._cl_outfit([100000 + peer, o.to_bytes()])
	_check(WardrobeHub.looks.size() <= WardrobeHub.MAX_LOOKS, "looks of made-up players stop at %d (%d)" % [WardrobeHub.MAX_LOOKS, WardrobeHub.looks.size()])
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x4_cap")
	get_tree().quit(1 if _fails else 0)
