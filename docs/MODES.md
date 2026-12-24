# Mode review: thirteen modes, one at a time

Sandbox, Fort Wars, Sky Stack, Prop Hunt and Blaster Brawl were reviewed from code (`game/modes/*.gd`). The other eight are stubs today (a title only), so everything said about them is a **guess** from the brief and from the contracts in `npc/`, `items/` and `data/weapons.json`. No mode has been played by people. Moonshots here are new: none repeats `VISION.md` or `moonshots.json`, and none is shared between modes.

## 1. Sandbox

**Really about:** making something and having someone see it.
**Fun:** the first machine that works; driving what you welded. **Stale:** alone after five minutes; no audience, no reason to finish anything.

Beta improvements:
1. Start in the Yard example world, not an empty meadow.
2. "Come and look" ping: one key invites everyone; accepting teleports them next to you.
3. Search box and favourites in the spawn menu (617 props are unbrowsable).

Moonshots:
- **Exhibit stand.** Put a machine "on show": the server builds a public control panel from its chip's input ports, so visitors can operate it without touching the wiring.
- **Scale-model table.** Build at 1:8 on a table, press Print, and the build appears full size in the world.
- **Commissions board.** Players pin requests ("a lift to my roof"); others take and deliver them; the board keeps the history.

**Smallest proof (Exhibit stand):** one button per numeric input of one chip, on a generated panel prop.
**First change:** the Yard start.

## 2. Fort Wars

**Really about:** building something under time pressure and then watching it be tested.
**Fun:** the moment a wall holds or fails. **Stale:** four minutes of building is long for non-builders; blasters chip a 40 HP core one point at a time, so endings drag; one map.

Beta improvements:
1. Build 3 minutes, with three one-click starter walls so nobody starts from nothing.
2. Core HP bars on the HUD and a "core exposed" call-out when an enemy has line of sight.
3. A repair tool in the fight phase so builders keep a job.

Moonshots:
- **Swap sides.** After the round, teams exchange forts and play again: now attack the fort you designed and defend theirs.
- **Part draft.** Before building, teams take turns picking three special parts from eight (cannon, shield door, drone nest, tar moat).
- **Powered forts.** Doors and turrets run from a generator the team places; raiders who cut the cable switch the fort off.

**Smallest proof (Swap sides):** keep the block and prop state, swap team spawns and cores, run a second fight phase.
**First change:** shorter build with starter walls.

## 3. Sky Stack

**Really about:** steady hands and greed.
**Fun:** the ten-second shake; one more prop on a tower that should not stand. **Stale:** the prop stream is random per player, so luck decides; players never affect each other.

Beta improvements:
1. The same seeded stream for everyone.
2. Live height bars for all pads at the screen edge.
3. Each drop offers two props; take one.

Moonshots:
- **One tower.** Everyone stacks on a single shared tower in turns, ten seconds each. Whoever's piece brings it down is out.
- **Unwanted gifts.** Once per round, throw a prop onto a rival's pad. They must keep it.
- **Shape of the day.** A silhouette hangs in the sky; score is how well your stack fills it.

**Smallest proof (One tower):** one pad, turn order, the existing connected-height check as the collapse detector.
**First change:** the shared stream.

## 4. Prop Hunt

**Really about:** bluff and nerve.
**Fun:** holding still while a seeker walks past. **Stale:** hiding spots are learned within an evening on one map; seekers spray despite the miss penalty.

Beta improvements:
1. Shuffle a third of the map's props every round.
2. Hiders may drop one decoy copy of themselves.
3. A voluntary taunt sound every 30 s that scores a point for the hider.

Moonshots:
- **Spot the difference.** Seekers study the room for 20 seconds, then leave; hiders add themselves; seekers return and look for what changed.
- **Working disguise.** Hide as a gadget inside a wired machine: when the button is pressed, you must light up like the real lamp.
- **Rolling escape.** A found hider gets five seconds as a physics prop: roll, bounce, knock things over, and re-hide if you break line of sight.

**Smallest proof (Spot the difference):** one Town interior, seekers locked in a viewing box for 20 s, hiders spawn as extra props.
**First change:** prop shuffling.

## 5. Blaster Brawl

**Really about:** aim and movement.
**Fun:** barrel explosions, a gravity-gun kill. **Stale:** it is the mode every shooter has; nothing in it is ours.

Beta improvements:
1. Five minutes or 15 kills.
2. Gravity gun in the loadout; a thrown-prop kill counts double.
3. Spawn away from enemies with 1.5 s of protection.

