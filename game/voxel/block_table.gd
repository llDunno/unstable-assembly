class_name BlockTable
extends RefCounted
## Flat per-block lookup tables built once from Registry. Read by the world, the item handler and the mesher
## (which runs on worker threads, so everything here is immutable after build()).

enum {AIR, OPAQUE, CUTOUT, BLEND}
enum {COL_NONE, COL_SOLID, COL_PICK}  ## PICK: no collision for bodies, a ray-only shape so players can aim at it (ladders)

const TOP := 0
const SIDE := 1
const BOTTOM := 2
const MAX_IDS := 65536   ## block ids are 16 bit

static var kind := PackedByteArray()        ## id -> AIR / OPAQUE / CUTOUT (leaves) / BLEND (glass, ice)
static var tile := PackedInt32Array()       ## id * 3 + TOP/SIDE/BOTTOM -> texture array layer
static var occ := PackedByteArray()         ## id -> 1 for blocks that hide faces behind them and cast ambient occlusion
static var glow := PackedFloat32Array()     ## id -> emission strength, 0 for normal blocks
static var protected_ := PackedByteArray()  ## id -> 1 for blocks no player or explosion may remove (bedrock, cores)
static var hidden := PackedByteArray()      ## id -> 1 for blocks that are not placeable by players
static var solid := PackedByteArray()       ## id -> 1 for blocks that stop bodies; 0 for air, water, ladders. Ask this, never `id != 0`
static var coll := PackedByteArray()        ## id -> COL_NONE / COL_SOLID / COL_PICK: what the chunk collision builds for it
static var fluid := PackedByteArray()       ## id -> 1 for water
static var mat := PackedByteArray()         ## id -> material id (Materials), "mat" in blocks.json
static var grip := PackedFloat32Array()     ## id -> walking traction 0.1-1 from the material's friction
static var count := 0
static var tnt := 0
static var _built := false

static func build() -> void:
	if _built: return
	var names := BlockAtlas.tile_names()
	var n := Registry.blocks.size()
	count = n
	Materials.ensure()
	kind.resize(MAX_IDS); tile.resize(MAX_IDS * 3); glow.resize(MAX_IDS); protected_.resize(MAX_IDS); hidden.resize(MAX_IDS)
	occ.resize(MAX_IDS); solid.resize(MAX_IDS); coll.resize(MAX_IDS); fluid.resize(MAX_IDS); mat.resize(MAX_IDS); grip.resize(MAX_IDS)
	kind.fill(AIR); grip.fill(1.0)
	for id in range(1, n):
		var b: Dictionary = Registry.blocks[id]
		var tiles := BlockAtlas.tiles_of(b)
		for k in 3: tile[id * 3 + k] = maxi(0, names.find(tiles[k]))
		if b.get("cutout", false): kind[id] = CUTOUT
		elif float(b.alpha) < 0.99: kind[id] = BLEND
		else: kind[id] = OPAQUE
		solid[id] = 1 if b.get("solid", true) else 0
		coll[id] = COL_SOLID if solid[id] == 1 else (COL_PICK if b.get("pick", false) else COL_NONE)
		fluid[id] = 1 if b.get("fluid", false) else 0
		mat[id] = maxi(0, Materials.id_of(str(b.mat)))
		grip[id] = Materials.grip(mat[id]) if solid[id] == 1 else 1.0   # nobody stands on water or a ladder
		occ[id] = 1 if solid[id] == 1 and (kind[id] == OPAQUE or kind[id] == CUTOUT) else 0
		glow[id] = 1.0 if b.light else 0.0
		hidden[id] = 1 if b.hidden else 0
		protected_[id] = 1 if (b.key == "bedrock" or str(b.key).begins_with("core_")) else 0
	tnt = Registry.block_id("tnt")
	_built = true

static func valid(id: int) -> bool: return id >= 0 and id < count
