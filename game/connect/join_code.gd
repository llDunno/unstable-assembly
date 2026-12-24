class_name JoinCode
extends RefCounted
## Join codes: an IPv4 address and a port (48 bits) as 10 Crockford base32 characters, written XXXXX-XXXXX.
const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

## "192.168.1.20", 24565 -> "00AQK-GPA5P"-style code. Returns "" for an address that is not a plain IPv4.
static func encode(ip: String, port: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4 or port < 1 or port > 65535: return ""
	var v := port
	for i in 4:
		if not parts[i].is_valid_int(): return ""
		var o := int(parts[i])
		if o < 0 or o > 255: return ""
		v |= o << (16 + 8 * (3 - i))
	var s := ""
	for i in 10: s = ALPHABET[(v >> (5 * i)) & 31] + s
	return s.substr(0, 5) + "-" + s.substr(5)

## Returns {ip, port}, or {} when the text is not a valid code. Accepts lower case, spaces, dashes, and the
## usual look-alikes (O is 0, I and L are 1).
static func decode(text: String) -> Dictionary:
	var s := text.to_upper().replace("-", "").replace(" ", "").replace("O", "0").replace("I", "1").replace("L", "1")
	if s.length() != 10: return {}
	var v := 0
	for c in s:
		var d := ALPHABET.find(c)
		if d < 0: return {}
		v = (v << 5) | d
	if v >> 48 != 0: return {}
	var port := v & 0xFFFF
	if port == 0: return {}
	return {"ip": "%d.%d.%d.%d" % [(v >> 40) & 255, (v >> 32) & 255, (v >> 24) & 255, (v >> 16) & 255], "port": port}

## Turns what a player typed (join code, "ip", "ip:port" or "host:port") into {host, port}, or {} if unusable.
static func parse_target(text: String, default_port := 24565) -> Dictionary:
	var t := text.strip_edges().replace(" :", ":").replace(": ", ":")
	if t.is_empty(): return {}
	if not t.contains(".") and not t.contains(":"):
		var c := decode(t)
		if not c.is_empty(): return {"host": c.ip, "port": c.port}     # otherwise a plain host name such as localhost
	var host := t
	var port := default_port
	var i := t.rfind(":")
	if i >= 0:
		if not t.substr(i + 1).is_valid_int(): return {}
		port = int(t.substr(i + 1)); host = t.substr(0, i)
	if host.is_empty() or port < 1 or port > 65535: return {}
	for ch in host:
		if not (ch.is_valid_identifier() or ch in ".-0123456789"): return {}
	if host.replace(".", "").is_valid_int():                            # only digits and dots: it has to be a real IPv4
		var parts := host.split(".")
		if parts.size() != 4: return {}
		for part in parts: if not part.is_valid_int() or int(part) > 255: return {}
	return {"host": host, "port": port}

## "" when `text` can be used as a join code or an address; otherwise one plain sentence on what is wrong and what a good one looks like
## (the join screen shows it before anything is dialled, ui/join_error.gd uses it too).
static func explain_bad(text: String) -> String:
	var t := text.strip_edges()
	if t.is_empty(): return "Type a join code (like K7Q-M4D) or an address (like 192.168.1.20:24565)."
	if not RelayProto.parse_join(t).is_empty(): return ""
	if "://" in t or "/" in t: return "Leave out the web prefix and any slashes: type only the address and port, like 203.0.113.5:24565."
	var s := t.to_upper().replace("-", "").replace(" ", "")
	var plain := true
	for c in s: if not (c in "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"): plain = false
	if plain and t.to_lower() != "localhost":   # no dot, no colon: someone typed a code
		if s.length() == RelayProto.CODE_LEN:
			for c in s:
				if RelayProto.ALPHABET.find(c) < 0: return "\"%s\" cannot be in a join code. Codes like K7Q-M4D use no vowels and no 0, 1, O, I or L: check the one you were given." % c
		elif s.length() == 10:
			if decode(s).is_empty(): return "That 10-character code is not valid. Check each character (letters and digits, no I, L, O or U) and ask for it again if unsure."
			return ""
		else:
			return "A join code has 6 characters (like K7Q-M4D) or 10 (XXXXX-XXXXX); this one has %d. For a computer name, add the port: name:24565." % s.length()
	if not parse_target(t).is_empty(): return ""
	var i := t.rfind(":")
	if i >= 0 and not t.substr(i + 1).is_valid_int(): return "The port after the colon must be a number from 1 to 65535, like 192.168.1.20:24565."
	if i >= 0 and (int(t.substr(i + 1)) < 1 or int(t.substr(i + 1)) > 65535): return "The port must be between 1 and 65535."
	var host := t if i < 0 else t.substr(0, i)
	if host.replace(".", "").is_valid_int(): return "An address is four numbers from 0 to 255 separated by dots, like 192.168.1.20 (this one has %d)." % host.split(".").size()
	return "That is not a valid join code or address. Addresses use letters, digits, dots and dashes only, like 192.168.1.20:24565."
