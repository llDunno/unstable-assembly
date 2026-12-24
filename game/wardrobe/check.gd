class_name OutfitCheck
extends RefCounted
## Server-side check of an outfit received from a client. Nothing is refused as a whole: values are clamped and every piece that
## breaks a rule is replaced or dropped on its own, with one reason per piece (sent back to the wearer as OUTFIT_DENY).
const PATTERNS := 24

## Brings every plain field of a look into range (body, sliders, colours, movement, part ids, region colours, patterns), one reason per change.
static func clamp_fields(o: Outfit, why: Array[String]) -> void:
	o.body = clampi(o.body, 0, Wardrobe.BODY_NAMES.size() - 1)
	for i in o.sliders.size(): o.sliders[i] = clampi(o.sliders[i], 0, 15)
	for i in o.colours.size():
		var rr := Wardrobe.role_range(i)
		if o.colours[i] > rr.y or o.colours[i] < rr.x:
			why.append("%s colour is not in its row of the palette" % Wardrobe.ROLES[i].capitalize())
			o.colours[i] = clampi(o.colours[i], rr.x, rr.y)
	o.movement = clampi(o.movement, 0, Wardrobe.MOVES.size() - 1)
	for s in o.parts.size():
		var p: Dictionary = o.parts[s]
		if int(p.id) != 0 and int(p.id) not in WardrobeSource.part_ids(Wardrobe.SLOTS[s]):
			why.append("%s: that piece does not exist here" % Wardrobe.SLOTS[s].capitalize())
			p.id = 0
		for k in 3: p.c[k] = int(p.c[k]) if (int(p.c[k]) == 255 or (int(p.c[k]) >= 0 and int(p.c[k]) <= 63)) else 255
		if int(p.pat) >= PATTERNS: p.pat = 0

## What a client does with a look the server sent it: the plain fields are clamped and pieces on points that cannot be worn are dropped,
## so a dishonest server cannot make the drawing code fail. Made items stay (they may still be on their way); the builder skips unknown ones.
static func for_drawing(src: Outfit) -> Outfit:
	var o := src.copy()
	var why: Array[String] = []
	clamp_fields(o, why)
	var kept: Array[Outfit.Acc] = []
	for a in o.acc:
		if kept.size() >= Wardrobe.MAX_ACC: break
		if a.point >= 0 and a.point < Wardrobe.POINTS.size() and Wardrobe.wearable_point(Wardrobe.POINTS[a.point]): kept.append(a)
	o.acc = kept
	return o

## ctx: {max_acc, max_tris, custom: Callable(hex: String) -> String ("" = allowed, else the reason), team_boxes: bool}.
## Returns {outfit: Outfit, denials: Array[String]}; `outfit` is a fresh object and always valid to draw.
static func sanitize(src: Outfit, ctx: Dictionary) -> Dictionary:
	var o := src.copy()
	var why: Array[String] = []
	clamp_fields(o, why)
	var kept: Array[Outfit.Acc] = []
	var tris := 0
	var per_point := {}
	for a in o.acc:
		if kept.size() >= int(ctx.get("max_acc", Wardrobe.MAX_ACC)):
			why.append("Too many accessories: only %d are allowed" % int(ctx.get("max_acc", Wardrobe.MAX_ACC))); break
		if a.point < 0 or a.point >= Wardrobe.POINTS.size() or not Wardrobe.wearable_point(Wardrobe.POINTS[a.point]):
			why.append("A piece was on a point that cannot be worn on (hands hold tools)"); continue
		var point := Wardrobe.POINTS[a.point]
		var it: Dictionary
		var label := ""
		if a.is_custom():
			var hex := Wardrobe.hex(a.key)
			var reason := str((ctx.custom as Callable).call(hex)) if ctx.has("custom") else "custom items are not allowed here"
			if reason != "": why.append("A made item: %s" % reason); continue
			it = WardrobeStore.baked(hex)
			if it.is_empty(): why.append("A made item could not be built"); continue
			label = str(it.name)
		else:
			it = WardrobeSource.item(a.id)
			if it.is_empty(): why.append("A piece that does not exist was dropped"); continue
			label = str(it.name)
		if point not in WardrobeSource.points_for(it):
			why.append("%s cannot be worn on %s" % [label, Wardrobe.POINT_TITLES[point].to_lower()]); continue
		if int(per_point.get(point, 0)) >= Wardrobe.PER_POINT:
			why.append("%s: at most %d pieces on %s" % [label, Wardrobe.PER_POINT, Wardrobe.POINT_TITLES[point].to_lower()]); continue
		var t := int(it.tris)
		if tris + t > int(ctx.get("max_tris", Wardrobe.PLAYER_TRIS)):
			why.append("%s: over the triangle budget of %d" % [label, int(ctx.get("max_tris", Wardrobe.PLAYER_TRIS))]); continue
		tris += t
		per_point[point] = int(per_point.get(point, 0)) + 1
		kept.append(a)
	o.acc = kept
	return {"outfit": o, "denials": why}

## Triangles an outfit's accessories cost (unknown items count nothing).
static func triangles(o: Outfit) -> int:
	var n := 0
	for a in o.acc:
		var it := WardrobeSource.resolve(a)
		n += int(it.get("tris", 0))
	return n
