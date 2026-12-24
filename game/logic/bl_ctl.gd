class_name BLCtl
extends RefCounted
## BlockLua execution control shared by every compiled closure of one chip: op counter, limits, error state.
## The fast path of the interpreter is `ops += 1; if ops > limit: slow()`.
const STEP := 256
const BIG := 1 << 60
var ops := 0
var limit := BIG          ## next op count at which slow() runs
var op_max := 0           ## 0 = unlimited
var deadline_us := 0      ## absolute Time.get_ticks_usec(), 0 = none
var failed := false
var fatal := false        ## budget / memory errors cannot be caught by pcall
var err := ""
var err_value: Variant = null
var line := 0
var depth := 0
var depth_max := 40
var entries := 0          ## live table entries (from the last GC) plus entries added in this event
var entries_max := 0      ## 0 = unlimited
var live_entries := 0
var str_bytes := 0        ## bytes of strings created in this event
var str_max := 0
var objs := 0             ## tables and closures created in this event
var objs_max := 0
var str_len_max := 0      ## longest single string, 0 = unlimited

func begin_event(op_budget: int, time_us: int) -> void:
	ops = 0; op_max = op_budget; failed = false; fatal = false; err = ""; err_value = null; depth = 0
	deadline_us = Time.get_ticks_usec() + time_us if time_us > 0 else 0
	str_bytes = 0; objs = 0; entries = live_entries
	limit = STEP if op_budget <= 0 else mini(STEP, op_budget)

func fail(msg: String, is_fatal := false) -> void:
	if failed: return
	failed = true; fatal = is_fatal
	err = "line %d: %s" % [line, msg]
	err_value = err

func fail_at(ln: int, msg: String) -> void:
	line = ln; fail(msg)

## Called when ops passes `limit`, or a counter forced it by setting limit = 0. Returns false when execution must stop.
func slow() -> bool:
	if failed: return false
	if op_max > 0 and ops > op_max:
		fail("instruction budget exceeded (%d ops)" % op_max, true); return false
	if entries_max > 0 and entries > entries_max:
		fail("memory limit exceeded (%d table entries)" % entries_max, true); return false
	if str_max > 0 and str_bytes > str_max:
		fail("memory limit exceeded (string data)", true); return false
	if objs_max > 0 and objs > objs_max:
		fail("memory limit exceeded (too many tables or functions created)", true); return false
	if deadline_us > 0 and Time.get_ticks_usec() > deadline_us:
		fail("time limit exceeded", true); return false
	limit = ops + STEP
	if op_max > 0: limit = mini(limit, op_max)
	return true

func tick() -> bool:
	ops += 1
	return ops <= limit or slow()

func add_str(n: int) -> void:
	str_bytes += n
	if str_max > 0 and str_bytes > str_max: limit = 0

func add_entry() -> void:
	entries += 1
	if entries_max > 0 and entries > entries_max: limit = 0
