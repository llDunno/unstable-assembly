extends Node
## What the Join screen may take from the clipboard (ServerBrowser.clipboard_offer): only a clear address or join code, never an ordinary word, a password or a number.
## Pure text: no clipboard, no window. Run headless:
##   ./gd run -- --test=res://tests/rf_clip_offer.gd
var fails := 0
func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[rf-clip] ", "ok   " if ok else "FAIL ", what)

## The rule the offer used before this fix, kept here only to show the fault: any text either parser could read.
func _old_rule(t: String) -> bool:
	return not RelayProto.parse_join(t).is_empty() or not JoinCode.parse_target(t).is_empty()

func _ready() -> void:
	var words := ["hunter2", "hello", "banana.txt", "555-1234", "1234567890", "password", "Summer2024!", "localhost"]
	for t in words:
		print("[rf-clip] old rule would offer '%s': %s" % [t, str(_old_rule(t))])
	for t in words:
		check(ServerBrowser.clipboard_offer(t) == "", "'%s' is not offered" % t)
	for t in ["", "   ", "two words", "line\nbreak", "a".repeat(200), "https://example.com/join", "hunter2:abc", "192.168.1:24565", "300.1.1.1", "192.168.1.20:99999", "K7Q-M4", "K7Q-M4DD", "AEI-OUL", "pass:word"]:
		check(ServerBrowser.clipboard_offer(t) == "", "'%s' is not offered" % t.left(30).replace("\n", "\\n"))
	var good := {"192.168.1.20": "192.168.1.20", " 192.168.1.20:24565 ": "192.168.1.20:24565", "203.0.113.5:24565": "203.0.113.5:24565",
		"K7Q-M4D": "K7Q-M4D", "k7q-m4d": "k7q-m4d", "K7QM4D": "", "0000X-00000": "", "[::1]:24565": "[::1]:24565", "play.example.com:24565": "play.example.com:24565",
		"my-pc:24565": "my-pc:24565", "K7Q-M4D@relay.example.com": "K7Q-M4D@relay.example.com"}
	for t in good:
		check(ServerBrowser.clipboard_offer(t) == good[t], "'%s' -> '%s'" % [t, ServerBrowser.clipboard_offer(t)])
	var c := JoinCode.encode("34.25.10.99", 41248)
	check(c.length() == 11 and ServerBrowser.clipboard_offer(c) == c, "a written ten-character code with its dash is offered (%s)" % c)
	check(ServerBrowser.clipboard_offer(c.replace("-", "")) == "", "the same code without the dash is not")
	print("[rf-clip] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)
