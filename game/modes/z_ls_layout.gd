class_name ZLsLayout
extends RefCounted
## The screen layout of the Last Stand price tags, as pure functions (tests/nx_minor.gd drives them without a world). A tag is one box on the screen (word, gun picture and ring together).
## It is lifted by exactly what is needed to clear what is in its way, so while the camera turns the lift grows and shrinks smoothly (a tag at the edge of a HUD panel stays at that edge);
## it only changes side (up or down) when the other side is clearly nearer.

const PAD := 4.0              ## px kept free round a block
const SIDE_MARGIN := 40.0     ## px: the side a tag chose last is kept unless the other is this much nearer
const EASE_TIME := 0.15       ## s: the lift in the world follows its target in about this time

## `items`: [{id, box: Rect2 (the whole tag at lift 0, screen px), reach: float (the most px it may be lifted either way)}], nearest first. `blocks`: rectangles that stay free (HUD panels, the
## banner and hotbar bands, the power switch diamond). `sides`: id -> -1 / 1, the last choice (updated). Returns id -> lift in px (up is positive) and, nearest first, takes each placed tag as a block.
static func solve(items: Array, blocks: Array[Rect2], sides: Dictionary) -> Dictionary:
	var out := {}
	var placed: Array[Rect2] = blocks.duplicate()
	for it: Dictionary in items:
		var box: Rect2 = it.box
		var lift := pick(box, placed, float(it.reach), int(sides.get(it.id, 0)))
		if absf(lift) > 0.5: sides[it.id] = 1 if lift > 0.0 else -1
		out[it.id] = lift
		placed.append(Rect2(box.position - Vector2(0, lift), box.size))
	return out

## The lift (px, up positive) of `box` with the least movement that leaves it clear of every block; `side` is the last side (0: none). Clamped to `reach`.
static func pick(box: Rect2, blocks: Array[Rect2], reach: float, side: int) -> float:
	var bad: Array = []   # forbidden open intervals [lo, hi] of the lift
	for b: Rect2 in blocks:
		var g := b.grow(PAD)
		if g.end.x <= box.position.x or g.position.x >= box.end.x: continue   # not above or below it
		bad.append([box.position.y - g.end.y, box.end.y - g.position.y])
	if bad.is_empty(): return 0.0
	bad.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var merged: Array = []
	for iv: Array in bad:
		if not merged.is_empty() and float(iv[0]) < float(merged[-1][1]): merged[-1][1] = maxf(float(merged[-1][1]), float(iv[1]))
		else: merged.append([float(iv[0]), float(iv[1])])
	var inside := false
	for iv: Array in merged: if iv[0] < 0.0 and 0.0 < iv[1]: inside = true
	if not inside: return 0.0
	var up := 0.0; var down := 0.0   # the nearest free lift above and below zero (the merged interval round zero)
	for iv: Array in merged: if iv[0] < 0.0 and 0.0 < iv[1]: up = float(iv[1]); down = float(iv[0])
	var go_up := up <= -down
	if side > 0: go_up = -down + SIDE_MARGIN >= up
	elif side < 0: go_up = up + SIDE_MARGIN < -down
	return clampf(up if go_up else down, -reach, reach)
