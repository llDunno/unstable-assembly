class_name Gadget
extends RefCounted
## Server state of one gadget prop (and, for chips, the running script).
enum {S_EMPTY, S_RUN, S_ERROR, S_STOPPED}
var pid := 0
var kind := ""
var owner := 0
var owner_name := ""
var author_uid := ""         ## who uploaded the running code; decides whether it is trusted
var author_name := ""        ## its name as the server knew it at the upload: the frame of a script panel says "by <this>" (never owner_name: with shared props someone else can upload to your chip)
var ins := {}
var outs := {}
var in_ports: Array = []     ## [[name, type]] (chips: from the header)
var out_ports: Array = []
var cfg := {}
var pending := {}            ## input names that changed since they were dispatched
var in_depth := 0
var out_depth := 0
var out_dirty := false
var vis_dirty := false
var vis_next := 0.0
var scratch := {}            ## per-kind runtime values (press timers, door position, ...)
# chip
var code := ""
var state := S_EMPTY
var err := ""
var vm: BLVm
var inputs_t: BLTable
var outputs_t: BLTable
var state_t: BLTable
var timers: Array = []       ## {name, at, interval, repeat, fn}
var rules := {}              ## hook name -> BLFunc
var console: Array[String] = []
var console_new: Array[String] = []
var event_prints := 0
var busy := false
var queued: Array = []        ## [fn, args, depth] of events that came while the chip was busy; part of the VM roots, so only changed in place
var ui_roots: Array = []      ## the panel tables and callbacks of this chip (ScriptUiHub.roots): part of the VM roots, only changed in place
var trusted := false
var ai_authored := false       ## the running code was uploaded through AI access: it only gets the game API when the server allows it
var pending_approval := false  ## loaded from a save made elsewhere: stopped until the host or an admin approves it
var ops_last := 0
var ops_total := 0
var mem_entries := 0
var alloc_acc := 0
var started := 0.0
var stats_dirty := false
var cost_us := 0               ## microseconds spent running events; the tick watchdog reads and clears it

func in_type(name: String) -> String:
	for p in in_ports: if p[0] == name: return p[1]
	return ""

func out_type(name: String) -> String:
	for p in out_ports: if p[0] == name: return p[1]
	return ""

func state_name() -> String:
	return ["empty", "running", "error", "stopped"][state]
