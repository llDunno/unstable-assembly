class_name PartyMsg
extends RefCounted
## Team V5, message ids 600-609 for the three party modes (Time Loop Co-op, Build Telephone, Heist Night). Every world message starts
## with world.session, so a late message never reaches the next world.
const TL_GHOSTS := 600   ## S->C [session, loop number, loop seconds, [[peer, name, PackedByteArray samples], ...]]: the recordings of earlier loops
const TL_VOTE := 601     ## C->S ["skip" | "clear"]: end the loop now / restart the room (every living player has to ask)
const BT_SUBMIT := 602   ## C->S [session, step, text, pick]: the name for the build in front of you (pick: index of a ready-made name, -1 for typed text)
const BT_NOTE := 603     ## S->C one player [session, step, kind, text, choices, done]: what to build (text) or to name (choices when typing is off), shown on the player's screen
const BT_DONE := 604     ## C->S [session]: a builder is finished; in the reveal: show the next one
