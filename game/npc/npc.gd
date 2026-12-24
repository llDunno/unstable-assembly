class_name Npc
extends Node3D
## OWNER N. One server-side npc. Combat hurts it with take_damage(), as with drones. The NpcManager moves it; modes read
## nid, kind, hp, meta, damage_by (peer -> total damage dealt) and connect to NpcManager signals.
enum S {IDLE, WALK, RUN, WINDUP, ATTACK, STAGGER, BREAK}
var nid := 0
var born_ms := 0                ## Time.get_ticks_msec() when it was spawned (a fresh one rises from the ground in the views that see it)
var kind := "walker"
var hp := 100.0
var max_hp := 100.0
var last_hit_head := false
var meta := {}      ## scratch space for modes
var damage_by := {} ## peer -> damage dealt to this npc (for pay and credit)
# configuration (NpcManager.spawn opts)
var speed := 2.0
var damage := 10
var breaks := false
var idle := false
var to_point := false
var point := Vector3.ZERO
var radius := 0.35
var height := 1.75
var reach := 1.5
var data := {}
# simulation, server only
var pos := Vector3.ZERO
var yaw := 0.0
var state := S.IDLE
var cell := Vector3i(-1, -1, -1)
var next := -1
var kvel := Vector3.ZERO
var lift := 0.0
var t := 0.0
var cool := 0.0
var target := 0
var block_cell := Vector3i(-1, -1, -1)
var prop_target: Prop
var stuck := 0
var stuck_t := 0.0
var last_pos := Vector3.ZERO
var wander_t := 0.0
var side := 0.0
var side_t := 0.0
var off := Vector2.ZERO
var near_props: Array = []
var near_t := 0.0
var scan_t := 0.0
var alive := true
var slot := 0         ## index in the manager list (this tick)
var fkey := ""        ## which path field this npc follows (NpcManager)
var sent := PackedInt32Array([-1, -1, -1, -1, -1])
var hist := PackedVector3Array()   ## where it was at the last NpcManager.HIST_N samples (a ring, slots as NpcManager._ht): shots are judged where the shooter saw it

func take_damage(amount: float, by := 0) -> void:
	if not alive or amount <= 0.0: return
	var mgr := get_parent() as NpcManager
	if mgr != null: mgr.damage_npc(self, amount, by)

## Shove (metres per second).
func knock(v: Vector3) -> void:
	var resist := 1.0 / maxf(1.0, max_hp / 80.0)
	kvel += Vector3(v.x, minf(v.y, 3.0), v.z) * resist
