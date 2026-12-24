class_name MapDef
extends RefCounted
## Base class for maps. generate() runs on the server only; build_decor() runs on both sides and must be
## deterministic. The world is VoxelWorld.SIZE blocks (128 x 48 x 128), 1 m per block, origin at a corner.
var id := ""
func title() -> String: return "Map"
func description() -> String: return ""
func cold() -> bool: return false              ## frozen climate: water beside ice or snow freezes again (SimIce)
func modes() -> Array: return ["sandbox"]       ## gamemode ids this map suits
func is_variant() -> bool: return false       ## a second light of another map (Vault Row by day): listed and offered as the vote's second map, never drawn at random for another mode
func generate(_v: VoxelWorld, _seed: int) -> void: pass
func build_decor(_parent: Node3D) -> void: pass ## static set dressing; collision from Registry.prop_shapes
func spawns(_team: int) -> Array: return [Transform3D(Basis(), Vector3(64, 20, 64))]  ## feet positions
func points(_tag: String) -> Array: return []   ## Vector3 list per tag, see docs/DESIGN.md
func initial_props() -> Array: return []        ## [{id: String, xf: Transform3D (body centre), frozen: bool, tag: String (optional)}]
## Server, once after the initial props exist and before the mode starts: wire gadgets, upload chip code, start guides.
## `tags` maps the optional "tag" of an initial prop to its prop id.
func populate(_world: World, _tags: Dictionary) -> void: pass
## Where the record board stands (feet position), or Vector3.INF for "in the middle of the spawns".
func board_spot() -> Vector3: return Vector3.INF
func surface_y(_x: float, _z: float) -> float: return 16.0   ## ground height at a world edge point; the distant terrain continues from it
## The mood of the map: `LightLook.of(look, {...})` (gfx/light_look.gd, docs/DESIGN.md "One light"). The look (clear_day, overcast, dusk, night, indoor) holds sun, sky, ambient,
## fog, shadow and exposure; the map adds only the sun's azimuth (`sun_deg`), clouds, mist, haze distance and its land (style, scatter, sea, far_y, hills, far_a, far_b, shore ...).
func sky() -> Dictionary: return LightLook.of("clear_day")

# --- large worlds (optional) -------------------------------------------------------------------------
var size := VoxelWorld.SIZE                      ## the world size in use, set by VoxelWorld
var seed_value := 0                              ## the world seed, set on both sides before the map is used
func large_ok() -> bool: return false            ## true when column() can produce any world size
func default_size() -> Vector3i: return VoxelWorld.SIZE
## Thread safe, pure function of its arguments: the 16 x 16 block column (cx, cz) as one 4096 byte array per chunk
## layer from the bottom (empty = air). Only used when large_ok().
func column(_cx: int, _cz: int, _size: Vector3i, _seed: int) -> Array: return []
## Ground height and colour of the distant terrain at a world position (any position, also outside the world).
func far_sample(x: float, z: float) -> Dictionary: return {"h": surface_y(x, z), "color": Color(0.3, 0.4, 0.2)}
func sea_level() -> float: return -1000.0        ## y of the water plane, or below -500 for none
## Cells below this height that are not solid count as water (`VoxelWorld.sea`: a cheap sea, nothing stored); 0 = none. Uses `size`.
func sea_cells() -> int: return 0
## Data layers for later systems (factories, bases): [{kind: String, pos: Vector3, radius: float, amount: int}] inside rect (x, z).
func deposits(_rect: Rect2) -> Array: return []
func sites(_rect: Rect2) -> Array: return []     ## [{kind: String, pos: Vector3, radius: float}] flat places good for bases

