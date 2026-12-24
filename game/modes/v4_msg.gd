class_name V4Msg
extends RefCounted
## Message ids 590-599 of the survival and deception variants (modes/v4_*.gd).
const BASE_STATE := 590     ## S->C one saboteur [console powered, cut count, systems [[id, kind, on, cooldown]]] (Turncoat: the base turns on you)
const BASE_ACT := 591       ## C->S [system id] a saboteur at the console switches one base system
const BASE_FX := 592        ## S->C everyone [kind, position] "lights", "doors", "turrets" were used at the console, "breaker" was reset
const GRID := 593           ## S->C everyone [session, "cut" | "mend", position, cable index, count] (Last Stand: keep the lights on)
const GROUND := 594         ## S->C everyone [session, kind, position, a, b] the ground leaves: warning rings and crumbling
const TRUCK := 595          ## S->C everyone [session, "jolt" | "go" | "stop", position, 0, 0] (Barricade: rolling fortress)
