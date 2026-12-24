extends Node
## Balance runs on the abstract match model (modes/z_sim.gd). docs/BARRICADE.md tests 6 to 8.
## ./zt.sh sim 26501 z_barricade_sim --mode=sandbox --case=roles|survive|comps
var failures := 0
const ROLES := ["builder", "gunner", "medic", "engineer", "guard", "scout"]

func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _batch(roles: Array, n: int, waves := 10) -> Dictionary:
	var wins := 0; var ended := {}; var per_role := {}; var team_means: Array = []
	for i in n:
		var r := ZSim.new(roles, 1000 + i * 7, waves).play()
		if r.won: wins += 1
		else: ended[r.wave] = ended.get(r.wave, 0) + 1
		var sum := 0.0
		for v in r.contrib: sum += v
		team_means.append(sum / roles.size())
		for role: String in r.income:
			for v in r.income[role]: per_role.get_or_add(role, []).append(v)
	return {"wins": wins, "n": n, "ended": ended, "per_role": per_role, "team_mean": team_means}

func _ready() -> void:
	var case := str(Config.args.get("case", "roles"))
	var n := int(Config.args.get("matches", 20))
	match case:
		"roles":
			var b := _batch(["gunner", "builder", "medic", "guard"], n)
			var b2 := _batch(["engineer", "scout", "gunner", "builder"], n)
			var b3 := _batch(["medic", "guard", "scout", "engineer"], n)
			var all := {}
			for bb in [b, b2, b3]:
				for role: String in bb.per_role: all.get_or_add(role, []).append_array(bb.per_role[role])
			var grand := 0.0; var cnt := 0
			for role: String in all: for v in all[role]: grand += v; cnt += 1
			grand /= cnt
			for role: String in ROLES:
				var arr: Array = all[role]; var m := 0.0
				for v in arr: m += v
				m /= arr.size()
				_check(absf(m / grand - 1.0) <= 0.2, "%s mean income %d is %.0f%% of the team mean %d" % [role, m, m / grand * 100.0, grand])
		"survive":
			var four := _batch(["gunner", "builder", "medic", "guard"], n)
			var solo := _batch(["gunner"], n)
			var sixteen := _batch(ROLES + ROLES + ["gunner", "builder", "medic", "guard"], n)
			var four2 := _batch(["engineer", "scout", "gunner", "guard"], n)
			print("[test] four bots: ", four.wins, "/", n, " ended on ", four.ended, " | solo ", solo.wins, " ended ", solo.ended, " | sixteen ", sixteen.wins, " ended ", sixteen.ended)
			_check(four.wins >= n * 0.4 and four.wins <= n * 0.8, "four mixed bots win %d of %d (40-80%%)" % [four.wins, n])
			_check(four2.wins >= n * 0.4 and four2.wins <= n * 0.8, "another four-bot mix wins %d of %d" % [four2.wins, n])
			_check(solo.wins >= n * 0.3 and solo.wins <= n * 0.7, "a solo bot wins %d of %d (30-70%%)" % [solo.wins, n])
			_check(sixteen.wins >= n * 0.4 and sixteen.wins <= n * 0.8, "sixteen bots win %d of %d (40-80%%)" % [sixteen.wins, n])
		"comps":
			for role: String in ROLES:
				var b := _batch([role, role, role, role], n)
				var reach := 0
				for i in n:
					var r := ZSim.new([role, role, role, role], 5000 + i * 11, 10).play()
					if r.won or r.wave >= 6: reach += 1
				_check(reach >= n * 0.5, "four %ss reach wave 6 in %d of %d matches (wins %d)" % [role, reach, n, b.wins])
	print("[test] ", "PASS" if failures == 0 else "FAIL", " sim ", case)
	get_tree().quit(0 if failures == 0 else 1)
