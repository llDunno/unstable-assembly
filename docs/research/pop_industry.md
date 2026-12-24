# What makes a game pop: industry case studies

Research date: 22 December 2026. Lens: developer postmortems, talks and their write-ups, platform documentation, published analytics, practitioner essays. Player reviews and academic papers are covered elsewhere.

## Short summary

1. **Fast and responsive beats fancy.** The clearest before/after case is Rocket League. It is close to the same game as its failed predecessor, but ran at 60 frames a second instead of 30, with simpler choices, better servers, better timing and a free launch on PS Plus. Frame rate was one of several changes, not the only one.
2. **The first five minutes decide a lot.** Roblox tells creators to reach the fun in five minutes or less, and counts leaving within 60 seconds, or within 3 minutes, against a game.
3. **A big menu is not a welcome.** The follow-up to Garry's Mod launched badly in 2026. Its creator blamed too much work on tools, too little on a game, and poor discovery. This is the most relevant warning we found for a many-mode sandbox.
4. **Friends make the content.** Lethal Company, Peak, Among Us and Human: Fall Flat all lean on people being funny together. Low-cost art did not stop them.
5. **"Feel" is many small things stacked:** forgiving jumps, quick response, camera, sound, and reactions from whatever you hit. No single effect does it.
6. **Fun and polish are not enough to keep players.** Splitgate and Knockout City were liked and still shrank. Reasons given include thin onboarding and progression, crowded markets, team size and running costs.
7. **Luck is real.** The makers of Rocket League, Among Us, Lethal Company and Vampire Survivors all say so. Treat hits as proof that something can work, not that it will.

### How to read this

- **Strong:** several independent developers agree, or a clear case plus platform-scale practice. **Moderate:** one or two credible first-hand accounts. **Weak:** one opinion, a secondary account, or a pattern we inferred.
- "Strong" here still means practitioner evidence. Almost none of it is a controlled experiment.
- Pages were read through a tool that extracts and summarises page text. "Read" in the source list means the tool returned the substance of the page, not that every line was checked by eye. Check the original before quoting a number publicly.
- **[Our target]** marks a number we propose for testing. It does not come from a source.

## Findings by theme

### 1. The first ten minutes

