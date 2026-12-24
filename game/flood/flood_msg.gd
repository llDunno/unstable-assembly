class_name FloodMsg
extends RefCounted
## Message ids of the flood mode (team P2, range 500-509; 505-509 belong to the race modes, race/race_msg.gd). Every world
## message starts with world.session, so a late message never reaches the next world.
const SEA := 500      ## S->C [session, level, target, seconds per cell]: the sea level of the flood (flood/sea_level.gd)
