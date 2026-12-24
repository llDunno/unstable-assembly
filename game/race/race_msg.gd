class_name RaceMsg
extends RefCounted
## Message ids of the race modes (team P2, 505-509; 500-504 are the flood). World messages carry world.session.
const RESET := 505     ## C->S []: put my car back on the track (costs a few seconds in a run)
const EVENT := 506     ## S->C [session, kind, a, b, c]: checkpoint, lap, finish, reset, baton and go events for the interface of one player
const READY := 691     ## C->S []: wave 8: I am done building (the same key again takes it back); the build phase ends early when every racer is ready
