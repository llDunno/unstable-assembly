# Polish plan, version 2: where the game stands, and what we aim for after polish

Written 2026-12-22 for the beta 3 review. Version 2 tests version 1 against three research reports in `docs/research/` (industry case studies, reviews, academic papers). Planning only: no game code was changed and the game was not started.

The yardstick is still `docs/POLISH.md` (100 yes/no points, sections A to L; beta needs every A item and 70 points, release every A and B item and 90).

Words used for evidence:

- **Checked**: I read the code or looked at the picture myself. **Inferred**: the code says so, nobody measured it. **Play**: only hands on the game can tell.
- **Strong / moderate / weak**: the research reports' own ratings, kept as they gave them.
- **[our target]**: a number we or the researchers propose for testing. It is not a published pass mark.

File references are in the tables of sections 5 and 10 and in the appendices.

---

## 1. One-page summary

1. **Score today: 38 to 67 of 100, most likely near 50** (unchanged from version 1; nothing was re-measured). Nine essential items are open for certain.
2. **The research confirms most of the plan and reorders it.** Its strongest message is "access before taste": people leave because the game will not start, will not join, or the controls and comfort are wrong, long before they judge sound or animation. Version 1 had none of that in front of polish.
3. **New first step, wave A: "it starts, it joins, it is comfortable".** Small, before the polish waves. Three real gaps were found in the code: graphics default to the heaviest setting with no first-run check; the join-code relay is built but switched off; the quick "Play" sandbox is never saved.
4. **The first minute is the Yard, not a menu of modes.** The game already sends a first-time player straight into a sandbox when they press Play. Version 2 removes the remaining click, puts a fun tool in the hand, and moves the mode front row one step deeper.
5. **Polish ten actions fully, not everything a little.** The ten are named in section 5, each with the same full set of answers.
6. **An effects rule.** Small for trying, medium for hitting, large for finishing; never cover the result; a total cap. The largest experiments found that louder effects alone do not help and can make players feel less capable.
7. **Smaller, later:** animation variety, map dressing, music. **Dropped:** realism in animation, more creator-tool features during polish, anything meant to pull players back.
8. **A watching test.** Three to five new people, ten silent minutes, one tally sheet, repeated after wave A, after the action waves and at the end.
9. **Target after polish: 92 of 100, every essential item,** the looks checklist, and the watching test passed. Frame rate on weak PCs stays in the optimisation stage, except the first-run safety net.
10. **Luck and other people matter more than any of this.** Liked, polished games still fade; none of the research offers a formula. The plan aims at "nothing stops a friend from having fun in the first ten minutes", which is the part we control.

---

## 2. What changed from version 1, and why

| Change | Why (evidence, rating) |
|---|---|
| New **wave A** (start, join, comfort) ahead of polish | 44 of 94 reasoned refunds were crashes, slowness or failed joining; controls and settings came next with 18 (reviews: strong for the order, moderate for the sizes) |
| First launch lands **in the Yard with a tool in hand**; mode front row moves one step deeper | "You can't land people on a menu of 60 games" (s&box creator: strong as a warning, one case); tutorials did not help simple games (academic: moderate to strong) |
| Waves 3 and 4 regrouped around **ten most-used actions** | Industry report: moderate to strong; reviews: unclear feedback marked games down (moderate) |
| **Effects rule** added to every wave that adds effects | 3,018- and 1,699-person experiments (academic: strong for action RPGs; other genres by analogy) |
| **Numeric budgets** for response and hitches, with how to measure | Academic: strong for shooting, moderate elsewhere. The numbers themselves are [our target] |
| Animation wave **smaller, later, response first** | One small platformer study plus one live test (academic: moderate) |
| World-look wave **smaller**: one look and a clean picture before scenery | Style beats fidelity (reviews: moderate); clutter slows even experts (academic: moderate) |
| Sound wave **narrower**: action sounds first, music last | Sound effects help feel (moderate); music uncertain; no proof sound makes people stay |
| Showcase modes must be **fun with one to three people** | "Weak alone or with strangers" is the main caveat of friend games (reviews: strong on the problem, weak on bots as the cure) |
| Working machines to **alter** move up; clips move down | "Create by changing" (industry and academic: moderate); sharing clips as a growth lever (weak to moderate) |
| **Watching test** added to waves 0, 4 and 10 | Three write-ups on Valve agree (industry: strong) |
| Decisions rewritten | Three of the five now come from the research |
| Fact corrected | All 28 picks, including the four V4 variants, now have a first version; still unmerged and in review |

**Confirmed, unchanged:** measure first; shared screen layout before single modes; shake, landing and forgiveness work; a few showcase modes from many; "basic is fine" for Last Zone, Robot League and the lesson worlds; none of the practices the three reports say to skip exist in the game (no shop, loot, streaks or timers).

**Contradicted:** version 1 treated the Forge as a place to spend polish. The closest case study warns against tools before game. You have said the modeller must stay strong, so this is decision 4, not a change.

---

## 3. What is built

Merged and in beta 3 unless marked **unmerged** (the 28 picks on branches V1 to V6: all have a first version, in review, not scored as final).

| Group | What exists |
|---|---|
| Moving | Walk, sprint, crouch, forgiving jump, flight with glide, swimming, ladders, ropes, ledge pull-up, surf, seats, beds, emote wheel |
| Building | Blocks with ghost and outline, rows by dragging, props with snapping, blueprints, undo, saves, large streamed worlds |
| Physics tools | Physgun (weight, turning, freeze), gravity gun, weld, rope, hinge, thruster, remover, paint, wire, ramp editor, bucket, fire starter, belt, seeds |
| Guns | 11 weapons, aiming down sights, scope, hit marker, tracers, decals |
| Vehicles | Cars, truck, motorcycle, race carts, rafts; **unmerged**: wheels on anything, control seat |
| Characters | New human bodies, 85 clips, undead, wardrobe, wear-your-own-model. The older small-bodied characters are still selectable |
| World depth | Fire, water, sand, ice, electricity, doors, chests, carrying, day clock, falling debris |
| Making things | Forge, chips with a code editor, factory, arcade screens, AI access; **unmerged**: logic blocks, ghost plans, part tags, exhibit stand, machine zoo, AI explains a machine |
| Sharing | Clips, replays, blueprints and cartridges, join codes and relay; **unmerged**: replay table, server gates |
| Interface | Dark theme, amber accent, Barlow; spawn menu, hotbar, settings with rebinding, comfort page, captions, scoreboard with mute, block, kick vote and report |
| Sound | About 70 general and 100 material sounds, one music loop (off by default), one ambience |
| Modes | 20 in the menu; **unmerged**: Time Loop Co-op, Build Telephone, Heist Night, seven round variants, four survival variants |

