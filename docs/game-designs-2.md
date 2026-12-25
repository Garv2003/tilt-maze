# Jubako: 144 more game designs (games 57 to 200)

Designs on paper. Nothing here has been played, so fun, batch order and numbers are opinion until people try them. The titles have not been checked against app stores or trademarks; do that before release. The 12 rules in `game-designs.md` still apply.

## 1. One-page summary

**Counts**

| Players | New games | Notes |
|---|---|---|
| 2 on one device | 42 | All also playable alone against the computer |
| Up to 4 on one device, at once or in quick turns | 30 | Computer players fill seats in 29; `finger_tangle` needs people |
| 3 to 10 passing one device | 24 | People only |
| Single player | 48 | |

Of the 42, six card and dice games also seat more than two by passing: `change_suit`, `one_more_roll`, `nine_lids`, `under_cup`, `matching_ends`, `home_stretch`. Ten of the first 56 already have a two-player mode.

| Category | New | | Category | New |
|---|---|---|---|---|
| Together (new) | 30 | | Tap | 9 |
| Party (new) | 24 | | Steer | 6 |
| Versus | 26 | | Aim | 6 |
| Cards | 15 | | Remember | 4 |
| Think | 19 | | Numbers | 5 |

**Two new categories, making 10.** *Together* is for up to four people sharing the screen. *Party* is for passing the device round. They need their own trays because people look for them by situation ("there are six of us"), not by skill. Word games stay in Think, because an eleventh tray is not worth it.

**Shared engines, in build order**

| # | Engine | Carries | Starts from |
|---|---|---|---|
| 1 | **Seats**: 1 to 4 players, one button each, shape marks, turned text, bots, rounds, scores | 30 | `push_over/duel.gd` |
| 2 | **Pass**: cover screen, "give it to player 3", secret view, secret vote, turn timer, teams | 24, plus hidden hands | new |
| 3 | **Sketch**: finger strokes stored as points, undo, replay | 5 | new |
| 4 | **Discs**: round bodies that collide, slide and settle; no engine physics | 13 | `bank_shot`, `face_off` |
| 5 | **Table**: hands, piles, dealing, dice, tiles | 15 | `patience/cards.gd`, `pocket_dice` |
| 6 | **Boards**: more rules for the existing player and search | 18 | `board_duel.gd`, `mind.gd` |
| 7 | **Turning arrow**: aim or move with one button | 4 | Seats |
| 8 | **Word lists**: checked words and prompts shipped as text | 13 party, 4 word games | new |

**Filter by number of players.** Put one row of large buttons at the top of the menu: `All  1  2  3-4  5+`. Remember the last choice. A tray with nothing to show disappears. Each card shows small figures: one, two, four or a crowd. Add three fields to each registry entry: fewest people, most people, and way of playing (`solo`, `versus`, `teams`, `co-op`, `pass`). Match on *people*, so `1` also shows games where the computer fills seats, marked "with computer", after the true solo games. Hide touch-only games on a desktop without a touch screen and sensor games without a sensor. A "Pick for us" button chooses a random match.

**Is it really 144 different games?** I dropped about 60 other ideas as near-copies. What remains differs in what you feel or decide, but not equally. Section 5 lists the closest calls and the first 16 I would cut. If time is short, 128 good games beat 144.

## 2. Rules for every multiplayer game here

