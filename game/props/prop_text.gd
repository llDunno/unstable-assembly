class_name PropText
extends Node
## Writing on things (docs/DEPTH.md item 242). A book, a menu, a plaque and a gravestone hold up to 120 characters. E opens a small
## panel with the text; whoever may modify the prop (owner, ownerless, admin, shared modes) can change it, everyone else reads. Plaques
## and gravestones also show their text on the prop for everybody; a book or menu shows it only in the panel. The host switches writing
## off with the rule `writing` (`/rule writing off`, server.cfg `[rules] writing="off"`): text already there stays readable.
## Which props write is data (`writing` in data/use.json: name words per kind, kinds "page", "front" and "top"). Part of the use layer
## (child "Text" of UseVerbs), message ids 532-534.
const VIEW := 532         ## S->C [pid, text, can write, limit, label]: open the panel
const SET := 533          ## C->S [pid, text]: the new text
const STATE := 534        ## S->C [pid, text]: the text of a prop changed (empty = none), also the late joiner's catch-up
const REACH := 5.0
const MAX_PER_SECOND := 3.0

var world: World
var texts := {}            ## pid -> text, server and clients
var panel: TextPanel       ## client
var _labels := {}          ## client: pid -> Label3D
var _buckets := {}

# --- data -------------------------------------------------------------------------------------------------------

static func _data() -> Dictionary: return UseData.data().get("writing", {})

## Characters a text may have.
static func limit() -> int: return int(_data().get("limit", 120))

## "page" (shown in the panel only), "front" or "top" (also drawn on the prop) for a writable definition, "" for anything else.
static func kind_of(def_id: String) -> String:
	var d := _data()
	var words := def_id.split("_")
	for s: String in d.get("skip", []): if s in words: return ""
	var kinds: Dictionary = d.get("kinds", {})
	for k: String in kinds:
		for w: String in kinds[k]: if w in words: return k
	return ""

static func label_of(def_id: String) -> String:
	return str(Registry.prop(def_id).get("name", "Note"))

# --- both sides -------------------------------------------------------------------------------------------------

func setup(w: World) -> void:
	world = w
	Net.on_server(SET, _sv_set, [Proto.I, Proto.S], 4.0)
	Net.on_client(VIEW, _cl_view)
	Net.on_client(STATE, _cl_state)
	w.props.prop_removed.connect(_on_removed)
	if not Net.is_dedicated():
		panel = TextPanel.new(); panel.world = w; panel.text = self; panel.name = "Panel"; add_child(panel)
		w.props.prop_added.connect(func(p: Prop): _draw(p.pid))
		if Game.services != null: Game.services.social.changed.connect(func() -> void: for pid: int in texts.keys(): _draw(pid))   # Block hides their signs, Unblock brings them back

func _on_removed(p: Prop) -> void:
	texts.erase(p.pid)
	var l: Variant = _labels.get(p.pid)
	if l != null and is_instance_valid(l): (l as Node).queue_free()
	_labels.erase(p.pid)

# --- server -----------------------------------------------------------------------------------------------------

## Server: E on a writable prop. Sends the text to the player, with the right to change it.
func open(p: PlayerInfo, prop: Prop) -> void:
	if not Net.is_server(): return
	var can := bool(Config.rule("writing")) and world.props.may_modify(p, prop) and world.mode.can_use_verb(p, "write", prop)
	Net.send(p.id, VIEW, [prop.pid, str(texts.get(prop.pid, "")), can, limit(), label_of(prop.def_id)])

func _sv_set(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or not p.ready: return
	var prop := world.props.get_prop(d[0])
	if prop == null or not world.matter.live(prop) or kind_of(prop.def_id) == "": return
	if not PropNet.take(_buckets, peer, MAX_PER_SECOND, MAX_PER_SECOND): return
	if world.players.eye(p).distance_to(prop.global_position) > REACH + prop.radius():
		world.ping.refuse(peer, "Too far away"); return
	if not bool(Config.rule("writing")):
		world.ping.refuse(peer, "Writing is switched off on this server"); return
	if not world.props.may_modify(p, prop) or not world.mode.can_use_verb(p, "write", prop):
		world.ping.refuse(peer, "Not yours to write on"); return
	set_text(prop.pid, IMsg.clean(str(d[1]), limit()))

## Server: the text of a prop (also for scripts and tests).
func set_text(pid: int, text: String) -> void:
	if text == "": texts.erase(pid)
	else: texts[pid] = text
	Net.broadcast(STATE, [pid, text, world.session])
	if not Net.is_dedicated(): _draw(pid)

func sync_to(peer: int) -> void:
	for pid: int in texts: Net.send(peer, STATE, [pid, texts[pid], world.session])

## The part of a save: the text of this prop, or "".
func prop_save(pid: int) -> String:
	return str(texts.get(pid, ""))

func prop_load(pid: int, text: String) -> void:
	if text != "": set_text(pid, IMsg.clean(text, limit()))

# --- clients ----------------------------------------------------------------------------------------------------

func _cl_view(d: Array) -> void:
	var vp := world.props.get_prop(int(d[0]))
	if vp != null and _owner_blocked(vp): return   # the panel of a blocked player's sign does not open
	if panel != null: panel.show_text(int(d[0]), str(d[1]), bool(d[2]), int(d[3]), str(d[4]))

func _cl_state(d: Array) -> void:
	if Net.is_server() or d.size() < 3 or d[2] != world.session: return
	var text := str(d[1])
	if text == "": texts.erase(int(d[0]))
	else: texts[int(d[0])] = text
	_draw(int(d[0]))

func _owner_blocked(prop: Prop) -> bool:
	if Game.services == null or prop.owner_peer == 0: return false
	var o: PlayerInfo = Game.players.get(prop.owner_peer)
	return o != null and Game.services.social.is_blocked(o.alias)

## Puts the text on the face of a plaque or gravestone (a Label3D child of the prop), or takes it off.
func _draw(pid: int) -> void:
	if Net.is_dedicated(): return
	var prop := world.props.get_prop(pid)
	var old: Variant = _labels.get(pid)
	var text: String = texts.get(pid, "")
	if prop != null and _owner_blocked(prop): text = ""   # a sign on a blocked player's prop is not drawn
	var kind := kind_of(prop.def_id) if prop != null else ""
	if prop == null or text == "" or kind not in ["front", "top"]:
		if old != null and is_instance_valid(old): (old as Node).queue_free()
		_labels.erase(pid)
		return
	var l: Label3D = old if old != null and is_instance_valid(old) else null
	if l == null:
		l = Label3D.new(); l.name = "Writing"
		l.shaded = false; l.double_sided = false; l.no_depth_test = false
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.modulate = Color(0.1, 0.1, 0.12); l.outline_modulate = Color(0.82, 0.82, 0.8, 0.9); l.outline_size = 4
		l.pixel_size = 0.004
		prop.add_child(l)
		_labels[pid] = l
	var s := prop.size
	var width := (s.x if kind == "front" else minf(s.x, s.z)) * 0.8
	l.width = width / l.pixel_size
	l.font_size = 30 if text.length() <= 50 else (24 if text.length() <= 90 else 20)
	l.text = text
	if kind == "front":
		l.position = Vector3(0.0, s.y * 0.08, s.z * 0.5 + 0.004)
		l.rotation = Vector3.ZERO
	else:
		l.position = Vector3(0.0, s.y * 0.5 + 0.004, 0.0)
		l.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
