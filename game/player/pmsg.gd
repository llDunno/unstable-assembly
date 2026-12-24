class_name PMsg
## Message ids and shared constants of the player and combat code (ids 80-99).
const STATE := 80       ## C->S unreliable: [pos, vel, yaw, pitch, flags, correction echo]
const SNAP := 81        ## S->C unreliable: [PackedByteArray of packed players]
const CORRECT := 82     ## S->C: [pos, vel, yaw, correction id]
const SPAWN := 83       ## S->C broadcast: [peer, pos, yaw, correction id]
const DEATH := 84       ## S->C broadcast: [victim, attacker (0 none), cause, respawn seconds]
const IMPULSE := 85     ## S->C: [velocity]
const FROZEN := 86      ## S->C: [on]
const USE := 87         ## C->S: []
const NOCLIP := 88      ## C->S [wanted], S->C [granted]
const VEHICLE := 89     ## S->C broadcast: [peer, prop id or 0]
const DAMAGE := 90      ## S->C victim: [amount, from direction]
const FIRE := 91        ## C->S: [origin, direction, weapon id]
const SHOT_FX := 92     ## S->C broadcast except shooter: [shooter, end, weapon id, impact normal (zero = none)]
const HIT_CONFIRM := 93 ## S->C shooter: [killed, amount]
const FX := 94          ## S->C broadcast: [kind, pos, extra]
const USE_AIM := 96     ## C->S [yaw, pitch] sent right before USE: where the crosshair was when E went down (the position stream the server aims by is about 100 ms older)
const ACT := 95         ## C->S [kind, arg] a one-shot action of the own body (HumanMotion.ACT_*); S->C broadcast [peer, kind, arg] (the sender does not get its own back)

# State flags (STATE, and the low bits of SNAP)
const F_GROUND := 1
const F_CROUCH := 2
const F_SPRINT := 4
const F_ALIVE := 8
const F_NOCLIP := 16
const F_SEATED := 32
const F_SIT_FLOOR := 64   ## with F_SEATED: sitting on the surface with the legs forward (beds, rugs) instead of on a seat
const F_SWIM := 128       ## the chest is in water
const HELD_SHIFT := 8     ## 5 bits (HELD_MASK): what is in the hand, see Avatar.HELD_KEYS (0 nothing, 1..11 weapon id, 12..14 tools)
const HELD_MASK := 31
const F_SURF := 1 << 13   ## the surf simulation moves the player
const F_CARRY := 1 << 14  ## holds a prop with the physgun or gravity gun (two-handed carry pose)
const F_DRIVER := 1 << 15 ## hands on the wheel (seat 0 of a vehicle)
const EMOTE_SHIFT := 16   ## 4 bits: 0 none, then the ids of `Emotes`
const F_CLIMB := 1 << 20  ## on a ladder or a rope, or pulling up onto a ledge (player/climb.gd); worked out by the server from the climb state
const F_LIE := 1 << 21    ## with F_SEATED: lying down (beds), see Seats
## The bits a client may send besides the ones the server works out itself; the server relays them. The flags travel as 32 bits.
const F_MANTLE := 1 << 22 ## with F_CLIMB: pulling up onto a ledge (not a ladder or a rope); client reported, relayed
const SEAT_SHIFT := 24    ## 4 bits (SEAT_MASK), server only: with F_SEATED the index of the seat (PlayerInfo.seat), so every client can put the body in the seat of the car it draws
const SEAT_MASK := 15
const EXTRA_MASK := F_SURF | F_MANTLE | (15 << EMOTE_SHIFT)

# Movement constants shared by client and server (metres, seconds)
const WALK := 5.0
const SPRINT := 8.0
const CROUCH_SPEED := 2.5
const NOCLIP_SPEED := 14.0
const GRAVITY := 20.0
const JUMP_SPEED := 7.2
const BOUNCE_SPEED := 17.0
const STAND_H := 1.8
const CROUCH_H := 1.4
const RADIUS := 0.35
const FALL_SAFE := 5.0
const VOID_Y := -20.0

## Round mutators and Game Master effects (modes/mx_rules.gd) scale movement for everybody; the server sends the four
## numbers in the mode state and both the local controller and the server's movement check read them.
static var gravity_scale := 1.0
static var jump_scale := 1.0
static var speed_scale := 1.0
static var grip_scale := 1.0
## Hop speed (host rule `bhop`, sent in the mode state): the local controller gains speed while it keeps jumping (Hop), the server's movement check
## allows up to Hop.MAX more metres a second. False: nothing of it exists, the check is the old one.
static var hop_on := false

static func set_mods(m: Array) -> void:
	gravity_scale = float(m[0]); jump_scale = float(m[1]); speed_scale = float(m[2]); grip_scale = float(m[3])

## How much higher a legitimate jump goes than the normal 1.3 m apex.
static func extra_rise() -> float:
	var v := JUMP_SPEED * jump_scale
	return maxf(0.0, v * v / (2.0 * GRAVITY * maxf(gravity_scale, 0.05)) - 1.3)

static func eye_height(h: float) -> float: return h - 0.18
