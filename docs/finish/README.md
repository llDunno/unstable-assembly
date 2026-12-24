# Unstable Assembly: the refining plan

This is the plan for the feature freeze: the game we have, done properly. It was written from the 15 finished-state reports in this folder, four challenge reviews, and one last check of the whole plan. That check was right on nearly every point, and this version is corrected by it. The largest corrections:

- There is now a cut line: three things that must ship even if nothing else does (section 1).
- The Yard no longer waits for the collapse work.
- The undead hit fix ships together with the tracer, in the first wave, not two waves later.
- The lost-build fault starts in wave 0, not after the first-ten-minutes wave.
- Each wave has at most ten things a player notices, and a fixed end.
- The modes are in three tiers. Only the front row is finished with people.
- The owner is asked seven questions now, not 36.
- The plan fits the people we really have, and says so where a feature stays "works, not proven with people".
- Every wave is a new version that everyone who plays together must install. Saving a "version break" was never real.

**Basis.** I ran nothing and read no web pages. Words like "seen", "read", "measured" and "guess" in the area files are the researcher's own. For this version I read six places in the code myself to confirm the check: the falling limits (`game/debris/debris_sim.gd` line 29), the version and content test on joining (`game/core/game.gd` lines 168 and 169), the hidden games of other versions (`game/ui/server_browser.gd` line 121), the 120 s clean-up by connection number (`game/props/prop_manager.gd` line 215), the judge sheet (`docs/polish/JUDGE_SHEET.md`), and the gate report's counts. Everything else in the check I took as read by the checker.

Nearly every "unknown" below has one cause: **only one outside person has ever played.**

---

## 1. If only three things get done

Everything after this section is a bonus. These three pay for most of the rest.

1. **The Yard shows the wrecking.** A grenade in a starting slot, "blow a hole in the shed" as the second task, help lines that are true, and Join a friend in the pause menu. It answers the one question the first outside player asked: how is this different from Garry's Mod. It needs no collapse work: a grenade-strength blast already took 67 blocks out of the shed wall in the researcher's run.
2. **Nobody loses what they built with friends.** Things belong to the person, not to the connection number. A drop, a save or a Continue never takes them or hands them to anyone. A leaver's things stay in Sandbox. There is a Reconnect button. Kick works with two players. A new world never opens or overwrites an old one. This is the only fault that destroys players' work, and it hits anyone whose line drops today.
3. **What you see in a fight is what happens.** Shots hit the undead where they are drawn, and the tracer ends on them, in one change. Changing guns ends the reload. A round has normal rules unless somebody votes for a twist. One respawn rule, far from enemies.

---

## 2. What the finished game feels like

You double-click and stand in the Yard with the physgun in your hand before you have read anything. One line of help at a time tells you something true about what you are doing. Within two minutes you have thrown something. Within five you have blown a hole in a wall. That is the answer to "how is this different": here the world itself breaks, and what you build stands in it.

Nothing lies to you. A click that cannot work says why. A wrong key never costs your build: actions go back with Z. Heavy things feel heavy, not late.

A friend gets in without learning a word about routers: start, Join a friend, paste, and they are beside you. If their line drops, one press brings them back and their machine is still theirs. Next week the world is in the list under its name.

When you want a game instead of a sandbox, the handful of modes in the front row explain themselves, start fast and end with a result that is true. The second round is the game you just learned. The other modes are still there in the full list for those who look.

The deep end (wires, chips, the Forge, blueprints, clips) is quiet for those who do not look for it. It looks like one game: clean daylight, dark panels, amber. And it stops growing.

---

## 3. All large features: where each stands

Close = small or medium work, then one check. Far = a rule or behaviour is wrong, or nothing was measured. "Round" = in the round now being built. Tier: **F** front row (finished with people), **S** second row (broken rules fixed, then "works, not proven with people"), **K** kept in the full list, out of votes until someone asks.

