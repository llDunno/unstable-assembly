class_name BLFunc
extends RefCounted
## BlockLua function value: a compiled closure or a native.
class Code extends RefCounted:
	var body: Callable
	var nslots := 3
	var nparams := 0
	var pslots := PackedInt32Array()
	var pboxed: Array = []
	var vararg := false
	var name := "?"
	var line := 0
var proto: Code = null
var ups: Array = []
var native: Callable
var is_native := false
var name := ""
var mark := 0
