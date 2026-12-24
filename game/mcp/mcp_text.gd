class_name McpText
extends RefCounted
## Text that other people wrote (names, signs, screens, chip code and console lines) must reach the AI only inside
## {"untrusted_text": "..."} so it can be told apart from instructions. Nothing here is ever put into a tool description.
const MAX := 400

static func clean(s: String, max_len := MAX) -> String:
	var out := ""
	for c in s:
		var u := c.unicode_at(0)
		if u == 10 or u == 9 or u >= 32 and u != 127 and not (u >= 0x200b and u <= 0x200f) and not (u >= 0x202a and u <= 0x202e) and not (u >= 0x2066 and u <= 0x2069): out += c
	if out.length() > max_len: out = out.substr(0, max_len) + "... (cut)"
	return out

static func untrusted(s: String, max_len := MAX) -> Dictionary:
	return {"untrusted_text": clean(s, max_len)}

## A player as the AI may see them: "you", an opted-in name wrapped as untrusted text, or "Player N".
static func player(p: PlayerInfo, share_names: bool) -> Variant:
	if p == null: return "nobody"
	if p.id == Net.my_id(): return "you"
	if share_names: return untrusted(p.name, 40)
	var ids := Game.players.keys()
	ids.sort()
	return "Player %d" % (ids.find(p.id) + 1)
