class_name VehicleCam
extends RefCounted
## The driver's camera yaw (docs/POLISH.md item 62). The camera is the player's own view and the mouse turns it; a car that bends away leaves it
## looking at the verge. When the mouse has been still for HOLD seconds and the car is moving, the view eases round to the car's heading: the
## speed of the ease grows with the angle (an exponential approach, so it has no corner at the start or the end) and is capped, and while the
## car crawls or the driver looks about nothing happens. Nothing here moves the camera by itself while the driver is turning it, and
## Comfort's reduced motion halves the follow. LocalController calls step() every rendered frame while the driver sits in seat 0.
const HOLD := 0.9          ## seconds of a still mouse before the camera follows
const RATE := 2.6          ## 1/s: how fast the angle to the car closes
const MAX_TURN := 2.2      ## rad/s cap of the follow
const ACCEL := 4.0         ## rad/s^2: how fast the follow speeds up and slows down, so it never starts or stops with a jolt
const MIN_SPEED := 2.0     ## m/s: slower than this the camera stays where it is
const MAX_DT := 0.05
const EPS := 0.0004        ## radians: a change of the yaw below this was made by step() itself

var _idle := 0.0
var _mine := NAN           ## the yaw step() returned last
var _omega := 0.0          ## rad/s the camera turns by itself

## `yaw`: the camera's yaw now; `car_yaw`: heading of the seat; `speed`: signed m/s along the car. Returns the new camera yaw.
func step(yaw: float, car_yaw: float, speed: float, dt_frame: float) -> float:
	var dt := minf(dt_frame, MAX_DT)   # a hitch of the frame must not become a jump of the view
	if is_nan(_mine) or absf(wrapf(yaw - _mine, -PI, PI)) > EPS: _idle = 0.0; _omega = 0.0   # the driver moved the mouse (or the view was set from outside)
	else: _idle += dt
	var want := 0.0
	var gap := wrapf(car_yaw - yaw, -PI, PI)
	if _idle >= HOLD and absf(speed) >= MIN_SPEED:
		want = clampf(gap * RATE, -MAX_TURN, MAX_TURN) * (0.5 if Comfort.reduced_motion() else 1.0)
	_omega = move_toward(_omega, want, ACCEL * dt)
	var d := _omega * dt
	if absf(d) > absf(gap) and signf(d) == signf(gap): d = gap; _omega = 0.0   # arrived: do not swing past the car
	var out := wrapf(yaw + d, -PI, PI)
	_mine = out
	return out

func reset() -> void: _idle = 0.0; _mine = NAN; _omega = 0.0
