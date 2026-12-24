class_name HoloMsg
## Team V6, message ids 614-619 of the replay table (610-613 are the gates'). Every server message starts with `world.session`.
const PUT := 614      ## C->S [pid, clip id, part, parts, bytes, names]: a player puts a clip on a table, in parts of at most PART bytes
const CLIP := 615     ## S->C [session, pid, clip id, part, parts, bytes, by (a player's name or "")]: the clip of a table, in parts (paced)
const STATE := 616    ## S->C [session, pid, clip id, elapsed seconds, paused, speed, names]: where the replay is right now (also sent now and then)
const CTL := 617      ## C->S [pid, action, value]: restart | pause | speed | clear
const OPEN := 618     ## S->C [session, pid, has clip, by, may change it]: E on a table opens its panel (may: the table is empty, or you may clear it)
const NOTE := 619     ## S->C [session, text]: a refusal or a hint

const PART := 4096            ## bytes of a clip in one message (the server refuses more in one packet)
const MAX_PARTS := 32
const REACH := 7.0            ## a player must be this close to put, control or clear
const PUT_COOLDOWN := 6.0     ## seconds between two puts of one player
const MAX_TABLES := 6         ## tables with a clip in one world
const SYNC_BYTES_PER_SEC := 48000   ## clip bytes sent to one joining player per second
const UP_PARTS_PER_SEC := 8.0   ## the client paces an upload so the server's rate limit for PUT (12 a second) is never hit
const RESYNC := 10.0          ## seconds between the repeated STATE messages
