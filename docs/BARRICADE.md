# Barricade: build-ready design

Co-op, 1 to 16 players: build prop defences around a **Beacon**, survive ten waves and a boss. Owner Z (`modes/barricade.gd`, `modes/z_*`). Bloodless: zombies fall apart into scrap. Every number is a starting guess and lives in `modes/z_barricade_tuning.gd`.

**One change to the request.** "Builders, DPS, healers" as fixed classes would make some roles mandatory and break the mode below four players. Roles here are light kits: everyone can shoot, build, repair and revive; a role is a bonus in one area plus one ability. Money lasts one match; nothing unlocks between sessions.

## 1. Round structure

| Phase | Length | Notes |
|---|---|---|
| Setup | 120 s | Pick role, build. Store open. |
| Wave 1 to 10 | ends when all zombies are down; at 150 s the rest enrage (speed x1.5) | Store closed except ammo boxes |
| Break | 45 s (60 s before waves 5 and 10) | Store, role switch, repair, downed players return |
| Mini-boss | inside wave 5 | one Wrecker |
| Boss | inside wave 10 | Wrecker Prime + normal wave |

About 30 minutes. Joining happens at breaks.

**Scaling** (`p` = players, `w` = wave):
- Zombies in wave: `round((6 + 3w) * (0.6 + 0.4p))`.
- Alive at once: `min(16 + 3p, 64)`.
- Zombie HP: base `* (1 + 0.08(w-1)) * (1 + 0.03*max(0, p-8))`.
- Beacon HP: `600 + 100p`.
- Spawn gates: 4 on the map; each wave uses 2 chosen at random (3 from wave 6).

## 2. Zombies and counters

| Kind | HP | Speed | Hit | Special | From wave | Hard counter |
|---|---|---|---|---|---|---|
| Walker | 100 | 3.0 | 10 | none | 1 | anything |
| Runner | 60 | 6.5 | 8 | ignores props unless blocked, goes for players | 2 | Guard taunt, Scattergun, tar |
| Crawler | 50 | 3.0 | 8 | passes 1 m high gaps | 3 | floor traps, Engineer |
| Brute | 600 | 2.5 | 30 | 4x damage to props | 4 | Longshot head shots, Thumper, spike traps |
| Climber (new kind, needs owner N) | 80 | 3.0, climbs 3 m/s | 10 | goes over walls under 4 m with no overhang | 5 | Scout, overhangs |
| Wrecker (boss, brute model x1.6) | `2500 * (0.5 + 0.5p)` | 2.0 | 40 | 8x to props, throws a prop every 8 s | 5, 10 | whole team |

Mix per wave: walkers fill the rest; runners 20%, crawlers 10%, brutes `floor(w/3) * ceil(p/4)`, climbers 10% from wave 5.

## 3. How zombies deal with structures

- Target: the Beacon. A zombie switches to a player within 8 m, and back when the player is 14 m away.
- **Path cost = walking time + breaking time.** Each prop gets `set_blocked_weight(cell, hp / 20)` on the cells it covers (seconds to break at walker strength). Zombies take the cheapest route, so a maze works only until walking it costs more than chewing through.
- Zombies spawn with `breaks: true`. Structure damage per hit: walker 20, runner 10, crawler 10, brute 120.
- **Prop strength by weight** (from `mass` in props.json):

| Class | Mass | HP | Build points | Price |
|---|---|---|---|---|
| Light | under 20 kg | 150 | 1 | 15 |
| Medium | 20 to 100 kg | 400 | 2 | 30 |
| Heavy | over 100 kg | 900 | 4 | 60 |

- **Budget:** 30 build points per player, plus a shared 40. Points return when a prop is destroyed or removed.
- **Anti-exploit rules:**
  1. No prop within 3 m of the Beacon or 6 m of a spawn gate.
  2. Frozen props must touch the ground, a block or a supported prop at wave start; otherwise they are unfrozen.
  3. Block editing is off. Blocks are indestructible in this mode.
  4. If no open route to the Beacon exists at wave start (fully sealed), the wave gains `1 + floor(w/2)` extra brutes. 
  5. Players never block paths. Welds add no HP.
