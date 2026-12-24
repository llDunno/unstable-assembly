class_name ForgeResult
extends RefCounted
## Outcome of evaluating a recipe: the solid, per-feature errors, timings and a content hash.
var solid: ForgeSolid                 ## null when the recipe produced nothing
var errors := {}                      ## feature id -> message (the feature was skipped, the last good shape stays)
var timings := {}                     ## feature id -> milliseconds (0 when cached)
var sketches := {}                    ## feature id -> {sk, frame, profiles, status}
var var_values := {}
var var_errors := {}
var paints: Array = []                ## [{ref, c}] resolved against the final shape
var tags: Array = []                  ## [{ref, kind}] part tags (forge_parts.gd), resolved when the model is baked
var mat := 2
var base := 0
var total_ms := 0.0
var cached := 0
var computed := 0
var truncated := false                ## stopped early because the rebuild budget ran out
var recipe_hash := ""
var tri_count := 0

func ok() -> bool: return solid != null and solid.is_valid() and not solid.is_empty()

func summary() -> String:
	return "%d tris, %d errors, %d computed / %d cached, %.0f ms" % [tri_count, errors.size(), computed, cached, total_ms]

## Per-patch colour ids: 0 = the material's colour, 1..16 = ForgeSchema.PALETTE. Base colour first, then paint dabs in order.
func patch_ids(patches: Dictionary) -> PackedByteArray:
	var n: int = patches.get("count", 0)
	var ids := PackedByteArray(); ids.resize(n)
	ids.fill(base)
	for d in paints:
		var idx := ForgeEval.resolve_patch(patches, d.ref, solid)
		if idx >= 0: ids[idx] = clampi(int(d.c), 0, 16)
	return ids

static func ids_to_colors(ids: PackedByteArray, material: int) -> PackedColorArray:
	var cols := PackedColorArray(); cols.resize(ids.size())
	var m: Color = ForgeSchema.MATERIALS[clampi(material, 0, ForgeSchema.MATERIALS.size() - 1)].color
	## Vertex colours are linear in Godot, the palette is written as sRGB.
	for i in ids.size(): cols[i] = (ForgeSchema.PALETTE[ids[i] - 1] if ids[i] > 0 else m).srgb_to_linear()
	return cols
