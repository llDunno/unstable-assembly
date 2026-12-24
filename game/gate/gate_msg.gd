class_name GateMsg
## Team V6, message ids 610-619. Every server message starts with `world.session`, so a late one never reaches the next world.
const OFFER := 610     ## S->C [session, pid, destination text, label, may_edit]: the player walked into a gate or pressed E on it
const SET := 611       ## C->S [pid, destination text, label]: the gate's owner (or an admin) changes the gate
const LABELS := 612    ## S->C [session, [[pid, label]]]: the names shown over the gates (not the destinations)
const REFUSED := 613   ## S->C [session, pid, text]: SET was refused

const RANGE := 9.0     ## E works from this far
const COOLDOWN := 4.0  ## seconds before the same gate may offer again to the same player