- Repair: any player, hammer tool, 40 HP/s, costs nothing.

## 4. Money

Personal wallet, start 300. One scale for every role:

| Source | Coins |
|---|---|
| Damage to zombies (guns, melee, your traps and turrets) | 1 per 10 damage. No kill bonus, so assists pay the same |
| Damage absorbed by props you placed | 1 per 10 |
| Repairing zombie damage | 1 per 10 HP |
| Healing others | 1 per 4 HP |
| Damage you take within 6 m of the Beacon or a teammate | 1 per 4 HP |
| Revive | 40 |
| Spotting (Scout mark on a zombie that then dies) | 3 |
| Wave survived | `80 + 20w` to everyone |

Per-wave cap against farming: absorbed and taken damage income each stop at `150 + 30w`.

**Team pot:** 20% of everything earned is added to the pot as extra money (not deducted). Any player proposes a team purchase; it passes when more than half of the living players press Accept within 15 s.

## 5. Store

Opened with B near the Beacon.

**Weapons** (ids from weapons.json). One primary, one secondary, one melee.

| Tier | Price | Weapons | From wave |
|---|---|---|---|
| 0 | free | blaster, bat | 1 |
| 1 | 250 | repeater, shotgun, knife | 1 |
| 2 | 600 | smg, rifle, axe | 3 |
| 3 | 1200 | marksman, launcher | 5 |

Upgrades per weapon: Mk II (+25% damage) for half its price (tier 0: 150); Mk III (+50% damage, +25% magazine) for its full price (tier 0: 300). Sell-back 50%.

**Ammo** (`uses_ammo()` true): the blaster has unlimited reserve. Per magazine: light 15, shell 25, heavy 35, boom 70. Grenade 75, hold 3.

**Building:** props at the class prices above; Reinforce (double HP, metal tint) 40; Tar patch (slows 50%, 60 s) 60; explosive barrel 60.

**Traps and gadgets** (existing gadgets, freely re-wirable):

| Item | Made of | Effect | Price |
|---|---|---|---|
| Spike piston | piston + plate, pre-wired | 60 damage per stroke, 1.5 s cycle | 120 |
| Gate | door | players pass with E; zombies must break 500 HP | 100 |
| Shock plate | plate | 20 damage/s while stood on, 30 s then 20 s recharge | 150 |
| Alarm | proximity + speaker + lamp | warns of a breach | 40 |
| Turret (new gadget, owner F) | inputs Fire, Yaw, Pitch; output Target | 60% of a repeater's damage; needs a chip or an Engineer to aim, else fires at whatever its ranger sees in front | 400 |
| Chip, ranger, timer, button | as in sandbox | for player-made traps | 30 each |

**One-wave power-ups** (personal): Second Wind (one self-revive) 250; Quick Hands (reload and repair +50%) 150; Flood Lights (zombies outlined) 100.

**Team purchases (pot):** Beacon repair +250 HP 400; Beacon shield (first 300 damage this wave ignored) 600; Supply drop (full ammo for all) 300; Recall (all downed and dead return now) 500; Double damage for one wave 800.

## 6. Roles

Free to change in any break. Active on key G.

| Role | Active (cooldown) | Passive 1 | Passive 2 |
|---|---|---|---|
| Builder | Instant Wall: a 3x2 m medium barrier, 20 s life (60 s) | repair 2x | +15 build points |
| Gunner | Overdrive: fire rate +40% for 6 s (60 s) | +15% weapon damage | magazines cost half |
| Medic | Heal Pulse: 40 HP to players within 6 m (45 s) | revives in 2 s, not 4 | regenerates 2 HP/s, carries 2 extra bandages |
| Engineer | Overclock: own traps and turrets 2x for 8 s (60 s) | gadgets cost 25% less | may run 4 chips (others 1); turrets auto-aim when owned |
| Guard | Taunt: zombies within 10 m target you for 5 s (40 s) | 150 HP | 30% less damage taken; melee hits knock back |
| Scout | Flare: marks all zombies within 25 m for 10 s, marked take +15% (45 s) | sprint +20% | sees the next wave's gates 30 s early; climbers and runners outlined |