Moonshots:
- **Last place rearranges.** Every minute the player in last place picks the arena's next layout; pistons and doors move the cover.
- **Kills pay in blocks.** Each kill gives five blocks to place instantly. By the end the arena is the history of the match.
- **Ricochet room.** Shots bounce twice off metal blocks, and players may place and break metal mid-fight.

**Smallest proof (Last place rearranges):** three cover layouts on Arena switched by wired pistons.
**First change:** gravity gun with double score.

## 6. King of the Hill (stub; guesses)

**Really about:** holding ground together.
**Fun:** the scrum. **Stale:** a fixed hill becomes spawn, run, die.

Beta improvements:
1. The hill moves every 60 s, with 10 s of warning.
2. Contested means nobody scores.
3. Whoever holds the hill may place ten blocks on it.

Moonshots:
- **The hill grows.** Every ten seconds held, the ground under the holder rises one block. The leader ends up on a tower everyone can shoot at and dig under.
- **The hill drives.** The zone is the bed of a truck on a looping route.
- **Carry the throne.** The hill is a heavy prop that scores only on your team's pad: a physgun tug of war.

**Smallest proof (The hill grows):** raise a 5x5 column one block per ten seconds held.
**First change:** the moving hill.

## 7. Gun Game (stub; guesses)

**Really about:** proving you can win with anything.
**Fun:** the last, silly rung. **Stale:** eleven weapons is a short ladder; weak players never leave rung two.

Beta improvements:
1. Ladder from weapons.json, strongest first, ending on the bat.
2. A melee kill sets the victim back one rung.
3. The bottom two players advance on assists.

Moonshots:
- **Not all rungs are guns.** The ladder includes a gravity-gun kill, a barrel kill, a kill from a moving vehicle and a kill by a trap you wired.
- **Killer picks.** After each kill, the killer chooses the victim's next weapon from three.
- **Forge the last rung.** The final kill must be made with something you welded together in the arena.

**Smallest proof (Not all rungs are guns):** three added rungs: gravity gun, barrel, vehicle.
**First change:** ladder order and the set-back rule.

## 8. Hide and Seek (stub; guesses)

**Really about:** knowing the map better than the seeker.
**Fun:** making your own hiding place. **Stale:** without disguises a 128 m map is solved quickly; it overlaps Prop Hunt.

Beta improvements:
1. Hiders get 20 blocks to build cover during the hide phase.
2. Seekers get a direction ping every 45 s.
3. Found hiders become seekers.

Moonshots:
- **Inside the walls.** Hiders may dig into terrain and seal themselves in. Seekers get ten digs and a listening tool that hears breathing through three blocks.
- **Hide the totem.** Each hider hides a personal block instead of themselves, then walks free and misdirects.
- **Alarm makers.** Hiders get plates and speakers to wire as decoys and early warnings.

**Smallest proof (Inside the walls):** dig-limited seekers on Meadow with a sound cue within 3 m.
**First change:** make it a Prop Hunt variant (see Cuts).

## 9. Turncoat (stub; guesses)

**Really about:** trust, and arguing about it.
**Fun:** the accusation. **Stale:** below five players it is a coin flip; if the only verb is shooting, it is Brawl with paranoia.

Beta improvements:
1. Offered only with five or more players.
2. Loyal players have physical jobs (weld the generator, wire the door) so there is something to sabotage and a way to win without a kill.
3. One Inspector with a single use test.

Moonshots:
- **The base turns on you.** Saboteurs reach a hidden console that gives them the base's doors, lights and turrets. The loyal answer is physical: find the cable and cut it.
- **Fingerprints.** Every prop and gadget remembers its last three handlers; a slow scanner reads them. Evidence instead of shouting.
- **Last words.** A fallen player leaves a five-second recording of what they saw, viewable once.

**Smallest proof (The base turns on you):** one door and one light circuit on Bunker switchable from a hidden console.
**First change:** the five-player floor and physical jobs.

## 10. Last Stand (stub; guesses)

**Really about:** holding a room you know while pressure rises.
**Fun:** boarding a window in a panic. **Stale:** a fixed map has one best corner; wave 15 is wave 5 with more HP.

Beta improvements:
1. Boards are physical props bought with `mat:plank`, repaired by hand, and set through `set_blocked_weight`.
2. Buying doors opens new rooms, so the map grows during a run.
3. Waves of two minutes at most, breaks of 20 s.

Moonshots:
- **Keep the lights on.** The bunker has a real circuit: generator, cables, lamps. One zombie kind goes for cables. In the dark you re-wire under fire.
- **The bunker re-rolls.** Interior walls are regenerated from a seed each run.
- **The puzzle box.** The weapon upgrade machine is a visible wired device; solve its small logic puzzle mid-wave for a better result.

