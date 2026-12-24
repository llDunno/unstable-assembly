class_name FMsg
extends RefCounted
## Message ids of the factory core: 460-469 (docs/FACTORY.md). Every world message carries world.session first, so a late one never hits the next world.
const BELT_SET := 460    ## C->S [cell, dir, slope]: lay or turn a belt
const BELT_DEL := 461    ## C->S [cell]: take a belt away
const PLACE := 462       ## C->S [prop def id, cell, quarter turns]: put a machine on the grid
const PANEL_ACT := 463   ## C->S [pid, action, arg]: enable, recipe, filter, take, refresh, close
const BELTS := 464       ## S->C [session, x y z code ..., replace]: belt layout, in batches (replace clears first)
const BELT_DELTA := 465  ## S->C [session, cell, code]: one belt changed, code -1 = removed
const EVENTS := 466      ## S->C [session, [[EV_IN, segment, item, distance] | [EV_OUT, segment]]]: only for segments near the player
const STATE := 467       ## S->C [session, deflated bytes, raw size]: corrections, per segment key (s64), count (u16), then item (u8) + gap (u16 / 1024)
const PANEL := 468       ## S->C [session, pid, info]: the machine panel
const CRATE := 469       ## S->C [session, pid, item index, count]: what a crate or heap holds
## 470-474: farming and the Millrace board (team FB)
const CROP_ACT := 470    ## C->S [cell, kind]: plant `kind` in the cell above the soil; kind "!" harvests or uproots the crop in the cell
const CROPS := 471       ## S->C [session, flat int array x y z kind stage ..., replace]: every crop, in batches
const CROP_DELTA := 472  ## S->C [session, cell, kind index, stage]: one crop changed, stage -1 = gone
const BOARD := 473       ## S->C [session, info]: the orders board window of Millrace
const BOARD_ACT := 474   ## C->S [action, arg]: deliver, order, survey, refresh, close
