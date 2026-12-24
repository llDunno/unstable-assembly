class_name IMsg
## Message ids of the interface layer (DepthMsg.INTERFACE_FIRST .. INTERFACE_LAST = 360-379) and its shared numbers.
const PING_REQ := 360     ## C->S [pos]: point at the aimed thing
const PING_ADD := 361     ## S->C [id, peer, pos, label, team, age seconds]: a marker exists (late joiners get the age)
const PING_DEL := 362     ## S->C [id]: a marker ended early (its owner left)
const NOTICE := 363       ## S->C [text, kind, pos]: kind NOTE_*, pos Vector3.ZERO = no cell to flash
const FLASH := 364        ## C->S [on]: my flashlight
const FLASH_STATE := 365  ## S->C [peer, on]
const HORN := 366         ## C->S [on]: my horn
const HORN_STATE := 367   ## S->C [peer, vehicle pid, on]
const TEST_A := 378       ## reserved for tests
const TEST_B := 379

const NOTE_REFUSE := 0    ## "no": red accent and the error sound
const NOTE_INFO := 1      ## neutral amber
const NOTE_GOOD := 2      ## done: green

const PING_LIFE := 5.0    ## seconds a marker stays
const PING_MAX := 3       ## live markers per player
const PING_RANGE := 160.0 ## metres from the player's eye
const CHAT_LIFE := 4.0    ## seconds a line floats over its speaker
const CHAT_RANGE := 20.0  ## metres
const EDIT_UNDO := 64     ## block edits remembered per player

## Text safe to show to others: no control characters, no BBCode brackets, at most `n` characters.
static func clean(s: String, n: int) -> String:
	var out := ""
	for c in s: if c.unicode_at(0) >= 32 and c not in "[]<>": out += c
	return out.strip_edges().substr(0, n)
