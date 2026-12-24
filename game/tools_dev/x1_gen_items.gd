extends Node
## Dev tool (x1): validates the 74 starter items (box, triangle budget, counts) and writes wardrobe/items/starter.json.
## Run: ./gd run -- --no-ui --no-save --test=res://tools_dev/x1_gen_items.gd
func _ready() -> void:
	var items := X1ItemsDef.all()
	var seen := {}
	for it: Dictionary in items:
		assert(not seen.has(it["id"]), "duplicate id " + String(it["id"]))
		seen[it["id"]] = true
	var f := FileAccess.open("res://wardrobe/items/starter.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"items": items, "outfits": X1ItemsDef.outfits()}, "\t"))
	f.close()
	print("wrote ", items.size(), " items")
	get_tree().quit()
