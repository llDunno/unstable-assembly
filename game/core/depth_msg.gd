class_name DepthMsg
## Message ids of the depth layer (docs/DEPTH.md; its own id table is superseded by these ranges). Each builder
## declares its constants in its own file inside its range, like the other owners; this file holds the ranges and
## the ids that the foundation itself sends.
const SIM_FIRST := 300       ## CellSim: loose, fire, water (sim/)
const SIM_LAST := 319
const THINGS_FIRST := 320    ## PropMatter, states, sounds (props/)
const THINGS_LAST := 339
const USE_FIRST := 340       ## UseVerbs, carry, seats (player/, vehicles/)
const USE_LAST := 359
const INTERFACE_FIRST := 360 ## Pings, prompts, captions (ui/)
const INTERFACE_LAST := 379

const PROP_SWAP := 320       ## S->C [pid, def_index]: PropManager.swap
