class_name Layers
const WORLD := 1    ## voxel chunks, decor
const PROPS := 2
const PLAYERS := 4
const TRIGGERS := 8
const SEATED := 16  ## a player sitting in a vehicle: hit by rays, but props and the vehicle itself pass through
const PICK := 32     ## ray-only block shapes (ladders): World.aim() sees them, bodies never collide with them
const ALL_SOLID := WORLD | PROPS | PLAYERS | SEATED
