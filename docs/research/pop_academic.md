# What makes a game "pop"? The academic evidence

Research pass: December 2026. Lens: peer-reviewed and conference research only. Developer case studies and game reviews are covered by separate documents.

**How to read this**

- **Strong** = large experiments, several agreeing studies, or a meta-analysis (a study that pools many studies). **Moderate** = one good experiment, or several smaller ones that mostly agree. **Weak** = small, indirect, self-report only, or conflicting.
- Reading depth is marked on every paper: **[F]** full text opened, key sections read (not always cover to cover); **[A]** abstract or official record only; **[S]** seen only through a search summary or another paper's description, so check before relying on it.
- "QoE" (quality of experience) is a player's own rating, usually 1 to 5. "A/B test" means live players are randomly given different versions. "g" and "d" are effect sizes: about 0.2 is small, 0.5 medium, 0.8 large.
- The recommendations are based on the project description, not on an inspection of the current build. Some may already be done.

---

## 1. Short summary

1. **Responsiveness comes first.** Delay between a press and the screen reacting is one of the best-supported ways to make a game worse. Local delay (inside the player's own machine) hurt skilled shooter players roughly twice as much as the same network delay. *Strong for shooters, moderate elsewhere.*
2. **Smoothness has a knee.** In a shooter test, scores stopped improving at roughly 60-90 frames per second. Players still noticed smoothness above that. Hitches of 150 ms or more damaged platforming. *Moderate to strong.*
3. **More juice is not better.** In a 3,018-person experiment both "none" and "extreme" effects lost to medium and high. In a 1,699-person follow-up, louder effects alone did not help. Effects tied to *success* did. *Strong by this field's standards.*
4. **Animation earns its place when it explains what is happening.** Removing animations cut play time in a live test. But the most realistic animation did not feel best to the people actually playing. *Moderate.*
5. **Let people play; teach at the moment of need.** Tutorials helped only the most complex of three games, and teaching in context beat a manual. *Moderate to strong.*
6. **Easier usually holds people longer than designers expect**, unless players choose the challenge themselves. *Moderate: the evidence comes from one educational game.*
7. **Other people are the strongest experience multiplier found.** A human opponent beats a computer, and a friend generally beats a stranger. *Moderate to strong.*
8. **Simple graphics are fine; cluttered graphics are not.** *Moderate.*
9. **The famous first-session claim is only half true.** First impressions matter, but first-session data predicted retention barely better than guessing in a 112,000-player dataset. *Moderate, one game.*
10. **Nobody has a validated formula for "pop" or for being talked about.** Academic evidence on word of mouth is thin.

---

## 2. Findings by topic

### 2.1 Game feel and juiciness

**Juice follows an upside-down U. (Strong for action RPGs)**
Four versions of one action RPG were compared (N = 3,018). None and Extreme both reduced play time, experience, motivation and performance against Medium and High. [Kao 2020](https://doi.org/10.1016/j.entcom.2020.100359) [A]

**What the effect says matters more than how big it is. (Strong, same genre)**
A pre-registered experiment (1,699 adults, average age 27) separated loudness from meaning:

- Making effects bigger did not raise enjoyment. It unexpectedly *lowered* feelings of competence and control.
- Tying the bigger effects to success raised every motive measured.
- The likely culprit was a large weapon glow that hid the hit and kill effects, so players could not tell what they had caused.
- Curiosity was the only measured motive that predicted voluntary extra play. Enjoyment ratings did not predict it.
- Average voluntary play ranged from 6.2 minutes (standard effects) to 10.2 minutes (big, success-tied, consistent effects). Individual variation was huge, and loudness itself had no significant direct effect on play time.

[Kao et al. 2024](https://doi.org/10.1145/3613904.3642656) [F]

**Visual effects reliably add visual appeal, not much else. (Moderate)**
Two studies (40 and 32 people; a Frogger clone, a first-person dungeon game and Quake 3) found better looks every time, but higher competence only in some cases. [Hicks et al. 2019](https://doi.org/10.1145/3311350.3347171) [A]

**Good hits need three things together. (Weak to moderate)**
Text mining of Steam comments found that hit-stop (a tiny freeze on impact), matching sound, and camera control were linked to satisfying impacts. Lacking even one weakened the feel. This is correlation, from Chinese-language comments only. [Lin et al. 2022](https://arxiv.org/abs/2208.06155) [F]

**Phone vibration can help. (Moderate, small samples)**
"Juicy haptics" improved enjoyment, looks and immersion in a phone game. [Singhal & Schneider 2021](https://doi.org/10.1145/3411764.3445463) [A]

**Pop-up words such as "BAM" worked about as well as particles.** Players rated them similarly, with comparable performance. *(Weak)* [Fabre et al.](https://arxiv.org/abs/2512.13695) [A]

*Gap: I found no controlled experiment that isolates screen shake.*

### 2.2 Input delay

**Local delay hurts more than network delay. (Strong for skilled shooter players)**
68 experienced Counter-Strike players started from 125 ms total delay. Cutting 100 ms gave:

| 100 ms removed from | Accuracy | Score | Rating (of 5) |
|---|---|---|---|
| Local system | +6% | +3 points/min | +1.6 |
| Network | +2% | +2 points/min | +0.7 |

They played bots, not each other. [Liu et al. 2021](https://web.cs.wpi.edu/~claypool/papers/csgo-net-local-21/paper.pdf) [F]

**Harm starts at about 41 ms for aiming. (Moderate)**
Real setups ranged from 23 to 243 ms, and performance already fell at 41 ms. Aim assistance removed much of the damage. [Ivkovic et al. 2015](https://doi.org/10.1145/2702123.2702432) [A]

**Speed decides sensitivity. (Moderate)**
Faster tasks suffer from smaller delays, which explains why published thresholds range from 50 to 500 ms. [Long & Gutwin 2018](https://doi.org/10.1145/3242671.3242678) [A]. Mouse, controller and touchscreen also react differently. [Long & Gutwin 2019](https://doi.org/10.1145/3290605.3300438) [A]

**Movement suffers too. (Moderate)**
In a first-person hide-and-seek game (30 people), each extra 100 ms cost about half a rating point. Scores were over 25% better at 25 ms than at 375 ms. [Liu & Claypool 2022](https://doi.org/10.1145/3491102.3517660) [F]

### 2.3 Network delay by type of game

- The much-quoted limits are 100 ms for first-person, 500 ms for third-person and 1,000 ms for overhead games. [Claypool & Claypool 2006](https://doi.org/10.1145/1167838.1167860) [A for the original; numbers via the survey below]
- A survey traced these back and found **two test players** behind some of the key data. It argues 45-60 ms is a better guide for the fastest games, and that results for third-person games run from 45 to over 500 ms. [Raaen & Grønli 2014](https://ntnu.no/ojs/index.php/nikt/article/download/5252/4728/20457) [F]
- In racing, two players could both see themselves in the lead at just 100 ms. [Pantel & Wolf, as described in the same survey] [S]
- Casual Minecraft players barely noticed delays up to 1 second, but that study had only **12 people**, all new to the game. *(Weak)* [Hohlfeld et al. 2016](https://doi.org/10.1109/itc-28.2016.313) [A]
- A review of more than 80 papers sorts the ways to hide delay into 11 techniques, including showing your own action immediately and correcting later. [Liu, Xu & Claypool 2022](https://doi.org/10.1145/3519023) [A]

**Takeaway:** one game with shooting, driving and building needs different network treatment for each, not a single delay target.

### 2.4 Frame rate and hitches

- 44 players, 7 to 500 frames per second: performance rose sharply to about 60, then flattened (the authors' summary says about 90). Perceived smoothness rose sharply to about 90 and crept up to 500. *(Moderate to strong)* [Tokey et al. 2025](https://doi.org/10.1145/3712678.3721877) [F]
- Older work agrees: shooting performance was seven times higher at 60 than at 3 fps, with no clear gap between 30 and 60. Movement tolerated low rates better. Nearly 100 users. [Claypool & Claypool 2007](https://doi.org/10.1007/s00530-007-0081-1) [F]
- Frame rate affects performance far more than resolution does. *(Moderate; over 25 users, older hardware)* [Claypool & Claypool 2009](https://doi.org/10.1145/1536513.1536530) [A]
- Single hitches in a platformer (31 players): 75 ms had no significant effect on success; 150 ms and up did, mainly on precise jumps. Smoothness ratings fell whatever the task. [Tokey et al. 2026, FDG](https://web.cs.wpi.edu/~claypool/papers/spikes-fdg-26/paper.pdf) [F]
- Hitches while aiming cost accuracy. Hitches during reloads only annoyed people. 38 players. [Tokey et al. 2025, QoMEX](https://doi.org/10.1109/qomex65720.2025.11219993) [A]
- Graphics quality changed how good the game looked but had little effect on scores; hitch size drove performance and smoothness. 21 players. [Tokey et al. 2026, I3D](https://web.cs.wpi.edu/~claypool/papers/frame-stutter-graphics-i3d-26/) [A]
- Uneven frame timing harms ratings separately from average frame rate. [Xu & Claypool 2024](https://doi.org/10.1145/3625468.3647625) [F]

*Caution: most of this comes from one university group, partly with a graphics-card maker's researchers as co-authors.*

### 2.5 Animation: response versus realism

- Same responsiveness, different animation: enjoyment changed. More realism at the cost of response: performance and sense of control fell. Players did **not** notice better motion in the most natural version, although outside viewers did. Players were most satisfied with their own performance using the *least* natural version. *(Moderate; one simple platformer, sample size not in abstract)* [Normoyle & Jörg 2014](https://doi.org/10.1145/2668064.2668087) [A]
- Live A/B test: removing animations in a puzzle game (7,765 players) cut median play from 570 to 480 seconds and return rate from 13% to 11%. The authors note those animations also explained what was going on, so this is partly about clarity. *(Moderate to strong)* [Andersen et al. 2011a](https://doi.org/10.1145/1978942.1979131) [F]

### 2.6 Camera and motion sickness

- Pooled evidence (97 studies) says narrowing peripheral view and adding stable visual references reduce sickness. This is about **virtual reality**, not monitors. [Allison & Palmisano 2025](https://doi.org/10.1163/22134808-bja10181) [A]
- For ordinary screens I found mainly interviews. Twelve affected players named first-person view most often. Field of view, head-bob, motion blur and quick view changes also came up. Triggers were very individual, and adjustable settings made some games playable. *(Weak, but the fix is cheap)* [Chen, Burtscher & Gerling 2024](https://doi.org/10.1145/3670653.3677494) [F]
- Beware: advice for headsets (narrow the view) may be wrong for monitors, where some players want a wider view. Offer a slider.

### 2.7 Sound and music

- Pooled result: game audio gives a more positive experience than silence (g = 0.48; 0.34 after removing one outlier). **Sound effects** helped consistently (g = 0.46). The extra value of music on top was uncertain (g = 0.31, range includes zero). Only six studies were pooled. *(Moderate)* [Heikkilä et al. 2026](https://doi.org/10.1371/journal.pone.0361519) [F]
- Another meta-analysis found that, of all design choices tested, **only the presence of music** significantly raised enjoyment. [Caroux & Pujol 2023](https://doi.org/10.1080/10447318.2023.2210880) [A]
- Yet live A/B tests in two browser games found **no** effect of music or sound on play time or return. Many may have played muted. [Andersen et al. 2011a](https://doi.org/10.1145/1978942.1979131) [F]
- In a driving game, players' own music gave the best experience; music picked by the experimenter gave the worst. *(Moderate)* [Cassidy & MacDonald 2009](https://doi.org/10.1177/102986490901300207), [2010](https://doi.org/10.1111/j.1467-9450.2010.00830.x) [A]

**Together:** sound makes play *feel* better; there is little proof that it makes people *stay*.

### 2.8 Visual style, fidelity and clutter

- 48 players, abstract versus stylised graphics: better graphics improved the impression, but simple ones were still compelling. The authors say small teams need not focus on elaborate visuals. *(Moderate)* [Gerling et al. 2013](https://doi.org/10.1145/2523429.2523473) [A]
- Busier backgrounds worsened performance in both search and shooting tasks. *(Moderate)* [Caroux et al. 2013](https://doi.org/10.1080/00140139.2013.847214) [A]
- High clutter slowed action-game experts as well as non-players; experience gave no protection. 58 people. *(Moderate)* [Delmas, Caroux & Lemercier 2022](https://doi.org/10.1016/j.apergo.2021.103628) [A]
- How much on-screen displays matter depends on genre and expertise. [Caroux & Isbister 2016](https://doi.org/10.1016/j.ijhcs.2015.11.001) [S]

### 2.9 Motivation and enjoyment

**Self-determination theory** says people enjoy activities that make them feel capable (competence), free to choose (autonomy) and connected (relatedness).

- Four studies found these feelings go with enjoyment and wanting to play again, and that intuitive controls help mainly by letting people reach them. Clear controls are an entry ticket, not the show. Three of the four used small groups of psychology students (89, 50 and 58), mostly women. *(Moderate)* [Ryan, Rigby & Przybylski 2006](https://doi.org/10.1007/s11031-006-9051-8) [F]
- Seven studies linked feeling incompetent, for example through poor controls, to more aggression, whether or not the game was violent. I did not find an independent replication. *(Moderate)* [Przybylski et al. 2014](https://doi.org/10.1037/a0034820) [A]
- **Critique:** a review of 259 papers says most game research cites the theory without testing it, and key questionnaire validation was never published. Use it as a checklist, not a law. [Tyack & Mekler 2024](https://arxiv.org/abs/2405.12639) [F, first part]

**Flow** (being absorbed when challenge matches skill)

- 28 pooled studies: matching challenge to skill relates moderately to flow, and *less* to motivation. Clear goals and a sense of control matter too. *(Moderate)* [Fong et al. 2015](https://doi.org/10.1080/17439760.2014.967799) [A]

**Difficulty**

- Two online experiments (about 10,000 and 70,000 plays) in a number-line game: easier was almost always more engaging, though the most engaging versions taught least. [Lomas et al. 2013](https://doi.org/10.1145/2470654.2470668) [F]
- Follow-up (over 20,000 sessions): moderate difficulty won **when players chose it**; when assigned, easiest won. Moderate novelty beat too little or too much. Close finishes helped. [Lomas et al. 2017](https://doi.org/10.1145/3025453.3025638) [A]
- A meta-analysis found no significant overall effect of difficulty on enjoyment. [Caroux & Pujol 2023](https://doi.org/10.1080/10447318.2023.2210880) [A]
- *Rating: moderate. The big experiments were on a school maths game, not a party game or shooter.*

**Points, levels and collectibles**

- Points, levels and leaderboards made people do more, without raising motivation or competence. This was an image-tagging task, not a game. *(Moderate)* [Mekler et al. 2017](https://doi.org/10.1016/j.chb.2015.08.048) [S]
- Optional coins **reduced** play in two browser games. In one, the group that quit earlier was four times the group that played longer. Moving coins onto the natural route fixed it and beat having none (return 21.0% versus 19.5%). Over 27,000 players. *(Strong for those games)* [Andersen et al. 2011b](https://doi.org/10.1145/2159365.2159370) [F]

**Player types**

- Neat types such as "Killer" or "Explorer" are popular but weakly supported. Reported critiques say one well-known seven-type quiz could separate only three types, and that people's types shift over time. Treat motives as sliders everyone has. *(Moderate)* [S; the underlying papers were not opened]
- Motives in online games fall into broad groups: achievement, social and immersion. [Yee 2006](https://doi.org/10.1089/cpb.2006.9.772) [A]

### 2.10 First session, retention and churn

- 112,000 Jelly Splash players: first-session data gave about 61-63% prediction accuracy when always guessing "leaves" would already score about 60% (our inference from the 40.5% who stayed). First day gave 68-69%, first week 79%. Number of rounds and total playtime were the best early signs. More than 20 hours away was a warning sign. *(Moderate; one phone puzzle game)* [Drachen et al. 2016](https://arxiv.org/abs/1607.03202) [F]
- Another phone-game study was more upbeat about first-day data and found that the social network added useful information. *(Moderate)* [Óskarsdóttir et al. 2022](https://doi.org/10.1007/s41109-022-00524-5) [A]
- Over 200 reviews plus interviews: early *intrigue and information* can matter as much as early *fun*. A "wow" moment with nothing behind it did not make reviewers want more. *(Weak to moderate; qualitative)* [Cheung et al. 2014](https://doi.org/10.1145/2658537.2658540) [F]
- 262,000 players and six million matches in a casual board game: facing stronger opponents and uneven matches raised quitting; wins lowered it. Easy opponents lowered quitting more than fair ones. *(Moderate; observational)* [Kang et al. 2024](https://doi.org/10.1016/j.heliyon.2024.e24891) [A]
- Matching players purely to keep them playing beat skill matching by about 0.7% per round, in a **simulation**. [Chen et al. 2017](https://arxiv.org/abs/1702.06820) [F] *This is a practice to skip: it quietly steers who wins and loses.*

*None of these says people benefit from being retained. Predictors are also not causes: heavy early play marks keen players.*

### 2.11 Tutorials and onboarding

Eight tutorial designs, three games, over 45,000 players [Andersen et al. 2012](https://doi.org/10.1145/2207676.2207687) [F]:

- **Complex, unusual game:** tutorials gave up to 29% more play time and 75% more progress. In-context teaching beat a manual by 16% in play time.
- **Two simpler games:** no significant benefit.
- **Locking controls** until the player obeys brought little or no benefit.
- **A help button** helped the complex game (+12% play time) but went with *less* play in one simple game (-15%).

*Rating: moderate to strong. Browser players from about 2011, single-player games.*

For this project, walking and party modes behave like the simple games. Machines and logic behave like the complex one.

### 2.12 Social play

- **Human versus computer:** a human opponent raised immersion strongly in two small experiments (d = 1.55 with 24 people; d = 1.41 with 12). [Cairns et al. 2013](https://doi.org/10.1016/j.ijhcs.2013.08.015) [F]
- A 2026 meta-analysis agrees: the only two significant immersion effects were a human co-player and being in the same place. [Caroux & Pujol 2026](https://doi.org/10.1080/1463922x.2026.2706451) [A]
- **Friend versus stranger:** a friend gave more engagement, arousal and positive emotion. [Ravaja et al. 2006](https://doi.org/10.1162/pres.15.4.381) [A]. Cairns saw no such difference, but with only nine people in the stranger group.
- **Skill gaps:** hidden help for weaker players' aim made scores closer. Weaker players had more fun, and accepted the help even after being told. [Bateman et al. 2011](https://doi.org/10.1145/1978942.1979287) [A]. In 3D shooters only some methods hold up; "bullet magnetism" and a wider hit area did. [Vicencio-Moreira et al. 2014](https://doi.org/10.1145/2556288.2557308) [A]. A related thesis found balancing raised enjoyment at *all* skill levels. [Vicencio-Moreira 2016](https://harvest.usask.ca/items/949fd3f0-0a4b-475d-822c-823e9d11e5bc) [A]
- **Audience:** cheering *and* booing both made players more engaged; silent watchers unnerved them. *(Weak to moderate; same-room)* [Kappen et al. 2014](https://doi.org/10.1145/2658537.2658687) [A]
- **Watching:** 548 Twitch users: social aspects drove most of the enjoyment. [Wulf et al. 2018](https://doi.org/10.1177/1555412018788161) [A]. For esports (888 people), learning about the game and novelty predicted watching. [Hamari & Sjöblom 2017](https://doi.org/10.1108/intr-04-2016-0085) [A]
- *Co-op versus competition: I found no pooled comparison of enjoyment. Do not assume either wins.*

### 2.13 Toxicity

- Call of Duty data (4.5 million players, one month) treated exposure to toxic voice chat as a near-experiment. Exposure delayed the next match by an estimated 16 to 61 hours, worst when it came from opponents and the player's team lost. Toxicity from a player's own party had no reliable effect. *(Moderate to strong; short-term, and the estimate applies only to some players)* [Morrier et al. 2024](https://arxiv.org/abs/2407.09736) [F]; published version: [PLOS One 2025](https://doi.org/10.1371/journal.pone.0325462) [A]
- Toxicity also spreads: exposure made similar behaviour more likely in the same match. [same]
- Players often do not report abuse because they see it as normal. [Beres et al. 2021](https://doi.org/10.1145/3411764.3445157) [A]. So report counts understate the problem.

### 2.14 Creativity and player-made content

- 352 students: free Minecraft play raised scores on a later creativity task compared with TV, a driving game, or Minecraft **with an instruction to be creative**. *(Moderate; one session, one test)* [Blanco-Herrera et al. 2019](https://doi.org/10.1080/10400419.2019.1594524) [A]
- Scratch, over 1 million users and 2.4 million projects: people who remix more go on to use a wider range of code commands. *(Moderate; observational)* [Dasgupta et al. 2016](https://doi.org/10.1145/2818048.2819984) [F]
- What gets remixed most is moderately complex and from known authors, but the results tend to be less original. [Hill & Monroy-Hernández 2013](https://doi.org/10.1177/0002764212469359) [A]. Related work reports that some creators see remixing as copying, so credit matters. [S]
- A two-year study of 8-13-year-olds on a Minecraft server suggests young people can share in running and moderating their own community. *(Weak to moderate; preliminary)* [Tekinbaş et al. 2021](https://doi.org/10.1145/3450290) [A]
- 18 teenage Roblox creators valued the skills and friendships but met conflict and scams. *(Qualitative)* [Choi et al. 2025](https://doi.org/10.1145/3706598.3713969) [A]

### 2.15 Accessibility

- A survey of 230 disabled players found that they play mainstream games and rely on options such as key remapping and subtitles. *(Moderate; recruited through a gaming charity)* [Beeston et al. 2018](https://arxiv.org/abs/1805.11352) [A]
- Disabled players especially value playing **the same game as everyone else**. 123 disabled and 71 other players. [Cairns et al. 2019](https://doi.org/10.1177/1555412019893877) [A]
- 13 interviews: difficulty and accessibility tangle together, and flexible settings and unusual ways to play are used as workarounds. [Martinez et al. 2024](https://doi.org/10.1145/3613904.3642804) [F]
- Colour-vision deficiency is reported at about 8.5% of men and 0.5% of women. Rizzi 2024, a thesis record found without a stable link [A]. Shapes and outlines should carry meaning before colour does.

### 2.16 Dark patterns and minors

- 133 apps used by 160 children aged 3-5: about 80% had at least one manipulative feature, such as time pressure, characters pressuring the child, or blocked exits. *(Moderate; convenience sample)* [Radesky et al. 2022](https://doi.org/10.1001/jamanetworkopen.2022.17641) [F]
- Loot-box spending goes with problem-gambling signs: r = 0.26 across 15 studies [Garea et al. 2021](https://doi.org/10.1080/14459795.2021.1914705) [A]. The link in 16-18-year-olds was moderate to large (1,155 people) [Zendle et al. 2019](https://doi.org/10.1098/rsos.190049) [A]. *Correlation strong; cause unproven.*
- Predatory selling appears in child-friendly user-made games, and many developers interviewed knew it. [Song et al. 2025](https://www.usenix.org/conference/soups2025/presentation/song) [A]

**Skip entirely, even in a free game:** loot boxes and random paid or timed rewards; streaks that punish absence; countdown "last chance" items; guilt messages; hidden exits; rigging matches to keep people playing. High play time is not proof of a good game.

### 2.17 Is playing a lot bad?

38,935 players' real play data showed little or no causal effect of play *time* on wellbeing; *why* people play mattered more. Adults only. *(Strong)* [Vuorre et al. 2022](https://doi.org/10.1098/rsos.220411) [A]

---

## 3. Useful numbers

These are measured points, not cliffs. "Total delay" is press-to-screen.

| What | Number | Measured in | Rating and source |
|---|---|---|---|
| Local delay where aiming already suffers | 41 ms | Controlled 3D shooter aiming test | Moderate, [Ivkovic 2015](https://doi.org/10.1145/2702123.2702432) |
| Range of local delay in real setups | 23-243 ms | Real gaming set-ups, 2015 or earlier | Moderate, same |
| Value of cutting 100 ms *local* delay (from 125 ms) | +6% accuracy, +1.6 of 5 rating | Skilled CS:GO players versus bots, study total n = 68 | Strong for this group, [Liu 2021](https://web.cs.wpi.edu/~claypool/papers/csgo-net-local-21/paper.pdf) |
| Value of cutting 100 ms *network* delay (from 125 ms) | +2% accuracy, +0.7 of 5 rating | Same | Same |
| Cost of +100 ms when *moving* in first person | -0.5 of 5 rating | Custom hide-and-seek, 25-375 ms, n = 30 | Moderate, [Liu 2022](https://doi.org/10.1145/3491102.3517660) |
| Fast-game delay guide | 45-60 ms, not 100 | Survey of mixed, small studies | Weak to moderate, [Raaen 2014](https://ntnu.no/ojs/index.php/nikt/article/download/5252/4728/20457) |
| Classic genre limits | 100 / 500 / 1,000 ms (first-person / third-person / overhead) | Older games; some data from two players | Weak as exact numbers, [Claypool 2006](https://doi.org/10.1145/1167838.1167860) |
| Racing disagreement | Both drivers "lead" at 100 ms | Two linked machines, old racing games | Weak to moderate, via Raaen 2014 |
| Casual building | Up to about 1,000 ms tolerated | Minecraft beginners, n = 12 | Weak, [Hohlfeld 2016](https://doi.org/10.1109/itc-28.2016.313) |
| Frame rate where score flattens | About 60-90 fps | Custom shooter, 7-500 fps, n = 44 | Moderate to strong, [Tokey 2025](https://doi.org/10.1145/3712678.3721877) |
| Frame rate where smoothness gains slow | About 90-120 fps | Same | Same |
| Nearly unplayable frame rate | 3-7 fps | Shooter, 2007 | Strong, [Claypool 2007](https://doi.org/10.1007/s00530-007-0081-1) |
| Single hitch: no significant failure increase | 75 ms | 2D platformer at 60 fps, n = 31 | Moderate, [Tokey FDG 2026](https://web.cs.wpi.edu/~claypool/papers/spikes-fdg-26/paper.pdf) |
| Single hitch: more failures | 150 ms and up | Same; worst on precise jumps | Same |
| Hitch while aiming | Tested at 225 and 675 ms: score falls as size grows | Custom shooter, n = 21 | Moderate, [Tokey I3D 2026](https://web.cs.wpi.edu/~claypool/papers/frame-stutter-graphics-i3d-26/) |
| Touch target for young children | About 2 x 2 cm | Practitioner guideline, not an experiment | Weak, [NN/g](https://www.nngroup.com/articles/children-ux-physical-development/) [S] |

---

## 4. Differences by genre

| Part of the game | What evidence suggests | Rating |
|---|---|---|
| Shooting | Most sensitive to delay, frame rate, hitches while aiming, and clutter | Strong |
| Precise platforming and parkour | Sensitive to hitches of 150 ms or more; players prefer response over realism | Moderate |
| Driving | Position disagreement is visible at 100 ms, so close racing and collisions need special care | Weak to moderate |
| Building | Probably tolerates network delay well, but the moving camera and cursor still need instant local response | Weak |
| Machines and logic | Benefits from in-context teaching | Moderate (by analogy with the complex puzzle game) |
| Party modes | Humans, close finishes and easy entry matter most | Moderate |
| Survival | I found little directly relevant experimental work | Gap |
| Action melee and hits | Medium to high juice, tied to success | Strong for action RPGs |

Juice findings come mostly from action RPGs, and difficulty findings from educational puzzles. Do not assume they carry over unchanged.

## 5. Differences by age, gender and culture

Averages hide big individual differences. Design with options, not stereotypes.

| Group | Findings | Rating |
|---|---|---|
| **4-5** | Much less accurate with a mouse than adults; bigger targets help. 13 four-year-olds, 13 five-year-olds, 13 adults ([Hourcade 2004](https://doi.org/10.1145/1035575.1035577)) [A]. Drag-and-drop is hard; tapping is easier [S] | Moderate |
| **About 6-8** | Reading and sustained focus vary a lot by age, so text needs care ([Markopoulos et al. 2021](https://doi.org/10.1002/9781119636113.ch49)) [A] | Weak to moderate |
| **8-12** | A UNICEF programme (including 255 children in three countries) links well-designed games to control, choice, mastery, creativity and connection, but not for every child or game. Partly developed with a toy company ([UNICEF](https://www.unicef.org/innocenti/reports/responsible-innovation-technology-children)) [press release read] | Moderate |
| **12-14** | Survey of 1,254 pupils: motives vary with mood, setting, personality and stage ([Olson 2010](https://doi.org/10.1037/a0018984)) [A]. In 2004 nearly half of those naming games regularly played mature-rated ones ([Olson 2007](https://doi.org/10.1016/j.jadohealth.2007.01.001)) [A], so age labels do not keep minors out | Moderate, dated |
| **Adults** | Most experiments use 18-30-year-olds, often students. This is who the "general" findings describe | n/a |
| **Older adults** | 463 players aged 55+: most play alone and report few difficulties ([Kaufman 2016](https://doi.org/10.1177/1046878116645736)) [A]. 150 older adults given a computer: many became long-term players, and background barely predicted who ([Boot 2018](https://doi.org/10.1093/geroni/igy009)) [A] | Moderate |
| **Age and competition** | A company survey of over 239,000 gamers reports competition appeal falling with age, explaining more than gender does. **Not peer reviewed**, and may reflect generations rather than ageing ([Quantic Foundry](https://quanticfoundry.com/2016/08/11/appeal-of-competition/)) [S] | Weak to moderate |
| **Gender** | 484 people, 17 genres: mostly moderate average differences, and people *overestimated* them ([Lange 2021](https://doi.org/10.3389/fpsyg.2021.657430)) [A] | Moderate |
| **Culture** | 634 students in Singapore, Germany and the US: motives differed by country and gender, but country did not predict wanting to keep playing ([Ratan 2021](https://doi.org/10.1109/tg.2021.3116077)) [A] | Moderate |

---

## 6. Myths and shaky claims

| Claim | What the evidence says |
|---|---|
| "More juice is always better" | False in the two largest experiments. |
| "100 ms ping is fine" | A rule of thumb built partly on two players. Fast play suffers sooner. |
| "People can't benefit above 30 (or 60) fps" | Gains in score run to about 60-90, and perceived smoothness goes further. |
| "Realistic animation feels better" | Watchers may think so. Players in one study did not. |
| "The first five minutes decide everything" | First-session *data* predicts little. Early experience still matters, but this slogan has no solid academic number behind it. I also could not trace a widely repeated "320% more likely to quit" toxicity figure to its original study. |
| "Players want a challenge matched to their skill" | Often easier wins, unless they pick the challenge. |
| "More collectibles mean more play" | Off-route coins drove many people away. |
| "Players fall into four types" | Weak support. Use mixtures. |
| "Every game needs a tutorial" | Not the simple ones. |
| "High-end graphics are needed" | Simple graphics can engage. Clarity matters more. |
| "Self-reported enjoyment tells you who will play on" | In Kao 2024, curiosity predicted extra play and enjoyment did not. |

---

## 7. What this means for our game

Ranked by likely impact against effort for a small team. The test targets are **our suggestions**, informed by the numbers above, not published pass marks.

| # | Recommendation | How to test it | Impact | Effort | Evidence |
|---|---|---|---|---|---|
| 1 | **Make every action answer instantly on the player's own machine.** Show movement, muzzle flash, tool use and block placement at once, then reconcile with the server. Never wait for an animation wind-up. | Film screen and hand at high speed, or use a delay meter. Aim for total local delay under about 50 ms at 60+ fps. Blind-compare with +50 ms added. | Very high | Medium | **Strong** (shooting), moderate elsewhere. [Liu 2021](https://web.cs.wpi.edu/~claypool/papers/csgo-net-local-21/paper.pdf), [Ivkovic 2015](https://doi.org/10.1145/2702123.2702432) |
| 2 | **Tie big effects to success, and never cover the result.** Small for trying, medium for hitting, large for finishing. Cap total effects on screen. | Compare low, medium, high and very high presets. Ask "did you hit?" from short clips. Drop any preset that lowers correct answers. | High | Low | **Strong.** [Kao 2024](https://doi.org/10.1145/3613904.3642656), [Kao 2020](https://doi.org/10.1016/j.entcom.2020.100359) |
| 3 | **Kill hitches before adding graphics.** Preload effects, spread out physics and building work. Aim for a steady 60 fps on a modest PC, 90+ where possible. | Log the worst frame per minute in busy scenes. Target none over 75 ms, and especially none while aiming or jumping. | Very high | Medium to high | **Moderate to strong.** [Tokey 2025](https://doi.org/10.1145/3712678.3721877), [Tokey 2026](https://web.cs.wpi.edu/~claypool/papers/spikes-fdg-26/paper.pdf) |
| 4 | **Start with a playable toy box, not a lesson.** Give movement and one fun physics tool within seconds. Show short prompts when needed. Save proper teaching for machines and logic. | Time to first meaningful action (suggested: under 30 s). Compare contextual prompts with a manual for machines: share who build a working one. | High | Low to medium | **Moderate to strong.** [Andersen 2012](https://doi.org/10.1145/2207676.2207687) |
| 5 | **Make playing with friends the shortest path.** Join by link or code, keep the party together between modes, and let late arrivals drop in. Use bots only as fillers, labelled as bots. | Time from invite to playing together. Compare enjoyment and "again?" for friends, strangers and bots. | High | Medium | **Moderate to strong.** [Ravaja 2006](https://doi.org/10.1162/pres.15.4.381), [Cairns 2013](https://doi.org/10.1016/j.ijhcs.2013.08.015) |
| 6 | **Ship a comfort and access menu early.** Field of view, camera shake, head-bob, motion blur, flashes, key remapping, hold/toggle, text size, subtitles. Never rely on colour alone. | Can each be found in under a minute? Ask about nausea before and after 20 minutes. Check with colour-blind filters and real players. | Medium to high | Low | **Moderate** (options used), weak (exact triggers). [Beeston 2018](https://arxiv.org/abs/1805.11352), [Chen 2024](https://doi.org/10.1145/3670653.3677494) |
| 7 | **Clean up the picture.** Calm backgrounds; strong contrast for players, threats, usable objects and goals. | Half-second screenshots: "where is the enemy or goal?" Compare speed and accuracy before and after. | High | Low to medium | **Moderate.** [Caroux 2013](https://doi.org/10.1080/00140139.2013.847214), [Delmas 2022](https://doi.org/10.1016/j.apergo.2021.103628) |
| 8 | **Default to easy, and let players raise the stakes.** Clearly described difficulty per mode; aim for close finishes. | Compare default-easy with default-medium: rounds finished, and whether they choose another round. | Medium to high | Low | **Moderate**, educational game. [Lomas 2013](https://doi.org/10.1145/2470654.2470668), [Lomas 2017](https://doi.org/10.1145/3025453.3025638) |
| 9 | **Give every key action a clear sound first; add music second.** Separate sliders, and easy use of players' own music outside the game. | Play with and without each layer; rate feel and hit recognition. Do not expect a retention jump. | Medium | Low to medium | **Moderate.** [Heikkilä 2026](https://doi.org/10.1371/journal.pone.0361519) |
| 10 | **Choose response over realism in animation.** Movement changes direction at once; the body catches up. Spend effort on readable starts, landings, hits and carried weight. | Players try two versions of the same movement and rate control and fun. Do not judge from video. | High | Medium | **Moderate.** [Normoyle & Jörg 2014](https://doi.org/10.1145/2668064.2668087), [Andersen 2011](https://doi.org/10.1145/1978942.1979131) |
| 11 | **Shrink skill gaps openly.** Balance teams, offer a visible handicap or aim help in casual modes, and avoid new-versus-expert matches. State the rule on screen. | Score gap and weaker players' "again?" answers with and without it. Check stronger players still enjoy it. | Medium to high | Medium | **Moderate.** [Bateman 2011](https://doi.org/10.1145/1978942.1979287), [Kang 2024](https://doi.org/10.1016/j.heliyon.2024.e24891) |
| 12 | **Safe social defaults.** Open voice and enemy chat off by default; party chat first; quick pings; one-press mute, block and report. Stricter settings for minors. | Mute and report rate per hour; asked-for feedback on feeling safe; can a tester mute within three seconds? | High | Medium | **Moderate to strong** for harm; weak for which fix works best. [Morrier 2024](https://arxiv.org/abs/2407.09736) |
| 13 | **Make creations easy to copy, change and credit.** Small working examples, "remix this", automatic credit, and creator control over sharing. Leave free building free of forced goals. | Share of new builders who finish something from a template versus blank; share later building from scratch. | Medium to high | Medium to high | **Moderate.** [Dasgupta 2016](https://doi.org/10.1145/2818048.2819984), [Blanco-Herrera 2019](https://doi.org/10.1080/10400419.2019.1594524) |
| 14 | **Put collectibles and side goals on the natural route**, or let players hide them. No streaks, countdown pressure or loot boxes. | Compare on-route, off-route and none: goal completion and quitting. | Medium | Low | **Strong** for two browser games. [Andersen 2011b](https://doi.org/10.1145/2159365.2159370) |
| 15 | **Tease the next thing honestly.** End a first round by showing one surprising combination or mode, keeping most controls familiar. | Ask "what do you want to try next?" Vague answers mean intrigue is missing. | Medium | Low | **Weak to moderate.** [Kao 2024](https://doi.org/10.1145/3613904.3642656), [Cheung 2014](https://doi.org/10.1145/2658537.2658540) |

**A realistic way to test with few players**

- Feel questions (1, 2, 3, 7, 9, 10) can use about 20-40 people who each try every version in random order. That is the size of many studies above.
- Retention questions need far more. Spotting a rise in return rate from 11% to 13% takes roughly 4,000 players **per version** (our calculation: usual 5% error level, 80% chance of detection). Do not trust small retention A/B tests.
- Decide the measure before looking, test one change at a time, and record actual choices such as "play again?" alongside ratings.
- With minors: get parental permission, collect as little as possible, and prefer observation over tracking.

**Good order:** measure delay and hitches (1, 3), then the effects and clarity pass (2, 7, 9), then movement animation (10). Items 4, 6, 8 and 14 are cheap and can run alongside.

---

## 8. Where studies disagree

- **Music:** raises enjoyment in one meta-analysis; uncertain in a newer one; no effect on staying in live tests. Likely reasons: different outcomes, muted players, and simple games.
- **Juice:** Kao 2020 favours medium or high; Kao 2024 found loudness itself did not help and could hurt. Likely reason: whether effects hide or clarify results.
- **Challenge:** flow research favours balance; Lomas favours easy; the meta-analysis finds no overall effect. Choice may explain part of this.
- **Same room or online:** the 2026 meta-analysis says being together adds immersion; Cairns found no difference.
- **Friend or stranger:** Ravaja found a clear gain; Cairns did not, with very few strangers.
- **Delay:** thresholds from 41 ms to 1 second, mostly explained by speed and precision of the task.
- **Early prediction of quitting:** one study says first-session data is nearly useless; another says the first day is quite accurate. Different games and definitions.
- **Fair matches:** good for perceived fairness, but data show easier opponents reduce quitting more. That is a reason for honesty, not for rigging.

## 9. Weak spots in this whole field

- Many samples are young adults or students playing one game for under an hour.
- Self-report dominates, and it did not match behaviour in Kao 2024.
- A review of 119 papers from a major games conference found that over half used significance tests without stating clear hypotheses, raising the risk of false positives. [Vornhagen et al. 2020](https://doi.org/10.1145/3410404.3414229) [S]
- Direct replications are rare. I found few.
- The big live tests are from browser games of about 2011 and phone games of 2014.

## 10. Gaps and what could not be verified

- **Not found:** controlled tests of screen shake alone; forgiving jump timing ("coyote time"); survival games; physics sandboxes; word of mouth or clip sharing causing growth; a pooled co-op versus competitive enjoyment comparison; head-bob on ordinary monitors.
- **Could not open:** several papers whose sites blocked automated reading. I did not work around the blocks. They are marked [A] or [S].
- **Kao 2020:** abstract only, so no effect sizes.
- **Children's touch research** (a multi-year programme with over 180 participants): the server failed, so it is described only from a search summary and not used for numbers.
- **UNICEF:** press release read, not the full report.
- **Player-type critiques:** secondary summaries only.
- Abstract-only papers may hide weaknesses that the abstract does not mention.

---

## 11. Paper list

DOI records or author/publisher pages were checked for each entry unless marked [S]. "n.s." = sample not stated in what I read.

**Feel, juice, animation**
1. Kao (2020). The effects of juiciness in an action RPG. *Entertainment Computing*. N = 3,018, online. [Link](https://doi.org/10.1016/j.entcom.2020.100359) [A]
2. Kao, Ballou, Gerling, Breitsohl, Deterding (2024). How does Juicy Game Feedback Motivate? *CHI*. n = 1,699 adults recruited online. [Link](https://doi.org/10.1145/3613904.3642656) [F]
3. Hicks, Gerling, Dickinson, Vanden Abeele (2019). Juicy Game Design. *CHI PLAY*. n = 40 and 32. [Link](https://doi.org/10.1145/3311350.3347171) [A]
4. Singhal, Schneider (2021). Juicy Haptic Design. *CHI*. A summary reports 38 in the game study. [Link](https://doi.org/10.1145/3411764.3445463) [A]
5. Lin, Duan, Wen, Cai (2022). What Features Influence Impact Feel? arXiv. Steam comments. [Link](https://arxiv.org/abs/2208.06155) [F]
6. Fabre, Seaborn, Verhulst, Itoh, Rekimoto (2024/2025). Juicy Text. *ICMI 2024* / arXiv. n.s. [Link](https://arxiv.org/abs/2512.13695) [A]
7. Normoyle, Jörg (2014). Trade-offs between responsiveness and naturalness for player characters. *Motion in Games*. n.s. [Link](https://doi.org/10.1145/2668064.2668087) [A]
8. Andersen, Liu, Snider, Szeto, Popović (2011a). Placing a value on aesthetics in online casual games. *CHI*. Thousands per test. [Link](https://doi.org/10.1145/1978942.1979131) [F]

**Delay and frame rate**

9. Liu, Claypool, Kuwahara, Scovell, Sherman (2021). Network Latency versus Local Latency on Competitive FPS Players. *EHPHCI workshop*. n = 68 skilled players. [Link](https://web.cs.wpi.edu/~claypool/papers/csgo-net-local-21/paper.pdf) [F]
10. Liu, Claypool (2022). The Impact of Latency on Navigation in a First-Person Perspective Game. *CHI*. n = 30. [Link](https://doi.org/10.1145/3491102.3517660) [F]
11. Ivkovic, Stavness, Gutwin, Sutcliffe (2015). Quantifying and Mitigating the Negative Effects of Local Latencies. *CHI*. n.s. [Link](https://doi.org/10.1145/2702123.2702432) [A]
12. Long, Gutwin (2018). Characterizing and Modeling the Effects of Local Latency. *CHI PLAY*. n.s. [Link](https://doi.org/10.1145/3242671.3242678) [A]
13. Long, Gutwin (2019). Effects of Local Latency on Game Pointing Devices. *CHI*. n.s. [Link](https://doi.org/10.1145/3290605.3300438) [A]
14. Claypool, Claypool (2006). Latency and player actions in online games. *Communications of the ACM*. [Link](https://doi.org/10.1145/1167838.1167860) [A]
15. Claypool, Claypool (2010). Latency can kill. *MMSys*. n.s. [Link](https://doi.org/10.1145/1730836.1730863) [A]
16. Raaen, Grønli (2014). Latency Thresholds for Usability in Games: A Survey. *NIK*. [Link](https://ntnu.no/ojs/index.php/nikt/article/download/5252/4728/20457) [F]
17. Hohlfeld, Fiedler, Pujol, Guse (2016). Insensitivity to Network Delay: Minecraft. *ITC 28*. n = 12. [Link](https://doi.org/10.1109/itc-28.2016.313) [A]
18. Liu, Xu, Claypool (2022). Survey and Taxonomy of Latency Compensation. *ACM Computing Surveys*. 80+ papers. [Link](https://doi.org/10.1145/3519023) [A]
19. Tokey, Boudaoud, Kim, Spjut, Claypool (2025). Pushing the Limits? *NOSSDAV*. n = 44. [Link](https://doi.org/10.1145/3712678.3721877) [F]
20. Claypool, Claypool (2007). On frame rate and player performance in FPS games. *Multimedia Systems*. Nearly 100. [Link](https://doi.org/10.1007/s00530-007-0081-1) [F]
21. Claypool, Claypool (2009). Perspectives, frame rates and resolutions. *FDG*. Over 25. [Link](https://doi.org/10.1145/1536513.1536530) [A]
22. Tokey et al. (2026). Frametime spikes in platformer games. *FDG*. n = 31. [Link](https://web.cs.wpi.edu/~claypool/papers/spikes-fdg-26/paper.pdf) [F]
23. Tokey et al. (2025). Timing Matters. *QoMEX*. n = 38. [Link](https://doi.org/10.1109/qomex65720.2025.11219993) [A]
24. Tokey et al. (2026). Graphical Fidelity and Frame-Time Stutter. *I3D*. n = 21. [Link](https://web.cs.wpi.edu/~claypool/papers/frame-stutter-graphics-i3d-26/) [A]
25. Xu, Claypool (2024). QoE models with frame display time variation. *MMSys*. Four studies. [Link](https://doi.org/10.1145/3625468.3647625) [F]

**Comfort, sound, visuals**

26. Allison, Palmisano (2025). Visual Factors in Cybersickness. *Multisensory Research*. 97 studies. [Link](https://doi.org/10.1163/22134808-bja10181) [A]
27. Chen, Burtscher, Gerling (2024). "I may only be able to sit through 30 minutes": Gaming Sickness and Its Impact. *Mensch und Computer*. n = 12 interviews. [Link](https://doi.org/10.1145/3670653.3677494) [F]
28. Heikkilä, Danso, Luck (2026). Sound and music in video games. *PLoS ONE*. 14 studies, 6 pooled. [Link](https://doi.org/10.1371/journal.pone.0361519) [F]
29. Caroux, Pujol (2023). Player Enjoyment in Video Games: meta-analysis. *IJHCI*. [Link](https://doi.org/10.1080/10447318.2023.2210880) [A]
30. Caroux, Pujol (2026). Effects of game design choices on immersion. *Theoretical Issues in Ergonomics Science*. [Link](https://doi.org/10.1080/1463922x.2026.2706451) [A]
31. Cassidy, MacDonald (2009). The effects of music choice on task performance. n.s. [Link](https://doi.org/10.1177/102986490901300207) [A]
32. Cassidy, MacDonald (2010). The effects of music on time perception and performance of a driving game. n.s. [Link](https://doi.org/10.1111/j.1467-9450.2010.00830.x) [A]
33. Gerling, Birk, Mandryk, Doucette (2013). The Effects of Graphical Fidelity on Player Experience. *Mindtrek*. n = 48. [Link](https://doi.org/10.1145/2523429.2523473) [A]
34. Caroux, Le Bigot, Vibert (2013). Motion and visual complexity of the background. *Ergonomics*. Three experiments. [Link](https://doi.org/10.1080/00140139.2013.847214) [A]
35. Delmas, Caroux, Lemercier (2022). Searching in clutter. *Applied Ergonomics*. n = 58. [Link](https://doi.org/10.1016/j.apergo.2021.103628) [A]
36. Caroux, Isbister (2016). Influence of head-up displays' characteristics. *IJHCS*. [Link](https://doi.org/10.1016/j.ijhcs.2015.11.001) [S]

**Motivation, difficulty, onboarding, retention**

37. Ryan, Rigby, Przybylski (2006). The Motivational Pull of Video Games. *Motivation and Emotion*. n = 89, 50, 58 students plus an online survey. [Link](https://doi.org/10.1007/s11031-006-9051-8) [F]
38. Przybylski, Deci, Rigby, Ryan (2014). Competence-impeding electronic games. *JPSP*. Seven studies. [Link](https://doi.org/10.1037/a0034820) [A]
39. Tyack, Mekler (2024). Self-Determination Theory and HCI Games Research. arXiv. 259 papers. [Link](https://arxiv.org/abs/2405.12639) [F, part]
40. Fong, Zaleski, Leach (2015). The challenge-skill balance and antecedents of flow. *J. Positive Psychology*. 28 studies. [Link](https://doi.org/10.1080/17439760.2014.967799) [A]
41. Lomas, Patel, Forlizzi, Koedinger (2013). Optimizing challenge in an educational game. *CHI*. About 10K and 70K, mostly in school hours. [Link](https://doi.org/10.1145/2470654.2470668) [F]
42. Lomas et al. (2017). Is Difficulty Overrated? *CHI*. n = 10,472; 5,065; 6,511. [Link](https://doi.org/10.1145/3025453.3025638) [A]
43. Mekler, Brühlmann, Tuch, Opwis (2017). Individual gamification elements. *Computers in Human Behavior*. [Link](https://doi.org/10.1016/j.chb.2015.08.048) [S]
44. Andersen et al. (2011b). On the harmfulness of secondary game objectives. *FDG*. Over 27,000. [Link](https://doi.org/10.1145/2159365.2159370) [F]
45. Andersen et al. (2012). The impact of tutorials on games of varying complexity. *CHI*. Over 45,000. [Link](https://doi.org/10.1145/2207676.2207687) [F]
46. Cheung, Zimmermann, Nagappan (2014). The first hour experience. *CHI PLAY*. 200+ reviews plus interviews. [Link](https://doi.org/10.1145/2658537.2658540) [F]
47. Drachen et al. (2016). Rapid Prediction of Player Retention. arXiv. About 112,000 after filtering. [Link](https://arxiv.org/abs/1607.03202) [F]
48. Óskarsdóttir et al. (2022). Social networks for enhanced player churn prediction. *Applied Network Science*. n.s. [Link](https://doi.org/10.1007/s41109-022-00524-5) [A]
49. Kang, Suh, Kim (2024). Match experiences affect interest. *Heliyon*. Over 262,000. [Link](https://doi.org/10.1016/j.heliyon.2024.e24891) [A]
50. Chen et al. (2017). EOMM. Simulation plus company data. [Link](https://arxiv.org/abs/1702.06820) [F]
51. Yee (2006). Motivations for Play in Online Games. *CyberPsychology & Behavior*. n.s. [Link](https://doi.org/10.1089/cpb.2006.9.772) [A]
52. Vuorre, Johannes, Magnusson, Przybylski (2022). Time spent playing video games is unlikely to impact well-being. *Royal Society Open Science*. n = 38,935. [Link](https://doi.org/10.1098/rsos.220411) [A]

**Social play**

53. Cairns, Cox, Day, Martin, Perryman (2013). Who but not where. *IJHCS*. n = 24, 12, 39, mostly students. [Link](https://doi.org/10.1016/j.ijhcs.2013.08.015) [F]
54. Ravaja et al. (2006). Does It Matter with Whom You Play? *Presence*. n.s. [Link](https://doi.org/10.1162/pres.15.4.381) [A]
55. Bateman, Mandryk, Stach, Gutwin (2011). Target assistance for subtly balancing competitive play. *CHI*. n.s. [Link](https://doi.org/10.1145/1978942.1979287) [A]
56. Vicencio-Moreira et al. (2014). The effectiveness (or lack thereof) of aim-assist techniques. *CHI*. Three studies. [Link](https://doi.org/10.1145/2556288.2557308) [A]
57. Vicencio-Moreira (2016). Player Balancing for First-Person Shooter Games. Master's thesis. Five studies. [Link](https://harvest.usask.ca/items/949fd3f0-0a4b-475d-822c-823e9d11e5bc) [A]
58. Kappen et al. (2014). Engaged by boos and cheers. *CHI PLAY*. n.s. [Link](https://doi.org/10.1145/2658537.2658687) [A]
59. Wulf, Schneider, Beckert (2018). Watching Players. *Games and Culture*. N = 548. [Link](https://doi.org/10.1177/1555412018788161) [A]
60. Hamari, Sjöblom (2017). What is eSports and why do people watch it? *Internet Research*. n = 888. [Link](https://doi.org/10.1108/intr-04-2016-0085) [A]
61. Morrier, Mahmassani, Alvarez (2024; related PLOS One paper 2025). Toxicity in Call of Duty. About 4.5 million players. [arXiv](https://arxiv.org/abs/2407.09736) [F], [PLOS One](https://doi.org/10.1371/journal.pone.0325462) [A]
62. Beres et al. (2021). Don't You Know That You're Toxic. *CHI*. n.s. [Link](https://doi.org/10.1145/3411764.3445157) [A]

**Creativity and communities**

63. Blanco-Herrera, Gentile, Rokkum (2019). Video Games can Increase Creativity, but with Caveats. *Creativity Research Journal*. n = 352 students. [Link](https://doi.org/10.1080/10400419.2019.1594524) [A]
64. Dasgupta, Hale, Monroy-Hernández, Hill (2016). Remixing as a Pathway to Computational Thinking. *CSCW*. Over 1 million users. [Link](https://doi.org/10.1145/2818048.2819984) [F]
65. Hill, Monroy-Hernández (2013). The Remixing Dilemma. *American Behavioral Scientist*. [Link](https://doi.org/10.1177/0002764212469359) [A]
66. Tekinbaş, Jagannath, Lyngs, Slovák (2021). Youth-Centered Moderation in Minecraft. *ACM TOCHI*. Ages 8-13. [Link](https://doi.org/10.1145/3450290) [A]
67. Choi, Choi, Seering (2025). Leveling Up Together. *CHI*. 18 teenagers. [Link](https://doi.org/10.1145/3706598.3713969) [A]

**Ages, gender, culture, accessibility, ethics**

68. Hourcade, Bederson, Druin, Guimbretière (2004). Preschool children and adults using mice. *ACM TOCHI*. n = 39. [Link](https://doi.org/10.1145/1035575.1035577) [A]
69. Markopoulos, Read, Giannakos (2021). Design of digital technologies for children. Handbook chapter. [Link](https://doi.org/10.1002/9781119636113.ch49) [A]
70. Olson et al. (2007). Violent video game use by adolescents. *J. Adolescent Health*. n = 1,254. [Link](https://doi.org/10.1016/j.jadohealth.2007.01.001) [A]
71. Olson (2010). Children's Motivations for Video Game Play. *Review of General Psychology*. n = 1,254 plus focus groups. [Link](https://doi.org/10.1037/a0018984) [A]
72. Kaufman et al. (2016). Older Adults' Digital Gameplay. *Simulation & Gaming*. n = 463, aged 55+. [Link](https://doi.org/10.1177/1046878116645736) [A]
73. Boot et al. (2018). Older Adults' Video Game Use in PRISM. *Innovation in Aging*. n = 150. [Link](https://doi.org/10.1093/geroni/igy009) [A]
74. Lange, Wühr, Schwarz (2021). Of Time Gals and Mega Men. *Frontiers in Psychology*. n = 484 and 226. [Link](https://doi.org/10.3389/fpsyg.2021.657430) [A]
75. Ratan et al. (2021). Gender, Gaming Motives, and Genre. *IEEE Transactions on Games*. n = 634 students. [Link](https://doi.org/10.1109/tg.2021.3116077) [A]
76. Beeston, Power, Cairns, Barlet (2018). Players with Disabilities. arXiv. n = 230. [Link](https://arxiv.org/abs/1805.11352) [A]
77. Cairns et al. (2019). Enabled Players. *Games and Culture*. n = 123 and 71. [Link](https://doi.org/10.1177/1555412019893877) [A]
78. Martinez, Froehlich, Fogarty (2024). Playing on Hard Mode. *CHI*. n = 13. [Link](https://doi.org/10.1145/3613904.3642804) [F]
79. Radesky et al. (2022). Manipulative Design in Apps Used by Children. *JAMA Network Open*. 160 children, 133 apps. [Link](https://doi.org/10.1001/jamanetworkopen.2022.17641) [F]
80. Zendle, Meyer, Over (2019). Adolescents and loot boxes. *Royal Society Open Science*. n = 1,155. [Link](https://doi.org/10.1098/rsos.190049) [A]
81. Garea et al. (2021). Loot box meta-analysis. *International Gambling Studies*. 15 studies. [Link](https://doi.org/10.1080/14459795.2021.1914705) [A]
82. Song et al. (2025). Predatory Monetization in Child-Friendly Games. *SOUPS*. n.s. [Link](https://www.usenix.org/conference/soups2025/presentation/song) [A]

**For phones later:** Baxter et al. (2023) found that on-screen joystick habits varied but did not significantly change performance in an obstacle-avoidance game. [Link](https://doi.org/10.1145/3623264.3624461) [A]

**Methods critique:** Vornhagen, Tyack, Mekler (2020). Statistical Significance Testing at CHI PLAY. 119 papers. [Link](https://doi.org/10.1145/3410404.3414229) [S]
