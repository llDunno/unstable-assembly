class_name ReplayMsg
## OWNER H. Message ids 160-179 and shared constants of the replay and clip code.
const SETTINGS := 160    ## S->C [allow_recording]: sent in answer to QUERY
const QUERY := 161       ## C->S []: "may I record on this server?"
const HIGHLIGHT := 162   ## S->C [kind, score, text, pos, peers]: something worth a clip just happened

const HZ := 30                  ## frames per second of the stream
const KEY_EVERY := 15.0         ## seconds between keyframes
const KEY_KEEP := 4             ## keyframes held, so 45 to 60 s of history
const CLIP_SECONDS := 30.0      ## what F9 saves
const MAX_CLIP := 30.0
const MIN_CLIP := 3.0

## Highlight kinds and scores (docs/LOOP_AND_CLIPS.md B4).
const SCORES := {"explosion": 5, "multikill": 6, "collapse": 7, "tall_stack": 6, "punt_kill": 8, "airtime": 4, "decider": 5, "crew_out": 6, "race_finish": 5, "race_crash": 4, "relay_pass": 4, "loud": 4}
const LABELS := {"explosion": "Big explosion", "multikill": "Multi-kill", "collapse": "Collapse", "tall_stack": "Tall stack",
	"punt_kill": "Long punt kill", "airtime": "Big air", "decider": "Round decider", "crew_out": "Crew lost", "race_finish": "Photo finish", "race_crash": "Big crash", "relay_pass": "Baton pass", "loud": "Loud moment"}
