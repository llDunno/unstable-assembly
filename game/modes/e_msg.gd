class_name EMsg
## Message ids of owner E (range 100-119). Modes use 100-104, vehicles 105-108.
const VOTE := 100       ## C->S [option index]
const SFX := 101        ## S->C [name, position (Vector3, or ZERO for a 2D sound)]
const DRONES := 102     ## S->C unreliable, PackedByteArray of drone states
const PICKUPS := 103    ## S->C reliable [[id, kind, pos, active], ...]
const BLIND := 104      ## S->C [seconds, text] black screen, 0 clears it
const VEH_INPUT := 105  ## C->S unreliable [throttle, steer, bits]  bit0 handbrake, bit1 flip/reset
const VEH_USE := 106    ## C->S [prop id to enter, or 0 to leave]
const VEH_SEAT := 107   ## S->C [prop id the receiver now sits in, or 0; seat index]
const VEH_STATE := 108  ## S->C unreliable, PackedByteArray: per vehicle pid, speed, steer, flags, driver
const VEH_SWAP := 109   ## C->S []: a passenger takes the empty driver's seat of the vehicle he rides in
