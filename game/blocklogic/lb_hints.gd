class_name LbHints
extends RefCounted
## The crosshair prompt for signal blocks ("E  Flip  Switch, on"): UsePrompt asks this when the aimed thing is a block and UseVerbs has no verb for it. Client only, read-only.
static func verb(world: World, hit: Dictionary) -> Dictionary:
	if hit.get("kind", "") != "block" or float(hit.get("dist", 99.0)) > 7.0: return {}
	var id := world.voxels.get_block(hit.get("cell", Vector3i.ZERO))
	var k := LbDefs.kind(id)
	if k == 0: return {}
	var on := "on" if LbDefs.is_on(id) else "off"
	var face: String = LbDefs.FACE_NAMES[LbDefs.facing(id)]
	match k:
		LbDefs.SWITCH: return _v("Flip", "Switch, %s" % on)
		LbDefs.WIRE: return _v("Read", "Signal wire, %s" % on)
		LbDefs.LAMP: return _v("Read", "Signal lamp, %s" % on)
		LbDefs.DELAY: return _v("Set the time", "Delay, points %s (crouch + E turns it)" % face)
	return _v("Turn", "%s, points %s" % [LbDefs.NAMES[k], face])

static func _v(label: String, noun: String) -> Dictionary:
	return {"label": label, "noun": noun, "key": "use", "extra": [], "hold": false}
