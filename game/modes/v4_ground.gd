class_name V4Ground
extends RefCounted
## Last Zone, variant "The Ground Leaves" (idea 137): instead of gas, the ground outside the zone is removed column by column. The server
## keeps a list of the columns of the map, looks at a slice of it every physics step, queues the ones beyond the zone edge and
## removes queued columns (top to bedrock) until the time budget of the step is spent, so one step never costs more than BUDGET_MAX_US plus one
## column and the edit traffic is bounded by the same budget. Players on a removed column fall into the void (PMsg.VOID_Y) and are out.
## Clients only receive the block edits (the voxel world replicates them) and one sound/dust message about twice a second.
const BUDGET_US := 1400      ## microseconds of block writes per physics step
const BUDGET_MAX_US := 2400  ## the budget grows to this while many columns wait (a ring that is closing fast)
const SLOW_US := 5000
const SCAN := 360            ## columns tested against the edge per step
const NOTE_GAP := 0.5        ## seconds between two crumble messages

var world: World
var cols := PackedInt32Array()      ## x | z << 16 of every column that is still inside the zone
var pending := PackedInt32Array()   ## columns beyond the edge, waiting to go, oldest first (a queue: `_head` is the next one, so nothing waits forever)
var _head := 0
var removed := 0                    ## columns removed so far
var cells := 0                      ## blocks removed so far
var steps := 0
var peak_us := 0
var slow := 0                       ## steps that took more than SLOW_US (a tall column on a busy PC)
var total_us := 0
var active := true                  ## false once the round is over: the island stays as it is for the end screen
var _scan := 0
var log_order := false              ## tests: remember the order in which columns went
var order := PackedInt32Array()
var _note := 0.0
var _last := Vector3.ZERO

func _init(w: World) -> void:
	world = w
	var v := w.voxels
	var s: Vector3i = v.size
	for z in s.z:
		for x in s.x:
			cols.append(x | (z << 16))

## y of the highest block of the column, -1 when it is empty.
func _top(x: int, z: int) -> int:
	var v := world.voxels
	for y in range(v.size.y - 1, -1, -1):
		if v.get_block(Vector3i(x, y, z)) != 0: return y
	return -1

func queued() -> int: return pending.size() - _head
func next_queued() -> int: return pending[_head] if _head < pending.size() else -1
func columns_left() -> int: return cols.size() + queued()

## One physics step: tests a slice of the columns against the circle (centre, radius) and removes what is queued.
func step(dt: float, centre: Vector2, radius: float) -> void:
	if not active: return
	var t0 := Time.get_ticks_usec()
	steps += 1
	var n := cols.size()
	if n > 0:
		var r2 := radius * radius
		var end := mini(_scan + SCAN, n)
		var gone: Array[int] = []
		for k in range(_scan, end):
			var c := cols[k]
			var dx := float(c & 0xffff) + 0.5 - centre.x
			var dz := float(c >> 16) + 0.5 - centre.y
			if dx * dx + dz * dz > r2: gone.append(k)
		# remove the found slots from the end so that the indices stay valid
		for j in range(gone.size() - 1, -1, -1):
			pending.append(cols[gone[j]])
			cols[gone[j]] = cols[cols.size() - 1]
			cols.resize(cols.size() - 1)
		_scan = end - gone.size()
		if _scan >= cols.size(): _scan = 0
	var spent := Time.get_ticks_usec() - t0
	var budget := mini(BUDGET_MAX_US, BUDGET_US + queued())
	while _head < pending.size() and spent < budget:
		var c := pending[_head]
		_head += 1
		_drop(c & 0xffff, c >> 16)
		spent = Time.get_ticks_usec() - t0
	if _head > 4096 and _head * 2 > pending.size():   # drop what is done, now and then
		pending = pending.slice(_head); _head = 0
	_note += dt
	if _note >= NOTE_GAP and removed > 0 and _last != Vector3.ZERO:
		_note = 0.0
		Net.broadcast(V4Msg.GROUND, [world.session, "crumble", _last, queued(), removed], Proto.CH_CTRL)
	var us := Time.get_ticks_usec() - t0
	total_us += us
	peak_us = maxi(peak_us, us)
	if us > SLOW_US: slow += 1

func _drop(x: int, z: int) -> void:
	var v := world.voxels
	var top := _top(x, z)
	for y in range(top, -1, -1):
		if v.set_block(Vector3i(x, y, z), 0, 0): cells += 1
	removed += 1
	if log_order: order.append(x | (z << 16))
	_last = Vector3(x + 0.5, maxi(top, 0) + 1.0, z + 0.5)

func average_us() -> float: return float(total_us) / maxf(1.0, float(steps))

## The round is over: no more columns go. Clients are told so (the end screen, tests).
func stop() -> void:
	if not active: return
	active = false
	Net.broadcast(V4Msg.GROUND, [world.session, "end", _last, queued(), removed], Proto.CH_CTRL)
