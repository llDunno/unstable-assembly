class_name WMsg
## Network message ids of the wardrobe (380-385 of WARDROBE.md section 9). All use the control channel except ITEM_DATA.
const OUTFIT_SET := 380   ## C->S [outfit bytes]
const OUTFIT := 381       ## S->C [peer, validated outfit bytes]
const OUTFIT_DENY := 382  ## S->C [Array of reason strings, one per piece that was replaced]
const ITEM_NEED := 383    ## both ways [Array of item ids (32 bytes each)]
const ITEM_DATA := 384    ## both ways, world channel [item id, part, parts, bytes]
const LOOKS_POLICY := 385 ## S->C [level, max accessories, max triangles, uniform]
const KIT_OFFER := 390    ## S->team [outfit bytes, name of the offerer]
const KIT_ANSWER := 391   ## C->S [accepted]
