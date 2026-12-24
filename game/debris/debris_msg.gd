class_name DebrisMsg
## Message ids of falling debris (team P4, 520-529). Every message starts with `world.session`, so a late one never
## reaches the next world.
const SPAWN := 520   ## S->C [session, entries]; entry = [id, xf, shape bytes, asleep, mat, mass]
const SNAP := 521    ## S->C unreliable [session, bytes]: tick u16, view origin (streamed worlds), then id u16 + position + rotation per awake body
const STATE := 522   ## S->C [session, id, xf]: a body went to sleep at exactly this pose
const GONE := 523    ## S->C [session, id, kind, pos, shards]: the body ended (GONE_*); shards = packed x, y, z, block id for GONE_BROKE
const FX := 524      ## S->C [session, kind, pos, mat, strength]: FX_* sound and dust

const GONE_LANDED := 0   ## it turned back into blocks (they arrive as normal block edits)
const GONE_BROKE := 1    ## it broke up into shards
const GONE_LOST := 2     ## it left the world or its region unloaded

const FX_CREAK := 0      ## a piece is about to come loose
const FX_HIT := 1        ## a body hit something hard
