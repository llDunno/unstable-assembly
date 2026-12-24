# Weapons, items and npcs (owner N): API for mode authors

Everything is data driven and idle until a mode calls it. Server side unless marked. Costs nothing in modes that never use it.

## Weapons (`data/weapons.json`, `combat/weapon_net.gd`, `combat/weapons.gd`)
- Types: `gun` (pellets, spread, range, head multiplier), `projectile` (Thumper shell), `thrown` (grenade, 2.5 s fuse, bounces), `melee` (cone, knockback).
- `GameMode.uses_ammo()` true: magazines and reserve (`ammo:<type>` items) are enforced, weapons must be owned (`items.give(p, "weapon:rifle")`), R reloads (server timed). False: everything infinite.
- Upgrades: `world.combat.weapons.set_mk(p, "rifle", 1..2)`; the `mk` list in weapons.json holds the multipliers (dmg, mag, reload, radius). `weapons.stats(p, key)` returns the data with the upgrade applied, `mk_level(p, key)` reads it.
- Client: `Combat.ammo_changed(mag, reserve)` (-1 = infinite), `WeaponNet.ammo_state`, `reload_started`. Touch: `WeaponHandler.fire_press/fire_release/request_reload/set_aim`.
- Models: `WeaponModels.view(id)` prefers `res://assets/weapons/view/<id>.glb`. Sounds: `NSfx.play("name", pos)` plays `assets/sounds/n_<name>.wav`.
- Messages 180-186.

## Items (`items/`)
```gdscript
var it := world.items
it.give(p, "weapon:rifle"); it.give(p, "ammo:heavy", 60)      # returns how many fitted (12 stacks, stack caps in ItemDefs)
it.drop("heal:medkit", 2, pos)                                  # loot on the ground; it.ground() lists it
it.take(p, "ammo:light", 5); it.count_of(p, "mat:plank"); it.inventory(p)
it.manage_hotbar(p)          # inventory drives the hotbar (automatic when the mode uses ammo or drops items)
it.hotbar_items(p)           # for a mode's own get_loadout()
it.drop_all(p); it.clear(p); it.save_player(p) / it.load_player(p, dict)
it.add_armor(p, 50); it.armor_of(p)   # armor soaks 70% of each hit until used up (Combat.damage calls items.absorb)
it.picked_up.connect(...); it.used.connect(...)
```
Keys: E pick up (walking over ammo and materials works), G drop selected, I inventory. Actions `drop`, `inventory`, `aim_down` are created in code; touch buttons call `pickup_aimed()`, `drop_selected()`, `toggle_inventory()`, `use_item(item)`. Messages 192-199.
`mode.drops_items()`: a dead player's inventory becomes loot. Heals and food have a use time and are interrupted by moving or taking damage.

## Npcs (`npc/`)
```gdscript
var n := world.npcs.spawn("walker", pos, {"breaks": true, "idle": false, "target": "players"})   # walker runner brute crawler climber
world.npcs.spawn("brute", pos, {"target": "point", "point": beacon_pos, "breaks": true})   # path cost = walking time + breaking time
world.npcs.retarget(n, true, beacon_pos)                 # switch an npc between players and a point
world.npcs.died.connect(func(npc, by, cause): ...)       # also damaged(npc, by, amount), hit_player(npc, p, dmg), spawned(npc)
n.damage_by                                              # peer -> damage dealt (for pay)
world.npcs.set_blocked_weight(cell, 20)                  # extra path cost, e.g. a boarded window
world.npcs.path_exists(a, b); world.npcs.noise(pos, r); world.npcs.perf()
```
Walkers step up 1, drop 4 (climbers climb 6), bash heavy props and breakable blocks in the way when `breaks`, prefer openings over strong walls. Messages 187-191.
