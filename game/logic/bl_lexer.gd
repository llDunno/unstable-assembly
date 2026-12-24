class_name BLLexer
extends RefCounted
## BlockLua tokenizer. Output is three parallel arrays. Keywords and symbols have kind SYM and their text as value.
const EOF := 0
const NAME := 1
const NUM := 2
const STR := 3
const SYM := 4
const KEYWORDS := {"and": 1, "break": 1, "do": 1, "else": 1, "elseif": 1, "end": 1, "false": 1, "for": 1, "function": 1, "if": 1,
	"in": 1, "local": 1, "nil": 1, "not": 1, "or": 1, "repeat": 1, "return": 1, "then": 1, "true": 1, "until": 1, "while": 1}
const SINGLES := "+-*/%^#<>=(){}[];:,."
var kinds := PackedInt32Array()
var vals: Array = []
var lines := PackedInt32Array()
var error := ""

func _add(kind: int, v: Variant, line: int) -> void:
	kinds.append(kind); vals.append(v); lines.append(line)

func _fail(line: int, msg: String) -> bool:
	error = "line %d: %s" % [line, msg]
	return false

static func _is_alpha(c: int) -> bool: return (c >= 97 and c <= 122) or (c >= 65 and c <= 90) or c == 95
static func _is_digit(c: int) -> bool: return c >= 48 and c <= 57
static func _is_hex(c: int) -> bool: return _is_digit(c) or (c >= 97 and c <= 102) or (c >= 65 and c <= 70)

## Level of a long bracket starting at i ('[' then '='* then '['), or -1.
static func _long_level(s: String, i: int) -> int:
	var j := i + 1
	var lvl := 0
	while j < s.length() and s.unicode_at(j) == 61: lvl += 1; j += 1
	return lvl if j < s.length() and s.unicode_at(j) == 91 else -1

## Reads a long bracket; returns [text, next index, lines consumed] or [] when unterminated.
static func _read_long(s: String, i: int, lvl: int) -> Array:
	var start := i + lvl + 2
	var close := "]" + "=".repeat(lvl) + "]"
	var e := s.find(close, start)
	if e < 0: return []
	var text := s.substr(start, e - start)
	var nl := text.count("\n")
	if text.begins_with("\r\n"): text = text.substr(2)
	elif text.begins_with("\n"): text = text.substr(1)
	return [text, e + close.length(), nl]

func tokenize(src: String) -> bool:
	var n := src.length()
	var i := 0
	var line := 1
	while i < n:
		var c := src.unicode_at(i)
		if c == 10: line += 1; i += 1; continue
		if c == 32 or c == 9 or c == 13: i += 1; continue
		if c == 45 and i + 1 < n and src.unicode_at(i + 1) == 45:
			i += 2
			if i < n and src.unicode_at(i) == 91:
				var lvl := _long_level(src, i)
				if lvl >= 0:
					var r := _read_long(src, i, lvl)
					if r.is_empty(): return _fail(line, "unfinished long comment")
					line += r[2]; i = r[1]; continue
			while i < n and src.unicode_at(i) != 10: i += 1
			continue
		if _is_alpha(c):
			var j := i + 1
			while j < n and (_is_alpha(src.unicode_at(j)) or _is_digit(src.unicode_at(j))): j += 1
			var w := src.substr(i, j - i)
			_add(SYM if KEYWORDS.has(w) else NAME, w, line)
			i = j; continue
		if _is_digit(c) or (c == 46 and i + 1 < n and _is_digit(src.unicode_at(i + 1))):
			var j := i
			var num := 0.0
			if c == 48 and i + 1 < n and (src.unicode_at(i + 1) == 120 or src.unicode_at(i + 1) == 88):
				j = i + 2
				var st := j
				while j < n and _is_hex(src.unicode_at(j)): num = num * 16.0 + float(("0x" + src[j]).hex_to_int()); j += 1
				if j == st: return _fail(line, "malformed number near '%s'" % src.substr(i, 2))
			else:
				while j < n and _is_digit(src.unicode_at(j)): j += 1
				if j < n and src.unicode_at(j) == 46:
					j += 1
					while j < n and _is_digit(src.unicode_at(j)): j += 1
				if j < n and (src.unicode_at(j) == 101 or src.unicode_at(j) == 69):
					var k := j + 1
					if k < n and (src.unicode_at(k) == 43 or src.unicode_at(k) == 45): k += 1
					if k < n and _is_digit(src.unicode_at(k)):
						while k < n and _is_digit(src.unicode_at(k)): k += 1
						j = k
					else: return _fail(line, "malformed number near '%s'" % src.substr(i, k - i + 1))
				num = src.substr(i, j - i).to_float()
			if j < n and (_is_alpha(src.unicode_at(j)) or src.unicode_at(j) == 46 and j + 1 < n and _is_digit(src.unicode_at(j + 1))):
				return _fail(line, "malformed number near '%s'" % src.substr(i, j - i + 1))
			_add(NUM, num, line); i = j; continue
		if c == 34 or c == 39:
			var r := _read_string(src, i, c, line)
			if r.is_empty(): return false
			_add(STR, r[0], line); i = r[1]; line += r[2]; continue
		if c == 91:
			var lvl := _long_level(src, i)
			if lvl >= 0:
				var r := _read_long(src, i, lvl)
				if r.is_empty(): return _fail(line, "unfinished long string")
				_add(STR, r[0], line); line += r[2]; i = r[1]; continue
		if src.substr(i, 3) == "...": _add(SYM, "...", line); i += 3; continue
		var two := src.substr(i, 2)
		if two == "==" or two == "~=" or two == "<=" or two == ">=" or two == "..":
			_add(SYM, two, line); i += 2; continue
		if SINGLES.contains(char(c)): _add(SYM, char(c), line); i += 1; continue
		return _fail(line, "unexpected symbol near '%s'" % char(c))
	_add(EOF, "<eof>", line)
	return true

## Returns [text, next index, newlines] or [] after setting error.
func _read_string(s: String, i: int, q: int, line: int) -> Array:
	var n := s.length()
	var j := i + 1
	var out := ""
	var nl := 0
	while true:
		if j >= n:
			_fail(line, "unfinished string"); return []
		var c := s.unicode_at(j)
		if c == q: j += 1; break
		if c == 10:
			_fail(line, "unfinished string"); return []
		if c == 92:
			j += 1
			if j >= n: _fail(line, "unfinished string"); return []
			var e := s[j]
			match e:
				"n": out += "\n"
				"t": out += "\t"
				"r": out += "\r"
				"a": out += char(7)
				"b": out += char(8)
				"f": out += char(12)
				"v": out += char(11)
				"\\": out += "\\"
				"\"": out += "\""
				"'": out += "'"
				"\n": out += "\n"; nl += 1
				"x":
					if j + 2 < n and _is_hex(s.unicode_at(j + 1)) and _is_hex(s.unicode_at(j + 2)):
						out += char(("0x" + s.substr(j + 1, 2)).hex_to_int()); j += 2
					else: _fail(line, "invalid escape sequence '\\x'"); return []
				_:
					if _is_digit(e.unicode_at(0)):
						var k := j
						var v := 0
						while k < n and k < j + 3 and _is_digit(s.unicode_at(k)): v = v * 10 + s.unicode_at(k) - 48; k += 1
						if v > 255: _fail(line, "escape sequence too large"); return []
						out += char(v); j = k - 1
					else: _fail(line, "invalid escape sequence '\\%s'" % e); return []
			j += 1
		else:
			out += s[j]; j += 1
	return [out, j, nl]
