class_name ZMsg
## OWNER Z. Message ids 220-229 of the survival modes. Barricade and Last Stand never run at the same time, so they share the ids.
const BUY := 220       ## C->S [item id] Barricade: store item; Last Stand: "wall:<n>", "door:<n>", "crate", "boost:<n>"
const ROLE := 221      ## C->S [role id]
const ABILITY := 222   ## C->S []
const HOLD := 223      ## C->S [] E is held: revive, repair, or work a board
const TEAM := 224      ## C->S [item id or "", accept] propose a team purchase, or vote on the open one
const LENGTH := 225    ## C->S [5 or 10] vote for the match length
const ME := 226        ## S->C [dict] what only you need: wallet, kit, cooldowns
const NOTE := 227      ## S->C [text, kind] kind 0 info, 1 good, 2 warning
const FX := 228        ## S->C [kind, pos, amount] small effects (coin pops, repairs, hits on the Beacon)
const AUX := 229       ## S->C [kind, data] Last Stand: crate roll
