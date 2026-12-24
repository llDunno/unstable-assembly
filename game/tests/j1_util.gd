class_name J1Util
extends RefCounted
## J1 test helpers: the hat of the end-to-end test (a sketch, a revolve and a round) as an item in the Forge's recipe format.

## Hat profile (x = radius, y = height) revolved around y, rounded, with a painted top. `w` is a recipe variable.
static func hat_recipe(seg := 48, crown := 0.16) -> Dictionary:
	var sk := ForgeSketch.empty({"k": "xy", "off": 0.0})
	var pts := [Vector2(0.0, 0.0), Vector2(0.28, 0.0), Vector2(0.28, 0.02), Vector2(0.16, 0.02), Vector2(0.16, crown + 0.02), Vector2(0.0, crown + 0.02)]
	ForgeSketch.add_polygon(sk, pts)
	var r := ForgeRecipe.new_recipe()
	r.vars = {"w": "0.28"}
	var s := ForgeRecipe.add_feature(r, "sketch", sk)
	ForgeRecipe.add_feature(r, "revolve", {"sketch": s, "axis": "y", "angle": 360.0, "seg": seg})
	ForgeRecipe.add_feature(r, "round", {"r": "w/28", "seg": 6})
	ForgeRecipe.add_feature(r, "paint", {"face": {"n": [0, 1, 0], "c": [0, crown + 0.02, 0], "p": true}, "c": 1})
	return r

## The recipe as an item of the wardrobe (`fg` marks it as a Forge recipe).
static func item_of(recipe: Dictionary, item_name := "Test Hat", point := "head_top", roles := ["main", "trim"]) -> Dictionary:
	var rec := recipe.duplicate(true)
	rec["fg"] = 1
	return WardrobeItem.sanitize({"v": 1, "name": item_name, "point": point, "recipe": rec, "roles": roles, "wobble": 0, "based_on": ""})

static func hat_item(item_name := "Test Hat") -> Dictionary: return item_of(hat_recipe(), item_name)
