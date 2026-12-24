extends Node
## Thrown props hurt (DEPTH.md item 210, the host rule thrown_damage): a barrel that hits a player at 14 m/s takes hit points off, a slow
## one does not, nor does one the player threw themselves, nor any prop while the rule is off.
## ./gd run -- --host --map=void --port=27218 --no-ui --no-save --test=res://tests/t_thrown.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "t_thrown"))
	Config.args["sandbox_damage"] = true   # the sandbox lets players hurt each other only when the host says so
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	await _wait(0.6)
	Config.set_rule("thrown_damage", "on")
	T.ok(Config.rule("thrown_damage") == true, "the rule is on")
	var fast := await _throw(14.0, 0)
	T.ok(fast > 0 and fast <= PropMatter.THROWN_CAP, "a barrel at 14 m/s hurts (%d hit points)" % fast)
	var slow := await _throw(4.0, 0)
	T.ok(slow == 0, "a barrel at 4 m/s does not (%d)" % slow)
	var own := await _throw(14.0, 1)
	T.ok(own == 0, "a player is not hurt by the prop they threw themselves (%d)" % own)
	var vehicle := await _throw(14.0, 0, "vehicle_car_sedan")
	T.ok(vehicle == 0, "vehicles keep their own rules (%d)" % vehicle)
	Config.set_rule("thrown_damage", "off")
	var off := await _throw(14.0, 0)
	T.ok(off == 0, "with the rule off nothing hurts (%d)" % off)
	Config.reset_rule("thrown_damage")
	T.ok(Config.rule("thrown_damage") == false, "the sandbox default is harmless")
	T.finish(get_tree(), "t_thrown")

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

## Fires a prop at the player from 6 m away and returns the hit points that went.
func _throw(speed: float, by: int, def_id := "proto_barrel_a") -> int:
	me.health = 100; me.alive = true
	var l := w.players.local
	l.global_position = Vector3(0, 0.05, 0); l.velocity = Vector3.ZERO   # the host's own body decides where its proxy stands
	w.players.server_player(1).set_proxy_enabled(true)
	await _wait(0.8)
	var b := w.props.spawn(def_id, Transform3D(Basis(), Vector3(6, 0.9, 0)), 0)
	b.last_toucher = by
	b.impact_grace = 0.0
	b.linear_velocity = Vector3(-speed, 0.2, 0)
	await _wait(1.0)
	var lost := 100 - me.health
	w.props.remove(b.pid)
	return lost
