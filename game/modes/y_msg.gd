class_name YMsg
## Message ids of owner Y (230-239) for Deadlands and Last Zone, and the shared tunables of both modes.
const STATS := 230     ## S->C owner: [food, water, bleeding (0/1), reserves, armor flag]
const CLOCK := 231     ## S->C broadcast: [design seconds elapsed, day number, night (bool)]
const CMD := 232       ## C->S: [command, argument] (craft <recipe>, spec <+1|-1>, door)
const EVT := 233       ## S->C broadcast: [kind, a, b, c] (fire, drop, land, open, marker, clear)
const SPEC := 234      ## S->C owner: [peer to watch, 0 = nobody]

const GLIDE_FALL := 5.5      ## m/s the glide lets you fall at
const GLIDE_PUSH := 9.0      ## m/s forward speed given at the start of a drop
const DOOR := "log"          ## block id key of a closed door
