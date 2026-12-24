class_name MxMsg
## Message ids of team L1 (mode extras, range 400-419).
const MUT_VOTE := 400      ## C->S [option index] vote for the twist of the next round (end screen)
const BALLOT_VOTE := 401   ## C->S [option index] vote in the mid-round rule ballot
const GM_ACT := 402        ## C->S [action id, text] the Game Master uses one action
const AWARD_VOTE := 403    ## C->S [peer id] "best build" vote after the contraption awards
const FX := 410            ## S->C [kind, a, b, c] one-shot client effects: telegraph, spotlight, slow motion, gm toast

## Broadcast one client effect: kind, a line of text, seconds, a position and two numbers.
static func fx(kind: String, text := "", secs := 0.0, pos := Vector3.ZERO, a := 0.0, b := 0.0) -> void:
	Net.broadcast(FX, [kind, text, secs, pos, a, b])