**Smallest proof (Keep the lights on):** two lamp circuits and one cable-seeking walker.
**First change:** physical boards.

## 11. Barricade

Design in `BARRICADE.md`.

**Really about:** dividing labour and seeing your part matter.
**Fun (guess):** the base holding by a thread; the trap you wired doing the work. **Stale (guess):** once a best base is known it is rebuilt every match.

Beta improvements (all in the design):
1. Path cost includes breaking time, so mazes and walls are both valid and neither is free.
2. Equal pay for damage, blocking, repair and healing.
3. Random active gates each wave, so the best base differs.

Moonshots:
- **Rolling fortress.** The Beacon is welded to a truck that must drive across the map. You build on the truck bed and defend it moving.
- **One of us commands them.** After a win, one player directs the next horde from above (choose gates and targets) against the same base.
- **Turret league.** Turrets do nothing without a chip. The server ranks each chip by damage per coin.

**Smallest proof (Rolling fortress):** Beacon on a truck following a straight path on Flatgrass, three waves.
**First change:** path-cost breaking, before any store work.

## 12. Deadlands (stub; guesses)

**Really about:** carrying something valuable home through danger.
**Honest problem:** the brief says open-map survival, but the world is 128 m across, a 20 second sprint. Hunger and thirst on that scale are chores. **Better version:** twelve-minute days of scavenging followed by a four-minute night at a shelter, in runs of three days.

Beta improvements:
1. Day and night as above; no hunger, food heals.
2. Loot positions re-seeded each day.
3. Everything not carried into the shelter by nightfall is lost; that is the whole tension.

Moonshots:
- **Noise is physics.** Zombies hear collisions: a dropped fridge, a crash, a collapsing shed. Throw things to lure a horde away (`NpcManager.noise` already exists).
- **The shelter is the server's build.** Scrap pays for props in a persistent shelter that every run starts from.
- **The map decays.** Each day some buildings lose blocks, so routes change.

**Smallest proof (Noise is physics):** prop impacts above a speed threshold call `noise()`.
**First change:** the day/night format.

## 13. Last Zone (stub; guesses)

**Really about:** position, and nerve as the space shrinks.
**Honest problem:** sixteen players on 128 m meet in seconds. Treat it as a six-minute match, not a long one. **Stale:** dying early and waiting.

Beta improvements:
1. Six minutes, four zone stages.
2. Loot in crates at the map's pickup points; weapons from weapons.json tiers.
3. Out players spectate and the next match starts within 25 s.

Moonshots:
- **The ground leaves.** There is no gas: blocks outside the zone fall away ring by ring. The final fight is on a crumbling island.
- **Arrive on furniture.** Each player picks a prop and rides it down from the sky; it is their first cover.
- **Loot is welded shut.** Crates are physical and locked; break, pry or blow them open, and everyone hears it.

**Smallest proof (The ground leaves):** remove one ring of block columns every 30 s on Flatgrass.
**First change:** the six-minute format.

## How the modes feed each other

- **Weapons:** one table. Tiers defined for Barricade (0 to 3) should be reused by Last Stand, Last Zone crates and the Gun Game ladder, so learning a weapon carries over.
- **Zombies:** one `NpcManager`, four kinds. Barricade, Last Stand and Deadlands should share one wave director (`modes/z_waves.gd`) and differ only in what the players do about it.
- **Records:** every mode writes to the server records board; survival modes by wave and player bucket.
- **Challenge night:** only modes of six minutes or less go in the playlist (Brawl, Sky Stack, King of the Hill, Gun Game, Prop Hunt, Last Zone). Barricade is its own evening.
- **No shared progression.** Nothing earned in one mode unlocks anything in another.

## Showcase, merge, cut

**Showcase (lead with these three):**
1. **Barricade:** the only mode that uses props, wiring, roles and zombies together.
2. **Fort Wars with Swap sides:** building that is tested twice.
3. **Sky Stack:** works from 1 to 16 players, reads instantly in a clip.

**Merge:**
- **Hide and Seek into Prop Hunt** as a "no disguise, with blocks" variant. Two votes for nearly one mode split a small lobby.
- **King of the Hill and Gun Game into the Brawl family:** one code base (`brawl.gd` plus rule sets), still three entries in the vote.
- **Last Stand as a Barricade preset** if time runs short: fixed bunker, boards instead of free props, same store and wave director.

**Cut or postpone:** Deadlands in its open-world form, until worlds are larger. Ship the day/night version or nothing.

That leaves nine distinct experiences instead of thirteen overlapping ones, which is better for a lobby of four to eight friends. This is my recommendation, not a requirement.
