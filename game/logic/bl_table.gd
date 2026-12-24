class_name BLTable
extends RefCounted
## BlockLua table: array part for keys 1..n, hash part for the rest. Integral float keys are stored as ints.
var arr: Array = []
var hash: Dictionary = {}
var meta: BLTable = null
var mark := 0
var ctl: BLCtl = null

func get_v(k: Variant) -> Variant:
	match typeof(k):
		TYPE_STRING: return hash.get(k)
		TYPE_FLOAT:
			if k >= -9.0e15 and k <= 9.0e15:
				var i := int(k)
				if float(i) == k:
					if i >= 1 and i <= arr.size(): return arr[i - 1]
					return hash.get(i)
			return hash.get(k)
		TYPE_NIL: return null
	return hash.get(k)

## Returns false when the key is not allowed (nil or NaN).
func set_v(k: Variant, v: Variant) -> bool:
	match typeof(k):
		TYPE_STRING:
			if v == null: hash.erase(k)
			else:
				var n := hash.size()
				hash[k] = v
				if hash.size() != n and ctl: ctl.add_entry()
			return true
		TYPE_FLOAT:
			if is_nan(k): return false
			if k >= -9.0e15 and k <= 9.0e15:
				var i := int(k)
				if float(i) == k:
					_set_int(i, v); return true
			if v == null: hash.erase(k)
			else:
				var n := hash.size()
				hash[k] = v
				if hash.size() != n and ctl: ctl.add_entry()
			return true
		TYPE_NIL: return false
	if v == null: hash.erase(k)
	else:
		var n := hash.size()
		hash[k] = v
		if hash.size() != n and ctl: ctl.add_entry()
	return true

func _set_int(i: int, v: Variant) -> void:
	var n := arr.size()
	if i >= 1 and i <= n:
		arr[i - 1] = v
		if v == null and i == n:
			while not arr.is_empty() and arr[arr.size() - 1] == null: arr.pop_back()
	elif i == n + 1:
		if v == null: hash.erase(i); return
		arr.append(v)
		if ctl: ctl.add_entry()
		if not hash.is_empty():
			hash.erase(i)
			while hash.has(arr.size() + 1):
				var j := arr.size() + 1
				arr.append(hash[j]); hash.erase(j)
	else:
		if v == null: hash.erase(i)
		else:
			var m := hash.size()
			hash[i] = v
			if hash.size() != m and ctl: ctl.add_entry()

func length() -> int: return arr.size()

func entry_count() -> int: return arr.size() + hash.size()

## Keys in iteration order (array part first). Keys come back as floats for numbers.
func keys() -> Array:
	var out: Array = []
	for i in arr.size():
		if arr[i] != null: out.append(float(i + 1))
	for k in hash.keys():
		out.append(float(k) if typeof(k) == TYPE_INT else k)
	return out

func clear_all() -> void:
	arr = []; hash = {}; meta = null