| Feature | State | The one thing that matters most |
|---|---|---|
| **First ten minutes** | | |
| Start, Continue, settings, lessons ticking | finished | Leave alone |
| The Yard as first place | close | Grenade in hand, hole in a shed wall that does not carry the keypad door |
| Help lines and first screen | close | Each line is true for what the hands are doing |
| Lessons 1 to 3 | close | One person gets through unaided |
| **Hands** | | |
| Walking, jumping, first-person camera on flat ground | finished | Leave alone |
| Stairs and uneven ground | close | No pull-back with jump held (3 of 6 climbs corrected in the researcher's run) |
| Third person | close | Own head off the crosshair |
| Bodies (death, seats, poses) | close | A dead body lies on the ground in the same place for everyone |
| Physgun and joining tools | close | Nothing lies, nothing is lost: joint on empty air, thaw-all on one key, undo that does not restore, false "Limit reached" |
| Spawn menu | close | Search looks in all tabs |
| Blocks in the hand | close | A row is one undo; undoing TNT does not blow up |
| Collapse and blasts | far | Promise only the size that holds when measured. The existing limits cannot do 4,000 blocks (the widest allows 1,024 in one piece) |
| Fire, water, electricity, prop materials | close | Every stop and refusal says why |
| Props breaking blocks | unknown | One test: car and dropped building break a wall, a crate does not |
| Large and streamed worlds | unknown | Offer only sizes that pass measurement |
| **Fighting** | | |
| Guns: instant answer, marks, refusals | close | Changing guns ends the reload. Gate items 42 and 44 need a person |
| Hitting what you see | far | Crossing runners missed 150 of 150; the shooter's tracer passes through undead |
| Grenade and Thumper | close | The blast is where the drawn ball is, also after bounces |
| Gun sound | unknown | Nobody has listened |
| **Driving** | | |
| Car feel | far | The first outside player drives the round version (wrong-seat fix) and names what is still weird |
| Tracks | far | No earth in the road (18 pillars on Downhill) |
| Machine parts and the Zoo machines | close | One newcomer changes a wheel and drives |
| **Playing together** | | |
| Join and Host screens | close | Only words that work now; Join a friend from the pause menu |
| Failed-join and ending texts | close | True for its cause: host closed, link silent, kicked, other version |
| Staying together: rejoin, ownership, leaving | far | Prove the fault in a run, then fix it (section 1, point 2) |
| Saved worlds | far | One kind of world, one list; "A new world" is always new |
| Host tools and permissions | far | Kick works with two players; a guest is told whose prop it is |
| Chat, mute, block, lost-connection banner, crash-safe writing | finished | Leave alone; add quiet join and leave lines |
| Network under load | far | Release A (round), then measure with 8 clients before deciding more |
| Getting, starting, updating; old saves | unknown | Beta 4 worlds, blueprints, settings and records open in every later version, by a test, from wave 0 |
| Dedicated server | unknown | Someone starts it from the README alone |
| **The round frame** (vote, countdown, end screen, twists, late join, next map) | far | Normal rules unless people choose otherwise; one owner for the screen |
| Records and own best | close | Twisted, Game Master and scripted rounds set no normal record |
| Game Master and challenge night | close | One real evening |
| **Modes** | | |
| Gun Game (F) | close, most finished | Watch the last two rungs in real matches |
| Blaster Brawl (F) | close | Far respawn; repeater lost on death |
| Sky Stack (F) | close | Same drops for all; a held prop is not height; pad size is in the round |
| Prop Hunt (F) | close | The prop and its hit body do not turn with the camera |
| Barricade (F) | close | A ready key ends the break; the break length stays |
| Contraption Circuit (F) | close | Place, points, result and record always agree |
| King of the Hill (S) | close | No team damage; at most 40 points from one hill |
| Last Stand (S) | far | Everyone is healed at a round's end (today only tonic owners are); the boss follows team size |
| Hide and Seek (S) | close | A sealed hider can be reached, by the smallest rule |
| Build Telephone (S) | close | Never "(no answer)" as a task; reveal under 3 minutes |
| Time Loop (S) | close, nearest | Watch one new pair if a pair is there |
| Last Zone (S) | close | Loot looks like the thing itself |
| Slipstream (S) | close | The first course teaches the wall keys; the middle of the screen is clear |
| Downhill (S) | far | The road is clear |
| Deadlands (S) | unknown | Time the walk before changing the day |
| Turncoat (S) | far | Deaths stay secret until a body is searched |
| Arcade Plaza (S) | close | Nothing lies over the screen you play |
| Fort Wars (K) | far | Only: hand damage to the core works or its dead rule is removed |
| Heist Night (K) | far | Only: defaults that fit 12 minutes |
| Flood (K) | far | Never seen with two real crews; nothing until someone asks |
| Relay Rally (K) | far | Only: drop the total record, keep fastest lap |
| Millrace (K) | far | Only: the first drill stops at the end of its ore; refund of what was paid |
| Robot League (K) | far | Only: a slow server never decides a fight |
| Custom courses (K) | far | Only: a test run never loses the course |
| Undead themselves | close | You hear the nearest one behind you |
| **Making and sharing** | | |
| Wiring, chips, editor | close after the round | Quiet labels and wires; a wire tool that offers only what will work |
| AI access | unknown | One proof with one real program, or labelled experimental |
| Wardrobe and store | close | Ask the friend what went wrong, then one wearing rule |
| Blueprints and sharing | close | A build with a forged part arrives whole in another world |
| Forge, model import and export | close | A first line on an empty bench; the host switch for import that was already promised |
| Cartridges | close | Clicks only |
| Clips and end replay | far | The clip shows the gun, the beam and the falling pieces; the end replay is not behind the vote panel |
| Trailer | close | Wrong name on the end card; re-film last |
| **Look and sound** | | |
| Light | rule finished, values not proven | Re-measure all maps on three levels after the round (Vault Row read 0.27 on Low) |
| Interface look | close | Fewer plates in the first seconds of a round |
| Maps | far, about 9 of 35 at standard or fewer | First views fixed everywhere; at most two rebuilds |
| Background sound and music | far | The owner listens to the one file we ship; play it or delete it |
| **Whole-game states** | | |
| Weak PCs and Low | unknown | A real old laptop, if one exists; otherwise it stays unproven and we say so |
| Reading without colour, captions, motion | unknown | Gate item 97 answered, one pass |
| The Sandbox as an evening | unknown | Three friends, two hours, and what is left when they return the next day |
| Not yet researched: items and containers, using things (doors, horns, flashlight), Ghost Plans, server gates, exhibit stands, replay table, world anchors and Overnight, pings | unknown | One short look each. Each gets one line: finished state, or a proposal to hide it |

---

## 4. Rules of the freeze

**Starts** when the round now being built is released (wave 0).

**Allowed without asking:** fixing a fault that can be shown in a run or a picture; true words in place of false or missing ones; a button for something that already exists as a command; undo and safety for an existing action; tests, measurements and logs kept on the host's own PC; tuning numbers in data files with evidence, one at a time; folding rarely used rows under "More".

**Not allowed:** new modes, maps, tools, guns, gadgets, blocks, props, clothes, emotes, twists, variants, script functions, settings, currencies or systems. "It is only small" is not an exception.

**Only the owner decides:** removing or hiding a mode, map or feature from a list or vote; changing behaviour players rely on (TNT lighting, thruster force, break length); changing a gate rule so a failing item passes; any download or licence; any freeze exception; reopening a closed feature. Wording, order on a screen and which fix comes first are the lead designer's. Each shared screen (end of round, Tab, pause, spawn menu, Records board, Join and Host) has one owner who may refuse content from any area.

**Struck from the plan as new features.** The earlier version asked for a yes to these. They are out:
- a "Destruction: calm / normal / wild" choice
- night or day as a choice for Vault Row
- Relay as a Teams switch of Circuit, and an extra-lap system for Relay
- a spawn-menu start page (search across tabs stays; it repairs the search)
- "one good map for each mode that has none" (it hid about six rebuilds)
- suggestions while typing, per-place sound beds and new music, quick video from the F9 toast, pull-up onto props, automatic reconnect tries, a give-admin button, regeneration inside a Last Stand round, Last Zone starting at zone 2, "Edit on the bench", a new menu scene

**Open exceptions, each needs the owner's yes or it is out:**
- *Step up to 0.45 m.* A new movement rule. Gain: planks, kerbs and your own rubble stop you dead today (15 cm is enough). Cut instead: pull-up onto props. Recommendation: yes, but only after hop speed is merged, with Prop Hunt limits.
- *A 3D resolution setting* (weak PCs). A new setting. Gain: named in `docs/plans/WEAK_PCS.md` as a step; I have not checked how much it gains. Recommendation: decide after the laptop baseline.
- *Driving prediction on the client.* Recommendation: no, unless the owner drives as a guest after release A and says the delay bothers him.

**No longer an exception:** rewinding undead for shots. It is a fault shown in a run, which the freeze allows. One thing must be confirmed in a run first: that it needs no new network message (player rewind already works from ping and a server-side history).

**Standing rules:**
- Every wave version must be installed by everyone who plays together. The game refuses to mix builds with a different network version or different content, and one tuned gun number changes the content. So the effort goes into the update path (wave 1), and a network format change is timed by need.
- Every version opens the worlds, blueprints, settings and records of beta 4. A kept set of real beta 4 files and a test that opens them all exists from wave 0.
- At most three lanes of work at a time, and at most ten player-visible items per wave.
- A wave has a fixed end, set when it starts. What is not done moves out and the version ships.

---

## 5. The waves

Every wave ends in a version the friends install. Every wave ends with the full gate on a quiet PC and the beta 4 file test.

**Hot files, one owner per wave, others hand in requests:** `props/prop_manager.gd`, `player/local_controller.gd`, `ui/pause_menu.gd`, `ui/hud.gd`, `ui/spawn_menu.gd`, `ui/refusals.gd`, `ui/scoreboard.gd`, `ui/edit_history.gd`, `combat/weapon_net.gd`, `modes/round_mode.gd`, `modes/mode_options.gd`, `connect/services.gd`, `core/game.gd`. Twist code (`modes/mx_*.gd`) belongs to the round frame's owner.

### Wave 0: close the round (the last adding) and take the baseline

- Merge the round; choose one Whisper Hall; run all tests on the merged tree and repair `f_logic.gd`.
- Full gate on a quiet PC. This is the baseline every later wave is compared with. Re-run items 21, 27 and 84 first: the held-prop runaway fix was merged after the last report.
- The owner fills in the judge sheet (`docs/polish/JUDGE_SHEET.md`, about 15 minutes for 21 items). It is the cheapest score there is.
- Copy a real set of beta 4 worlds, blueprints, settings and records into a test folder, with a test that opens them all.
- Re-measure light on all maps and three levels.
- Weak PCs: build the measuring tool, take the baseline on the development PC (WEAK_PCS step 0).
- Network release A (A1, A3, A4, A6, already agreed).
- **Prove the lost-build fault in a run.** Then the small half at once: in Sandbox, a leaver's things stay (the time already comes from the setting `disconnect_cleanup`). Decide with step A4 how kept things count against the 400-prop world limit.
- **Clear the Downhill road**, with its test.
- One log line per finished round on the host's PC (mode, map, players, winner, length, longest wait, twist).
- A short look at each not-yet-researched feature.
- People: one message to the first outside player (what went wrong with the costume; what we changed because of him), sent with this version. He drives the car in it. One newcomer watched in silence as the "before".
- The owner answers the seven questions in section 6.

### Wave 1: the wrecking is shown, and nothing lies

Ten items. The Yard goes first and waits for nothing.

1. **The Yard:** grenade in a starting slot; tasks in rising order (catapult, hole in the shed, weld and drive); the target is a wall without the keypad door, checked with ten grenades on a client at 100 ms; say what Continue shows afterwards.
2. **Help lines and first screen:** each line true; less text at once.
3. **Join a friend** in the pause menu; Join and Host in plain words; no code or master-server wording while no service is set.
4. **Tool actions that lie or lose work:** a second click on nothing joins nothing; thaw-all needs a double press; undo brings back a removed prop and puts thawed props back where they were frozen; every refusal has its own true sentence, including the silent one at the world edge and Bucket and Fire Starter (gate item 34 as a whole).
5. **Blocks:** undoing TNT is safe and lit TNT stays visible; a dragged row is one undo.
6. **Changing guns ends the reload.**
7. **Undead are hit where they are drawn, and the shooter's tracer ends on them.** One change. Cost measured with 60 and 200 undead.
8. **Grenade:** one shared bounce step for client and server, then the ball at the click. The same seeded spread for Thumper and Scattergun.
9. **Jump held on stairs** is never pulled back (after hop speed is merged, with the stair test).
10. **The update path:** "your friend has version X" in plain words, games of another version shown greyed instead of hidden, one zip link, and old version meeting new tried once.

No player sees it: weak-PC waste fixes that change nothing on High (WEAK_PCS step 1); the 60-barrel measurement that decides network step A5.

People: the second newcomer in a silent first hour; the first outside player on the changed Yard.

### Wave 2: nobody loses what they built, and rounds are true

1. **Ownership by a stable identity** across a drop, a save, a Continue and a restart; decide what ownerless props mean.
2. **Reconnect** button.
3. **True endings:** "the host closed the game" and the whole table.
4. **Real Kick and Ban** with two players; a guest is told whose prop it is.
5. **One list of saved worlds;** "A new world" is always new.
6. **The real router answer** before a friend tries.
7. **The round frame:** no vote means no twist, a visible "No twist", ballot off by default, challenge night written down as the exception; twisted, Game Master and scripted rounds set no record.
8. **One respawn rule** (far spawn first) and a death line with killer and weapon.
9. **The batch of small, certain rule fixes:** King of the Hill team damage, 40 points per hill and a true result text; Brawl repeater lost on death; Last Stand heal at round end and boss by team size; Barricade ready key and the false teammate text; Telephone "(no answer)"; Sky Stack shared drops and held props; Hide and Seek whistle text; race places by time with penalties.
10. **Collapse, with a time limit.** Measure falls of 1,100, 1,500 and 4,000 blocks first: server step time under 16.6 ms at the 95th percentile, with the processor limited as a stand-in for a weak host. Promise only the size that holds, with the hand rule kept separate from the blast rule. If 1,500 fails, finish with an honest creak and one sentence, and close it.

People: **the Sandbox evening.** Three friends, no mode, two hours, then save, quit, and return the next day. It tests joining, ownership, undo, collapse, saves and load in one go. If a friend is in another home, it is also the two-homes join.

Then measure, do not build: the 8-client load run. Only after it does the owner decide on network release B, step A2 (only if large worlds stay on offer) and the format change.

### Wave 3: the front row, and seeing each other

1. **Front-row modes finished with people:** Gun Game rungs, Brawl, Sky Stack (quake), Prop Hunt (yaw, hit body, smooth turn), Barricade's first minute, Circuit.
2. **Driving:** only what the first outside player still calls weird; barrier slide; the view follows sooner.
3. **Second-row broken rules:** Hide and Seek's smallest rule; Telephone reveal length; Turncoat secret deaths; Last Zone loot models and prompt; Slipstream hint, clear screen and a run that may finish.
4. **Kept modes, only what lies or loses:** Fort Wars hand damage; Heist defaults; Millrace drill and refund; league chips left out of the watchdog; a custom course kept after a test run; Relay total record dropped.
5. **Undead sound** by time and distance, nearest first, at most four voices.
6. **The end-of-round screen:** end replay out from behind the vote panel, own best, vote labels that explain themselves; fewer plates at round start.
7. **Bodies** on the ground in the same place for everyone.
8. **Third-person camera** beside the head, done alone with the aim tests.
9. **Wardrobe:** one wearing rule after the friend's answer, then the five hats.
10. **First views:** Records board out of spawn views and only shown with a record; Topout spawns; Tidewater and Race Ring; spawn-menu search across all tabs.

Also: the owner's listening sitting (11 guns, a held prop, the ambience file). Levels only.

People: a friends' evening with fights and party modes from the front row; the eight-player evening.

### Wave 4: makers, weak PCs, and closing

1. **Logic:** quiet chips and wires; an honest wire tool; Logic tab order.
2. **Blueprints** carry forged recipes (over-limit and older-version cases included); library pictures and true reasons.
3. **Host switch for model import** together with millimetres; a first line on the empty Forge bench.
4. **Clips:** gun and beam; falling pieces; the clip list; F9 says the truth in large worlds.
5. **Weak PCs:** cheaper Low, loading and memory (WEAK_PCS steps after 1), its budgets in the gate.
6. **Large worlds:** sizes that fail measurement are no longer offered.
7. **Dedicated server:** complete `server.cfg`, a stop that saves, an overnight soak.
8. **Maps:** at most two rebuilds, Bunker (Last Stand has only Bunker and Farmstead) and one the owner picks from the contact sheet. Votes prefer each mode's best existing map.
9. **Reading without colour:** gate item 97, one pass across the front row.
10. **Tools, remaining:** weld frozen to frozen; a sentence for a group too big to lift; weld and frozen marks on the aimed group only; rope curve; thruster arrow (force unchanged). Step-up only if the exception was granted.

Then every open statement gets a decision: pass, cut, or written down as "works, not proven with people". The full gate at 92 or better. The trailer's end card, then the film once, last.

People: a third friends' evening (survival, one robot fight, one build sent to a friend); the last newcomer; the laptop, if there is one.

### When a feature is closed

1. Every "by us" statement is a test in the gate and passes on the merged tree.
2. The owner has played it once and says yes.
3. A people check is required only for: the Yard, joining, driving, and the six front-row modes. Everything else may close as "works, not proven with people", which is an honest finished state.
4. Its finish document is marked "Closed in version X". After that only reproducible bugs are touched.

A finish document is corrected in full when its area is worked on. Until then the section "Corrections after review" at its end is the truth where the two differ.

---

## 6. Questions for the owner

### Seven to answer now

1. **Mode tiers.** Front row: Gun Game, Blaster Brawl, Sky Stack, Prop Hunt, Barricade, Contraption Circuit. Second row: the modes marked S in section 3. Kept in the full list but out of votes until someone asks: Fort Wars, Heist Night, Flood, Relay Rally, Millrace, Robot League, Custom Course. Nothing is removed. **Recommendation: yes; change any name between rows as you like.**
2. **Normal rules unless someone votes for a twist,** and the mid-round ballot off by default? **Yes.**
3. **When a friend leaves your Sandbox, do their machines stay** until you remove them? **Yes.** They then count against the world's 400 props, not against anyone's own share.
4. **May hosting for friends ask your router to open the port by itself,** with a switch to turn it off? **Yes.**
5. **One list of saved worlds,** where "A new world" is always new and the "Keep my world" switch goes? **Yes.**
6. **Whisper Hall:** evening light, or the roofed hall by day? **Your eye decides.**
7. **How many people and evenings are realistic, and is there an old laptop?** The plan assumes 3 newcomers in all, 3 friends' evenings and one evening with eight. If that is too much, say so and more features close as "not proven with people". If no laptop exists, weak PCs stay unproven and we say so.

### Done unless you object

- The grenade takes the place of glass in the Yard's starting slots; the first thing to blow up is a shed wall without the door.
- New world opens the Yard until another map was chosen.
- The Internet tab and join-code wording are hidden until a service exists.
- The Sky Stack offer at minute 6 goes; the Records board leaves spawn views.
- Subtitle "Build it, break it, together"; "Store" becomes "Items".
- "Axis" is called "Hinge"; seven tools move under More.
- Thruster force stays; only the arrow is added.
- A tower dug out by hand in Sandbox floats, with one line that says why. A blast may bring down what it cuts loose. Put back for the host comes in the pause menu (blocks return, props do not, and it says so).
- Breaking your own TNT still fires it; only undo becomes safe.
- "Giant" worlds leave the host screen, and "huge" too if it fails.
- Friendly fire off in team modes, with a host switch.
- Variants leave the vote until the base modes are right; Swap Sides may stay.
- Turncoat in the vote only from 5 players, Telephone only from 4.
- Barricade: 5 waves by default.
- Relay: the total record goes, fastest lap stays.
- Port and router under More; Host tools on one pause page.
- Store merged into the Wardrobe as a tab; triangle counts hidden outside the Forge; Workshop window called Builds.
- Model import by host switch (your earlier decision), with the size fix in the same step.
- AI access: one proof, else labelled experimental.
- The music switch and the 20 s loop go.
- Gate item 65 reports a missing sound called "none" that is in fact generated in code. The test is corrected, not the game. This is the only gate rule touched without you.
- Marks dropped in Millrace; the contract board hidden outside it.
- The second network release waits for the 8-client measurement.

### Asked only while you are playing

- Does the heavy prop feel heavy, or slow? (Decides gate item 20. Until then it counts as failed.)
- As a guest in a friend's game: does the car lag behind your hands?
- `ambience.ogg` on headphones: leave it on in the Meadow, or delete it?
- The contact sheet of all maps: proud, fine, or would not show.
- Lighthouse in Millrace: an evening, a weekend or a month? (Only if Millrace is asked for.)
- Deadlands day length (only after the walk is timed).

---

## 7. People

So far one outside person has played. The plan is cut to what a group of friends can give.

| Session | When | Who | What it decides |
|---|---|---|---|
| Newcomer 1, silent first hour | wave 0 | someone new | The "before": where they stall |
| First outside player again | waves 0 and 1 | him | Costume, car, the changed Yard: "After these five minutes, how does it differ from Garry's Mod?" |
| Newcomer 2, silent first hour | after wave 1 | someone new | The Yard, a wheel, a hat, one wired lamp |
| The Sandbox evening | wave 2 | three friends | Two hours, no mode, return next day: "Was anything gone or not yours any more?" |
| Fights and party evening | wave 3 | four or more | Front-row modes: "What killed you? When did you want it to go faster?" |
| The messy eight | wave 3 | eight friends | "Was there a moment someone else's stuff spoiled it?" |
| Survival and builders evening | wave 4 | owner and friends | Barricade, one robot fight, one build sent across: "Did you want one more go?" |
| Newcomer 3 | wave 4 | someone new | The whole first hour, as the "after" |
| The owner alone, three short sittings | waves 0 and 3 | owner | Judge sheet; headphones; contact sheet of maps |
| The old laptop | when one exists | its owner | "What looks broken rather than simple?" |

The same two questions are asked word for word every time: "What was that game?" and "One more go?"

Not planned, and said so: three round checks for each of 22 modes; five newcomers per area; a wiring test with three more newcomers; 20 logged rounds per mode for balance. Balance numbers stay in the round log and block nothing.

---

## 8. How we notice that refining makes it worse

1. **One baseline, kept.** The gate run and pictures of wave 0. The previous version stays installable for side-by-side feel.
2. **The gate is the list of moments.** Only three are added to it: a tower fall, a rejoin with props, and one round's end screen.
3. **The beta 4 file test** runs on every version.
4. **Counters that may not rise:** plates on screen at round start, rows on the Host screen, buttons on Tab, pause and end screens, words in the first help lines, download size, frame time, load time.
5. **The round log** on the host's PC. A number is changed only when the log asks for it, one at a time.
6. **Every change is one commit or one switch.** If a session or the gate says worse, it is taken out, not patched over.
7. **Gate rules are not bent.** A rule changes only by the owner's word. "Needs a person" never counts as passed.
8. **Closed means closed.**
9. **One "what was better before" list** per version. Each entry is answered before the next wave starts.
10. **Warning signs:** a wave with more than ten visible items, a statement reworded after it failed, a "small" item that needs a new file or setting, two waves without a people session.

---

## 9. The way to 92 gate points

The last report (`.tools/work/P3int/scratch/gate/report.md`): 68 sure passes, 9 fails, 21 waiting for a person, 1 partly measured, 1 not measured. Even if every undecided item passed, the top is 91. So 92 needs the judge sheet answered **and** at least one real failure fixed.

| Item | What fails | Who and when |
|---|---|---|
| 21 | Held prop jumps | Re-run in wave 0 (fix merged after the report) |
| 27, 84 | Held-prop trail and related | Re-run in wave 0 with 21 |
| 34 | A server refusal without words | Tools lane, wave 1 |
| 82 | Own shots and held prop predicted | Combat lane: grenade at the click, wave 1; the held-prop half follows item 20 |
| 20 | Held prop within 15 cm of the aim at 100 ms | The owner feels it first; counts as failed until then |
| 85 | A server correction cuts instead of gliding | Player lane, wave 3 |
| 65 | A sound named "none" | Test corrected in wave 0 (false alarm, see section 6) |
| one more | The report counts 9; I found these eight by number. The check names item 9 | Looked up in wave 0 and given a wave |
| 42, 44, 97 and 18 more | Need a person | The owner's judge sheet, wave 0 |

---

## 10. Not checked

- I ran nothing. No fault in this plan was reproduced by me.
- The lost-build fault, the save that drops ownership, the "new world" that opens an old one, Fort Wars hand damage, the grenade drifting after bounces and the tracer through undead are read in code by the researchers and checkers, not shown in a run.
- That the undead rewind needs no new network message is the checker's reading.
- No wave has a date. The fixed end is set when a wave starts.
- Nobody knows whether an old laptop exists, or how many people and evenings there are (question 7).
- The mode tiers are a proposal. The game's own front row today also holds Slipstream; moving modes between rows needs the owner's yes.
- The gain of a 3D resolution setting is not measured.
- Which is the ninth failing gate item.
- The eight not-yet-researched features.
- The network plan (`docs/plans/NETWORKING.md`) is not on this branch; it exists on the NX_net_feel and NX_net_server branches. Steps A2 and A5 are open owner decisions, taken after the measurements named above.