No kit is required to win; test 8 enforces it.

## 7. Downed, win, loss

- At 0 HP a player is **downed** for 30 s: crawls at 1 m/s, may fire the blaster only. Revive: hold E for 4 s, gives 40 HP.
- After the timer they are out until the next break and keep everything.
- **Loss:** Beacon at 0 HP, or every player downed or out at once.
- **Win:** the boss and wave 10 are cleared. The team then votes: stop, or **Endless**. In Endless, wave 11+ uses the same formulas with HP `* 1.1` per wave more and a Wrecker every fifth wave.
- **Solo:** two free auto-aiming turrets, one free Second Wind per wave, breaks last 60 s.

## 8. Scoring and records

Personal score is contribution points earned (not money held). Records per map and player bucket (1, 2 to 4, 5 to 8, 9 to 16): highest wave, fastest ten-wave win, Beacon HP left. A match where a script changed tuning is marked "modified" and sets no records.

## 9. Scripts and cartridges

A trusted chip may set any tuning key (`game.mode_set`), replace the wave plan (`game.rule("wave_plan", fn(w, p))` returning `{kind, count, gate}` entries), reprice or add store items (`game.mode_call("store_set", id, price)`) and spawn zombies (`game.mode_call("spawn", kind, x, y, z)`). Ordinary chips deal damage only through bought trap gadgets.

## 10. UI (owner D; all usable by touch)

- **Store:** full-screen grid of 96 px tiles in five tabs (Weapons, Ammo, Build, Gadgets, Team). Tap to buy, long-press or right-click for details. Wallet and pot always visible. No drag and drop, nothing hover-only.
- **Role picker:** six cards, three ability lines each, with the count of teammates per role.
- **Wave banner:** wave number, zombies left, which gates are active, break countdown.
- **Team panel** (left): name, role icon, HP bar, downed timer, wallet.
- **Beacon bar** top centre. Prop HP bar when aiming at a prop. Build points next to the hotbar.
- Team purchase prompt: Accept / Decline.

## 11. Tuning table


| Key | Value | Key | Value |
|---|---|---|---|
| setup_s | 120 | start_coins | 300 |
| break_s / long_break_s | 45 / 60 | pot_share | 0.20 |
| wave_soft_cap_s | 150 | coin_per_damage | 0.1 |
| waves_to_win | 10 | coin_per_heal | 0.25 |
| count_base / per_wave | 6 / 3 | revive_coins | 40 |
| player_factor | 0.6 + 0.4p | income_cap | 150 + 30w |
| alive_cap | min(16 + 3p, 64) | build_points | 30 (+40 shared) |
| hp_per_wave | 0.08 | prop_hp | 150 / 400 / 900 |
| beacon_hp | 600 + 100p | repair_rate | 40 HP/s |
| aggro_in / out | 8 m / 14 m | downed_s / revive_s | 30 / 4 |
| sealed_penalty | 1 + floor(w/2) brutes | weight_per_hp | 1/20 s |

## 12. Tests (`tests/z_barricade_*.gd`)

1. `round`: one accelerated match; phase order; win and loss both reached.
2. `scale`: formulas give the table values for p = 1, 4, 8, 16.
3. `store`: tier locks, insufficient funds, sell-back, team vote pass and fail.
4. `path`: a sealed ring makes zombies break in and adds the brute penalty; a floating frozen prop is unfrozen; a long maze is abandoned for a wall when cheaper.
5. `downed`: revive timing, all-downed loss, return at break.
6. `sim_roles`: headless role bots, 20 seeded matches of four mixed bots; each role's mean income within 20% of the team mean.
7. `sim_survive`: default four-bot team wins 40 to 80% of matches; solo bot 30 to 70%; sixteen bots 40 to 80%. On failure it prints the wave that ended most runs.
8. `sim_comps`: four of one role, for each role, must reach wave 6 at least half the time.
9. `exploit`: a bot spends the whole budget on one thick box; the Beacon must still take damage by wave 5.
10. `script`: a trusted chip changes `wave_plan`; the match is flagged modified.
