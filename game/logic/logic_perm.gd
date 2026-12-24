class_name LogicPerm
extends RefCounted
## Script permission tiers and limits. server.cfg [server]:
##   script_trust = "none" | "admins" | "all"   (default "admins"; the listen host is an admin)
##   script_unlimited = false   trusted chips get no instruction budget at all (admins accept the risk of a stalled server)
##   script_ops_event, script_time_us, script_ops_second, script_chips, script_wires, script_code_bytes   limits for ordinary players
##   script_trusted_scale = 10   trusted chips get this multiple of those limits
##   script_ui = "all" | "trusted" | "off"   who may draw panels (docs/plans/SCRIPT_UI.md): every chip, only trusted chips, or nobody
##   script_ui_hud, script_ui_windows, script_ui_world, script_ui_hud_parts = true | false   one switch per kind of panel (hud_parts: game.hud_part and game.hud_label)
##   script_ui_bytes = bytes a second one owner may send; script_ui_panels, script_ui_elements = panels per chip and elements per panel of an ordinary chip
## A trusted player's chips get the `game` API and larger limits. Players added with /trust count in
## "admins" mode; "none" trusts nobody at all. Trust belongs to PlayerInfo.uid, never to a name (names can be faked).
const FILE := "user://logic_trust.json"
var mode := "admins"
var unlimited := false
var names := {}     ## uid -> name when trusted
var ops_event := 20000
var time_us := 1000
var ops_second := 200000
var chips := 8
var wires := 60
var code_bytes := 16384
var scale := 10
var script_ui := "all"
var script_ui_hud := true
var script_ui_windows := true
var script_ui_world := true
var script_ui_hud_parts := true
var ui_bytes := 0       ## 0 = the default of the tier
var ui_panels := 0      ## 0 = the default of the tier (ordinary chips; trusted chips get four times as many)
var ui_elements := 0

func load_config() -> void:
	mode = str(Config.sv("script_trust", "admins")).to_lower()
	if mode not in ["none", "admins", "all"]: mode = "admins"
	unlimited = bool(Config.sv("script_unlimited", false))
	ops_event = clampi(int(Config.sv("script_ops_event", ops_event)), 100, 5000000)
	time_us = clampi(int(Config.sv("script_time_us", time_us)), 100, 100000)
	ops_second = clampi(int(Config.sv("script_ops_second", ops_second)), 1000, 100000000)
	chips = clampi(int(Config.sv("script_chips", chips)), 1, 500)
	wires = clampi(int(Config.sv("script_wires", wires)), 1, 2000)
	code_bytes = clampi(int(Config.sv("script_code_bytes", code_bytes)), 256, 262144)
	scale = clampi(int(Config.sv("script_trusted_scale", scale)), 1, 1000)
	script_ui = str(Config.sv("script_ui", "all")).to_lower()
	if script_ui not in ["all", "trusted", "off"]: script_ui = "all"
	script_ui_hud = bool(Config.sv("script_ui_hud", true))
	script_ui_windows = bool(Config.sv("script_ui_windows", true))
	script_ui_world = bool(Config.sv("script_ui_world", true))
	script_ui_hud_parts = bool(Config.sv("script_ui_hud_parts", true))
	ui_bytes = clampi(int(Config.sv("script_ui_bytes", 0)), 0, 10000000)
	ui_panels = clampi(int(Config.sv("script_ui_panels", 0)), 0, 64)
	ui_elements = clampi(int(Config.sv("script_ui_elements", 0)), 0, 64)
	names.clear()
	if FileAccess.file_exists(FILE):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if v is Dictionary: for id in v: names[str(id)] = str(v[id])

func _save() -> void:
	if Config.args.has("no-save"): return
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(names))

func is_admin(p: PlayerInfo) -> bool:
	return p != null and (p.admin or (p.id == 1 and not Net.is_dedicated()))

## p is the online player with this uid, or null.
func is_trusted(uid: String, p: PlayerInfo) -> bool:
	match mode:
		"all": return true
		"none": return false
	if p != null and not p.bound: return false   # the address was not verified: it could be a relayed login
	return (p != null and is_admin(p)) or (uid != "" and names.has(uid))

## False for a player whose address was not verified: stored trust is for verified identities only.
func trust(p: PlayerInfo) -> bool:
	if not p.bound or p.uid == "": return false
	names[p.uid] = p.name; _save()
	return true
## By the name it was trusted under, or by uid. Returns how many entries went.
func untrust(who: String) -> int:
	var gone := names.keys().filter(func(id): return id == who or str(names[id]).to_lower() == who.to_lower())
	for id in gone: names.erase(id)
	_save()
	return gone.size()

## Does a chip get the `ui` table at all? With "trusted" an ordinary chip has the table but every call says why it does nothing (checked per call,
## so a change of trust takes effect at once).
func script_ui_on() -> bool: return script_ui != "off"


## The limits of the script panels (docs/plans/SCRIPT_UI.md section 5): panels, elements, text, rows, bytes a second, shows and clicks.
func ui_limits(trusted: bool) -> Dictionary:
	var u := {"ui_panels": 2, "ui_elements": 12, "ui_text": 80, "ui_panel_bytes": 2048, "ui_rows": 12, "ui_row_len": 40, "ui_overlays": 8,
		"ui_bps": 2048, "ui_burst": 8192, "ui_shows": 6, "ui_clicks": 5}
	if trusted:
		u = {"ui_panels": 8, "ui_elements": 32, "ui_text": 200, "ui_panel_bytes": 8192, "ui_rows": 50, "ui_row_len": 80, "ui_overlays": 1000,
			"ui_bps": 16384, "ui_burst": 65536, "ui_shows": 20, "ui_clicks": 20}
	if ui_bytes > 0:
		u["ui_bps"] = ui_bytes; u["ui_burst"] = ui_bytes * 4
	if ui_panels > 0: u["ui_panels"] = ui_panels if not trusted else maxi(int(u.ui_panels), ui_panels * 4)
	if ui_elements > 0: u["ui_elements"] = ui_elements if not trusted else maxi(int(u.ui_elements), ui_elements * 4)
	if trusted and unlimited: u["ui_panels"] = 64; u["ui_elements"] = 64
	return u

## Limits for a chip. ops 0 / time 0 = none.
func limits(trusted: bool) -> Dictionary:
	if not trusted:
		return {"ops": ops_event, "time_us": time_us, "depth": 40, "entries": 4000, "str_len": 8192, "str_event": 65536, "objs": 2000,
			"ops_second": ops_second, "chips": chips, "wires": wires, "code": code_bytes, "blocks_per_s": 10, "block_range": 12.0}
	if unlimited:
		return {"ops": 0, "time_us": 2000000, "depth": 80, "entries": 0, "str_len": 0, "str_event": 0, "objs": 0,
			"ops_second": 0, "chips": 1000, "wires": 4000, "code": 262144, "blocks_per_s": 100000, "block_range": 1.0e9}
	return {"ops": ops_event * scale, "time_us": time_us * scale, "depth": 80, "entries": 4000 * scale, "str_len": 8192 * scale,
		"str_event": 65536 * scale, "objs": 2000 * scale, "ops_second": ops_second * scale, "chips": chips * 4, "wires": wires * 4,
		"code": code_bytes * 4, "blocks_per_s": 1000, "block_range": 1.0e9}
