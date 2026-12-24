class_name SurfMsg
## OWNER S. Message ids of Slipstream (280-289) and the event kinds of SurfMsg.EVENT.
const EVENT := 280      ## C->S [kind, stage, cp index, position]: a gate, a fall, a restart, a practice load or the finish
const SUBMIT := 281     ## C->S [kind (0 map, 1 stage), stage, chunk, chunks, claimed ticks, end position, bytes]
const INFO := 282       ## S->C [Dictionary]: course, records, top list, personal bests, or {result: ...} for a submission
const REC := 283        ## S->C [stage, ticks, name, packed log]: a stage record run, for the record ghost
const CTRL := 284       ## C->S [action, value]
const COURSE := 285     ## S->C [SCourse.encode()]: the course of a custom map, sent to every joining client
const LAB := 286        ## Sandbox ramp lab, C->S [packed program]
const LAB_SYNC := 287   ## S->C [packed program]: the lab course after every edit and for a new player
const E_GATE := 0
const E_FALL := 1
const E_RESTART_STAGE := 2
const E_RESTART_MAP := 3
const E_PRACTICE_LOAD := 4
const E_FINISH := 5
const C_PRACTICE := 0
const C_STAGE := 1
