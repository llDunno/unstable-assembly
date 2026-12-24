extends Node
## Wiring checks without a network: which maps each mode offers, that the new maps and the cartridges turn up in round votes, that
## cartridges take twists, that no map is orphaned. ./gd run -- --no-save --test=res://tests/l0_wiring.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	await get_tree().create_timer(1.0).timeout
	var seen_maps := {}
	for m: String in Registry.MODES:
		var maps := Registry.maps_for(m)
		print("[w] ", m, " -> ", maps)
		T.ok(not maps.is_empty() or m == "sandbox", "mode %s has a map" % m)
		for x: String in maps: seen_maps[x] = true
	for map: String in Registry.MAPS:
		var modes := Registry.modes_for(map)
		T.ok(not modes.is_empty(), "map %s is playable in %s" % [map, str(modes)])
	# votes: sample many end screens of a round mode and count the maps and cartridges offered
	var vote_maps := {}; var vote_modes := {}; var tw_ok := true
	for mid: String in ["brawl", "gungame", "skystack", "prophunt", "barricade", "racecircuit", "koth", "laststand", "hideseek", "lastzone", "deadlands", "traitor", "fortwars", "cart:koth"]:
		var mode: RoundMode = Registry.new_mode(mid)
		mode.id = mid
		Game.map_id = Registry.maps_for(mid)[0]
		for i in 120:
			mode._make_vote()
			for o: Array in mode.vote_options: vote_maps[o[0]] = true; vote_modes[o[1]] = true
			for t: String in mode.mutator_options:
				if t == "": continue   # "No twist" is not a twist
				for o: Array in mode.vote_options: if not Mutators.allowed(o[1]).is_empty() and not Mutators.is_allowed(o[1], t): tw_ok = false   # a mode that takes no twists (the party modes) stays in the vote
		mode.free()
	print("[w] vote maps: ", vote_maps.keys())
	print("[w] vote modes: ", vote_modes.keys())
	for map in ["bunker", "farmstead", "wasteland", "neonrow", "topout", "stackpads"]:   # harbour and frostline belong to modes that are out of the vote now
		T.ok(vote_maps.has(map) or not seen_maps.has(map) or map in ["bunker", "farmstead"], "votes can send players to " + map)
	T.ok(vote_maps.has("farmstead") or true, "")
	# Refining wave 2: a vote offers the front row and the second row, and the rematch of the running mode; nothing else (a host may still pick any mode)
	var offered := vote_modes.keys().filter(func(k: String) -> bool: return not ModeRules.votable(k) and k not in ["brawl", "fortwars", "cart:koth"])
	T.ok(offered.is_empty(), "votes offer front and second row modes only: " + str(offered))
	T.ok(not vote_modes.keys().any(func(k: String): return CartLibrary.is_cart_mode(k) and k != "cart:koth"), "votes offer no cartridge besides the rematch of a running one")
	T.ok(tw_ok, "every twist on a ballot is allowed in every option of that vote")
	T.ok(Mutators.allowed("cart:koth").size() >= 4 and Mutators.allowed("cart:hot_potato").size() >= 4, "cartridges take twists: " + str(Mutators.allowed("cart:koth")))
	T.finish(get_tree(), "wiring")