## 4. Where we stand against POLISH.md

Unchanged from version 1. Low = confirmed only; high = everything the code suggests also passes when measured. Item-by-item table: appendix A.

| Section | Pts | Now | Target | Certain gaps (item) |
|---|---|---|---|---|
| A Input response | 9 | 5 to 8 | 9 | click buffering (7) |
| B Tools | 10 | 6 to 8 | 10 | no reason text when a tool is refused (12); no cooldown on the crosshair (14) |
| C Physgun, gravity gun | 10 | 5 to 8 | 9 | no hum while holding (24); no strain cue (26) |
| D Blocks and props | 9 | 5 to 7 | 9 | rotate sound unused (37); ghost does not fade when sprinting or hurt (38) |
| E Weapons and hits | 9 | 3 to 5 | 8 | kill sounds like a hit (41); silent when firing is forbidden (43); static crosshair (44); identical shots (45) |
| F Movement and flight | 9 | 4 to 6 | 8 | small falls silent (52); no landing dip (53); uncrouch (56) |
| G Camera | 7 | 2 to 5 | 7 | shake is random per frame (57) |
| H Audio | 9 | 2 to 4 | 7 | unused sound names (64); actions without sound (65); no limiter (66); no ducking (70) |
| I Interface | 9 | 2 to 4 | 8 | panels without transition (73); announcements overlap (75); hotbar static (76); no spawn-menu tooltips (80) |
| J Hiding the network | 7 | 2 to 5 | 6 | other players' props step 60 times a second, not once per drawn frame (83) |
| K Rounds, loading | 6 | 2 to 4 | 6 | no loading tips (93) |
| L Accessibility, performance | 6 | 0 to 3 | 5 | no bob or reduced-motion setting (95) |
| **Total** | 100 | **38 to 67** | **92** | essential items open: 12, 43, 57, 64, 65, 73, 75, 83, 95 |

Two targets moved: audio 8 to 7 (music ducking, item 70, is now "if time": the benefit of music is uncertain) and accessibility 4 to 5 (item 98, a Low form for effects, is pulled into wave A).

