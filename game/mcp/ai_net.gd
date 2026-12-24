class_name AiNet
extends RefCounted
## Team L4 "AI access": network message ids 450-459 and shared limits. See docs/MCP.md.
const STATE := 450     ## C->S [on, areas]       this player's AI access switch and ticked areas (bit mask, see AREAS)
const POLICY := 451    ## S->C [mode, allowed, trusted_scripts, reason]   what the server allows this player
const ACT := 452       ## C->S [call, op, part, parts, bytes]   an AI-flagged request: JSON in parts of <= 3000 bytes
const RESULT := 453    ## S->C [call, part, parts, bytes]       JSON answer to ACT or UNDO, in parts
const MARKS := 454     ## S->C [peers, objects]  players with AI access on, and the props AI calls created or changed
const UNDO := 455      ## C->S [call, steps]     revert the AI session (steps 0 = all)
const PART := 3000
const MAX_REQUEST := 300000
const AREAS := ["chips", "build", "gm", "modeler"]   ## bit i of the mask = AREAS[i]
const CALLS_PER_SECOND := 10.0
const CALLS_PER_MINUTE := 300
const MAX_RESULT := 65536

static func mask_of(areas: Dictionary) -> int:
	var m := 0
	for i in AREAS.size(): if areas.get(AREAS[i], false): m |= 1 << i
	return m

static func has_area(mask: int, area: String) -> bool:
	var i := AREAS.find(area)
	return area == "read" or (i >= 0 and (mask & (1 << i)) != 0)

## Cut a JSON-able value into message parts.
static func parts_of(v: Variant) -> Array:
	var bytes := JSON.stringify(v).to_utf8_buffer()
	var out: Array = []
	var n := maxi(1, ceili(float(bytes.size()) / PART))
	for i in n: out.append(bytes.slice(i * PART, (i + 1) * PART))
	return out
