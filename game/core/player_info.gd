class_name PlayerInfo
extends RefCounted
## One connected player. Public fields replicate through Game.push_info(p); the rest is server-only.
var id := 0
var name := "Player"
var skin := 0      ## index into SKINS
var team := 0      ## 0 none, 1 red, 2 blue
var score := 0
var kills := 0
var deaths := 0
var ping := 0
var alive := false
var health := 100
var disguise := ""  ## prop id while hidden in Prop Hunt
var outfit := PackedByteArray()  ## wardrobe look (Outfit.to_bytes), validated by the server and sent by WardrobeHub, not by to_net()
var admin := false
var ready := false  ## finished loading and in the game
# server-only
var uid := ""       ## stable private identity derived from the player's public key (core/identity.gd); never send it to clients
var bound := true   ## server-only: false when the address the client dialled could not be checked; never trusted or admin
var alias := ""    ## per-server pseudonym of the uid, sent to clients so mutes survive without exposing uids
var position := Vector3.ZERO  ## feet position, updated by PlayerManager
var yaw := 0.0
var pitch := 0.0
var noclip := false
var vehicle := 0    ## prop id (int) of the vehicle or seat prop being used, 0 if none
var seat := 0       ## index into VehicleManager.seats_of(that prop); 0 is the driver's seat of a vehicle
var meta := {}      ## scratch space for gamemodes, cleared on every session

const SKINS := ["Knight", "Barbarian", "Mage", "Rogue", "Rogue_Hooded"]
const TEAM_NAMES := ["", "Red", "Blue"]
const TEAM_COLORS := [Color(0.95, 0.95, 0.95), Color(0.95, 0.3, 0.28), Color(0.3, 0.55, 1.0)]

func to_net() -> Array:
	return [id, name, skin, team, score, kills, deaths, ping, alive, health, disguise, admin, ready, alias]

func from_net(a: Array) -> void:
	id = a[0]; name = a[1]; skin = a[2]; team = a[3]; score = a[4]; kills = a[5]; deaths = a[6]
	ping = a[7]; alive = a[8]; health = a[9]; disguise = a[10]; admin = a[11]; ready = a[12]; alias = a[13]