**What the gate does not measure** (pictures and fault list; details in version 1's findings, still valid): bare and dark maps; no common lighting rule; two character styles; animation faults; wheels that do not turn; panels placed independently around the top centre; overlapping world labels; a physgun that covers about a quarter of the screen; thin sound variety. The research adds two more that the gate lacks: **does it start and join**, and **can a new player do something fun in a minute**.

---

## 5. The seven questions, answered

### 5.1 The first minute

**What exists (checked).** Pressing Play already starts a sandbox at once: the Yard the first time, Meadow afterwards. The starting hotbar holds four blocks, physgun, gravity gun, weld, remover and a blaster, with a grass block selected.

**What the evidence asks for.** A live sandbox with a fun tool in hand (industry: strong warning, few cases); a finished toy within 60 seconds (reviews: moderate); teach at the moment of need (academic: moderate to strong).

**How the two fit: three doors, one rule.** The rule: nobody meets the mode list before they have had fun once.

| Who | What they get | Change needed |
|---|---|---|
| **First launch ever** | No menu. Straight into the Yard, physgun in hand, standing next to a car that works and a stack that falls over. One line on screen: what the left button does. Esc opens the menu | Skip the menu once; select the physgun instead of grass; place the toys at the spawn |
| **Returning player** | The menu, with **Continue** on top (their last world) and **Play with others** second. The mode front row lives behind "Play with others" and in the host and vote screens | Add Continue; move the front row one step deeper |
| **Joining a friend by code** | Code field reachable in one step from the menu; they land in whatever the host is running, see a one-line rule for that mode, and skip the Yard. Their own first Play later still starts in the Yard | One-line rule card per mode (wave 1) |

The showcase front row from version 1 stays, as the answer to "which mode?", not as the welcome. This is decision 1.

### 5.2 Access before taste

Optimisation for weak PCs remains a later stage by your order. What the evidence says cannot wait is a safety net, so that the first people we show the game to can start it, join it and set it up.

| Need | Exists today (checked) | Real gap | Where |
|---|---|---|---|
| Starts on a modest PC | Low, Medium, High setting | **Default is High** with the heaviest lighting; **no first-run check**; one renderer only, no fallback for old graphics chips | Wave A: first run measures the menu for two seconds and picks a level; a "safe graphics" start option. Full frame-rate work stays in the optimisation stage. Decision 2 |
| Join a friend | Join codes; relay with direct connection first and relayed fallback; plain failure messages for most cases | **Relay is off** (no address configured); never tried over real home routers | Wave A: switch a relay on for testers and try it with real pairs. Decision 3 |
| Know why joining failed | Relay failures say why | Direct connection failures all say the same "could not reach" | Wave A, small |
| Controls | Full key rebinding, sensitivity, view angle, hold or toggle | Hints on screen say "LMB / RMB" whatever is bound | Wave 1 |
| Comfort | Comfort page: interface size, flash intensity, reduced shake, colour palette, captions | No bob switch, no reduced-motion switch, shake is on/off rather than a slider (item 95) | Wave A (moved from wave 2) |
| Settings in reach | Settings from the menu and the pause menu | With the menu skipped on first launch, the first line on screen must name Esc | Wave A |
| Never lose a build | Autosave every two minutes for worlds hosted with "keep this world" | **The quick Play sandbox is hosted without saving** | Wave A |
| Old builds still load | Blueprint and save formats are versioned | No routine test that stored builds load in each new version | Wave 0: keep 20 to 50 stored builds and load them in every run |
| Low form of effects | Particles are reduced on Low | Effect lights are not (item 98) | Wave A |

### 5.3 The effects rule

Applies to waves 2, 3, 4 and 8, and to every effect already in the game.

1. **Linked to success.** Small answer for trying (a click, a small kick), medium for a hit or a placed piece, large only for a finish (a kill, a collapse, a win).
2. **Never cover the result.** No glow, flash, beam, smoke or viewmodel may hide what the action did. Test: from a three-second clip a viewer answers "did it hit?" If answers get worse with an effect, the effect goes [our target, taken from the academic report's suggestion].
3. **A total cap.** The budget already in POLISH.md (about 400 live particles, 8 effect lights, 48 decals) becomes a hard limit, checked in the gate.

What this changes: the physgun shrinks on screen; beam glow must not hide the held prop; muzzle flash must not hide the hit marker; shake stays small and capped; no hit-stop (also unfair with several players). No controlled test of screen shake alone was found, so shake is tuned by play, not by rule.

### 5.4 Response before realism, with budgets

**Animation rule.** Speed and direction change at once; the body catches up. No action waits for a wind-up. Animation changes are judged by people playing two versions, never from video: in the one study on this, watchers preferred the natural motion while players did not notice it and felt better with the snappier one (moderate; one small platformer). Effort goes to readable starts, landings, hits and carried weight.

**Budgets (all [our target]).**

| What | Budget | Source of the figure | How we measure |
|---|---|---|---|
| Press to first reaction, counted inside the game | 3 drawn frames at 60 per second (50 ms), same with 100 ms of pretend network delay | POLISH.md; aiming already suffers at 41 ms local delay (moderate) | Script presses a button on frame N and records the first frame the hand, sound or crosshair changes. Run for each of the ten actions |
| Press to light on the screen, whole chain | 67 ms good, never over 100 ms | Practitioner article (moderate, old hardware) | Phone in slow-motion filming hand and screen, a dozen presses. Tells us about the PC as much as the game; done once per test machine |
| Worst single hitch | None over 75 ms in a busy scene; none at all while aiming or jumping in the test run | 75 ms harmless, 150 ms harmful in a platformer (moderate, 31 players) | Log the longest frame of every minute during the standard run; the gate prints it |
| Frame rate on the development PC | Steady 60 on Medium | Scores flatten at about 60 to 90 (moderate to strong) | Same log. Weak PCs: optimisation stage |
| Retry in Slipstream and races | Under 2 seconds from key to moving | Industry and reviews suggestion | Stopwatch script |

Honest limit: the in-game count leaves out mouse, graphics driver and monitor. It proves the game adds no delay of its own, not that every PC feels instant.

### 5.5 The ten most-used actions of this game

A **full set** for each: (1) the hand or tool moves at once, (2) its own sound, never twice the same, (3) the thing acted on reacts, (4) a small world effect scaled by the effects rule, (5) the crosshair changes only when that informs, (6) when refused: a clear "no" plus a reason in words, (7) other players can see and hear it.

| # | Action | Has today (checked) | Missing for a full set |
|---|---|---|---|
| 1 | Step, jump, land | Steps by ground for everyone, jump sound, dust, forgiving jump | Sound and view dip for ordinary landings; uncrouch feedback |
| 2 | Place a block | Ghost, held block swings, sound in four takes, reason when refused | Visible pop of the placed block; ghost that steps aside in a fight |
| 3 | Break a block | Outline, sound, debris | Stronger debris and flash (noted as too faint); sound by material |
| 4 | Grab and move with the physgun | Instant follow, weight, turning, crosshair ring | Hum while holding; strain when blocked; smaller tool on screen; reason text when refused |
| 5 | Let go, throw, punt | Throw keeps speed; punt has kick and sound | Clear cooldown cue; pitch by weight |
| 6 | Spawn a prop | Ghost in green or red, sound, reason when refused | Shape cue besides colour; rotate sound; tooltips in the menu |
| 7 | Join two things (weld, rope, hinge, wire) | First point marked, live line to the second, spark on success | Reason text when refused; others see only a generic pose |
| 8 | Fire a gun | Kick, flash, tracer, impact, decal | A voice per gun in several takes; crosshair that shows spread and reload; an answer when firing is not allowed |
| 9 | Hit or kill | Hit marker, hit sound, direction arrow for the victim | Kill different by sound and shape |
| 10 | Use (E): door, button, lever, seat, car | Prompt with the key, reasons when dimmed | Enter and exit sounds; engine loop; wheels that turn; prompt out of the driver's view |

Test for each [our target, from the industry report]: a tester names the action with the sound off, and again with eyes shut.

### 5.6 Watching new players

A test a hobby project can repeat.

- **Who:** three to five people who have never seen the game. Each person is "new" only once, so keep a list and do not use them up early. Friends of friends over a join code and a shared screen count, and test joining at the same time.
- **How:** ten minutes, starting from the first launch. Say nothing and answer nothing. Record the screen. Afterwards ask two questions: "what was that game?" and "what do you want to try next?" A vague second answer means curiosity is missing, and curiosity, not stated enjoyment, predicted further play in the large experiment (strong for that game).
- **Tally sheet, one line per person:** seconds until they move something on purpose; seconds until the first laugh or "again"; every stall over ten seconds and what they were looking at; whether they opened settings and found what they wanted; whether they could say a mode's rule after one round.
- **Pass marks [our target, from the reports' suggestions]:** 4 of 5 build or wreck something unaided within 2 minutes; nobody stalls on the same thing as the person before; nobody stops from feeling ill in 20 minutes.
- **When:** after wave A, after wave 4, at the end. Fix the top three stalls each time, nothing else.
- **What not to conclude:** whether people will come back. Seeing a rise in return rate from 11 % to 13 % needs about 4,000 players per version (academic report's calculation). With five testers we learn where people get stuck, which is what we can fix.
- **Children:** only with a parent present and agreeing; watch, do not track.

### 5.7 Safety and trust

| Topic | Exists (checked) | Real gap | Belongs |
|---|---|---|---|
| Losing a build | Autosave for kept worlds; undo; versioned saves | Quick Play sandbox not saved; no stored-builds test | Wave A and wave 0 |
| Mute, block, kick, report | Buttons for each player on the scoreboard; vote kick with rules against abuse; reports go to a server file; bans by identity; host can switch chat off | Whether a block also hides that player's signs, outfit items and horn was not checked; nobody is told when a report arrives; no "beginner-friendly" server label | Small check in wave 1; the rest outside polish |
| Voice | There is no voice chat at all, so nothing can be on by default. Pings and an emote wheel exist | None for polish | Outside polish. If voice is ever added: opt-in, friends first, off in public rooms (adults praise it, parents fear it: strong on both sides) |
| Scripts from other players | Chips run only on the server, in a language with no file or system access | No outside review yet | Outside polish, before sharing opens to strangers |
| Shared models, outfits, blueprints, worlds | Model import off unless the host allows it; size and shape limits on shared items; three reports hide an item; AI access off by default; no hosting of assets by us | Hostile files have not been tried systematically against the loaders | Outside polish: a separate security pass. Two malware outbreaks in one year hurt a 97 % game (reviews: strong) |
| Hand-picked creations | The three house robots and the zoo machines ship in every library | Central picking of player work conflicts with your decision not to host assets | Not planned; the built-in machines play this role |
| Cheating | Server checks as they are | Out of focus by your decision | Not in this plan |
| Telling players what is happening | Nothing in the game | A short note each month (fixed, broken, next) is the cheapest trust-builder found (reviews: strong) | A habit, not code |

---

## 6. Judging the ideas, re-tested

Tier is a recommendation about polish attention. All modes stay separate, as decided.

| Tier | Modes | Verdict against the evidence |
|---|---|---|
| **Front door** | **Sandbox** (the Yard) | **Raised.** The closest case study recovered by putting its sandbox back in front (moderate, recent, its creator's own account) |
| **Showcase** | **Slipstream** | **Confirmed.** Good alone; flow, instant retry and beating your own time are what reviews praise in movement games (moderate) |
| | **Barricade** | **Confirmed.** Has bots already, so it works with one to three people; co-op tension is praised (moderate) |
| | **Contraption Circuit** | **Confirmed with a caveat.** Playable alone against the clock; no AI drivers. Close racing over a network needs care (weak to moderate), which is not polish |
| | **Flood** | **Confirmed with a caveat.** Your idea and the best-looking mode, but it has no bots and is the most likely to be "weak alone" (strong on the problem). Play-test item 9 decides whether it stays in the front row for small groups |
| Showcase candidate | **Build Telephone** (unmerged) | **Strengthened.** Instant rules, funny failure, other people: exactly what party evidence names (moderate) |
| **Solid** | Fort Wars, Prop Hunt, Hide and Seek, Gun Game, Blaster Brawl, King of the Hill, Last Stand, Deadlands, Millrace, Downhill Dash, Turncoat; Time Loop Co-op, Heist Night (unmerged) | **Confirmed.** Deadlands and Millrace carry the named traps of their genres: scope growth for survival, a slow start for automation (one or two cases each) |
| **Basic is fine** | Sky Stack, Last Zone, Relay Rally, Robot League | **Confirmed.** "Modes that never fill" appear in refunds (moderate) |

Every showcase mode now has to pass two extra tests: **fun with one to three people**, and **the rule can be said in one sentence after one round**.

| Tier | Features | Verdict |
|---|---|---|
| **Showcase** | Physgun and tools; block building with ghost; machines you can alter (wheels anywhere, control seat, logic blocks, the zoo's thirty working machines; unmerged); characters and wardrobe | Zoo machines **raised** from basic: starting from a working thing beats a blank page (moderate). Appealing characters matter more than graphics quality (moderate) |
| **Showcase, with a limit** | The Forge | **Contradicted for polish time** (see decision 4) |
| **Solid** | Vehicles, fire and water, electricity, factory, blueprints and ghost plans, impacts break blocks, guns, clips | Clips **lowered** from showcase: built and working, weak evidence that polishing them matters |
| **Basic is fine** | Arcade screens, robots, AI access, server gates, replay table, exhibit stand, overnight machines, lesson worlds | **Confirmed.** Lessons: tutorials helped only the complex game in the large test, so teach machines and logic in place, not walking and building |

---

## 7. The target state after polish

### First ten minutes

- **Launch.** The game picks graphics it can run. No menu the first time: the player stands in the Yard in daylight, physgun in hand, a car and a stack of crates in front of them.
- **First minute.** They grab something and throw it. The tool hums, the crate follows the hand, the stack falls with wood and metal sounds. One line of text names the button; Esc is named too.
- **Minutes two to five.** A working machine nearby invites a change: swap a wheel, flip a switch. Blocks show where they will go and say why not. Nothing on screen overlaps.
- **A friend arrives.** A six-symbol code typed once; they appear, with a line saying what is going on. Either can mute the other in two clicks.
- **First round of a mode.** One sentence of rule, one announcement at a time, a countdown, a clear end, "again?" within seconds.
- **Leaving.** What they built is still there next time.

### Testable targets

| Area | Target | Kind |
|---|---|---|
| Gate | 92 points, every A item; every B item except 70 (if time) and 99, 100 (optimisation stage) | POLISH.md |
| Start | 20 clean starts out of 20 on each machine we can borrow; first run picks a level that holds 30 frames a second or better in the Yard | [our target] |
| Join | Every pair of testers we can find on different home networks connects by code within a minute, or sees a reason | [our target] |
| First minute | 4 of 5 newcomers build or wreck something unaided within 2 minutes | [our target] |
| Ten actions | Full set for each; named by testers with sound off and with eyes shut | [our target] |
| Response and hitches | The budgets of section 5.4 | [our target] |
| Effects | "Did it hit?" answered no worse with effects on than off; caps hold in the storm test | [our target] |
| Showcase modes | Fun with one to three; rule in one sentence; pictures with no overlapping text | Play and pictures |
| Looks | Ten mixed screenshots are recognised as one game by most people asked | [our target, from the reviews report] |
| Comfort | Every camera effect has a switch; nobody stops from feeling ill in 20 minutes | [our target] |

### What will still NOT be at that level

- Frame rate on weak PCs beyond the safety net, download size, server time: the optimisation stage.
- Touch controls and phones: later stages.
- Bots for Flood and races; balance; anti-cheat; voice chat.
- A security review of shared files and scripts.
- Scenery on maps outside the showcase modes; faces; cloth; a clip for every direction of walking.
- Anything that measures or encourages coming back. We will not know from this stage whether people return.

---

## 8. The path: waves, version 2

Sizes are relative. Each wave lists its verdict against the evidence.

| # | Wave | Scope | Done when | Assets | Size | Verdict |
|---|---|---|---|---|---|---|
| 0 | **Measure and watch** | Merge the picks. One command prints the 100-item score, the response count for the ten actions and the worst hitch per minute. Before-pictures of every mode. Stored builds that must load. Prepare the tally sheet | The command runs; pictures stored; sheet printed | none | M | **Confirmed and enlarged** (measure delay and hitches first: academic, strong for shooting) |
| A | **It starts, it joins, it is comfortable** | First-run graphics check and safe start; first launch into the Yard with the physgun selected and toys at the spawn; Continue in the menu; quick Play world saved; clear reasons for failed joins; relay on for testers; bob, reduced-motion and shake slider; Low form for effect lights. Then the **first watching test** | The start, join and first-minute targets of section 7; items 95 and 98 pass | none | M | **New** (reviews: strong on order) |
| 1 | **One screen, one voice** | Screen slots every mode uses; announcement queue; one-line rule card per mode; panel and button motion; hotbar tick; tooltips; reason text for refused tools; hints built from the bound keys; one visual language for usable, dangerous, goal, unbreakable and teammate; loading tip and fade-in; mode front row behind "Play with others" | Items 12, 73 to 78, 80, 90, 93; one picture per mode with no overlap; a newcomer points to the goal within 5 seconds [our target] | none | L | **Confirmed** (clutter: moderate; readability: strong among practitioners) |
| 2 | **Body and camera** | Noise-based shake, small and capped; landing dip and sound; click buffering; uncrouch feedback; death and respawn transition; other players' props drawn every frame. No camera motion the player did not cause, apart from the landing dip, and that has a switch | Items 7, 50, 52, 53, 56 to 60, 63, 83 | none | M | **Confirmed, trimmed** (comfort moved to A; forgiveness already present) |
| 3 | **The ten actions, part one: sound** | For the ten actions only: a voice per gun in three takes, reload, kill sound, physgun hum and strain, landing, engine loop, enter and exit, rotate, pitch on every one-shot, limiter, clean sound table. Enemy steps slightly louder than friends'. Music ducking and extra ambience only if time remains | Items 24, 37, 41 (sound), 45, 64 to 69, 72 | snd_firearms, snd_reload | M (was L) | **Changed** (sound effects help feel: moderate; music uncertain; no proof for staying) |
| 4 | **The ten actions, part two: sight** | Complete the full set of section 5.5: crosshair states, kill shape, answers where firing is silent, placed-block pop, stronger break debris, strain look, smaller physgun, shape cue on the prop ghost. Apply the effects rule to everything old and new. Then the **second watching test** | Items 14, 26, 35, 38, 41 to 44; the "did it hit?" test; caps hold | none | M | **Changed** (regrouped; effects rule: strong for action RPGs) |
| 5 | **Vehicles and machines** | Wheels that turn and steer, for cars and for wheels-anywhere; prompt out of the driver's view; raft sits on the water; a tab of working machines to spawn and alter | Item 62; picture sequence of a turn; a newcomer changes and uses a machine within 5 minutes [our target] | none | M | **Confirmed, enlarged** by the machines tab. Steering already eases with speed |
| 6 | **One look** | The lighting rule and palette for every map; grown bodies as the only default; showcase maps and the three party maps dressed, calmly, with the kits; everything else gets daylight, a sky and a floor that reads. Every addition checked against the hitch log and on Medium | Looks target of section 7; no new hitch over budget | kit_city, kit_nature, kit_scifi, polyhaven, ambientcg | M (was L) | **Changed** (style over fidelity: moderate; clutter: moderate) |
| 7 | **Animation, response first** | No wind-up before any action; landings, hits and carrying read clearly; ledge and ladder fixed where they mislead; air pose. Sideways and backward walking as a cheap blend, not new clips | Players prefer the new version in a two-version try; looks checklist rows | Animation libraries already in | S to M (was L) | **Changed and moved later** (moderate) |
| 8 | **Showcase passes** | Per showcase mode: the one-sentence rule, start and end as moments, fun with one to three, retry under 2 seconds where it applies, mode-specific faults | The showcase tests of section 6 | as wave 6 | M each | **Confirmed**, two tests added |
| 9 | **Sweep of the rest** | Solid and basic modes against the shared layer only | No overlap, start and end sounds, rule card, hint correct | none | S each | **Confirmed** |
| 10 | **Gate run and third watching test** | Full gate, after-pictures, fix the top three stalls, review with you | 92 points; watching test passed; your sign-off | none | M | **Confirmed** |

**Order.** 0, then A. Then 1, 2 and 3 side by side (interface, player and audio code). Then 4. Then 5, 6 and 7 side by side (vehicles, maps, characters). Then 8 and 9 together, then 10.

**Collisions to remove first.** The crosshair is drawn inside the HUD file: split it out at the start of wave 1 so wave 4 does not touch the HUD. The machine parts of the picks and the vehicle code meet in wave 5: merge the picks first. The first-launch change in wave A and the menu work in wave 1 touch the same two files: A goes first.

**For optimisation and mobile later.** Unchanged from version 1: judge looks on Medium too; instanced scenery and textures of 1K or less; every effect born with a Low form and from a pool; agree how other players' props are smoothed with whoever leads optimisation before wave 2 builds it; hints from bound controls; no hover-only cues; anchored screen slots. New: the first-run graphics check is the seed of the later automatic settings, so keep it one small, replaceable piece.

### Added by the owner (2026-12-22): beams come from the tool in the player's hands

Seen by others, the physgun and gravity gun beams start at a fixed point 1.25 m above the player's feet (`tools_game/beam_fx.gd`, `_muzzle()`), not at the tool. Gun shots already start at the gun (`combat/combat.gd`, `_cl_shot_fx`).

| Wave | Item | Done when |
|---|---|---|
| 4 | **Main fix:** for other players use `avatar.muzzle_global()` as the beam start | A second client sees the beam leave the tip of the physgun and gravity gun, standing, walking, crouching, turning, for both body types and at far detail, with no lag behind the hand |
| 4 | The player's own beam in third person starts at the tool in the hand, not at the hidden first-person model | Checked in third person |
| 4 | Others see the short flash of a tool click (weld, rope, paint, remove). Today only the user sees it. Sent by the server, rate limited, inside the effects caps | A second client sees it; no measurable bandwidth jump with 6 players |
| 7 | Arms and upper body turn towards a held object. First check how much already works | The tool points along the beam at any angle |

Replays, clips and the trailer rig must show the same beam start. Film trailer shot A1 again afterwards.

### What the evidence says not to spend time on

- **Realistic animation**, faces, cloth, a separate clip for every direction (moderate).
- **Dressing every map** or raising graphics quality; simple and consistent is enough (moderate).
- **More or louder effects**, hit-stop, bigger shake (strong for action RPGs).
- **More music** before every action has a good sound (moderate).
- **Tutorials for simple things.** Teach only machines and logic, in place (moderate to strong).
- **New creator-tool features during polish** (strong warning, one case; subject to decision 4).
- **Anything to bring players back**: streaks, timed rewards, collectibles off the route, tuned matchmaking. Not in the game, and it stays that way.
- **Measuring return rates** with a handful of testers.
- **Frame rates above about 90**, and perfect behaviour under heavy packet loss for building (weak evidence that building is sensitive to it).
- **Voice chat.**
- **Polishing clips and sharing** beyond what works today (weak to moderate).

---

## 9. Decisions for you (five)

**Owner's answers (2026-12-22): yes to all five.** As put to the owner in chat, "yes" means:
1. First launch skips the menu into the Yard with the physgun in hand; showcase modes first, behind "Play with others".
2. Only the first-run graphics check and the safe start move forward from the optimisation stage.
3. First tests stay on the owner's own network; no relay is switched on or hosted now (relay_address stays empty).
4. New modeller features wait until after polish; the Forge stays a showcase feature and still gets usability fixes.
5. Finish line: 92 points with every essential item, daylight on nearly every map (at most one dusk, one night), grown bodies as the only default, newcomers getting by without help.
   Update (2026-12-23, beta 4): the night maps are Arcade Plaza, and Heist, which is night by default with a day version that the host picks or the players vote for. Heist's day dressing and vault floor are darker than the night ones and must be fixed before the day version counts.

The owner also said: once the survival team (V4) is done, do the full plan with as many agents as needed. The watching tests need real newcomers and stay with the owner.

1. **The first launch skips the menu and lands in the Yard with the physgun in hand; the mode front row moves behind "Play with others".** Recommend yes. Front row: Slipstream, Barricade, Contraption Circuit, Flood, plus Build Telephone if you like it in review. This replaces version 1's decisions 1 and 2.
2. **Pull a small safety net forward from the optimisation stage:** a first-run graphics check and a safe start, nothing more. Recommend yes. Your order puts optimisation after polish; the evidence says a game that will not run is the most common reason to give up, and polish cannot be judged by testers who cannot start it.
3. **Switch a relay on before anyone outside your network tests.** You planned to run a public relay later. Recommend: a small private relay for testers now, or else limit the watching tests to people in the same house.
4. **The Forge during polish.** The closest case study says tools before game was the mistake; you have said the modeller must stay strong. Recommend: it stays a showcase feature, polish spends only on making it fit the screen and on starting from a working model, and new modeller features wait until after polish.
5. **What "polished" means for sign-off, and one look.** Recommend: 92 points with every essential item; the looks rule (daylight everywhere with at most one dusk and one night map; grown bodies as the only default); and the watching test passed. The name can wait if the title stays plain text that is swapped in one place.

---

## 10. Play-test checklist for the beta 3 review (twelve)

| # | Try | Notice |
|---|---|---|
| 1 | Start the game cold on the oldest PC or laptop you can reach | Does it start? How long until you can move? Is the menu itself smooth? |
| 2 | Press Play and time yourself | How many seconds until you have thrown or broken something? Was the right thing in your hand? |
| 3 | Have a friend in another house join by code | First try? If it failed, did the message say why? |
| 4 | Change three settings: a key, the view angle, shake | Under a minute? Anything you looked for and did not find? |
| 5 | Physgun: a crate, then a car; sweep; push into a wall; turn it | Follows the hand? Heavy feels heavy? Does the tool hide what you are holding? |
| 6 | Every tool on a prop, a block and the sky | Always an answer? A reason when refused? |
| 7 | Place and break blocks fast; drag a row; try a blocked spot | Ghost clear? In the way? |
| 8 | Fire all six guns at a bot | Tell them apart by ear? Could you always see whether you hit? |
| 9 | Flood, then Barricade, alone and then with one friend | Is either fun alone? Could you say the rule after one round? Count overlapping texts |
| 10 | Slipstream: one course five times | How fast is "again"? Is this the smoothest thing in the game? |
| 11 | Drive round a bend; then take a zoo machine and change one part | Wheels turn? Did changing the machine feel like play or like work? |
| 12 | Quit from the quick Play sandbox after building something, start again | Is it still there? Then look at ten pictures from different modes: one game or several? |

---

## 11. What remains uncertain

- Everything about feel and timing; the budgets are targets, and nothing has been measured.
- How the game behaves on a weak or old PC, and whether it starts at all on old graphics chips. No picture or test covers anything but High.
- Whether join codes work across real home routers; only simulated routers were tested.
- Load time from launch to the Yard.
- Whether blocking a player hides more than their chat.
- Whether hostile shared files can crash or harm a client.
- The research itself: almost all cases are commercial games; juice findings come from action RPGs, difficulty findings from a school maths game, the refund sample leans on two games, and the academic report did not inspect our build. Where a finding is used outside its genre, the plan says "by analogy".
- Whether any of this makes people return. None of the three reports claims a formula, and all three name luck.

---
## Appendix A: the gate, item by item

State: **Y** checked yes, **y** inferred yes (needs measuring), **N** checked no, **n** partly or probably no, **?** unknown. Paths are under `game/`.

| # | Sev | Item (short) | State | Evidence |
|---|---|---|---|---|
| 1 | A | Primary reacts in 3 frames | y | `tools_game/tool_handler.gd:41` answers in the input event; `combat/weapons.gd:134`; `gfx/block_view.gd:34` |
| 2 | A | Secondary same | y | `tools_game/tool_feedback.gd:118` |
| 3 | A | Reload same | y | same; weapon reload when full stays silent |
| 4 | B | Mouse look same frame | y | `player/local_controller.gd:149`, camera at `:433` |
| 5 | B | Hotbar switch within 100 ms | y | equip motion in `gfx/gun_view.gd` |
| 6 | A | No handler waits for the server | y | tools, blocks and shots answer locally; prop spawn not checked |
| 7 | B | Clicks buffered near cooldown end | N | no buffer anywhere outside jump (`local_controller.gd:5`) |
| 8 | C | Physgun wheel gives sight or sound | ? | no cue in `tool_gun_anim.gd`; the prop itself moves |
| 9 | B | No click over 2 ms | ? | never measured |
| 10 | A | Every tool, button, target gives V and S | y | `tool_feedback.gd:70-112`, tests `tests/b_feel.gd` |
| 11 | A | "Nothing there" identical | Y | `tool_feedback.gd:160` |
| 12 | A | "Not allowed" shows a reason | N | tools: `tool_server.gd:439` gives ring and sound only. Blocks and props do show text (`ui/refusals.gd`) |
| 13 | B | "Too far" differs | Y | `tool_reticle.gd:50` |
| 14 | B | Cooldown on crosshair | N | `ui/hud.gd:219` static cross |
| 15 | A | Tool viewmodel moves | Y | `tools_game/tool_gun_anim.gd` |
| 16 | B | Two-click preview | Y | `tool_feedback.gd:268` |
| 17 | C | Cancel has a sound | y | `tool_feedback.gd:94` |
| 18 | B | Remover and paint outline target | Y | `tool_feedback.gd:258` |
| 19 | B | Others see my tool | n | `player/avatar.gd:197`: physgun, gravity gun, one pose for all other tools |
| 20 | A | Held prop within 0.15 m at 100 ms | y | `tools_game/hold_predict.gd`; `tests/b_feel_net.gd` exists |
| 21 | A | No jump over 0.3 m per frame | y | same |
| 22 | B | Settle time rises with mass | Y | `tools_game/hold_ctrl.gd:8-13` |
| 23 | A | Beam on click at nothing | y | short pulse `tool_feedback.gd:139`, repeats while held `:249` |
| 24 | B | Hum while holding | N | hum starts only when holding nothing (`tool_feedback.gd:243-253`) |
| 25 | B | Held prop can be rotated | Y | hint `tool_handler.gd:60`, `local_controller.gd:146` |
| 26 | B | Strain when blocked | N | no strain code |
| 27 | B | Release keeps velocity | y | `hold_ctrl.gd:11` |
| 28 | A | Punt kick, sound, cooldown cue | y | `tool_feedback.gd:120-143`; the cooldown cue is only "no reaction" |
| 29 | C | Remote beam from the hand | ? | not checked |
| 30 | A | Ghost of the held block | Y | `voxel/block_cursor.gd`, picture `V2/deliver/v2_plan_empty.png` |
| 31 | A | Outline readable dark and light | y | needs two pictures |
| 32 | A | Invalid differs by shape | Y | grey and hatched, `block_cursor.gd:4` |
| 33 | B | Ghost and outline distinguishable | y | |
| 34 | A | Server denial never silent | Y | `voxel/voxel_world.gd:369`, `ui/refusals.gd` |
| 35 | B | Placed block pops; break has debris | n | TODO: flash and debris too faint |
| 36 | B | Block viewmodel moves | Y | `gfx/block_view.gd:34` |
| 37 | C | Prop rotate sound | N | `rotate` in `audio/sfx.gd:21` is never played |
| 38 | B | Ghost fades when sprinting or hurt | N | only a quiet ghost in fast modes (`block_cursor.gd:13`) |
| 39 | A | Every weapon fires with V, S, L | Y | `combat/weapons.gd`, `combat/fx.gd` |
| 40 | A | Hit marker in time | y | `combat/combat.gd:135` |
| 41 | B | Kill differs by sound and shape | N | same `hit` sound; colour only (`combat/hit_marker.gd:25`) |
| 42 | B | Reload shows progress | n | gun tilt only (`weapons.gd:126`) |
| 43 | A | Standard answer when firing is not allowed | N | silent returns `weapons.gd:137-141` |
| 44 | B | Crosshair shows spread or aim | N | `ui/hud.gd:219` |
| 45 | B | No identical shot twice | N | one file per gun type, fixed pitch (`weapons.gd:191`, `data/weapons.json`) |
| 46 | C | Starter gun extra detail | ? | |
| 47 | B | Victim gets direction, sound, flash | Y | `ui/hud.gd:228-241` |
| 48 | A | Flight glides to rest | y | TODO "fixed"; not measured |
| 49 | A | Leaving flight causes no correction | y | TODO "FIXED" |
| 50 | B | Entering flight keeps velocity | y | `local_controller.gd:115` no longer zeroes it |
| 51 | B | Coyote and buffer | Y | `local_controller.gd:5-6` |
| 52 | B | Every fall over 0.4 m has a sound | N | only over 9 m/s (`local_controller.gd:303`) |
| 53 | B | Camera dips on hard landing | N | gun dips, camera does not |
| 54 | B | Steps vary and follow surface | Y | `player/footsteps.gd`, `assets/sounds/mat/` |
| 55 | B | Others' steps audible | Y | `player/footsteps.gd:3` |
| 56 | C | Blocked uncrouch feedback | N | `local_controller.gd:335` |
| 57 | A | Shake noise-based, frame-rate independent | N | `local_controller.gd:442` random per frame |
| 58 | A | Shake setting 0 removes shake | Y | `comfort/comfort.gd:15` (a switch, not a slider) |
| 59 | B | No first-person camera movement except landing | y | |
| 60 | B | FOV eases, one default | Y | `ui/settings_panel.gd:12`, `local_controller.gd:446` |
| 61 | B | Third-person camera never clips walls | y | ray in `local_controller.gd:424` |
| 62 | C | Vehicle camera follows smoothly | ? | play |
| 63 | B | Death and respawn transition | ? | `comfort/spectate.gd` exists; no fade found |
| 64 | A | Every sound name used or removed | N | at least `rotate`; a full check is a wave 0 script |
| 65 | A | Every matrix action has a sound | N | prop rotate, block and tool selection, small landings |
| 66 | B | Master never clips | N | no limiter on any bus |
| 67 | B | Repeated sounds vary | n | tools and steps vary; guns, UI, jumps partly |
| 68 | B | Loops have no seam | ? | listening check |
| 69 | B | World sounds attenuate, own are flat | y | `audio/sfx.gd`, `combat/n_sfx.gd:48` |
| 70 | B | Music ducks under stingers | N | none; music is off by default (`sfx.gd:58`) |
| 71 | C | Prop impacts differ by material | Y | `props/mat_sound.gd` |
| 72 | B | Volume sliders act at once | y | `sfx.gd:49` |
| 73 | A | Every panel has a transition | N | only toasts, notices and the announcement tween |
| 74 | A | Buttons show hover, press, disabled | y | theme styles and sounds (`ui/ui_kit.gd:32`); no press motion |
| 75 | A | Announcements never overlap | N | pictures: `.tools/z_sheet.png`, `V5/deliver/v5_heist_attack_hud.png`, `v5_telephone_build_hud.png`, `v5_timeloop_hud_bridges.png`, `V3/deliver/shot_v3_spot_study.png` |
| 76 | B | Hotbar selection animates and ticks | N | `ui/hotbar.gd:33` swaps a style |
| 77 | B | Numbers ease; health shows recent loss | n | not found |
| 78 | B | Hint updates within 0.2 s | y | `ui/hud.gd:211` |
| 79 | B | Text contrast on bright sky | y | dark panels behind text in all pictures; the big announcement has only an outline |
| 80 | C | Tooltips in the spawn menu | N | tooltips only in Forge and clip editor |
| 81 | B | UI scale 75 to 150 % | n | 80 to 150 (`comfort/comfort.gd:7`) |
| 82 | A | Own blocks, shots, held prop predicted | Y | `hold_predict.gd`, block prediction, local shots |
| 83 | A | Mirrors at render rate | N | `props/prop.gd:294` steps mirrors in the physics tick; players are fine (`player/remote_player.gd:45`) |
| 84 | B | Nothing teleports at 150 ms and 2 % loss | ? | |
| 85 | B | Corrections ease | ? | |
| 86 | B | Lost connection shows within 2 s | Y | `ui/link_banner.gd` from `Proto.PULSE` (630); the banner appeared 1.44 s after the server process was killed (`tests/pl0a_join.sh`) |
| 87 | C | Overlay shows ping | Y | `ui/net_overlay.gd` |
| 88 | B | Late joiners see beams and frozen states | y | `core/game.gd:218` |
| 89 | A | Loading shows progress; cancel works | Y | `ui/loading_screen.gd` |
| 90 | B | World fades in | ? | none found |
| 91 | B | Start, end, win, lose have sight and sound | y | sounds exist; per mode not checked |
| 92 | B | Last-10-seconds cue | n | only in Sky Stack |
| 93 | C | Loading tips | N | |
| 94 | B | Return to menu freezes under 250 ms | ? | |
| 95 | A | Settings for shake, flash, bob, reduced motion | N | shake and flash only (`comfort/comfort_page.gd`) |
| 96 | A | No full-screen flash over 3 per second | ? | |
| 97 | A | No meaning by colour alone | n | ghost and ring use shape; kill marker and team scores use colour |
| 98 | B | Low halves particles, drops effect lights | n | particles yes (`gfx/quality.gd:19`), lights no |
| 99 | B | Effect storm holds 60 fps on the Low machine | ? | optimisation stage |
| 100 | B | Node count returns to baseline | ? | |

## Appendix B: evidence for the access and safety findings, and files per wave

Paths are under `game/`.

| Finding | Evidence |
|---|---|
| Play already starts a sandbox (Yard first, Meadow after) | `ui/ui_root.gd:177-180` |
| Quick Play world is hosted without saving | `ui/ui_root.gd:180` (last argument `persist` is false); autosave only runs for kept worlds, `connect/services.gd:43,107-109` |
| Starting hotbar: grass selected, physgun in slot 5 | `modes/sandbox.gd:13-16` |
| Graphics default is High; no first-run check | `gfx/quality.gd:9` (default 2), `ui/settings_panel.gd:140`; no detection code found by search |
| One renderer, no fallback | `project.godot` `[rendering]` sets only anti-aliasing |
| Relay is built but off | `project.godot:14` `relay_address=""`; `connect/services.gd:154,185`; `docs/RELAY.md` |
| Join failure texts | relay: `connect/relay_client.gd:38-100`, `connect/relay_host.gd:226-227`; direct: one message, `ui/ui_root.gd:147`, `core/net.gd:30` |
| Rebinding, sensitivity, view angle | `ui/settings_panel.gd:3,88` |
| Comfort page | `comfort/comfort_page.gd`, `comfort/comfort.gd:5-22` |
| Mute, block, kick vote, report | `ui/scoreboard.gd:4,148,170`; `connect/social.gd`; `connect/moderation.gd:4-16` |
| Block hides chat (other effects not checked) | `connect/services.gd:113` |
| No voice chat | no microphone code found by search |
| Chips have no file or system access | `logic/bl_std.gd:3`, `logic/logic_api.gd:4` |
| Model import off by default | `forge/forge_io.gd:5`, `forge/forge_manager.gd:278` |
| Limits on shared items | `share/item_check.gd:13-17` |
| Steering eases with speed | `vehicles/vehicle_sim.gd:86` |
| A lag test exists to build on | `tests/h1_lag.gd`, `tests/b_feel_net.gd` |

| Wave | Systems |
|---|---|
| 0 | `tests/b_feel*.gd`, `tests/f2_*.gd`, `tests/h1_lag.gd`, the `*_shot.gd` picture scripts, `ui/net_overlay.gd` (frame time) |
| A | `ui/ui_root.gd`, `ui/main_menu.gd`, `gfx/quality.gd`, `core/config.gd`, `modes/sandbox.gd`, `maps/yard*.gd`, `connect/services.gd`, `comfort/comfort.gd`, `comfort/comfort_page.gd`, `combat/fx.gd` |
| 1 | `ui/hud.gd` (crosshair split out first), `ui/ui_kit.gd`, `ui/hotbar.gd`, `ui/toasts.gd`, `ui/notice_view.gd`, `ui/loading_screen.gd`, `ui/spawn_menu.gd`, `assets/theme/by_theme.gd`, `tools_game/tool_server.gd`, `tools_game/tool_handler.gd` (hints), every mode's client panel, world labels in `mcp/ai_ui.gd`, `logic/`, `factory/machine_view.gd`, `share_builds/` |
| 2 | `player/local_controller.gd`, `props/prop.gd`, `comfort/spectate.gd` |
| 3 | `audio/sfx.gd`, `combat/n_sfx.gd`, `data/weapons.json`, `tools_game/tool_sound.gd`, `tools_game/tool_feedback.gd`, `vehicles/vehicle_manager.gd`, `player/footsteps.gd`, `assets/sounds/` |
| 4 | the new crosshair file, `combat/hit_marker.gd`, `combat/weapons.gd`, `gfx/gun_view.gd`, `tools_game/beam_fx.gd`, `tools_game/tool_view.gd`, `voxel/block_fx.gd`, `voxel/block_cursor.gd`, `tools_game/prop_handler.gd` |
| 5 | `vehicles/`, the picks' machine parts, `ui/use_prompt.gd`, `ui/spawn_menu.gd` (machines tab), `flood/`, `race/` |
| 6 | `maps/*.gd`, `gfx/gfx_env.gd`, `gfx/sky.gdshader`, `ui/skin_picker.gd`, `ui/main_menu.gd` |
| 7 | `humans/`, `player/avatar.gd`, `player/climb.gd` |
| 8 | `maps/yard*.gd`, `flood/`, `modes/slipstream.gd` and `modes/s_*.gd`, `modes/barricade.gd` and `modes/z_*.gd`, `race/` |

## Appendix C: pictures looked at

Beta and earlier: `shots/input_menu.png`, `shots/input_spawnmenu.png`, `deliver/day_cover.png`, `.tools/maps_sheet.png`, `.tools/z_sheet.png` (Barricade, Last Stand), `.tools/k_sheet.png` (depth), `.tools/y_sheet2.png` (Deadlands, Last Zone), `.tools/s_sheet.png` (Slipstream), `.tools/m_sheet.png` (Forge), N0 `shot_h1_cars.png`, `shot_h1_hands_a.png`, `shot_p2_race_ring_drive1.png`, `shot_p2_flood_hud.png`, `shots/ml_valley_hud.png`, and twelve frames of `scratch/clip/town.mp4`.
Picks (unmerged): all eight of V1, four of V2, eight of V3, eight of V5, four of V6. V4 has none.

Research read for version 2: `docs/research/pop_industry.md`, `pop_reviews.md`, `pop_academic.md`, all in full.
