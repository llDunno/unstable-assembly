class_name SuiMsg
extends RefCounted
## Script UI (docs/plans/SCRIPT_UI.md): the message ids 640-649 and the names both sides need. Chips declare panels with the `ui`
## table; the server keeps them (script_ui_hub.gd) and sends only what changed; the client draws them with the game's own theme
## (script_ui_view.gd). Scripts never run on a client: only clicks and "closed" go back.
const UI_PANEL := 640   ## S->C [pid, panel id, version, head {title, kind, slot, author, akey, priority}, [[key, type, value, opts], ...]]
const UI_SET := 641     ## S->C [pid, panel id, version, [[key, field, value], ...]]: the latest value of each changed field
const UI_DROP := 642    ## S->C [pid, panel id]; panel id "" = every panel of that chip
const UI_PARTS := 643   ## S->C [hidden part names, labels {name: text}]: the merged result of every game.hud_part and game.hud_label for this viewer
const UI_CLICK := 644   ## C->S [pid, panel id, version, key, index]: a button (index 0) or a list row (1 to n)
const UI_CLOSED := 645  ## C->S [pid, panel id, reason]: "player" (Esc or Close) or "busy" (the client could not open it)
const UI_MUTE := 646    ## C->S [pid, scope, on, akey]: scope 0 this chip, 1 every chip of its author (akey: the key from the panel head), 2 every script, 3 clear every Hide; the pause menu's Hide
const UI_SYNC := 647    ## C->S []: after loading; the server sends every panel this player should see
const UI_NOTE := 648    ## S->C [pid, kind, title, text]: kind 0 "this chip can now show a panel" (fixed words, text empty), 1 info, 2 good, 3 bad (ui.notify)
# 649 is spare.

const KIND_HUD := "hud"
const KIND_WINDOW := "window"
const KIND_WORLD := "world"      ## a panel that hangs on a prop or a point in the world (`at`)
## Parts of the standard HUD a trusted chip may hide, and the two banner words it may replace. Never health, chat, warnings, votes or the result panel.
const PARTS := ["banner", "score", "feed", "hint", "hotbar", "ammo", "crosshair"]
const LABELS := ["title", "objective"]
const LABEL_LEN := 40
const RANGE_MIN := 4.0
const RANGE_MAX := 40.0
const RANGE_DEFAULT := 20.0
## E on a chip links the player to it; an ordinary chip may open a window only for a player linked this recently.
const WINDOW_LINK_S := 30.0
const NOTICE_WORDS := "This chip can now show a panel. Pause menu: Script panels"
const NOTE_GAP := 3.0            ## seconds between two ui.notify lines of an ordinary chip to one player
## Slots a script may name (GameScreen slots), and "score" which only game.timer uses (under the banner, where the old timer was).
const SLOTS := ["left", "right", "left_low", "right_low", "card"]
const INTERNAL_SLOTS := ["left", "right", "left_low", "right_low", "card", "score"]
const TYPES := ["text", "bar", "timer", "icon", "button", "list"]
const COLORS := ["white", "muted", "amber", "green", "red", "blue", "team1", "team2"]
const SIZES := ["small", "normal", "large"]
const STYLES := ["normal", "primary", "danger"]
## Option names that can change later (p:set / p:set_for opts) and are sent as a field of the element.
const FIELDS := ["enabled", "visible", "color", "label", "over", "text", "selected", "right"]
const BUTTON_ROW := 3             ## buttons declared one after another share a row, at most this many
const LIST_MAX := 12              ## ui.choose
const PANELS_ON_SCREEN := 6       ## script hud panels shown at once on one player's screen (the plan, section 5); the rest wait, lowest priority and newest first
const TITLE_LEN := 32
const KEY_LEN := 24
const REASONS := ["player", "busy", "away", "hidden"]
## Time the buttons of a window ignore presses after it opened (a window can open while somebody shoots).
const STRAY_CLICK := 0.3
## Client side limits that keep an honest player under the server's message rates (net.gd kicks 20 violations in 10 s).
const CLIENT_CLICKS_PER_S := 4.0
const CLIENT_CLOSES_PER_S := 2.0

static func is_color(name: String) -> bool: return name in COLORS