- **Reach the fun in about five minutes; keep teaching short; celebrate the first completed loop.** Evidence: moderate to strong (platform guidance from a company with a very large data set, but the supporting data is not published). [Roblox retention guide](https://create.roblox.com/docs/production/analytics/retention), [Roblox onboarding guide](https://create.roblox.com/docs/production/game-design/onboarding)
- **Very early exits matter.** Roblox lists first-play bounce among its most important ranking signals, split into under 60 seconds and 61-180 seconds. Evidence: strong that Roblox uses it; moderate as a general measure of quality. [Roblox discovery](https://create.roblox.com/docs/discovery)
- **Players need an early win.** Steve Swink argues that people need to feel successful within the first couple of minutes. Evidence: moderate (expert essay). [Principles of Virtual Sensation](https://www.gamedeveloper.com/design/principles-of-virtual-sensation)
- **Show what the game really is, first.** Factorio's team found its tutorial opened with hand mining, took roughly 30-45 minutes to reach automation, and spread information over three channels. Evidence: moderate. [Factorio FFF-241](https://factorio.com/blog/post/fff-241)
- **A well-liked opening can still be the wrong one.** Factorio later removed a replacement introduction despite very positive feedback, because it was expensive and promised a different game. Evidence: moderate. [Factorio FFF-342](https://cf-www.factorio.com/blog/post/fff-342)
- **Watch real players early, often and silently.** Portal testing began in week one with one half-finished room, and ran nearly weekly. Evidence: strong; three write-ups agree. [GMTK on Valve](https://gmtk.substack.com/p/valves-secret-weapon), [Faliszek](https://www.gamedeveloper.com/game-platforms/valve-s-faliszek-playtesters-aren-t-idiots-it-s-you), [Portal at GDC](https://www.gamedeveloper.com/game-platforms/best-of-gdc-the-secrets-of-i-portal-i-s-huge-success)

### 2. Teaching without a tutorial

- **Clean up the space so the lesson is visible.** Portal swapped cluttered rooms for clean ones after players missed key objects. Evidence: moderate to strong. [GMTK on Valve](https://gmtk.substack.com/p/valves-secret-weapon)
- **Make the level require the move.** Titanfall players did not trust wall-running and jumped off early; early forced wall-runs fixed that. Tilting the camera before contact also helped. Evidence: moderate. [Titanfall controls interview](https://www.gamedeveloper.com/design/designer-interview-getting-i-titanfall-i-s-controls-just-right)
- **Start creators from something that already works.** Dreams had beginners alter ready-made pieces before building from nothing, and preferred gestures to long menus. Evidence: moderate for the method. Note that Dreams' own live support later ended, so good tools did not guarantee an audience. [Dreams toolset interview](https://gamedeveloper.com/design/how-media-molecule-designed-a-fun-and-robust-toolset-for-i-dreams-i-)
- **Reuse a tiny set of inputs.** Jackbox uses only drawing, choosing and typing, one task at a time, so learning one game teaches the rest. Evidence: moderate. [Jackbox design](https://builtin.com/articles/jackbox-games-design-party-pack)

### 3. Responsiveness and movement

- **Response time.** A practitioner article measured games with a camera. Its advice: about 3/60 s (50 ms) is ideal at 60 fps, 4/60 s (67 ms) is acceptable, 6/60 s (100 ms) is a good target at 30 fps, and 12/60 s (200 ms) is too long. Evidence: moderate, old hardware. [Measuring responsiveness](https://www.gamedeveloper.com/design/measuring-responsiveness-in-video-games)
- **Slow games can still be hits.** The same article measured Halo 3 at about 8-10/60 s (133-167 ms) and GTA IV at about 10/60 s (167 ms). Low latency helps; it is not a requirement for success.
- **Competitive players notice tiny changes.** Riot reports that skilled players in blind tests could detect about 10 ms of change in peeker's advantage (the edge a moving attacker has over a waiting defender). It aims for 35 ms round trip for 70% of players, with 128 updates a second. Evidence: moderate, one studio, expert players. [Riot netcode](https://www.riotgames.com/en/news/peeking-valorants-netcode)
- **Forgive near misses.** Celeste uses a grace period after leaving a ledge ("coyote time"), remembers early jump presses, nudges players round corners, lowers gravity at the jump peak and keeps momentum from moving platforms. The author gives distances (wall jump from 2 pixels; about 5 for the special version, in a 320x180 game) but not the ledge time. Evidence: strong that these are standard and useful. [Celeste and Forgiveness](https://maddymakesgames.com/articles/celeste_and_forgiveness/index.html)
- **Starting number for ledge grace: about 0.1-0.2 s.** Evidence: moderate to weak (a teaching site, not a study). A fast 3D game may need the low end so mid-air jumps do not look odd. [GDQuest](https://www.gdquest.com/library/glossary/coyote_time)
- **Speed has to have a purpose.** Titanfall's wall-run became worthwhile because it gave a boost, and jumping off gave more. Skilled movement reached up to 30 mph, over double sprint speed. Evidence: moderate. [Titanfall](https://www.gamedeveloper.com/design/designer-interview-getting-i-titanfall-i-s-controls-just-right)
- **Tie vehicle turning to speed.** Halo's Warthog was easier to control and felt faster after this. Evidence: moderate. [Griesemer interview](https://www.engadget.com/2011-07-14-half-minute-halo-an-interview-with-jaime-griesemer.html)

### 4. Impact, camera and "juice"

- **Stack small changes.** Vlambeer's well-known talk improves a dull shooter with about 30 tweaks, including nudging the screen against the direction of fire. Evidence: moderate to strong. [Vlambeer write-up](https://gamedeveloper.com/design/vlambeer-co-founder-shares-advice-on-building-better-action-games)
- **Guns: treat the parts as one system.** Practitioners list hand motion, weapon motion, camera kick, recoil, flash, short smoke, and different impact effects. One studio resets sideways recoil faster than vertical so rapid fire stays controllable. Evidence: moderate; no timings given. [The Astronauts](https://www.theastronauts.com/2019/03/making-gun-come-to-life/), [Tools of Destruction](https://gamedeveloper.com/design/tools-of-destruction-creating-the-perfect-shooter-firearm)
- **Hit-stop (a tiny freeze on contact) needs care in multiplayer.** Sakurai scales it with damage, caps it, and holds back in Smash because a frozen pair is open to a third player. Evidence: moderate, unofficial fan translation. [Sakurai column](https://sourcegaming.info/2015/11/11/thoughts-on-hitstop-sakurais-famitsu-column-vol-490-1/)
- **Camera motion can make people ill.** A Titanfall developer says any view movement the player did not cause can trigger sickness. Valve cut a wall-walking paint after testers felt queasy. Evidence: moderate to strong. [Titanfall](https://www.gamedeveloper.com/design/designer-interview-getting-i-titanfall-i-s-controls-just-right), [GMTK on Valve](https://gmtk.substack.com/p/valves-secret-weapon)
- **Vary the good bit.** The "30 seconds of fun" line is usually misquoted. Griesemer says the missing half was about changing the place, weapons, vehicles and enemies around it. Evidence: strong that this is what he meant. [Interview](https://www.engadget.com/2011-07-14-half-minute-halo-an-interview-with-jaime-griesemer.html)

### 5. Sound

- **Mix by danger, not by loudness.** Overwatch boosts enemies who are near, looking at you or shooting at you and lowers the rest; enemy footsteps are louder than allies'. Sound also bends round walls. Evidence: moderate to strong. [PC Gamer, partial](https://pcgamer.com/how-overwatch-uses-sound-to-pinpoint-threats-you-cant-see), [GDC write-up](https://gamedeveloper.com/audio/video-how-i-overwatch-i-was-designed-so-people-could-play-by-sound-)
- **Use material rules to avoid thousands of recordings.** Unpacking first faced a 75,000-file plan. It shared material sounds, let the softer material decide the result, and added small "sweetener" layers. It still ended above 14,000 files. The speed of movement changed the sound. Evidence: moderate, and very practical for a block game. [Unpacking audio](https://www.gamedeveloper.com/marketing/auditory-tales-from-the-making-of-zen-puzzler-unpacking)
- **Short sounds feel quick.** Unpacking kept pick-up sounds short to match a one-frame pick-up. Evidence: moderate. Same source.

### 6. Readability

- **Outline what matters.** Left 4 Dead added see-through teammate outlines because testers could not find friends in trouble. Evidence: moderate to strong. [GMTK on Valve](https://gmtk.substack.com/p/valves-secret-weapon)
- **Mark what cannot break.** Teardown limits unbreakable things to rock and ground so the rule stays clear. Evidence: moderate. [Teardown design notes](https://blog.voxagon.se/2020/11/05/teardown-design-notes.html)
- **A stranger should follow the route first time.** Trackmania asks for clear jumps, signs and scenery that guide, visible checkpoints and no required tricks. Evidence: moderate to strong (a working rule for a large map library). [Weekly Shorts guidelines](https://doc.trackmania.com/create/map-review/weekly-shorts-guidelines/)
- **Tiny visual edits can break play.** A changed texture hid a ladder and ruined a Left 4 Dead test. Evidence: moderate. [Faliszek](https://www.gamedeveloper.com/game-platforms/valve-s-faliszek-playtesters-aren-t-idiots-it-s-you)

### 7. Social play and shareable moments

- **Build for stories, not scripted jokes.** Lethal Company mixes fear with silliness, limits voice by distance and separates the group. Evidence: moderate (developer interview plus the author's view). [Push to Talk](https://www.pushtotalk.gg/p/how-lethal-company-sold-10-million-copies)
- **Rounds should be simple, replayable and capable of a one-in-a-million moment.** This was Fall Guys' stated aim, with deliberately uneven difficulty, and failure that feels like your own fault. Evidence: moderate. [Fall Guys Q&A](https://gamedeveloper.com/design/q-a-designing-for-seasons-in-bumbling-platform-royale-i-fall-guys-i-)
- **Small end-of-round rules create drama.** Rocket League ends only when the ball lands, which allows goals at zero seconds. Evidence: moderate. [Rocket League](https://www.gamedeveloper.com/business/smart-calls-timing-luck-poverty-how-i-rocket-league-i-succeeded)
- **Support people without microphones.** Respawn muted testers and gave them random names for a month to tune Apex's pings. Evidence: moderate to strong. [Respawn](https://gamedeveloper.com/design/respawn-played-with-muted-mics-to-get-i-apex-legends-i-smart-comms-system-just-right)
- **Friendship needs repeated meetings.** A practitioner report recommends recognisable players, shared places, regular events, reuniting past teammates, low-risk emotes, and opt-in voice with strong blocking. Evidence: moderate. [Friendship patterns](https://gamedeveloper.com/design/game-design-patterns-for-building-friendships)
- **Add co-op if players keep asking.** Human: Fall Flat's creator had not planned it, added it by request, and later saw a strong second wave. Cause is not proven. Evidence: moderate. [Human: Fall Flat](https://www.gamedeveloper.com/business/-i-human-fall-flat-i-dev-credits-community-feedback-for-success)

### 8. Session loops and return visits

- **Most players do not come back, even to decent games.** GameAnalytics' 2026 report (via a newsletter) puts PC day-one return at about 15-16% for the *top quarter* of titles. Mobile's top quarter is just above 30%; median mobile day 7 is just under 4%. Median PC session is 18 minutes. Evidence: moderate to strong; the PC sample (3,582 games) includes very small games. [Summary](https://gamedevreports.substack.com/p/gameanalytics-mobile-and-pc-game)
- **Short, repeatable attempts work.** Trackmania's Weekly Shorts cap a strong run at about 20 seconds. Crossy Road's makers credit the "one more go" urge and beating friends. Evidence: moderate. [Trackmania](https://doc.trackmania.com/create/map-review/weekly-shorts-guidelines/), [Crossy Road](https://www.pocketgamer.biz/making-of-crossy-road/)
- **Optional goals bring people back to old places.** Teardown uses optional targets and better tools to make old missions fresh. Its designer says this loop still needed work. Evidence: moderate. [Teardown](https://blog.voxagon.se/2020/11/05/teardown-design-notes.html)
- **A steady rhythm of small updates.** Roblox suggests small ones every 2-4 weeks and larger ones every 2-3 months. Evidence: moderate, and heavy for a small team. Fall Guys took about two years to make 25 launch rounds. [Roblox](https://create.roblox.com/docs/production/analytics/retention), [Fall Guys](https://gamedeveloper.com/design/q-a-designing-for-seasons-in-bumbling-platform-royale-i-fall-guys-i-)

**Practices to skip, especially as children may play:** loot boxes, streaks that punish a missed day, limited-time pressure, timed return rewards, paid advantages, and near-miss gambling effects. Some games cited here use such things (Crossy Road's six-hour gifts, season passes in Roblox's guide, slot-machine-inspired chests in [Vampire Survivors](https://gamedeveloper.com/design/vampire-survivors-development-sounds-like-an-open-source-fueled-fever-dream)). Their success is not a reason to copy them. Our game is free and non-commercial, so it has little reason to.

### 9. Player-made content and discovery

- **It can become a huge share of play.** Epic says creator-made islands were 36.5% of Fortnite playtime in 2024. Evidence: strong for the figure as Epic's own claim, seen through press. [Tubefilter](https://www.tubefilter.com/2025/01/23/fortnite-epic-games-creator-payouts-2024/)
- **Attention is very uneven.** The same report shows about 70,000 paid creators but only 37 above $1 million. That measures money, not play, but suggests most work gets little notice. Evidence: moderate.
- **People need to do some picking.** Dreams had staff searching new work, making playlists and avoiding the same few names. Trackmania picks one community map a day, and gives everyone the same map and leaderboard. Evidence: moderate to strong. [Dreams curation](https://www.gamedeveloper.com/marketing/ad-infinitum-handling-community-curation-on-a-cosmic-scale-in-dreams), [Track of the Day](https://doc.trackmania.com/play/what-is-totd/)
- **Rank by whether people return, not by clicks.** Roblox widened its window from 7 to 28 days and says overvaluing short-term engagement hurt retention. Evidence: moderate. Roblox also ranks on spending, which we should not copy. [Roblox newsroom](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox)

### 10. Many-mode games

- **A wall of choices is a poor start.** s&box creator Garry Newman: "You can't land people on a menu of 60 games and say have fun." Evidence: strong as a first-hand warning, one case. [Dexerto](https://www.dexerto.com/gaming/gmod-creator-ashamed-by-new-game-reviews-as-it-hasnt-taken-off-3419079/)
- **Its repair was to return to the sandbox.** The team put the sandbox back in focus, restored addons and Workshop, changed off-putting characters and improved performance. Newman says reviews then turned positive. Evidence: moderate, very recent, his own account. [80.lv](https://80.lv/articles/garry-s-mod-successor-s-box-is-now-free-to-play/), [PC Gamer](https://www.pcgamer.com/software/platforms/we-probably-made-an-easy-and-fun-to-use-game-engine-at-the-worst-time-in-human-history-garrys-mod-successor-s-and-box-goes-free-to-play/)
- **Pick a few from many.** Jackbox keeps about 50 ideas and ships five per pack. Evidence: moderate. [Jackbox](https://builtin.com/articles/jackbox-games-design-party-pack)
- **Share one set of verbs.** Jackbox shares inputs and Fall Guys shares one body and moves. Our inference: 30 modes can feel like one game if they use the same movement, tools and signals. Evidence: weak to moderate.
- **Too many queues split players.** Search results pointed to official Battlefield 6 and Halo Infinite statements on this, but we could not open the pages. Evidence: weak here; sensible, and easy to test.

### 11. What small teams got the most from

| Team | What paid off | Source |
|---|---|---|
| Peak | Mostly built in a month-long jam, under $200,000, about hanging out. 2 million sold in nine days. | [Inverse](https://www.inverse.com/gaming/peak-steam-landcrab-friendslop-update-interview-nick-kaman-pc) |
| Valheim | Cut from MMO ideas to small groups. Limited 3D skills led to a quick, distinctive style. | [PCGamesN](https://www.pcgamesn.com/valheim/indie-game-works-chapter) |
| Vampire Survivors | Free and ready-made sprites, open-source engine. A YouTuber's video set off sales. | [Game Developer](https://gamedeveloper.com/design/vampire-survivors-development-sounds-like-an-open-source-fueled-fever-dream) |
| Gang Beasts | Grew from game-jam physics and one very simple premise. | [bit-tech](https://bit-tech.net/reviews/gaming/pc/interview-gang-beasts/1/) |
| Portal | About ten people, ruthless cutting. | [Game Developer](https://www.gamedeveloper.com/game-platforms/best-of-gdc-the-secrets-of-i-portal-i-s-huge-success) |
| Crossy Road | Twelve weeks (planned six), clear shapes, one simple action. | [GameAnalytics](https://gameanalytics.com/case-studies/hipster-whale/) |

Common thread (our reading, moderate): one clear idea, one consistent look, early testing, and effort spent on what players touch every few seconds.

## Differences by genre

| Genre | What mattered most in the cases | Main trap |
|---|---|---|
| Sandbox / creation | A toy that is fun at once; easy first creation; curation | Building an engine and forgetting the game (s&box) |
| Party / social | Instant rules, funny failure, other people | Novelty fades; rounds are slow to make |
| Shooter | Response time, clear sound, weapon feedback | Fun alone does not hold players (Splitgate) |
| Movement | Forgiveness, momentum, camera that explains | Players not trusting the move; sickness |
| Survival | Small groups, clear step-by-step goals, distinct look | Scope growth |
| Automation | Reach the first machine quickly; teach ideas, not recipes | Slow hand work first (Factorio's old tutorial) |
| Cozy | Remove what does not serve the feeling; tactile sound | Adding scores and failure by habit |
| Puzzle | Clean rooms, one idea at a time | Clutter |
| Mobile | One simple action, short tries, clear shapes | Manipulative return hooks |

Automation, cozy and survival rest on only one or two well-read cases each.

## Differences by age

- **Ages 3-8:** simple taps, swipes and drags; avoid precision and two-handed control. Touch targets at least 2 x 2 cm for young children, against 1 x 1 cm for adults. Evidence: moderate to strong. [NN/g](https://www.nngroup.com/articles/children-ux-physical-development/)
- **Ages 9-12:** dragging and scrolling become practical; by about 11, children manage the same physical actions as adults. That does not make open voice chat suitable for them. Same source.
- **Teens and young adults:** the friend-comedy games suggest hanging out matters, but no source here gives a clean age breakdown. Evidence: weak.
- **Broad ages:** Unpacking was designed to be completed by people from 5 to 75, with no fail states or scores. Evidence: moderate for intent. [Unpacking pillars](https://www.gamedeveloper.com/design/unpacking-the-design-pillars-of-a-chill-puzzle-game)
- **Older players:** AARP surveys appear to say many people over 50 feel games are not made for them and find them complicated. We could not open the AARP pages, so treat this as unverified. Adjustable text, camera, controls and difficulty are safe choices in any case.

## Failures and fades

| Game | What happened | Reasons given | Lesson |
|---|---|---|---|
| **s&box** (2026) | Poor reviews and low player counts at launch; free from December | Tools before fun, poor discovery, disliked characters | Put a good sandbox in front of the platform |
| **Splitgate 1 / 2** | First flopped in 2019, boomed in 2021. The second launched in June 2025 and returned to beta in July | Scope, staff growth from 15 to almost 200, login failures, messaging, server costs up to $700,000 in launch month | A fun core needs onboarding, staying small and cheap hosting |
| **Knockout City** (2021-23) | Liked, over 12 million players reported, closed | Needed big changes to attract and keep players, too small a team (search summaries only) | A large total says little about who stays; leave people a private server |
| **Supersonic Acrobatic Rocket-Powered Battle-Cars** (2008) | Sold poorly, though near-identical to Rocket League | 30 fps, weaker online play, little polish or marketing, bad name | Execution and access can decide the fate of a good idea |
| **Fall Guys** | Huge launch, then a fade | No developer account found; content pace is a likely factor | Novelty needs a cheap source of new rounds |
| **Dreams** | Admired tools, live support ended | No official postmortem found | Great tools do not create an audience |
| **LawBreakers, Concord** | Closed quickly | Crowded market and weak difference are the usual explanations (search summaries only) | Be clearly different in one sentence |

Sources: [Dexerto](https://www.dexerto.com/gaming/gmod-creator-ashamed-by-new-game-reviews-as-it-hasnt-taken-off-3419079/); Splitgate from [Game Developer](https://www.gamedeveloper.com/business/splitgate-developers-1047-games-reveal-they-are-still-around-in-postmortem-assessment), [Inven Global](https://www.invenglobal.com/articles/30056/splitgate-studio-1047-games-publishes-postmortem-now-down-to-about-25-staff) and [Digital Trends](https://www.digitaltrends.com/gaming/splitgate-one-year-later-post-mortem/); [Rocket League](https://www.gamedeveloper.com/business/smart-calls-timing-luck-poverty-how-i-rocket-league-i-succeeded).

### Where success looks like timing, streamers or luck

- **Among Us** released in 2018 and exploded in mid-2020 after Korean and Brazilian creators, an itch.io feature, a Steam deal, a 75% sale and a Twitch wave. The developer also credits patience, updates and strong retention. [Game Developer](https://gamedeveloper.com/business/behind-the-dizzying-ride-to-the-top-for-among-us), [How To Market A Game](https://howtomarketagame.com/2020/09/14/among-us-the-4-lessons-of-their-viral-success/)
- **Rocket League** had about 6 million downloads from its PS Plus launch and a quiet release window. Its design director openly credits luck and timing.
- **Lethal Company** was its maker's 20th game. Practice helped; he still calls the scale rare and lucky.
- We mostly hear from winners. Many games with good jumps, screen shake and voice chat vanished without a postmortem.

## Where sources disagree

1. **Polish or speed?** Rocket League credits polish. Peak was mostly a one-month project, and Lethal Company's roughness is seen as charm. Likely answer: polish control and clarity; let looks be simple.
2. **One mode or many?** Rocket League credits one mode and one layout. Garry's Mod, Roblox and Fortnite live on variety. Likely answer: one obvious starting place, with variety behind it.
3. **How much does latency matter?** Riot fights for 10 ms; Halo 3 sold on 133-167 ms. It depends on competition and on camera control.
4. **Follow player feedback?** Human: Fall Flat's maker credits it. Factorio removed something players loved, and Valve trusts behaviour over opinions. Likely answer: trust reported problems, not proposed fixes.
5. **Hit-stop:** a staple of one-on-one fighters, risky in group fights.
6. **Return hooks:** platform guides recommend passes, frequent rewards and spending. That conflicts with our values, and we side against them.
7. **Craft or luck?** The author of the Lethal Company piece rejects the "lucky break" story; the developer calls it lucky. Both can be true.

## What this means for our game

Ranked by impact against effort. Tests are proposals.

| # | Do this | Impact / effort | Evidence | How we know it worked |
|---|---|---|---|---|
| 1 | **Silent new-player tests every week.** Watch 3-5 people who have never seen it, say nothing for ten minutes, fix the top three sticking points. | High / low | Strong | [Our target] 4 of 5 build or wreck something without help inside 2 minutes; fewer stalls each week |
| 2 | **One front door.** Start in a live sandbox with a fun tool already in hand and one "Play with others" button. Put the full mode list one step deeper. | High / low-medium | Strong warning, few cases | [Our target] first funny physics event within 60 seconds; under 10% leave in the first 3 minutes |
| 3 | **Forgiving movement.** Ledge grace from 0.10 s, early-jump memory from 0.10 s, corner nudge, ledge help, kept momentum from moving machines. | High / low | Strong for the idea, moderate for numbers | Fewer "I pressed jump!" moments; blind A/B with 8 testers prefers it |
| 4 | **Set a response budget.** Steady 60 fps on the target PC. Show movement, tool and gun reactions on the player's own screen at once, before the server replies. | High / medium-high | Strong for direction, moderate for thresholds | [Our target] button to visible reaction 67 ms or less, never above 100 ms, also with 100 ms of simulated network delay |
| 5 | **Polish the ten most-used actions, not everything.** Give jump, land, place, break, grab, throw, shoot, hit, enter vehicle and switch-on the same set: motion, sound, particle, camera, object reaction. | High / medium | Moderate to strong | Side-by-side clips; testers can name the action with the sound off, and again with the picture off |
| 6 | **Readability pass.** One consistent look each for usable, dangerous, goal, unbreakable and teammate. Teammate outlines when they need help. | High / medium | Strong | New player points to the goal within 5 seconds in every mode [our target] |
| 7 | **Sort the modes into tiers.** Choose 5-6 for the front list, rotate the rest, keep all in private games. Every mode shares controls and signals and has a one-line rule. | High / low-medium | Moderate | 4 of 5 newcomers can say the rule after one round; featured queues fill faster |
| 8 | **Sound by material and by danger.** Build impact sounds from material pairs plus size and speed. Boost nearby threats and lower the rest. | High / medium | Moderate to strong | Testers point toward an unseen enemy and name wood, metal or glass by ear |
| 9 | **Short rounds, instant retry, funny failure.** Quick reset, uneven difficulty, let a last throw or falling object finish after the clock hits zero. | Medium-high / low-medium | Moderate | [Our target] retry under 2 seconds; most groups choose another round unprompted |
| 10 | **Talk without a microphone, then careful voice.** Pings and emotes first. Nearby voice opt-in, off by default for young players, with easy mute, block and report. | High / medium | Moderate | A team finishes a co-op task with mics off, in a repeat of Respawn's test |
| 11 | **Create by changing, not from blank.** Offer a working car, door, trap and machine to alter in one or two steps. | Medium-high / medium | Moderate | 4 of 5 newcomers change and use a machine within 5 minutes [our target] |
| 12 | **One hand-picked creation a day or week.** Published checklist: loads, can be restarted, clear route, clear goal. Rotate creators and include beginners. No rewards for daily attendance. | Medium-high / low-medium | Moderate to strong | Share of players trying a community build; number of different creators featured |
| 13 | **Comfort settings from the start.** Sliders for shake, bob, camera tilt, flash and view angle; text size; simple controls. Never freeze or shake everyone for one player's hit. Plan 1 cm touch targets, 2 cm for young children. | Medium / low | Moderate to strong | No tester stops from sickness in 20 minutes; all effects can be turned off |
| 14 | **Work with few players and low cost.** Good with 1-4 people, bots where sensible, player hosting, a private server that outlives us. | High later / medium-high | Moderate | Every front-list mode is fun with 3 people; hosting cost stays flat as players grow |
| 15 | **Make moments easy to share.** Quick clip or replay of the last seconds, clean view without menus, clear silhouettes. | Medium / medium-high | Weak to moderate | A tester saves a clip in two actions; people share without being asked |

**Suggested order:** 1, 2, 3 and 13 first (cheap); then 4-6 and 8 as the main polish stage; 7 alongside; 9-12 after that; 14 as a standing rule; 15 last.

**State to aim for after polish:** a newcomer lands in the sandbox, does something funny within a minute, understands any featured mode from one line, never feels cheated by a jump, and can play with friends without a microphone.

## Sources

"Read" means the page text was retrieved and extracted in substance. Years marked ~ are inferred or were not shown.

| # | Source | Author / organisation, year | Access |
|---|---|---|---|
| 1 | [Celeste and Forgiveness](https://maddymakesgames.com/articles/celeste_and_forgiveness/index.html) | Maddy Thorson, ~2020 | Read |
| 2 | [Onboarding](https://create.roblox.com/docs/production/game-design/onboarding) | Roblox, current docs | Read |
| 3 | [Retention](https://create.roblox.com/docs/production/analytics/retention) | Roblox, current docs | Read, key claims rechecked |
| 4 | [Discovery](https://create.roblox.com/docs/discovery) | Roblox, current docs | Read, key claims rechecked |
| 5 | [Optimizing discovery](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox) | Roblox, 2026 | Read |
| 6 | [FFF-241 New player experience](https://factorio.com/blog/post/fff-241) | Wube, 2018 | Read |
| 7 | [FFF-342 The new old tutorial](https://cf-www.factorio.com/blog/post/fff-342) | Wube, 2020 | Read |
| 8 | [Teardown design notes](https://blog.voxagon.se/2020/11/05/teardown-design-notes.html) | Dennis Gustafsson, 2020 | Read |
| 9 | [Mobile and PC benchmarks 2026](https://gamedevreports.substack.com/p/gameanalytics-mobile-and-pc-game) | GameDev Reports on GameAnalytics, 2026 | Read; secondary, charts not visible |
| 10 | [How Lethal Company sold 10 million copies](https://www.pushtotalk.gg/p/how-lethal-company-sold-10-million-copies) | Push to Talk, year not shown | Read; sales are an estimate |
| 11 | [Vlambeer on better action games](https://gamedeveloper.com/design/vlambeer-co-founder-shares-advice-on-building-better-action-games) | Game Developer, ~2013 | Read; talk not watched |
| 12 | [Fall Guys Q&A](https://gamedeveloper.com/design/q-a-designing-for-seasons-in-bumbling-platform-royale-i-fall-guys-i-) | Game Developer with Joe Walsh, ~2020 | Read |
| 13 | [Peeking into VALORANT's netcode](https://www.riotgames.com/en/news/peeking-valorants-netcode) | Riot, 2020 | Read; recheck on mirror timed out |
| 14 | [Titanfall's controls](https://www.gamedeveloper.com/design/designer-interview-getting-i-titanfall-i-s-controls-just-right) | Game Developer with Respawn, 2017 | Read |
| 15 | [Half-Minute Halo](https://www.engadget.com/2011-07-14-half-minute-halo-an-interview-with-jaime-griesemer.html) | Engadget with Jaime Griesemer, 2011 | Read |
| 16 | [Among Us: 4 lessons](https://howtomarketagame.com/2020/09/14/among-us-the-4-lessons-of-their-viral-success/) | How To Market A Game, 2020 | Read |
| 17 | [Among Us' dizzying ride](https://gamedeveloper.com/business/behind-the-dizzying-ride-to-the-top-for-among-us) | Game Developer with Innersloth, 2020 | Read |
| 18 | [Curation in Dreams](https://www.gamedeveloper.com/marketing/ad-infinitum-handling-community-curation-on-a-cosmic-scale-in-dreams) | Game Developer with Media Molecule, year not shown | Read |
| 19 | [Dreams toolset](https://gamedeveloper.com/design/how-media-molecule-designed-a-fun-and-robust-toolset-for-i-dreams-i-) | Game Developer with Media Molecule, 2019 | Read |
| 20 | [1047 Games postmortem news](https://www.gamedeveloper.com/business/splitgate-developers-1047-games-reveal-they-are-still-around-in-postmortem-assessment) | Game Developer, 2026 | Read; original post not opened |
| 21 | [1047 Games postmortem](https://www.invenglobal.com/articles/30056/splitgate-studio-1047-games-publishes-postmortem-now-down-to-about-25-staff) | Inven Global, 2026 | Read; secondary |
| 22 | [Splitgate one year later](https://www.digitaltrends.com/gaming/splitgate-one-year-later-post-mortem/) | Digital Trends with Ian Proulx, ~2022 | Read |
| 23 | [s&box reviews](https://www.dexerto.com/gaming/gmod-creator-ashamed-by-new-game-reviews-as-it-hasnt-taken-off-3419079/) | Dexerto on Newman's blog, 2026 | Read; blog not opened |
| 24 | [s&box is free](https://80.lv/articles/garry-s-mod-successor-s-box-is-now-free-to-play/) | 80.lv, 2026 | Read |
| 25 | [s&box goes free](https://www.pcgamer.com/software/platforms/we-probably-made-an-easy-and-fun-to-use-game-engine-at-the-worst-time-in-human-history-garrys-mod-successor-s-and-box-goes-free-to-play/) | PC Gamer with Newman, 2026 | Read |
| 26 | [Thoughts on hitstop](https://sourcegaming.info/2015/11/11/thoughts-on-hitstop-sakurais-famitsu-column-vol-490-1/) | Masahiro Sakurai, fan translation, 2015 | Read |
| 27 | [Unpacking design pillars](https://www.gamedeveloper.com/design/unpacking-the-design-pillars-of-a-chill-puzzle-game) | Game Developer on Wren Brier's talk, ~2023 | Read |
| 28 | [Unpacking audio](https://www.gamedeveloper.com/marketing/auditory-tales-from-the-making-of-zen-puzzler-unpacking) | Game Developer on Jeff van Dyck's talk, 2022 | Read |
| 29 | [Human: Fall Flat](https://www.gamedeveloper.com/business/-i-human-fall-flat-i-dev-credits-community-feedback-for-success) | Game Developer, ~2018 | Read |
| 30 | [Measuring responsiveness](https://www.gamedeveloper.com/design/measuring-responsiveness-in-video-games) | Game Developer, ~2008 | Read |
| 31 | [Principles of Virtual Sensation](https://www.gamedeveloper.com/design/principles-of-virtual-sensation) | Steve Swink, year not shown | Read |
| 32 | [Children's UX and physical development](https://www.nngroup.com/articles/children-ux-physical-development/) | Nielsen Norman Group, year not shown | Read |
| 33 | [How Rocket League succeeded](https://www.gamedeveloper.com/business/smart-calls-timing-luck-poverty-how-i-rocket-league-i-succeeded) | Game Developer on Corey Davis's talk, ~2016 | Read |
| 34 | [Valve's Secret Weapon](https://gmtk.substack.com/p/valves-secret-weapon) | Mark Brown, 2023 | Read; secondary |
| 35 | [Faliszek on playtesters](https://www.gamedeveloper.com/game-platforms/valve-s-faliszek-playtesters-aren-t-idiots-it-s-you) | Game Developer, year not shown | Read |
| 36 | [Secrets of Portal's success](https://www.gamedeveloper.com/game-platforms/best-of-gdc-the-secrets-of-i-portal-i-s-huge-success) | Game Developer, ~2008 | Read |
| 37 | [Vampire Survivors development](https://gamedeveloper.com/design/vampire-survivors-development-sounds-like-an-open-source-fueled-fever-dream) | Game Developer, year not shown | Read |
| 38 | [Weekly Shorts guidelines](https://doc.trackmania.com/create/map-review/weekly-shorts-guidelines/) | Ubisoft Nadeo, current docs | Read |
| 39 | [Track of the Day](https://doc.trackmania.com/play/what-is-totd/) | Ubisoft Nadeo, current docs | Read |
| 40 | [Tools of Destruction](https://gamedeveloper.com/design/tools-of-destruction-creating-the-perfect-shooter-firearm) | Game Developer, year not shown | Read |
| 41 | [Making of Crossy Road](https://www.pocketgamer.biz/making-of-crossy-road/) | PocketGamer.biz, 2015 | Read |
| 42 | [Hipster Whale case study](https://gameanalytics.com/case-studies/hipster-whale/) | GameAnalytics, year not shown | Read; vendor marketing |
| 43 | [Fortnite creators in 2024](https://www.tubefilter.com/2025/01/23/fortnite-epic-games-creator-payouts-2024/) | Tubefilter, 2025 | Read; Epic page blocked |
| 44 | [Apex ping testing](https://gamedeveloper.com/design/respawn-played-with-muted-mics-to-get-i-apex-legends-i-smart-comms-system-just-right) | Game Developer, 2019 | Read |
| 45 | [Gang Beasts interview](https://bit-tech.net/reviews/gaming/pc/interview-gang-beasts/1/) | bit-tech, 2014 | Page 1 only |
| 46 | [Making a gun come to life](https://www.theastronauts.com/2019/03/making-gun-come-to-life/) | The Astronauts, 2019 | Read |
| 47 | [Coyote time](https://www.gdquest.com/library/glossary/coyote_time) | GDQuest, updated 2026 | Read |
| 48 | [Jackbox design principles](https://builtin.com/articles/jackbox-games-design-party-pack) | Built In, 2020 | Read |
| 49 | [Patterns for building friendships](https://gamedeveloper.com/design/game-design-patterns-for-building-friendships) | Daniel Cook and Project Horseshoe group, ~2017 | Read |
| 50 | [Valheim, Indie Game Works](https://www.pcgamesn.com/valheim/indie-game-works-chapter) | PCGamesN with Richard Svensson, year not shown | Read |
| 51 | [Peak interview](https://www.inverse.com/gaming/peak-steam-landcrab-friendslop-update-interview-nick-kaman-pc) | Inverse with Nick Kaman, 2025 | Read |
| 52 | [Overwatch: play by sound](https://gamedeveloper.com/audio/video-how-i-overwatch-i-was-designed-so-people-could-play-by-sound-) | Game Developer, 2016 | Read; talk not watched |
| 53 | [Overwatch and unseen threats](https://pcgamer.com/how-overwatch-uses-sound-to-pinpoint-threats-you-cant-see) | PC Gamer, ~2016 | Part only |

## Gaps and things we could not verify

- **No talk videos were watched.** Talks are covered through write-ups.
- **Hit-stop and screen-shake numbers.** No first-hand duration or strength was found. The slides for a well-known 2016 GDC camera talk would not load. Tune by testing.
- **Celeste's ledge time.** Often given as five frames; the developer's own article gives no number.
- **Riot's detail.** Our extraction gave an odd claim about win rates swinging on 10 ms. We left it out because we could not recheck it.
- **PC medians.** The benchmark summary gives no median day-one figure for PC, and the original report was too large to open.
- **Blocked or cut-off pages:** Epic's Fortnite review, AARP, EA's and NME's playlist pieces, several Fall Guys interviews, PC Gamer on Garry's Mod, Minecraft and Knockout City, Satisfactory interviews, and Kitfox's essay on coziness.
- **Thin areas:** Minecraft, Satisfactory, older players, teenagers, Concord, LawBreakers and Fall Guys' decline. No strong first-hand source was opened for these.
- **Sales figures.** Lethal Company's 10 million is an outside estimate.
- **Fortnite payouts.** Press reports differ slightly ($342m in one headline, $352m in another). We rely only on the playtime share.
- **Free, non-commercial games.** Almost every case is commercial. Return-rate figures may not carry over.
