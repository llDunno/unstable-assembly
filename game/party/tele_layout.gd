class_name TeleLayout
extends RefCounted
## Team V5, Build Telephone: where everything stands on Whisper Hall. Eight build plots of 16 x 16 blocks in two rows (a colour each), the stage in the
## middle where the finished chains are shown, and the audience line in front of it.
const PLOT := 16
const FLOOR_Y := 4
const HEIGHT := 18          ## blocks above the floor a build may use
const MAX_PLOTS := 8
const COLORS := ["red", "orange", "yellow", "green", "blue", "purple", "neon_cyan", "neon_pink"]
const COLOR_NAMES := ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Cyan", "Pink"]
const STAGE_CENTER := Vector2(64.0, 64.0)

## Minimum corner of plot i (the first cell of the build area, at y = FLOOR_Y + 1).
static func plot_min(i: int) -> Vector3i: return Vector3i(8 + (i % 4) * 28, FLOOR_Y + 1, 10 if i < 4 else 102)
static func plot_max(i: int) -> Vector3i: return plot_min(i) + Vector3i(PLOT - 1, HEIGHT - 1, PLOT - 1)
static func plot_center(i: int) -> Vector3:
	var m := plot_min(i)
	return Vector3(float(m.x) + PLOT * 0.5, float(FLOOR_Y + 1), float(m.z) + PLOT * 0.5)
static func in_plot(i: int, p: Vector3) -> bool:
	var a := plot_min(i); var b := plot_max(i)
	return p.x >= a.x and p.x < b.x + 1 and p.y >= a.y - 0.5 and p.y < b.y + 1 and p.z >= a.z and p.z < b.z + 1
static func cell_in_plot(i: int, c: Vector3i) -> bool:
	var a := plot_min(i); var b := plot_max(i)
	return c.x >= a.x and c.x <= b.x and c.y >= a.y and c.y <= b.y and c.z >= a.z and c.z <= b.z

## The builder stands at the back of the plot, looking over it.
static func home_xf(i: int) -> Transform3D:
	var c := plot_center(i)
	var back := Vector3(c.x, c.y, c.z + (-6.0 if i >= 4 else 6.0))
	return MapUtil.face(back, c)

## Where somebody stands to look at plot i from outside.
static func view_xf(i: int) -> Transform3D:
	var c := plot_center(i)
	var spot := Vector3(c.x, c.y, c.z + (-15.0 if i >= 4 else 15.0))
	return MapUtil.face(spot, c + Vector3(0, 3, 0))

static func stage_min() -> Vector3i: return Vector3i(int(STAGE_CENTER.x) - PLOT / 2, FLOOR_Y + 1, int(STAGE_CENTER.y) - PLOT / 2)
static func stage_max() -> Vector3i: return stage_min() + Vector3i(PLOT - 1, HEIGHT - 1, PLOT - 1)
static func stage_origin() -> Vector3: return Vector3(STAGE_CENTER.x, float(FLOOR_Y + 1), STAGE_CENTER.y)

## A place in the audience line (k-th), looking at the stage.
static func audience_xf(k: int) -> Transform3D:
	var x := 64.0 + (float(k % 8) - 3.5) * 2.2
	var z := 40.0 - float(k / 8) * 2.5
	return MapUtil.face(Vector3(x, float(FLOOR_Y + 1), z), Vector3(64, 8, 64))