1. **Telling players apart.** Player 1 is a solid disc, 2 a hollow square, 3 a striped triangle, 4 a diamond with a dot. The accent marks only the thing everyone wants, or whose turn it is.
2. **One finger each.** Four players are four fingers. Never ask for a second one in a four-player game.
3. **Seats.** Buttons sit at the corners, at least 120 px, with text turned to face their owner. The action happens in the middle, where hands meet. One designer suspects that edge controls cause [less contact between players](https://www.gamedeveloper.com/business/local-multiplayer-for-tablets-dos-don-ts-), so several games have no zones at all.
4. **Keys.** Q, C, M and O by default, or button A on each gamepad. Cheap keyboards can lose keys held together, so test this and allow changes. Two people dragging at once need a touch screen or gamepads; with one mouse, the second player uses keys.
5. **Short.** Rounds of 20 to 90 s, matches under 5 minutes: the same designer says [groups lose focus after about 5](https://www.gamedeveloper.com/business/local-multiplayer-for-tablets-dos-don-ts-).
6. **Nobody waits long.** Anyone knocked out can still meddle, or the round ends within 15 s.
7. **No mashing.** Speed of tapping never wins, which is kinder to older hands and [better for access](https://gameaccessibilityguidelines.com/full-list/). Holding games get a "tap on, tap off" setting.
8. **Fair ties.** Presses in the same frame draw. The seat order changes every round.
9. **Reaching over.** People [will meddle in other areas](https://www.gamedeveloper.com/business/local-multiplayer-for-tablets-dos-don-ts-). It must never break the game.
10. **Explain once.** One picture and at most 8 words, then a practice round that doesn't count. In family studies, [unfamiliar rules](https://pmc.ncbi.nlm.nih.gov/articles/PMC12118378/) were a main barrier for older players.
11. **Party prompts** are plain, kind and known to a 10-year-old. Nobody is asked about looks, money, romance, faith or politics. Any prompt can be skipped.
12. **No betting look.** No chips, coins staked or jackpots. Dice and cards score points only.

## 3. The 144 games

**How to read them.** *Choice* is the safe or greedy decision. *Ages* is why a 10-year-old and a 50-year-old can share it. *With* is what it shares. `1-4` means the computer fills empty seats. `pass` means the device goes round.

### Batch 11: Four corners, one button (Seats)

**57. `which_me` WHICH ONE IS ME?** · Together · 1-4 · 2D
Thirty identical walkers wander. One is yours, and nobody tells you which. Hold your button and yours stops. Work out who you are, then get to the door unnoticed. A spotlight wanders; double-tap to accuse whoever is in it.
*Choice:* test often to be sure, or rarely so rivals can't spot you.
*Ages:* needs watching, not speed; everyone laughs at guarding the wrong walker.
*Ends:* one walker leaves by the door. First to three.
*With:* Seats.

**58. `not_me` NOT ME!** · Together · 1-4 · 2D
A fizzing parcel sits with one player. Tap to throw it to the next. You score for every second you hold it, but nobody can see how much fuse is left.
*Choice:* throw at once, or keep earning.
*Ages:* pure nerve; no skill gap at all.
*Ends:* it pops and the holder loses that turn's points. Seven parcels.
*With:* Seats.

**59. `here_cat` HERE, CAT** · Together · 1-4 · 2D
Hold to call a cat in the middle. It strolls towards a lone voice, but if two people call together it sulks and backs off.
*Choice:* call now and risk a clash, or stay silent and let others spoil it.
*Ages:* you read faces, so grandparents often win.
*Ends:* the cat reaches a lap. First to three cats.
*With:* Seats. Later rounds add a second cat.

**60. `recoil_room` RECOIL ROOM** · Together · 1-4 · 2D
Your cannon turns slowly by itself. Tap to fire, and the kick throws you backwards. Shooting is your only way to move.
*Choice:* fire at a rival, or save the shot to escape a wall of spikes.
*Ages:* one tap, slow turning, and lucky bounces help beginners.
*Ends:* one cannon is left, within 60 s as the walls close in.
*With:* Seats, Discs.

**61. `low_tide` LOW TIDE** · Together · 1-4 · 2D
Everyone is out on the sand holding their button. Shells wash up and are shared by whoever is still there. Let go to walk home with your share.
*Choice:* leave early with little, or stay as others go and split it fewer ways.
*Ages:* simple greed, best played out loud.
*Ends:* the wave comes, after a visible warning that is sometimes false. Five tides.
*With:* Seats.

**62. `last_brake` LAST BRAKE** · Together · 1-4 · 3D
All sledges slide towards a cliff. Tap once to brake. The nearest to the edge scores most, and going over scores nothing.
*Choice:* stop safely in the middle, or wait one more moment.
*Ages:* a single tap; surfaces differ each round (ice, snow, gravel), so judgement beats reflex.
*Ends:* all have stopped or fallen. Six slides.
*With:* Seats. Camera from the side.

### Batch 12: Draw and laugh (Pass, Sketch)

**63. `copy_of_copy` COPY OF A COPY** · Party · 3-10 pass · 2D
The first player sees a picture for four seconds and draws it from memory. The next sees only that drawing, and so on. At the end the whole chain plays back.
*Choice:* draw exactly, or simplify so the idea survives.
*Ages:* no words or skill needed; bad drawing is the joke.
*Ends:* everyone has drawn. Vote for the best mistake.
*With:* Pass, Sketch.

**64. `one_line_each` ONE LINE EACH** · Party · 3-10 pass · 2D
Everyone is secretly told what to draw, except one person. Take turns adding one line to the same picture, twice round. Then vote on who didn't know.
*Choice:* draw clearly to prove you know, or vaguely so the bluffer learns nothing.
*Ages:* one line is easy for all.
*Ends:* the vote; a caught bluffer may still guess the picture to steal the win.
*With:* Pass, Sketch, words.

**65. `three_part_beast` THREE PART BEAST** · Party · 3-10 pass · 2D
One person draws a head, another a body, another legs, each seeing only two joining marks. The beast then stands up and walks.
*Choice:* follow the joining marks neatly, or send them somewhere strange for the next person.
*Ages:* nobody can fail, so it suits the shyest player.
*Ends:* the reveal, when the group picks a name from three offered.
*With:* Pass, Sketch.

**66. `who_drew_it` WHO DREW IT?** · Party · 3-10 pass · 2D
Everyone gets eight seconds to draw the same simple thing. The drawings are shuffled, and all guess whose is whose.
*Choice:* draw your usual way so friends score, or in disguise and score by fooling them.
*Ages:* families know each other's hands, so it is warm rather than competitive.
*Ends:* all are matched. Three rounds.
*With:* Pass, Sketch, words.

**67. `eyes_shut` EYES SHUT** · Party · 3-10 pass · 2D
One player shuts their eyes and draws a finger through a maze while the team calls directions. Touching a wall buzzes and costs a second.
*Choice:* short safe instructions, or "go, go, go" down the long corridor.
*Ages:* a child guiding a parent is the best version.
*Ends:* the exit or 45 s. Teams swap; best of three.
*With:* Pass. Mazes from the `maze` generator, wider.

**68. `five_strokes` FIVE STROKES** · Party · 4-10 pass, teams · 2D
Both teams' artists see the same word and bid down: "I can do it in five strokes", "in three". The lowest bidder must draw it in that many.
*Choice:* bid low to win the turn, or let the other team try and fail.
*Ages:* clever ideas beat good drawing.
*Ends:* the team guesses or 40 s pass. First to five.
*With:* Pass, Sketch, words.

### Batch 13: Two people, one table (Discs, duel layout)

**69. `through_gap` THROUGH THE GAP** · Versus · 1-2 · 2D
A wall with one small gap splits the table. Both players pull back and fling discs at once, with no turns. Clear your half first.
*Choice:* fling fast and jam the gap, or aim each shot while discs pour in.
*Ages:* a well-loved French wooden game; easy to grasp, frantic for all.
*Ends:* one half is empty. Best of five.
*With:* Discs, `aim.gd`.

**70. `spot_kick` SPOT KICK** · Versus · 1-2 · 3D
Swipe to shoot; the keeper swipes to dive. Players swap roles each kick. The kicker's run-up shows a small lean, which can be faked by swiping late.
*Choice:* the wide corner that can miss, or a safer shot the keeper may read.
*Ages:* a guessing contest, not a speed test.
*Ends:* best of five kicks, then sudden death.
*With:* Duel layout.

**71. `last_stone` LAST STONE** · Aim · 1-2 · 3D
Slide heavy stones up the ice, four each in turn. Only the stones nearest the centre score. While a stone moves, rub the ice to carry it farther.
*Choice:* place a guard, or knock the rival's best stone away and risk your own.
*Ages:* slow, tactical, every throw is a talking point.
*Ends:* three ends of eight stones.
*With:* Discs, `aim.gd`.

**72. `thread_pair` THREAD THE PAIR** · Aim · 1-2 · 2D
You have three coins. Flick one so that it passes *between* the other two. Succeed and go again; fail and your rival plays. Shoot at goal when you dare.
*Choice:* another careful pass upfield, or a long shot now.
*Ages:* the old school-desk coin game many parents know.
*Ends:* first to three goals.
*With:* Discs, `aim.gd`.

**73. `over_net` OVER THE NET** · Versus · 1-2 · 2D
Two round players, one ball, one net. Drag to run and flick up to jump. Three touches, then it must cross.
*Choice:* send it back at once, or use all three touches to set up a steep smash.
*Ages:* floaty ball and big players give everyone time.
*Ends:* first to seven. Two against two computers is a later rung.
*With:* Discs, duel layout.

**74. `hill_and_wind` HILL AND WIND** · Aim · 1-2 · 2D
Two forts face each other across a hill. Take turns to set angle and power against the wind. Every shot leaves a crater.
*Choice:* arc safely over the hill, or dig straight through it over three shots and own a flat line afterwards.
*Ages:* no clock, and each miss teaches the next shot.
*Ends:* a fort takes three hits.
*With:* `aim.gd`; ground stored as a row of heights.

### Batch 14: On the same side (Seats, co-op and teams)

**75. `long_rope` LONG ROPE** · Together · 1-4 · 2D
One long rope turns and everyone jumps it, each with their own button. Players stand along it, so the rope reaches each at a slightly different moment.
*Choice:* the group may tap together between jumps to speed up for double points.
*Ages:* playground game; one shared streak, and the group counts aloud.
*Ends:* the third trip by anyone.
*With:* Seats.

**76. `table_lift` TABLE LIFT** · Together · 1-4 · 3D
Four people each hold up one corner of a table. Hold to raise your corner, release to lower it. Roll the ball together into the marked hollow.
*Choice:* roll gently, or tip hard to beat the clock and collect the far star.
*Ages:* you must talk, and nobody can win alone.
*Ends:* the ball falls three times. Levels continue.
*With:* Seats; ball maths from `maze`. Two people take two corners each.

**77. `one_way_each` ONE WAY EACH** · Together · 1-4 · 2D
One small explorer, four directions, and each player owns just one of them. Guide it through a maze of moving hazards.
*Choice:* the short path past the hazard, or the long way that needs more swaps between people.
*Ages:* "Left! Who is left?" is funny at any age.
*Ends:* three lost lives. Directions change owner on each floor.
*With:* Seats. With two people each owns two.

**78. `in_stroke` IN STROKE** · Together · 1-4, teams · 2D
Two boats, two rowers in each. Press to dip your oar and release to pull. Matched strokes surge; mismatched ones turn the boat.
*Choice:* a slow steady rhythm, or a faster one your partner may lose.
*Ages:* a calm rower suits an excited one, and pairs mix ages well.
*Ends:* first over the line, about 60 s.
*With:* Seats. Strokes are paced, so mashing sinks you.

**79. `crossroads` CROSSROADS** · Together · 1-4 · 2D
Each player owns the stop light of one road. Hold for red. Let traffic through without a crash or an endless queue.
*Choice:* let your long queue go for a bonus, or hold it so a neighbour's can pass.
*Ages:* everyone understands traffic; panic builds slowly.
*Ends:* three bumps, or a queue leaves the screen.
*With:* Seats. Alone, you run two roads.

**80. `two_a_side` TWO A SIDE** · Together · 1-4, teams · 2D
Table football for four. Your row of figures slides by itself; tap to kick. A late kick goes harder and straighter.
*Choice:* clear the ball at once, or trap it by holding and wait for a gap.
*Ages:* one button, and partners cover each other.
*Ends:* first to five.
*With:* Seats, Discs.

### Batch 15: Secrets (Pass, secret view and vote)

**81. `blank_one` THE BLANK ONE** · Party · 3-10 pass · 2D
Everyone sees the same secret word except one, who sees a blank. In turn, each says one clue word aloud. Then all vote.
*Choice:* a clear clue proves you know, but hands the word to the blank one.
*Ages:* words are things a child knows; adults overthink and look guilty.
*Ends:* the vote. If caught, the blank one gets one guess at the word.
*With:* Pass, words.

**82. `loose_plank` LOOSE PLANK** · Party · 5-10 pass · 2D
A crew builds bridges. The leader picks builders, and each secretly lays a sound plank or a cracked one. Two or more players are secret spoilers.
*Choice:* a spoiler can crack a plank now, or lay a good one and be trusted later.
*Ages:* nobody is ever knocked out, so all argue to the end.
*Ends:* three sound or three fallen bridges.
*With:* Pass.

**83. `whats_in_box` WHAT'S IN THE BOX?** · Party · 3-8 pass · 2D
You peek in a box: treat or sock. Give it to someone and say what's inside. They keep it, or peek and pass it on with their own claim.
*Choice:* believe and open, or peek and take over the lying.
*Ages:* one sentence of bluffing; children are alarmingly good.
*Ends:* someone holds three socks; most treats wins.
*With:* Pass.

**84. `lowest_alone` LOWEST ALONE** · Party · 3-10 pass · 2D
Everyone secretly picks a number from 1 to 12. The lowest number that nobody else picked wins the round and scores its value.
*Choice:* a low number is likelier to win but likelier to be shared.
*Ages:* explained in ten seconds, endlessly arguable.
*Ends:* seven rounds, about three minutes. Reveals climb up from 1 for drama.
*With:* Pass.

**85. `how_many_of_us` HOW MANY OF US?** · Party · 4-10 pass · 2D
A gentle question such as "Have you ever fallen asleep on a bus?" Everyone secretly answers yes or no, and guesses how many said yes.
*Choice:* an exact guess scores three; a two-number range scores one.
*Ages:* you learn things about your own family.
*Ends:* eight questions. Only the total is shown, never who.
*With:* Pass, prompts.

**86. `hide_and_peek` HIDE AND PEEK** · Party · 3-10 pass · 2D
A drawn house has 20 hiding places. Each player secretly picks one, then takes turns opening a door. Opening next to someone creaks.
*Choice:* the cosy cupboard everybody thinks of, or the dull spot that scores less.
*Ages:* hide and seek, sitting down.
*Ends:* one hider is left. Found players haunt: they may fake one creak.
*With:* Pass.

### Batch 16: Everyone's favourites (single player)

**87. `drop_and_double` DROP AND DOUBLE** · Numbers · 1 · 2D
Drop round numbers into a jar. Two equal ones that touch join into one bigger ball, which shoves its neighbours.
*Choice:* drop where it's tidy, or on a slope hoping it rolls into a chain.
*Ages:* one finger, no clock, happy accidents.
*Ends:* the jar stays above its line for two seconds.
*With:* Discs, at most 45 bodies. Unlike `hot_merge`, it is physical and never exact.

**88. `one_more_room` ROOM FOR ONE MORE** · Think · 1 · 2D
Three pieces at a time. Place them on an 8 by 8 board; full rows and columns vanish.
*Choice:* clear a line now, or build two and clear both with one piece for triple.
*Ages:* unhurried, familiar, playable while chatting.
*Ends:* no piece fits. The three pieces dealt always fit in some order.
*With:* `grid_input.gd`, piece dragging from `snug_fit`.

**89. `hang_on` HANG ON** · Aim · 1 · 2D
Shoot shapes up at a hanging cluster. Three alike let go, and everything below them falls too.
*Choice:* pop the easy three, or bank a shot off the wall to cut the thread holding twenty.
*Ages:* aiming is slow and the line is shown.
*Ends:* the cluster reaches the floor.
*With:* `ricochet` path maths, hex grid. Shapes and fills, never colour.

**90. `pour_over` POUR OVER** · Think · 1 · 2D
Glasses hold layers of patterned liquid. Pour the top layer onto a matching one until each glass is pure.
*Choice:* use the spare glass for quick progress, or save it for a star.
*Ages:* restful, no reading, free undo.
*Ends:* all glasses are sorted. Endless levels.
*With:* Boards made by a solver ahead of time. Stripes, dots, solid and waves mark the liquids.

**91. `two_flippers` TWO FLIPPERS** · Tap · 1 · 2D
A pinball table drawn in white lines: left half for the left flipper, right half for the right. Light the five lamps to open the deep hole.
*Choice:* shoot the safe middle, or the narrow ramp that returns fast.
*Ages:* nostalgia for one, new toy for the other.
*Ends:* three balls.
*With:* Discs. One excellent table, not five weak ones.

**92. `free_tiles` FREE TILES** · Cards · 1 · 2D
Tiles lie in layers. Take matching pairs whose long side is free until none remain.
*Choice:* take the easy pair, or the one that uncovers three more.
*Ages:* a favourite of older players; bold shapes replace tiny script.
*Ends:* clear, or no pairs remain and you undo.
*With:* Table. Deals are built backwards, so all can be won.

### Batch 17: Quick clever boards (Boards)

**93. `nowhere_left` NOWHERE LEFT** · Versus · 1-2 · 2D
Move your piece one step, then knock out any empty tile. Whoever can't move loses.
*Choice:* wreck the floor round your rival, or keep your own patch large.
*Ages:* two sentences of rules, and a child can truly beat an adult.
*Ends:* someone is stuck, about two minutes.
*With:* Boards. 6 by 6 board.

**94. `borrowed_moves` BORROWED MOVES** · Versus · 1-2 · 2D
Five move cards lie in the open: two yours, two theirs, one waiting. Use a card and it goes to the waiting slot, so your rival gets it next.
*Choice:* make the strong move now, or refuse to hand it over.
*Ages:* nothing to memorise; the cards show every move.
*Ends:* capture the leader, or walk yours to the far gate.
*With:* Boards. Invent all move patterns ourselves.

**95. `sent_there` SENT THERE** · Versus · 1-2 · 2D
Nine small three-in-a-row boards form a big one. The square you choose decides which small board your rival must play in.
*Choice:* win a small board, or avoid sending them somewhere good.
*Ages:* everyone knows the small game already, so it takes seconds to start.
*Ends:* three small boards in a row.
*With:* Boards.

**96. `corner_only` CORNERS ONLY** · Versus · 1-2 · 2D
Lay odd-shaped pieces on a shared board. Yours may touch each other only at the corners, never along a side.
*Choice:* grab the middle early with big pieces, or keep small ones to slip through gaps.
*Ages:* spatial, not verbal; pieces turn with a tap.
*Ends:* neither can place. Fewest squares left wins.
*With:* Boards for turns, `snug_fit` pieces. 10 by 10.

**97. `long_way_round` THE LONG WAY ROUND** · Versus · 1-2 · 2D
Race a piece to the far side. Each turn, step once or place one of eight fences. You may never close the last path.
*Choice:* run, or spend a fence to add six steps to their trip.
*Ages:* mischief is easy to see and enjoy.
*Ends:* someone arrives.
*With:* Boards. A path search checks fences and shows both distances.

**98. `big_over_small` BIG OVER SMALL** · Versus · 1-2 · 2D
Three in a row with small, medium and large pieces. A larger one may cover a smaller, and pieces can move later, uncovering what lay beneath.
*Choice:* cover a threat, or keep your last large piece in reserve.
*Ages:* a memory slip loses to a child who remembered.
*Ends:* three visible in a row.
*With:* Boards.

### Batch 18: Strange things to do together (Seats)

**99. `finger_tangle` FINGER TANGLE** · Together · 2-4 · 2D
Everyone keeps one finger on their own drifting shape. The paths cross, so hands and arms knot together. Lift and you're out.
*Choice:* follow closely, or lean over and block with your wrist.
*Ages:* physical comedy; age means nothing.
*Ends:* one finger is left, within 60 s.
*With:* Seats marks. Touch only, with no computer rivals. Shapes keep 130 px apart.

**100. `tippy_plate` TIPPY PLATE** · Together · 1-4 · 3D
A plate balances on a point. In turn, set one of your pieces on it. If it tips, you collect whatever slides off.
*Choice:* a light piece near the middle, or your heaviest far out, so the next player is doomed.
*Ages:* one shared held breath each turn.
*Ends:* someone has no pieces left.
*With:* Seats for turns. Tilt is a simple sum of weight times distance.

**101. `you_cut` YOU CUT, I PICK** · Together · 1-4 · 2D
One player slices an odd-shaped cake with toppings into as many parts as there are players. The others pick first, and the cutter gets what's left.
*Choice:* cut evenly, or make a slice that only *looks* small and hope it's left.
*Ages:* every family already has this argument.
*Ends:* everyone has cut once.
*With:* Seats. Areas by polygon maths.

**102. `in_your_head` IN YOUR HEAD** · Together · 1-4 · 2D
A clock runs to a target, say 11 seconds, then hides. Press when you think it is time. Nearest wins, but late scores nothing.
*Choice:* press early and safe, or squeeze the last half second.
*Ages:* no reactions at all; steady people shine.
*Ends:* seven rounds. The screen tries to distract you.
*With:* Seats.

**103. `peek_throw` PEEK AND THROW** · Together · 1-4 · 2D
Four snow forts. Hold to stand up, and your aim narrows while you are up. Release to throw and duck.
*Choice:* a quick wild throw, or stand longer for a sure hit while exposed.
*Ages:* hiding and popping up is a child's joy; patience wins.
*Ends:* a fort loses its three hats. Others may still throw soft snow.
*With:* Seats. Target changes with a short second tap.

**104. `corner_flip` CORNER FLIP** · Together · 1-4 · 2D
Each corner has a goal and one flipper. Balls roll about, and more join.
*Choice:* bat the ball away early, or hit at the very tip for a fast shot across the table.
*Ages:* a single flip, slow first ball, and big saves feel heroic.
*Ends:* someone concedes seven; fewest wins. About 90 s.
*With:* Seats, flippers from `two_flippers`, Discs.

### Batch 19: Card evenings (Table)

**105. `clean_table` CLEAN TABLE** · Cards · 1-2 · 2D
Play a card to take one of equal value, or several that add up to it. Empty the table for a bonus.
*Choice:* take two cards now, or leave a total your rival can't make.
*Ages:* small sums make good practice; from an old Italian game.
*Ends:* a 40-card deck runs out, about four minutes.
*With:* Table. Hidden hands use the cover screen.

**106. `change_suit` CHANGE THE SUIT** · Cards · 1-4 pass · 2D
Match the pile by suit or number, or draw. Eights fit anywhere and let you name the suit.
*Choice:* play your eight to escape now, or keep it for the last card.
*Ages:* almost every family knows a cousin of it.
*Ends:* an empty hand; others count what they hold. Three deals.
*With:* Table, Pass. No action cards beyond the eight.

**107. `quick_piles` QUICK PILES** · Cards · 1-2 · 2D
No turns. Both players race to play cards one higher or lower onto two shared piles.
*Choice:* play the first card you see, or hold it to run three in a row.
*Ages:* a speed handicap deals the faster player extra cards.
*Ends:* a hand is empty. Best of three.
*With:* Table, duel layout. The real-time cousin of `up_down`.

**108. `blind_bids` BLIND BIDS** · Cards · 1-2 · 2D
A prize card from 1 to 9 is shown. Both secretly spend one card from the same set of nine. Higher takes the prize, and both cards are gone.
*Choice:* spend your nine on the big prize, or make them waste theirs.
*Ages:* no luck in your hand, and guessing the person matters most.
*Ends:* nine prizes, two minutes. Ties carry over.
*With:* Table, cover screen.

**109. `tidy_hand` TIDY HAND** · Cards · 1-2 · 2D
Draw and discard to sort seven cards into runs and sets. Knock when your loose cards are low.
*Choice:* knock early for a small win, or wait to finish completely and risk being caught.
*Ages:* unhurried, and the game marks your sets for you.
*Ends:* a knock or a complete hand. First to 50.
*With:* Table, cover screen.

**110. `call_it` CALL IT** · Cards · 1-2 · 2D
Look at your cards and say exactly how many rounds you'll win. High card takes each round; you must follow suit.
*Choice:* promise low and duck, or promise high for more points.
*Ages:* a bad hand is as good as a great one if you judge it well.
*Ends:* hands of 3, 5, 7, 5, 3 cards.
*With:* Table, cover screen. A gentle door into trick games.

### Batch 20: Talk, act, shout (Pass, words)

**111. `held_high` HELD HIGH** · Party · 3-10 pass, teams · 2D
Hold the device up so that only the others see the word. They describe or act it. Tip it down for right, up to skip.
*Choice:* stick with a hard word, or skip and lose a second.
*Ages:* choose easy, mixed or tricky words.
*Ends:* 60 s per player.
*With:* Pass, words, `tilt.gd`. Without a sensor, a friend taps.

**112. `word_by_word` WORD BY WORD** · Party · 4-10 pass, teams · 2D
Two people give a clue together, each saying one word at a time in turn, to make a sentence. Their team guesses.
*Choice:* steer the sentence your way, or trust where your partner is heading.
*Ages:* a child and a grandparent make the funniest pair.
*Ends:* 60 s, then swap. Two rounds each.
*With:* Pass, words.

**113. `say_it_like` SAY IT LIKE THIS** · Party · 3-10 pass · 2D
Read out an ordinary sentence ("The soup is ready") in a secret mood, such as proud, spooky or sleepy. The rest pick from six moods.
*Choice:* play it plainly for one point each, or choose a subtle mood for double.
*Ages:* short sentences, large print, no acting talent needed.
*Ends:* everyone has performed twice.
*With:* Pass, prompts.

**114. `somewhere_between` SOMEWHERE BETWEEN** · Party · 3-10 pass, teams · 2D
A dial runs between two opposites, such as "quiet" and "loud". One person sees the hidden target and names one thing that belongs there. The team turns the dial.
*Choice:* a common example, or a clever one only your team will get.
*Ages:* the arguing is the game, and there is no wrong knowledge.
*Ends:* everyone has given a clue.
*With:* Pass, word pairs.

**115. `name_that_many` NAME THAT MANY** · Party · 4-10 pass, teams · 2D
"Things in a kitchen." Teams bid up: "We can name eight in 30 seconds." When a team is dared, it must do it.
*Choice:* bid one more, or dare them now.
*Ages:* children win at animals, adults at tools.
*Ends:* bid met or missed. First to five.
*With:* Pass, topics. The rivals tap to count.

**116. `say_and_pass` SAY IT AND PASS** · Party · 3-10 pass · 2D
Name something from the topic and hand the device on before a hidden timer buzzes. No repeats.
*Choice:* say the easy answer now, or save it in case the phone returns.
*Ages:* a short panic everyone shares.
*Ends:* it buzzes and the holder takes a mark. Fewest marks after nine topics.
*With:* Pass, topics. The spoken cousin of `not_me`.

### Batch 21: Weight and momentum (single player)

**117. `soft_landing` SOFT LANDING** · Tap · 1 · 2D
Drift down to a landing pad. Hold left or right for a side engine, both for a strong brake. Fuel is short.
*Choice:* the wide pad, or a narrow one that pays five times and refuels you.
*Ages:* slow and thoughtful; early pads are huge.
*Ends:* a hard landing or no fuel.
*With:* Nothing. Feel: arguing with inertia.

**118. `heavy_feather` HEAVY FEATHER** · Tap · 1 · 2D
A round bird rolls over endless hills. Hold to become heavy going down; release to fly off the rise.
*Choice:* small safe hops, or hold deeper for a huge flight that may land badly.
*Ages:* one button that feels lovely before you are any good.
*Ends:* dusk catches you. Great landings hold it back.
*With:* Heights as in `hill_and_wind`.

**119. `into_wind` INTO THE WIND** · Steer · 1 · 3D
Sail round buoys. You can't sail straight at the wind, so you zigzag towards it, and the sail shows how well it is filled.
*Choice:* hug the wind for a short slow line, or bear away for a longer, faster one.
*Ages:* adults enjoy the craft, children enjoy the boat.
*Ends:* a three-buoy race against your best ghost.
*With:* Best-run ghost from `drift_ring`.

**120. `back_it_up` BACK IT UP** · Steer · 1 · 3D
Reverse a small truck and trailer into a bay. The trailer swings the opposite way to your steering.
*Choice:* one brave sweep for three stars, or pull forward and straighten up.
*Ages:* a real puzzle parents know and children find hilarious.
*Ends:* parked. No clock; bumps cost a star.
*With:* Nothing. Levels made from bay, angle and obstacles.

**121. `swing_load` SWING LOAD** · Tap · 1 · 3D
A crane slides by itself with its load swinging below. Tap once to stop the crane, again to release. The load keeps its swing.
*Choice:* wait for it to settle, or let go mid-swing for a bonus.
*Ages:* watching the rhythm matters more than reflexes.
*Ends:* three missed crates.
*With:* `stack` scene. Here you throw, not line up.

**122. `gathering_snow` GATHERING SNOW** · Steer · 1 · 3D
Roll a snowball through a tiny village. It picks up anything smaller than itself: pebbles, then hats, benches and finally houses.
*Choice:* tidy up small things, or charge at something that may be too big and break you smaller.
*Ages:* pure delight; nobody is bad at it.
*Ends:* a two-minute sunset. Score is size.
*With:* `tilt.gd`, MultiMesh.

### Batch 22: Moving with one button (Seats)

Four people share one arena or track, each moving with a single button. In `hot_crown` your arrow turns by itself, and you hold to go where it points. `all_at_once`, `recoil_room` and `tongue_out` aim with the same turning arrow.

**123. `hot_crown` HOT CROWN** · Together · 1-4 · 2D
Touch the crown to take it. Wearing it scores, but makes you slower and wider.
*Choice:* chase the wearer, or wait where they must flee to.
*Ages:* tag round a table, and the leader is always the target, so scores stay close.
*Ends:* someone has worn it for 20 s in total.
*With:* Seats, turning arrow.

**124. `land_loop` LAND LOOP** · Together · 1-4 · 2D
You always move; tap to turn a corner clockwise. Leave your patch, draw a loop and return home to own everything inside.
*Choice:* a little loop close to home, or a giant one while anyone may cut your trail.
*Ages:* small loops alone can win against greedy adults.
*Ends:* 75 s; most land wins. A cut trail only sends you home.
*With:* Seats, grid. Unlike `walled_in`, you build rather than block.

**125. `on_your_head` ON YOUR HEAD** · Together · 1-4 · 2D
Tap to flap. You drift the way you last bounced. When two players meet, the higher one wins and the lower drops a feather.
*Choice:* stay high and safe, or dive for feathers on the ground.
*Ages:* paced flapping, slow falls and silly collisions.
*Ends:* first to eight feathers.
*With:* Seats, Discs.

**126. `all_at_once` ALL AT ONCE** · Together · 1-4 · 2D
Everyone locks an arrow and a strength on a small floating floor. Then all pieces launch together.
*Choice:* attack where they are, or guess where they will go.
*Ages:* no speed needed; the crash you planned rarely happens.
*Ends:* one player's pieces remain. The floor shrinks each turn.
*With:* Seats, Discs. Unlike `push_over`, it is a plan, not a wrestle.

**127. `keep_up` KEEP UP** · Together · 1-4 · 2D
All run on one shared screen. Tap to jump. The leader pulls the camera along, and anyone who falls off the back floats in a bubble until the next checkpoint.
*Choice:* follow the low road, or the high road with a boost that may end in a gap.
*Ages:* bubbles keep beginners in; leaders meet hazards first.
*Ends:* first to three checkpoints led.
*With:* Seats, `overunder` track pieces.

**128. `crossed_tracks` CROSSED TRACKS** · Together · 1-4 · 3D
Four toy trains run on loops that cross. Hold to go, release to stop. A bump sends both back.
*Choice:* wait at the crossing, or trust the other person to blink first.
*Ages:* two states, go and stop, and a lot of eye contact.
*Ends:* first to five laps.
*With:* Seats, `drift_ring` camera. Here the danger is people, not bends.

### Batch 23: Words and clues (single player)

English only at first. The words need a checked, freely licensed list. Never use slurs or rare words.

**129. `one_letter` ONE LETTER AT A TIME** · Think · 1 · 2D
Turn COLD into WARM by changing one letter at a time, with a real word at every step.
*Choice:* any path wins; the shortest earns three stars.
*Ages:* starts with three letters; a hint shows one step for free. Lewis Carroll's puzzle from the 1870s.
*Ends:* the target word is made.
*With:* Word list. Shortest path by search.

**130. `winding_words` WINDING WORDS** · Think · 1 · 2D
Drag through neighbouring letters to spell. Used letters vanish and new ones drop in.
*Choice:* clear short words quickly, or build round a long one while hot letters burn down.
*Ages:* three-letter words keep a child alive; adults hunt for seven.
*Ends:* a hot letter reaches the bottom.
*With:* Word list, `grid_input.gd` drag. Turn-based, no clock.

**131. `secret_letters` SECRET LETTERS** · Think · 1 · 2D
An old proverb has every letter swapped for a shape. Guess one and it fills in everywhere.
*Choice:* reason from short words, or gamble on a guess that spoils a star.
*Ages:* children spot patterns, older players know the sayings.
*Ends:* the proverb is read.
*With:* A list of about 200 traditional proverbs, checked by hand.

**132. `four_groups` FOUR GROUPS** · Think · 1 · 2D
Sixteen words hide four groups of four. Some words seem to fit two groups.
*Choice:* send the sure group first, or the tricky one early for a bonus star.
*Ages:* best solved leaning over one screen together.
*Ends:* all found, or four mistakes and a friendly reveal.
*With:* Word lists. Boards must be written by a person: at least 100.

**133. `one_lies` ONE OF THEM LIES** · Think · 1 · 2D
Four suspects each make a statement about who ate the pie. Exactly one is lying. Tap the culprit.
*Choice:* accuse now for a star, or ask for a free extra clue.
*Ages:* tiny stories, real logic, good to read aloud.
*Ends:* a correct accusation. Later cases have more suspects and two liars.
*With:* A generator proves one answer; sentences come from templates.

**134. `weigh_up` WEIGH IT UP** · Numbers · 1 · 2D
Scales show that two stars balance three moons. Find what each shape weighs.
*Choice:* use a limited weighing to be sure, or answer from what you have.
*Ages:* early algebra without any letters.
*Ends:* all weights are right. Later: find the one false coin in few weighings.
*With:* Generator with one answer.

### Batch 24: Knowing each other (Pass)

**135. `line_up` LINE UP** · Party · 3-10 pass, co-op · 2D
Everyone gets a secret number from 1 to 100. Given a topic ("things that are heavy"), say an example to match your number. Together, line up from low to high.
*Choice:* lock the certain neighbours, or place all at once for a clean sweep.
*Ages:* no losers, and "How heavy is a cow to *you*?" starts real talk.
*Ends:* the reveal. Three lives over five rows.
*With:* Pass, topics.

**136. `best_to_worst` BEST TO WORST** · Party · 3-10 pass · 2D
One player secretly ranks five small things: rain, toast, Mondays, socks, queues. The rest agree on the order they think that person chose.
*Choice:* the group may lock two sure places for one point each, or go for all five.
*Ages:* everyone is the expert on themselves.
*Ends:* each person has ranked once.
*With:* Pass, prompts.

**137. `real_or_made_up` REAL OR MADE UP?** · Party · 3-10 pass · 2D
You see either an odd little picture or an empty card. Describe the picture for 20 seconds. The others vote whether there was one.
*Choice:* invent something believable, or make the truth sound false.
*Ages:* imagination beats knowledge.
*Ends:* everyone has described twice.
*With:* Pass. Pictures are assembled from drawn parts.

**138. `add_a_beat` ADD A BEAT** · Party · 3-10 pass · 2D
Repeat the tapped tune on four pads, then add one note of your own and pass.
*Choice:* add something easy to be kind, or an awkward one that may return to you.
*Ages:* pads light up as well as sound, so it works muted.
*Ends:* a mistake costs one of two lives; last player wins. The finished tune plays back.
*With:* Pass, `sfx.gd` pitches.

**139. `full_brim` FULL TO THE BRIM** · Party · 3-10 pass, teams · 2D
The device is a bowl of water. Carry it to your teammate without spilling. Then back.
*Choice:* walk slowly, or hurry with a fuller bowl for more points.
*Ages:* careful old hands against quick young feet.
*Ends:* one minute per team; the most water wins.
*With:* Pass, `tilt.gd`. Sensor only. Say "walk, don't run, two hands".

**140. `sleepy_wink` SLEEPY WINK** · Party · 5-10 pass · 2D
The device secretly names one Sandman and is put down. The Sandman winks at people, who fall asleep with a loud snore. Accuse them before all are asleep.
*Choice:* accuse on a hunch, or wait for proof and maybe get winked at.
*Ages:* the traditional winking game, made gentle.
*Ends:* a right accusation, or two wrong ones.
*With:* Pass.

### Batch 25: Busy hands (single player)

**141. `lift_duty` LIFT DUTY** · Tap · 1 · 2D
Run a lift in a small hotel. Tap a floor to send it. Guests carry the number they want and slowly lose patience.
*Choice:* fetch one cross guest, or wait to fill the lift for a bonus.
*Ages:* understood at a glance; pressure grows floor by floor.
*Ends:* three guests take the stairs.
*With:* Queue drawing, shared with `short_lines`.

**142. `switch_yard` SWITCH YARD** · Tap · 1 · 2D
Trains marked with shapes roll into a yard. Tap junctions so each reaches its matching shed.
*Choice:* set points early and safely, or let two trains through one gap for double.
*Ages:* looking ahead beats fast fingers.
*Ends:* three wrong sheds.
*With:* `crossroads` vehicles.

**143. `short_lines` SHORT LINES** · Think · 1 · 2D
Stops appear on a map. Draw lines between them, and little trains carry passengers to matching shapes.
*Choice:* extend a line to reach a new stop, or keep it short so trains return sooner.
*Ages:* calm drawing at first, real planning later. Pausing to redraw is allowed.
*Ends:* a stop stays overcrowded.
*With:* `lift_duty` queues. At most 25 stops.

**144. `keep_them_up` KEEP THEM UP** · Tap · 1 · 2D
Juggle. Tap a ball as it falls: low taps send it high, high taps send it low.
*Choice:* throw high to buy time, or low for more points. Take a fourth ball when offered?
*Ages:* two balls are easy for anyone, five for no one.
*Ends:* three drops.
*With:* Nothing. Keyboard uses one key for each hand.

**145. `catch_rain` CATCH THE RAIN** · Aim · 1 · 2D
Hot rocks fall towards your six tents. Tap the sky, and an umbrella opens *after a delay*, so aim where the rock will be.
*Choice:* one umbrella per rock, or wait and catch three with one.
*Ages:* slow rocks teach the lead; umbrellas are limited, so no mashing.
*Ends:* no tents are left. One is rebuilt each wave.
*With:* Growing circles from `chain_bloom`.

**146. `stand_guard` STAND GUARD** · Think · 1 · 2D
Beetles follow a winding path to your picnic. You own only four guards, each with a different reach. Move them as the wave passes.
*Choice:* leave them safe, or lift one mid-wave to use it twice.
*Ages:* no shop or upgrades, only good places.
*Ends:* the picnic is gone.
*With:* Nothing. Moving guards replaces buying them.

### Batch 26: Quick eyes round the table (Seats)

**147. `same_same` SAME, SAME** · Together · 1-4 · 2D
Shapes turn over one by one. Press when the last two match, but the rule changes: same shape, same number, same fill.
*Choice:* press on instinct, or check the rule and risk being second.
*Ages:* a handicap can give one player a head start. Based on Snap.
*Ends:* first to seven. A wrong press gives everyone else a point.
*With:* Seats. `hair_trigger` tests speed, this tests attention.

**148. `about_that_many` ABOUT THAT MANY** · Together · 1-4 · 2D
A flock crosses the screen. Then a counter climbs from zero, and you press when it reaches the number you saw.
*Choice:* press first and win ties, or wait to be exact.
*Ages:* estimating is equal at every age; nobody can count forty birds.
*Ends:* five flocks; later ones mix birds and kites.
*With:* Seats.

**149. `going_going` GOING, GOING** · Together · 1-4 · 2D
A set of shapes is for sale and its price ticks *down*. First to press buys. Collect three alike; everyone starts with the same 20 leaves.
*Choice:* pay now, or wait one tick and perhaps lose it.
*Ages:* silence, glances, then a sudden slap.
*Ends:* twelve sales. Leftover leaves break ties.
*With:* Seats. Leaves, not money.

**150. `tongue_out` TONGUE OUT** · Together · 1-4 · 2D
Four frogs, one pond. Hold to stretch your tongue and release to snap it back with what it touched. Long tongues return slowly.
*Choice:* the near fly, or the golden one beyond the wasp.
*Ages:* funny at once, and distance balances quick players.
*Ends:* 60 s. Wasps make a frog hiccup for two.
*With:* Seats. The frog turns slowly by itself.

**151. `hop_or_skip` HOP OR SKIP** · Together · 1-4 · 2D
Race along stepping stones. Tap for one stone, hold briefly for two. Wrong step, wet feet, a second lost.
*Choice:* steady single hops, or read ahead and use long ones.
*Ages:* longer lanes can be set for faster players.
*Ends:* first across, 30 s. Best of five.
*With:* Seats. A race of reading, not of tapping.

**152. `when_it_looks` WHEN IT LOOKS** · Together · 1-4 · 3D
Hold to creep towards a sleeping owl's lamp. When it turns its head, let go. Movers go back to the start.
*Choice:* stop at the first twitch, or steal one more step.
*Ages:* played in playgrounds everywhere; pauses vary, so nobody can learn them.
*Ends:* a lamp is touched. Best of three.
*With:* Seats. Hold must feel instant to release.

### Batch 27: Uneven duels (duel layout)

**153. `arms_length` ARM'S LENGTH** · Versus · 1-2 · 2D
Two fencers on a line. Drag to step; tap to lunge. A lunge reaches exactly two steps and leaves you open.
*Choice:* step in to tempt a lunge and strike back, or attack first.
*Ages:* slow footwork, single touches, long stares.
*Ends:* first to five touches.
*With:* Duel layout. A fight about distance only.

**154. `junk_mail` JUNK MAIL** · Versus · 1-2 · 2D
Both sort falling pairs of shapes into three-of-a-kind. Every match posts junk into the other person's tray.
*Choice:* clear now to stay alive, or build a chain that buries them.
*Ages:* each side picks its own speed.
*Ends:* a tray overflows. Best of three.
*With:* Duel layout, `one_more_room` grid. Alone, it is a survival game too.

**155. `barely_there` BARELY THERE** · Versus · 1-2 · 2D
Both players are invisible. You show for a moment when you throw, bump a wall or cross the light. Even you must remember where you are.
*Choice:* throw and reveal yourself, or creep closer.
*Ages:* thinking and listening beat aiming.
*Ends:* a hit. First to three.
*With:* Duel layout. Later rounds add a slow sweeping light.

**156. `exact_zero` EXACTLY ZERO** · Aim · 1-2 · 3D
Throw darts at a ring board: drag to steady a swaying hand, release to throw. Count down from 101 and land on zero exactly.
*Choice:* aim for the thin triple, or the fat single that leaves an easy finish.
*Ages:* the game does the sums; children learn them anyway.
*Ends:* exactly zero. Too many and the turn is void.
*With:* `ten_down` turns and scoreboard.

**157. `two_ends` TWO ENDS** · Versus · 1-2, co-op · 2D
A bar carries a rolling ball up a wall full of holes. One person raises the left end, the other the right. Bring it to the lit hole.
*Choice:* climb slowly and level, or tip and roll past a cluster.
*Ages:* a team of two learns each other's pace.
*Ends:* three balls lost.
*With:* `maze` ball maths. Alone, use both thumbs.

**158. `dodge_drop` YOU DODGE, I DROP** · Versus · 1-2 · 2D
One player runs below. The other drops blocks from above with a small, refilling supply. Swap after 30 seconds.
*Choice:* the dropper spends blocks at once, or saves up for a trap with no way out.
*Ages:* give the harder job to whoever is winning.
*Ends:* both have run twice; the longest total wins.
*With:* Duel layout. A gap is always left.

### Batch 28: Dice and tiles (Table)

**159. `one_more_roll` ONE MORE ROLL** · Cards · 1-4 pass · 3D
Roll and add to your heap. Stop to keep it. Roll a one and the heap is gone.
*Choice:* the purest form of it: stop, or once more?
*Ages:* a child can play it at once and shout advice at others.
*Ends:* first to 60, and everyone gets one last turn.
*With:* `pocket_dice` dice. The device lies flat, no hidden parts.

**160. `nine_lids` NINE LIDS** · Cards · 1-4 pass · 3D
Roll two dice and shut lids that add up to the total. Go on until you can't.
*Choice:* shut one large lid, or several small ones that you'll miss later.
*Ages:* an old pub game that teaches sums.
*Ends:* no lid fits. Lowest left wins; three rounds.
*With:* Dice, Table. Alone, play against your best.

**161. `under_cup` UNDER THE CUP** · Cards · 1-6 pass · 3D
Everyone has five hidden dice. Claim how many of a face lie under *all* cups, each claim higher than the last, until someone says "No way".
*Choice:* raise the claim, or call it.
*Ages:* a little maths, a lot of face.
*Ends:* a wrong caller or claimer loses a die. Short match: three dice.
*With:* Dice, Pass secret view. No stakes.

**162. `quick_tables` QUICK TABLES** · Cards · 1-2 · 2D
A short backgammon: seven pieces each on 12 points. Roll, move, and send lone pieces back to the start.
*Choice:* run ahead alone, or move slowly in safe pairs.
*Ages:* luck gives a child a real chance, and skill still shows.
*Ends:* one side is home, about four minutes.
*With:* Dice, Boards. No doubling cube.

**163. `matching_ends` MATCHING ENDS** · Cards · 1-4 pass · 2D
Dominoes. Match a tile to either end of the line, or draw.
*Choice:* dump your heavy tile now, or play the one that leaves an end nobody can match.
*Ages:* known in nearly every country.
*Ends:* a hand is empty or the line is blocked. Three deals.
*With:* Table, cover screen. The line turns to fit the screen.

**164. `home_stretch` HOME STRETCH** · Cards · 1-4 pass · 2D
Race four pieces round a cross-shaped track, sending back any you land on. Roll *two* dice and choose who gets which.
*Choice:* bring one piece home, or stop to bump the leader.
*Ages:* a family favourite across India and beyond, with a decision every turn.
*Ends:* two pieces home, about ten minutes: a longer game.
*With:* Dice, Table. Descended from pachisi.

### Batch 29: Notice and remember (single player)

**165. `what_changed` WHAT CHANGED?** · Remember · 1 · 2D
Look at a tray of drawn objects. The screen blinks, and one is moved, turned, swapped or gone. Tap it.
*Choice:* look for as long as you like, or answer sooner for double.
*Ages:* good shoulder to shoulder; the old tray game.
*Ends:* three misses.
*With:* `odd_shape` shapes, but from memory.

**166. `back_to_door` BACK TO THE DOOR** · Remember · 1 · 3D
Walk into a maze, seen through your own eyes, to fetch a lamp. Then the lights fade, and you must find your way out.
*Choice:* take the near lamp, or go deeper for one worth triple.
*Ages:* turn by whole corners, no speed; leave three marks on walls.
*Ends:* you are out, or the lamp burns down.
*With:* `maze` generator.

**167. `follow_that` FOLLOW THAT ONE** · Remember · 1 · 2D
Three of ten identical dots blink, then all drift and cross. When they stop, tap the three.
*Choice:* stop them early for few points, or let them mix on for more.
*Ages:* soft staring works better than chasing, which surprises everyone.
*Ends:* three mistakes.
*With:* Discs.

**168. `copy_tune` COPY THE TUNE** · Remember · 1 · 2D
A short tune plays. Rebuild it by placing dots on a small grid of steps and heights, then play it back.
*Choice:* listen again, or answer after one hearing for three stars.
*Ages:* musical ear not needed; lines show the shape of the tune.
*Ends:* it matches. A free-play page lets you write your own.
*With:* `add_a_beat` pads. Must be playable muted by watching.

**169. `from_here` FROM HERE** · Think · 1 · 3D
Bits of wire float in space. Turn the view until, from one angle, they line up into a picture.
*Choice:* turn freely, or name the picture early from four choices for an extra star.
*Ages:* slow, silent, then a gasp. No text needed.
*Ends:* it clicks into place.
*With:* `turntable` input, but free turning. About 60 line pictures, drawn as points.

**170. `right_moment` RIGHT MOMENT** · Tap · 1 · 2D
You have six photographs. Birds, a boat, the moon and a dog wander by at their own pace. Take each picture when things line up as the caption asks.
*Choice:* accept a decent shot, or wait for the perfect overlap that may not return.
*Ages:* patience rewarded; you keep the album.
*Ends:* the film is used up.
*With:* Nothing.

### Batch 30: Old boards of the world (Boards)

Traditional rules, small boards, new drawings. A one-line note says where each game comes from.

**171. `corner_hare` CORNER THE HARE** · Versus · 1-2 · 2D
Three hounds, one hare, eleven points. Hounds never move back; the hare goes anywhere. Trap it, or slip past.
*Choice:* hounds may rush to close in, or keep the line whole.
*Ages:* so small it fits in two minutes, and you swap sides at once.
*Ends:* trapped, past, or ten sideways moves in a row for the hare.
*With:* Boards on points. Medieval Europe.

**172. `let_me_out` LET ME OUT** · Versus · 1-2 · 2D
A king and four guards sit in the middle of a 7 by 7 board; eight hunters surround them. Pieces slide like rooks and are caught between two enemies.
*Choice:* open a path early, or free your guards first.
*Ages:* one side escapes, the other traps, and both feel like a story.
*Ends:* the king reaches a corner or is caught.
*With:* Boards. Northern Europe; exact rules are a modern rebuild.

**173. `three_and_take` THREE AND TAKE** · Versus · 1-2 · 2D
Place nine pieces on three linked squares, then slide them. Each new row of three removes an enemy piece.
*Choice:* block their row, or open and close your own row again and again.
*Ages:* found scratched into old stone all over the world.
*Ends:* a side has two pieces or no move. With three left you may fly.
*With:* Boards on points.

**174. `round_the_bend` ROUND THE BEND** · Versus · 1-2 · 2D
Step one point at a time, but capture only by racing along a line and round at least one corner loop.
*Choice:* guard the loops, or empty a lane to open your own attack.
*Ages:* captures arrive from behind you, which makes everyone yelp.
*Ends:* one side is gone, or most pieces after 60 quiet moves.
*With:* Boards on points. Indonesia. A preview traces each path.

**175. `toward_away` TOWARD OR AWAY** · Versus · 1-2 · 2D
Move next to a line of enemies and it vanishes, or start beside one and back away with the same effect. Keep going while you can.
*Choice:* take the longest line now, or the capture that leaves you safe.
*Ages:* huge captures, quickly reversed.
*Ends:* one colour is left.
*With:* Boards on points. Madagascar, on the 5 by 5 board.

**176. `out_of_air` OUT OF AIR** · Versus · 1-2 · 2D
Place stones on a 7 by 7 board. A group with no empty point beside it is captured. The first capture wins.
*Choice:* chase, or fix your own weak group.
*Ages:* the friendliest door into a game people study for life.
*Ends:* one capture. Later rungs need three.
*With:* Boards. From East Asia. The game marks groups with one breath left.

### Batch 31: Nerve, eye and quick thinking (single player)

**177. `thick_of_it` THE THICK OF IT** · Steer · 1 · 2D
Drag a tiny ship through slow, beautiful patterns of dots. It fires by itself, and harder the closer you are.
*Choice:* stay back and chip away, or sit in the gap right under its nose.
*Ages:* only the ship's small centre can be hit; one shield per wave.
*Ends:* two hits without a shield.
*With:* Nothing. At most 150 dots, drawn in one call.

**178. `feel_your_way` FEEL YOUR WAY** · Steer · 1 · 2D
You are in total darkness. Tap to send out a ring that lights the walls as it passes, and wakes whatever lives there.
*Choice:* ring often and be hunted, or move blind on memory.
*Ages:* tense, never gory; you set the pace.
*Ends:* something reaches you.
*With:* `maze` walls.

**179. `soft_shoes` SOFT SHOES** · Steer · 1 · 2D
Slip past guards whose view is a drawn cone. Slow steps are silent, fast ones are heard.
*Choice:* leave by the door, or go back for the third cake.
*Ages:* you can wait and watch for ever; being seen costs only the room.
*Ends:* room cleared. New rooms from tested pieces.
*With:* `maze` movement.

**180. `chain_bloom` ONE TAP BLOOM** · Tap · 1 · 2D
Dots drift. You get one tap. It opens a bloom, and every dot it touches blooms too.
*Choice:* tap the crowd you see now, or wait for a better one.
*Ages:* anyone can be lucky, watching wins more often.
*Ends:* the last bloom fades. Reach the target to go on.
*With:* Discs without collisions.

**181. `even_split` EVEN SPLIT** · Think · 1 · 2D
Cut an odd shape into two equal halves with one swipe. Then thirds, then by two rules at once.
*Choice:* cut at once for a speed star, or study it.
*Ages:* a good eye is all, and children often have it.
*Ends:* ten shapes; the score is how close you came.
*With:* `you_cut` polygon maths. No rivals and no bluff here.

**182. `all_four` ALL FOUR** · Numbers · 1 · 2D
Make 24 from four numbers with plus, minus, times and divide, using each once.
*Choice:* take the easy deal, or swap it for one worth triple.
*Ages:* starts with plus and minus and a target of 10. No clock unless you want one.
*Ends:* ten deals.
*With:* Cards drawing. Every deal has a checked answer.

### Batch 32: Hidden plans (Boards, cover screen)

**183. `quiet_water` QUIET WATER** · Versus · 1-2 · 2D
Two hidden submarines. Each turn, move one square or send a ping, which tells you the distance but tells your rival where you are.
*Choice:* learn, or stay hidden.
*Ages:* deduction with a map the game keeps for you.
*Ends:* a torpedo hits. Each has three.
*With:* Boards, cover screen. The target moves, so no blind guessing over a grid.

**184. `four_shapes` FOUR SHAPES** · Versus · 1-2 · 2D
Each hides a row of four shapes. Guess in turn; answers show how many are right and how many are right but misplaced.
*Choice:* a guess that could win, or one that can't but teaches more.
*Ages:* set four shapes for a child and five for an adult.
*Ends:* first to crack it.
*With:* Boards, cover screen. Alone, crack the computer's in few tries.

**185. `bent_light` BENT LIGHT** · Versus · 1-2 · 2D
Place or turn one mirror per turn. Then your lamp shines, bounces and burns out whatever it hits, even your own.
*Choice:* build a long trap over several turns, or knock their mirror askew.
*Ages:* the beam does the talking.
*Ends:* a home stone is lit.
*With:* Boards, `ricochet` reflections. Also offers solo puzzles.

**186. `crossed_plans` CROSSED PLANS** · Versus · 1-2 · 2D
Both secretly give their robot three orders: step, turn, push. Then all orders play out together, step by step.
*Choice:* carry out your plan, or plan for *theirs*.
*Ages:* small mistakes are the best part.
*Ends:* a robot is pushed off twice.
*With:* Boards, cover screen. Orders engine shared with `walk_through`.

**187. `side_to_side` SIDE TO SIDE** · Versus · 1-2 · 2D
Place one stone each turn on a honeycomb. Join your two sides before your rival joins theirs. A draw is impossible.
*Choice:* extend your chain, or cut across with a stone that does both.
*Ages:* one rule. The swap option makes the first move fair.
*Ends:* a path is complete.
*With:* Boards, hex grid from `hang_on`. 7 by 7, later 9 by 9.

**188. `leave_me_one` LEAVE ME ONE** · Versus · 1-2 · 2D
Skittles stand in a ring. Knock down one, or two that stand together. Whoever takes the last one wins.
*Choice:* take two to rush it, or one to split the ring your way.
*Ages:* one minute long, and there is a secret to discover.
*Ends:* none are left. Gaps and rows vary so the secret changes.
*With:* Boards. The computer sometimes errs, by level.

### Batch 33: Lines, folds and rooms (single player)

**189. `join_pairs` JOIN THE PAIRS** · Think · 1 · 2D
Draw a path between each pair of shapes so that no paths cross and every square is used.
*Choice:* draw the obvious path, or the long detour that leaves room for others.
*Ages:* finger drawing, free erasing, no reading.
*Ends:* the board is full.
*With:* `grid_input.gd` drag. A solver confirms one answer.

**190. `one_fence` ONE LONG FENCE** · Numbers · 1 · 2D
Draw a single closed loop. Each number says how many of its sides are fence.
*Choice:* mark only what is certain for a star, or try an idea and undo.
*Ages:* starts at 4 by 4 with many threes; grows into a real challenge.
*Ends:* the loop closes correctly.
*With:* Edge input from `fenced_in`. One proven answer.

**191. `loose_knots` LOOSE KNOTS** · Think · 1 · 2D
A net of dots and strings is in a mess. Drag the dots until no strings cross.
*Choice:* fix one crossing now, or move a hub dot that frees ten.
*Ages:* soothing at any age, and no wrong moves exist.
*Ends:* nothing crosses.
*With:* Nothing. Nets are built flat, then tangled, so all can be solved.

**192. `turn_the_room` TURN THE ROOM** · Think · 1 · 2D
Turn the whole room a quarter turn, and everything loose falls. Bring the key to the door.
*Choice:* the quick turn that drops a crate on the exit, or a longer safe order.
*Ages:* you can picture it, and then you are wrong, and then you laugh.
*Ends:* the key arrives.
*With:* `black_ice` search. All pieces fall together, unlike a single slider.

**193. `fold_flat` FOLD IT FLAT** · Think · 1 · 2D
Fold a sheet of paper along lines you choose until it fills the outline.
*Choice:* a safe extra fold, or the exact number for three stars.
*Ages:* real paper beside you is allowed and even better.
*Ends:* the outline is filled.
*With:* `you_cut` polygon maths with mirroring. Puzzles are made by unfolding.

**194. `see_three` SEE THREE** · Numbers · 1 · 3D
Build towers of different heights, never two alike in a row. A number at the edge says how many can be seen from there, as tall ones hide short ones.
*Choice:* reason it out, or spin the city round to check, which costs a star.
*Ages:* you can truly look, not just count.
*Ends:* all views are right.
*With:* `six_pack` generator.

### Batch 34: Plan ahead (single player)

**195. `three_of_me` THREE OF ME** · Think · 1 · 2D
Walk, press switches, then rewind. Your earlier self repeats what you did while you do something else.
*Choice:* use as few selves as you can, or bring in one more.
*Ages:* children explain this one to their parents.
*Ends:* one of you reaches the door.
*With:* Recording from `ghost_step`; there ghosts hurt, here they help. Turn-based steps.

**196. `walk_through` WALK IT THROUGH** · Think · 1 · 2D
Give a little robot its orders in advance: step, turn, jump, repeat. Press go and watch.
*Choice:* a long plain list that works, or a short clever loop for three stars.
*Ages:* first steps in programming for one, tidy thinking for the other.
*Ends:* all lamps are lit. The first wrong step is shown.
*With:* `crossed_plans` orders.

**197. `take_them_all` TAKE THEM ALL** · Think · 1 · 2D
A few chess pieces on a tiny board. Every move must capture, until one piece is left.
*Choice:* take the easy capture, or keep the piece you'll need last.
*Ages:* tap a piece to see its moves, so no chess is needed.
*Ends:* one is left.
*With:* `last_peg` board and backwards generator.

**198. `little_island` LITTLE ISLAND** · Think · 1 · 3D
Place tiles from a small stack on an island: mill, wood, field, house, harbour. Each scores by its neighbours.
*Choice:* place it well now, or leave the perfect gap for a tile that may not come.
*Ages:* peaceful building with a pretty result, and a score to chase.
*Ends:* the stack is empty, 25 tiles.
*With:* Hex grid from `hang_on`.

**199. `deck_of_trouble` DECK OF TROUBLE** · Cards · 1 · 2D
The deck is a dungeon. Four cards form each room: monsters, swords and potions. Deal with three, and one stays for the next room.
*Choice:* use your fine sword on a small monster and blunt it, or take the hit.
*Ages:* a five-minute adventure with a normal pack of cards.
*Ends:* no health, or the deck is beaten.
*With:* Table. Our own rules for wear and healing.

**200. `spare_rooms` SPARE ROOMS** · Cards · 1 · 2D
All cards face up. Build down in alternating suits, with four spare rooms for single cards, and move everything home.
*Choice:* fill the rooms for a quick breakthrough, or keep one empty.
*Ages:* no luck after the deal; a favourite with patient players.
*Ends:* all are home. Free undo.
*With:* `patience` cards. Only deals a solver has won.

### Batch 35: Classics everyone knows

Asked for by the owner on 2026-12-26, in a tray of their own at the top. Real
rules, our own look and, where a name is protected, our own name.

| Id | Game | Players | Notes |
|---|---|---|---|
| `hand_cricket` | Hand Cricket | 1-2 | Odd-even toss, bat and bowl with fingers |
| `ludo` | Ludo | 1-4 pass | Full rules and a quick mode; replaces `home_stretch` |
| `snakes_ladders` | Snakes and Ladders | 1-4 pass | |
| `chess` | Chess | 1-2 | All rules, computer from easy to hard |
| maze chase, name to choose | Dots, a maze and chasers | 1 | Own name, character, chasers and maze: Pac-Man is a protected brand |
| `stone_paper` | Stone Paper Scissors | 1-2 | Best of five, hidden picks |
| `carrom` | Carrom | 1-2 | With Discs |
| `tic_tac_toe` | Tic Tac Toe | 1-2 | |
| `bingo` | Bingo | 1-6 | Tambola tickets too |
| `brick_breaker` | Brick Breaker | 1 | |
| `bubble_shooter` | Bubble Shooter | 1 | |
| `word_search` | Word Search | 1 | |

They take the places of `home_stretch`, `leave_me_one`, `sleepy_wink`,
`crossed_tracks`, `on_your_head`, `switch_yard`, `big_over_small`,
`toward_away`, `call_it`, `right_moment`, `hop_or_skip` and `dodge_drop`.

## 4. If work stops early

| After batch | You have |
|---|---|
| 14 | 80 games: a first set for four seats, two people, a team and a party |
| 18 | 104 games: all key engines exist, and every group size has a real choice |
| 24 | 140 games: a complete collection; what follows adds depth |
| 34 | 200 games |

Build one game per engine first, play it with real people of different ages, and only then make its batch. Computer players cannot judge a party game: batches 12, 15, 20 and 24 need an evening with a family. Headless tests can still check the rules: secret roles dealt evenly, no secret shown on a shared screen, votes counted correctly and every prompt fitting the screen.

## 5. Closest calls

These pairs are the most alike. Build the second only if it feels different in the hand.

| Pair | Why both are listed |
|---|---|
| `not_me` / `say_and_pass` | Secret fuse in both; one is nerve, the other is words |
| `all_at_once` / `push_over` | Planned launch against live wrestling |
| `land_loop` / `walled_in` | Claiming land against blocking a rival |
| `drop_and_double` / `hot_merge` | Physical heap against exact grid |
| `sent_there` / `big_over_small` | Both grow from three in a row |
| `crossroads` / `switch_yard` | Shared panic against solo routing |
| `take_them_all` / `last_peg` | Chess moves against simple jumps |
| `spare_rooms` / `patience` | Everything visible against hidden cards |
| `crossed_plans` / `walk_through` | Guessing a person against solving a level |
| `quick_piles` / `up_down` | Race against puzzle |

**First 16 to cut if quality slips:** `sleepy_wink` (the device does little), `leave_me_one` (solvable), `crossed_tracks`, `on_your_head`, `switch_yard`, `big_over_small`, `toward_away`, `call_it`, `take_them_all`, `right_moment`, `real_or_made_up`, `hop_or_skip`, `tidy_hand`, `soft_shoes`, `dodge_drop`, `two_a_side`.

**Biggest risks**
- `finger_tangle`: fingers and palms close together may confuse cheap screens. Test on one early.
- `full_brim`: a dropped phone. Consider seated play only.
- `four_groups`, `secret_letters` and all prompts: a person must write and check the text, and translation means writing it again.
- `into_wind` and `back_it_up`: odd steering may defeat beginners.
- `three_of_me`, `from_here`, `fold_flat`: good levels are hard to generate.
- `two_flippers`, `drop_and_double`: physics feel needs long tuning.
- Games close to modern designs (`borrowed_moves`, `long_way_round`, `corner_only`, `one_line_each`, `somewhere_between`, `line_up`, `loose_plank`, `big_over_small`, `whats_in_box`, `deck_of_trouble`): rules are not normally protected by copyright, but names, wording, layouts and art can be, and some games are patented. Use our own, and check before release.

## 6. Sources

What was read, and what it was used for. Most design advice is one maker's experience, not research. Rules not listed here come from general knowledge and must be checked before building.

**Multiplayer on one device**
- [Local multiplayer for tablets: dos and don'ts](https://www.gamedeveloper.com/business/local-multiplayer-for-tablets-dos-don-ts-): short sessions, obvious rules, some luck, flexible player counts, touch limits.
- [Time for local multiplayer to get physical](https://gamedeveloper.com/design/time-for-local-multiplayer-to-get-physical): hands as part of the game, shared centre, stealing across the line. Used for `finger_tangle` and `through_gap`.
- [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/full-list/): avoid mashing, offer an alternative to holding, never colour alone.

**Seen only as search summaries, not read in full**
- [Intergenerational play in family settings](https://pmc.ncbi.nlm.nih.gov/articles/PMC12118378/): unfamiliar rules are a barrier.
- [Family board game study, abstract](https://ifp.nyu.edu/2025/journal-article-abstracts/fare-13117/): supportive behaviour during shared play, one reason for the co-op batch.
- [Interview on a party game's design](https://news.xbox.com/en-us/2025/09/30/smg-studios-favorite-minigames-from-lego-party/): keep losing players involved.
- [Multi-touch on Android](https://discussions.unity.com/t/multi-touch-on-android/444593): older phones vary in how many fingers they track.
- [Table with elastic, or passe-trappe](https://rulespal.com/le-passe-trappe/rulebook): `through_gap`. Playing at the same time was not confirmed there.
- [Exquisite corpse](https://en.wikipedia.org/wiki/Exquisite_corpse) and Consequences: `three_part_beast`, `copy_of_copy`.
- [Wink murder](https://en.wikipedia.org/wiki/Wink_murder): `sleepy_wink`.
- [Kim's Game](https://en.wikipedia.org/wiki/Kim%27s_Game): `what_changed`.
- [Word ladder](https://en.wikipedia.org/wiki/Word_ladder): `one_letter`.
- [Pig](https://en.wikipedia.org/wiki/Pig_(dice)), [Shut the box](https://en.wikipedia.org/wiki/Shut_the_box), [Liar's dice](https://regimentalrogue.com/srsub/rules_liars_dice.htm): `one_more_roll`, `nine_lids`, `under_cup`.
- [Hex](https://en.wikipedia.org/wiki/Hex_(board_game)), invented in 1942: `side_to_side`.

**Traditional rules read**
- [Hare games](https://en.wikipedia.org/wiki/Hare_games), [Tafl games](https://en.wikipedia.org/wiki/Tafl_games), [Surakarta](https://en.wikipedia.org/wiki/Surakarta_(game)), [Fanorona](https://en.wikipedia.org/wiki/Fanorona): batch 30. The tafl page gives the 7 by 7 piece counts but not a full rule set, so the corner escape needs a second source.
- [Scopa](https://en.wikipedia.org/wiki/Scopa): `clean_table`. [Goofspiel](https://en.wikipedia.org/wiki/Goofspiel): `blind_bids`.
- [List of abstract strategy games](https://en.wikipedia.org/wiki/List_of_abstract_strategy_games): used to look for more.
