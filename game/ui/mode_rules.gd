class_name ModeRules
extends RefCounted
## The one-line rule of every mode (data/mode_rules.json: one sentence each, for every id of Registry.MODES) and the order in which modes are
## offered. The rule card (Hud) shows the sentence when somebody joins and when a round starts.
const FILE := "res://data/mode_rules.json"
## The showcase modes first, behind "Play with others", in the host and the vote screens; every other mode follows in the order of Registry.MODES.
const FRONT := ["slipstream", "barricade", "racecircuit", "flood", "telephone"]
static var _rules := {}

static func _load() -> void:
	if not _rules.is_empty(): return
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if v is Dictionary: _rules = v

## The sentence for a mode, with the keys the player has bound. A mode that has none (a cart) falls back to its description.
static func line(id: String) -> String:
	_load()
	var t := str(_rules.get(id, ""))
	if t == "" and (Registry.MODES.has(id) or CartLibrary.is_cart_mode(id)): t = UIKit.mode_description(id)
	return YardPrompts.keys(t)

static func has_line(id: String) -> bool:
	_load()
	return str(_rules.get(id, "")) != ""

## The end-of-round vote offers these only (docs/finish/README.md, mode tiers, owner's yes 2026-12-23): the front row, then the second row. The other modes (Fort Wars, Heist Night,
## Flood, Relay Rally, Millrace, Robot League, cartridges) stay in Registry.MODES and in the host's list; a host may still pick them and they are the rematch of a round that is running.
const VOTE_FRONT := ["gungame", "brawl", "skystack", "prophunt", "barricade", "racecircuit"]
const VOTE_SECOND := ["koth", "laststand", "hideseek", "telephone", "timeloop", "lastzone", "slipstream", "racedownhill", "deadlands", "traitor"]

static func votable(id: String) -> bool: return id in VOTE_FRONT or id in VOTE_SECOND

## `ids` that the vote may offer, in random order: two front-row modes to every second-row one, so the first free slot is the front row twice in three and the
## second row once in three (the vote has room for one or two modes besides the rematch; the second row would never come up if the front row always went first).
static func vote_order(ids: Array) -> Array:
	var front := ids.filter(func(m: String) -> bool: return m in VOTE_FRONT)
	var second := ids.filter(func(m: String) -> bool: return m in VOTE_SECOND)
	front.shuffle(); second.shuffle()
	var out := []
	var turn := randi() % 3   # which place of the F F S pattern the vote starts at
	while not front.is_empty() or not second.is_empty():
		var want_second := (turn % 3) == 2
		if (want_second and not second.is_empty()) or front.is_empty(): out.append(second.pop_back())
		else: out.append(front.pop_back())
		turn += 1
	return out

## `ids` in random order but the front row first (the vote offers the showcase modes before the rest).
static func shuffled(ids: Array) -> Array:
	var front := ids.filter(func(m: String) -> bool: return m in FRONT)
	var rest := ids.filter(func(m: String) -> bool: return not m in FRONT)
	front.shuffle(); rest.shuffle()
	return front + rest

## `ids` with the front row first (in FRONT order), then the rest in their own order.
static func ordered(ids: Array) -> Array:
	var out := []
	for f: String in FRONT: if f in ids: out.append(f)
	for m in ids: if not m in out: out.append(m)
	return out
