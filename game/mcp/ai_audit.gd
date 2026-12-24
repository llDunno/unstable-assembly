class_name AiAudit
extends RefCounted
## Every AI call is appended to user://ai_log/<date>.jsonl: time, tool, a digest of the arguments (never the arguments
## themselves, which may be a whole chip script), whether it worked and how long it took. The log is never offered
## to the AI: no tool and no resource reads it.
const DIR := "user://ai_log"
var last: Array[Dictionary] = []   ## the most recent entries, for the settings page

func write(tool: String, args: Dictionary, ok: bool, ms: int, note: String) -> void:
	var text := JSON.stringify(args)
	var line := {"time": Time.get_datetime_string_from_system(), "tool": tool, "args": text.sha256_text().substr(0, 12), "bytes": text.length(),
		"ok": ok, "ms": ms, "note": McpText.clean(note, 120)}
	last.append(line)
	if last.size() > 30: last.pop_front()
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := "%s/%s.jsonl" % [DIR, Time.get_date_string_from_system()]
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null: return
	f.seek_end()
	f.store_line(JSON.stringify(line))

static func today_path() -> String: return "%s/%s.jsonl" % [DIR, Time.get_date_string_from_system()]
