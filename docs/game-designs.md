# Monobox: 12 rules and 50 game designs

These are designs on paper. Hooks, batch order and tuning numbers are opinion until a person has played the game. The titles have not been checked for trademarks or against the app stores; do that before release.

## 1. Rules a programmer can check

The numbers are starting targets chosen for Monobox, unless a source is given for the number itself.

1. **Restart fast.** One press goes from the end panel to live play in under 1 s, with no menu. Super Hexagon's quick restart was deliberate, and its music restarts at a random point so failure doesn't feel like starting over. [Engadget](https://www.engadget.com/2012-09-21-terry-cavanagh-goes-inside-super-hexagon.html)
2. **Forgive input.** Buffer a press for about 3–10 frames and allow about 5–10 frames of lateness at edges. Input feels heavy well above roughly 100 ms. [Webiano](https://webiano.digital/knowledge-base/gaming/game-design/game-feel/) (a secondary source)
3. **Match hitboxes to the drawing.** How well they match strongly affects how collisions feel. Our addition: make hazard boxes slightly smaller than drawn and pickups slightly larger. [Game feel survey](https://ar5iv.labs.arxiv.org/html/2011.09201)
4. **Scale the juice.** Every action gets a response, and big effects are only for big events. The survey cites a study where medium and high juice beat both none and extreme. Never cover the next hazard. [Same survey](https://ar5iv.labs.arxiv.org/html/2011.09201)
5. **Start easy, then vary.** A CMU study says early play should minimise difficulty and add moderate novelty. Target: a first-timer survives 20 s, or clears the first 3 levels. [CMU](https://hcii.cmu.edu/news/chi-preview-researchers-hcii-believe-difficulty-can-be-overrated-games)
6. **Show honest closeness.** Show the distance to the best score, and mark real close calls. In the CMU study, players who narrowly won were the most motivated to continue. Never fake a near miss: evidence for the effect is mixed, and one experiment [did not support it](https://pubmed.ncbi.nlm.nih.gov/31522339/) (abstract seen in search only).
7. **Make patterns learnable.** Random runs are built from recognisable, always-passable pieces. Super Hexagon trains recognition, not pure reaction. [Engadget](https://www.engadget.com/2012-09-21-terry-cavanagh-goes-inside-super-hexagon.html)
8. **Pay for risk.** Every score game has a safe line and a greedier line worth more. "Lacks depth" and little reason to return are real complaints about collections. [101-in-1 reviews](https://gamebrain.co/game/101-in-1-games) (aggregator)
9. **Fix the core rule, don't add power-ups.** The Threes team called walls, arrows and power-ups "band-aids" and removed them. Test: one verb, one twist. [PocketGamer.biz](https://www.pocketgamer.biz/feature/58813/fighting-the-monsters-the-making-of-threes/)
10. **Teach by doing.** The first obstacle can only be passed with the core action. Keep a cue visible until the action is done. Hint of at most 8 words, George Fan's figure as reported in search summaries of [this article](https://uxdesign.cc/lessons-in-onboarding-from-plants-vs-zombies-d936d58c10c) (the page itself was blocked). [Roblox onboarding guide](https://create.roblox.com/docs/production/game-design/onboarding-techniques). UFO 50 players complain about sparse instructions. [Vaporlens](https://vaporlens.app/app/1147860/ufo_50) (aggregator)
11. **Be readable and reachable.** Touch targets of at least 48 dp, about 9 mm. [Android](https://support.google.com/accessibility/android/answer/7101858) (from search results). No information by colour or sound alone, no flicker, and separate settings for sound and vibration. [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/basic/). Offer reduced shake. Orange must always differ in shape too.
12. **Respect the player.** No ads, locked games or point grinding. Collections are criticised for ads, freezes and tedious unlocking. [101-in-1 reviews](https://gamebrain.co/game/101-in-1-games). Every game opens from the first launch.

## 2. The 50 games

**Defaults**
- **Tap** means touch, click or Space.
- **Grid** means tap a cell, or arrows plus Space (`grid_input.gd`).
- **Aim** means pull and release, or arrows plus Space (`aim.gd`).
- **Steer** means tilt, drag or arrows (`tilt.gd`).
- Seeded levels use the level number as the seed, as All White does.
- "Bot" is the headless check. Arcade bots run 20 seeds.

### Batch 1: One finger, exact timing (2D)

**1. `loose_orbit` LOOSE ORBIT** · 2D · one-tap
- Controls: tap to let go.
- Loop: a dot circles a ring. Release it along the tangent so the next ring catches it.
- Ends: it flies off screen, or a slow shrinking ring closes.
- Score: 1 per ring, x2 if you leave within one lap.
- Ramp: smaller, faster, moving rings.
- Hook: skipping a ring pays triple, so you gamble on long shots.
- Bot: simulates each release angle and takes one that hits.

**2. `swing_out` SWING OUT** · 2D · one-tap physics
- Controls: hold to grab the nearest peg, release to fly.
- Loop: swing forward from peg to peg over a void.
- Ends: you fall.
- Score: distance, plus a bonus for full loops.
- Ramp: wider gaps, then pegs that break after one swing.
- Hook: real momentum, so good releases build huge flights.
- Bot: searches release times ahead, and the generator keeps only reachable pegs.

**3. `two_step` TWO STEP** · 2D · timing
- Controls: tap.
- Loop: two linked dots walk a tile path. One stands while the other spins round it. Tap as the spinner crosses the next tile.
- Ends: a miss beyond the forgiveness angle.
- Score: 1 per tile, 2 if dead centre.
- Ramp: faster spin and tighter turns.
- Hook: corners change the beat, so the path becomes a rhythm.
- Bot: taps at the computed angle with a 40 ms error.

**4. `brick_echo` BRICK ECHO** · 2D · paddle and ball
- Controls: drag the paddle, or left/right. The ball launches with a tap.
- Loop: bounce a ball into rows of bricks. A broken brick leaves an outline and returns after a few seconds, unless its whole row is broken first.
- Ends: the ball drops three times.
- Score: 1 per brick, plus 10 times the row streak when a row is finished for good.
- Ramp: each wall adds rows, shortens the return time and speeds the ball.
- Hook: where the ball meets the paddle sets its angle, so you finish one row instead of spraying, and the last brick is a race.
- Bot: predicts the landing point and angles towards the emptiest row. It must clear the first three walls.

**5. `dial_in` DIAL IN** · 2D · reflex
- Controls: tap.
- Loop: a hand sweeps a dial. Tap over the mark and it reverses to a new mark.
- Ends: a miss, or passing the mark.
- Score: 1 per hit, 3 for the last sliver.
- Ramp: smaller marks, faster hand, then decoy outlines.
- Hook: waiting for the sliver shortens your next reaction, so greed raises the pace.
- Bot: taps at mark centre plus noise, and minimum travel time is asserted.

### Batch 2: 3D runners and steering
Shared: chunk recycling, one light, capped draw distance, and chunks checked for a gap reachable at the current speed.

**6. `tunnel_turn` TUNNEL TURN** · 3D · steering
- Controls: drag, tilt or left/right to rotate round the inside of a tube.
- Loop: line up with openings in oncoming walls.
- Ends: a crash.
- Score: distance, plus a chain for grazing edges.
- Ramp: speed, then rotating walls, then double walls.
- Hook: turning either way round is always possible, so there is a snap decision every time.
- Bot: takes the shorter rotation to the next opening.

**7. `ski_line` SKI LINE** · 3D · tilt
- Controls: steer.
- Loop: ski downhill through gates between trees.
- Ends: you hit a tree or miss three gates.
- Score: gates times current speed.
- Ramp: steeper slope and offset gates.
- Hook: sharp turns lose speed, and a clean line close to the pole gains it.
- Bot: follows a smoothed line through gate centres.

**8. `knife_edge` KNIFE EDGE** · 3D · one-tap
- Controls: tap to turn 90 degrees.
- Loop: a ball rolls along a zigzag ledge.
- Ends: it falls.
- Score: 1 per turn, plus chained gems on outer corners.
- Ramp: narrower path and higher speed.
- Hook: gems need the latest possible turn, so the scoring line is the scary one.
- Bot: turns at segment centre to survive. A second bot collects gems.

**9. `long_hop` LONG HOP** · 3D · steering, rhythm
- Controls: steer.
- Loop: a ball bounces forward at a steady beat. Place it on the next disc.
- Ends: it misses a disc.
- Score: 1 per landing, and centre landings grow a multiplier.
- Ramp: smaller, sliding, farther discs.
- Hook: a landing shadow plus rising notes makes a streak feel musical.
- Bot: steers the shadow to the predicted disc. Gap width never exceeds the steering limit.

**10. `low_pass` LOW PASS** · 3D · flight
- Controls: steer on two axes.
- Loop: fly a dart over ridges and between towers.
- Ends: a crash.
- Score: distance times a multiplier that rises near the ground.
- Ramp: speed, taller ridges, arches.
- Hook: height is safety and lowness is points, adjustable every second.
- Bot: a high bot proves survival, and a low bot must outscore it.

### Batch 3: Aim and physics

**11. `ricochet` RICOCHET** · 2D · aiming puzzle
- Controls: aim. A dotted line shows the first bounce only.
- Loop: one shot must break every target.
- Ends: the level clears. Failed shots retry instantly.
- Score: level reached, with stars for few attempts.
- Ramp: more walls, targets and movers.
- Hook: you plan the bounces you can't see.
- Bot: tests 720 angles. Keep only seeds where a run of at least 3 neighbouring angles wins.

**12. `short_putt` SHORT PUTT** · 2D · golf
- Controls: aim.
- Loop: putt round walls, sand and slopes across nine seeded holes.
- Ends: after nine holes, or 8 strokes on a hole.
- Score: points under par, so higher is better.
- Ramp: longer holes with moving gates.
- Hook: every hole offers a risky bank for a hole in one.
- Bot: searches angle and power per stroke, and its result sets par.

**13. `bank_shot` BANK SHOT** · 2D · billiards
- Controls: aim.
- Loop: strike the white ball to pocket the orange one. A new orange ball then appears.
- Ends: the cue ball drops, or three misses in a row.
- Score: 1 per pot, plus 2 per cushion used.
- Ramp: blocker balls accumulate.
- Hook: where you leave the cue ball decides the next shot.
- Bot: samples angle and power, and spawns only positions with a found pot.

**14. `ten_down` TEN DOWN** · 3D · bowling
- Controls: swipe to roll, and curve the swipe for spin. Keys set position, angle and power.
- Loop: knock down pin layouts.
- Ends: ten frames.
- Score: real bowling scoring.
- Ramp: later frames use splits, a moving blocker and a narrow lane.
- Hook: unusual layouts reward learned spins.
- Bot: tries a small set of throws, and every layout must be clearable in two.

**15. `skipstone` SKIPSTONE** · 3D · relaxing timing
- Controls: aim the throw, then tap at each water touch.
- Loop: keep a stone skipping across a lake.
- Ends: it sinks.
- Score: skips times distance.
- Ramp: each skip is lower and quicker, and waves shift the contact.
- Hook: perfect touches keep speed, and one throw takes 20 seconds.
- Bot: taps at contact with noise. Perfect timing must beat late timing.

### Batch 4: Grid logic with solvers

**16. `safe_steps` SAFE STEPS** · 2D · deduction
- Controls: grid, long press or X to flag.
- Loop: reveal safe tiles from neighbour counts.
- Ends: you hit a mine or clear the board.
- Score: board reached.
- Ramp: size and density.
- Hook: every board is solvable without guessing, and one shield per board forgives a slip.
- Bot: a constraint solver must finish from the first tap, or the seed is rejected.

**17. `way_out` WAY OUT** · 2D · sliding blocks
- Controls: drag a block, or select it and use arrows.
- Loop: clear a path for the orange bar to the exit.
- Ends: the bar leaves.
- Score: level, with stars against the fewest moves.
- Ramp: solutions grow from 5 to 25 moves.
- Hook: one stubborn block unravels everything.
- Bot: breadth-first search gives solvability and par. Unlimited undo.

**18. `black_ice` BLACK ICE** · 2D · route puzzle
- Controls: swipe or arrows.
- Loop: slide until something stops you. Stop exactly on the ring.
- Ends: you stop on it.
- Score: level, with stars for shortest route.
- Ramp: bigger rinks, then ice that becomes a wall after one pass.
- Hook: the obvious direction is usually wrong.
- Bot: searches position plus changed cells, and minimum moves rise with level.

**19. `leakproof` LEAKPROOF** · 2D · connection
- Controls: tap to turn a tile.
- Loop: rotate pipes until all connect to the orange source.
- Ends: no loose ends.
- Score: board reached, with stars for few turns.
- Ramp: 4x4 to 8x8, then edges that wrap round.
- Hook: orange visibly floods connected pipes.
- Bot: boards start as a solved spanning tree and are then scrambled. Reversing the scramble wins.

**20. `shove` SHOVE** · 2D · box pushing
- Controls: swipe, arrows, or tap a destination.
- Loop: push boxes onto marks, never pull.
- Ends: all marks are filled.
- Score: level, with stars for pushes.
- Ramp: 1 to 4 boxes.
- Hook: tiny rooms, one key insight each, with full undo.
- Bot: generate by pulling boxes backwards from solved, then confirm by search. Generate offline and ship as text.

### Batch 5: Calm and spatial

**21. `tip_over` TIP OVER** · 3D · spatial puzzle
- Controls: swipe or arrows.
- Loop: roll a 1x1x2 block over floating tiles and stand it upright in the hole.
- Ends: it stands in the hole. Falling resets the level instantly.
- Score: level, with stars for moves.
- Ramp: gaps, tiles too weak for a standing block, switches.
- Hook: easy to move, strange to plan.
- Bot: breadth-first search over position and orientation.

**22. `full_coat` FULL COAT** · 3D · relaxing puzzle
- Controls: swipe or arrows.
- Loop: a roller slides until blocked, painting the floor. Coat every tile.
- Ends: all tiles are painted.
- Score: level, with stars for swipes.
- Ramp: larger rooms and pillars.
- Hook: tiles pop up in a wave behind you, and you can't lose.
- Bot: searches position plus painted set. Reject rooms with a trap state.

**23. `long_tail` LONG TAIL** · 2D · steering
- Controls: drag towards a point, or left/right to turn.
- Loop: a smooth ribbon grows as it eats dots.
- Ends: it hits itself or a wall.
- Score: food, plus a bonus for enclosing the dot in a loop first.
- Ramp: length and speed.
- Hook: circling food pays well, but draws your own trap.
- Bot: steers to food with a look-ahead for free space.

**24. `deep_line` DEEP LINE** · 2D · tilt, relaxing
- Controls: steer.
- Loop: a hook sinks while you dodge fish. The first touch starts the climb, when you catch as many as you can.
- Ends: the hook surfaces. Five casts per run.
- Score: weight times depth.
- Ramp: deeper water holds quicker, heavier fish.
- Hook: one level is played with opposite goals.
- Bot: avoids going down, chases going up, and must beat a still hook.

**25. `snug_fit` SNUG FIT** · 2D · packing
- Controls: drag pieces, or pick with Space, move with arrows and place with Space.
- Loop: fill a box exactly with odd pieces.
- Ends: it is full.
- Score: board, with stars for speed.
- Ramp: 3 to 9 pieces, then boxes with holes.
- Hook: pieces click home and nothing punishes trying.
- Bot: cut boards from a solved box into mixed 3–6 cell pieces, and an exact-cover search confirms.

### Batch 6: Numbers and picture logic

**26. `hot_merge` HOT MERGE** · 2D · merging
- Controls: swipe or arrows.
- Loop: slide equal numbers together on a 4x4 grid.
- Ends: no moves are left.
- Score: merge value, tripled when the orange tile takes part.
- Ramp: the board fills by itself.
- Hook: the orange mark jumps to the newest merge, so you plan chains, not just corners.
- Bot: a shallow look-ahead must greatly outscore random play.

**27. `inkling` INKLING** · 2D · picture logic
- Controls: grid. Tap fills, hold marks empty, drag paints.
- Loop: use row and column counts to reveal a picture.
- Ends: it is complete.
- Score: board reached, with stars for no mistakes.
- Ramp: 5x5 to 10x10.
- Hook: logic becomes a small symmetrical picture.
- Bot: line solving alone must finish, which proves one answer and no guessing.

**28. `island_hop` ISLAND HOP** · 2D · connection logic
- Controls: drag between islands, or select and press an arrow.
- Loop: build one or two bridges so each island matches its number and all connect, with no crossings.
- Ends: everything matches.
- Score: board reached.
- Ramp: 5 to 25 islands.
- Hook: one forced bridge sets off a cascade.
- Bot: a backtracking solver confirms exactly one answer.

**29. `even_odds` EVEN ODDS** · 2D · binary logic
- Controls: tap cycles empty, black disc, white ring.
- Loop: fill rows and columns with equal halves, and never three alike in a line.
- Ends: the board is valid.
- Score: board, with stars for time.
- Ramp: 4x4 to 10x10 with fewer clues.
- Hook: two tiny rules, no arithmetic.
- Bot: remove clues only while a solver still finds exactly one answer.

**30. `six_pack` SIX PACK** · 2D · number placement
- Controls: tap a cell and then a number, or arrows and 1–6.
- Loop: each row, column and 2x3 block holds 1 to 6.
- Ends: the board is full.
- Score: board, with stars for few errors.
- Ramp: fewer clues, then cages with sums.
- Hook: a coffee-break size, and finished lines ripple.
- Bot: the solver proves one answer, and logic-only steps grade difficulty.

### Batch 7: Boards against a bot or a friend
Shared: legal moves, two-ply to four-ply search, 1P/2P switch, white discs against black ringed discs, orange only for the last move or selection. End with `finish_match`, and save the highest bot level beaten.

**31. `flip_side` FLIP SIDE** · 2D · board
- Controls: grid.
- Loop: trap a line of discs to flip it.
- Ends: nobody can move.
- Score: disc margin and bot level.
- Ramp: the bot searches deeper and learns corners.
- Hook: late swings flip half the board, and a preview shows what turns.
- Bot: the strong bot beats random in at least 90% of games, and full games obey the rules.

**32. `four_fall` FOUR FALL** · 2D · board
- Controls: tap a column, or left/right and Space.
- Loop: drop discs to line up four.
- Ends: four in a row, or a draw.
- Score: bot level.
- Ramp: search depth.
- Hook: instead of dropping, you may push your own disc out of the bottom row, so old positions can wake up.
- Bot: finds every one-move win and block, and beats random.

**33. `fenced_in` FENCED IN** · 2D · board
- Controls: tap an edge, or cursor and Space.
- Loop: draw one line per turn. Closing a box claims it and gives another turn.
- Ends: all lines are drawn.
- Score: boxes won.
- Ramp: 3x3 to 6x6, and the bot learns chains.
- Hook: giving away two boxes can win ten.
- Bot: a chain-aware bot beats a greedy one.

**34. `kingmaker` KINGMAKER** · 2D · board
- Controls: tap a piece and then a target.
- Loop: diagonal moves and forced jumps on a quick 6x6 board.
- Ends: a side has no pieces or moves. Call a draw after 30 quiet moves.
- Score: bot level.
- Ramp: search depth, then 8x8.
- Hook: forced captures let you set traps.
- Bot: checks move counts on known positions, and beats random.

**35. `seedlings` SEEDLINGS** · 2D · sowing board
- Controls: tap a pit.
- Loop: scoop seeds and sow one per pit. A last seed in your store gives another turn.
- Ends: one side is empty.
- Score: seed margin.
- Ramp: search depth and starting seeds.
- Hook: chained extra turns, with a preview of where the last seed lands.
- Bot: checks that seed total is constant and that search beats greedy.

### Batch 8: Duels in real time
Shared: 1P/2P switch, multi-touch zones, and keyboard sides WASD and arrows.

**36. `push_over` PUSH OVER** · 3D · tilt, physics duel
- Controls: steer in 1P. Two thumb zones or two key sets in 2P.
- Loop: knock the other marble off a disc.
- Ends: first to five.
- Score: wins in a row in 1P.
- Ramp: the disc shrinks, and later bots brake better.
- Hook: charging hard wins or throws you off.
- Bot: an edge-aware bot beats a charging bot in at least 80% of rounds.

**37. `walled_in` WALLED IN** · 2D · trails duel
- Controls: tap your left or right half to turn, or keys.
- Loop: both riders leave solid trails.
- Ends: a crash. Best of five.
- Score: bot streak.
- Ramp: speed and smarter bots.
- Hook: riding close beside a trail boosts speed, so attacks are risky.
- Bot: a flood-fill bot beats a random-turn bot.

**38. `face_off` FACE OFF** · 2D · table duel
- Controls: drag the mallet, or keys.
- Loop: hit a puck into the far goal.
- Ends: first to seven.
- Score: goal margin.
- Ramp: bot reaction and speed.
- Hook: the goal you concede from narrows, keeping matches close.
- Bot: two bots finish within a time limit, and the puck never leaves the table or sticks.

**39. `drift_ring` DRIFT RING** · 3D · one-button racing duel
- Controls: hold to drift into the bend, release to straighten. In 2P each player has half the screen or one key.
- Loop: the car drives itself round a small looping track. Hold and release to hug each bend, seen from a high fixed camera.
- Ends: 1P ends when you leave the track. 2P is first to five laps, and leaving the track costs a second.
- Score: laps, plus drift points that bank only when you straighten cleanly.
- Ramp: each lap is faster and the track narrows. Later tracks add tighter bends, always turning the same way.
- Hook: a longer drift gives a bigger exit boost but slides you towards the edge, and your best lap runs beside you as an outlined ghost.
- Bot: holds when its predicted path leaves the outer edge. It must finish 10 laps, and a longer-drifting bot must outscore it.

**40. `hair_trigger` HAIR TRIGGER** · 2D · reaction duel
- Controls: tap your half, or one key each.
- Loop: wait for the orange shape, ignore decoys, then hit first.
- Ends: first to five.
- Score: rounds beaten against faster bots.
- Ramp: closer decoys and shorter tells.
- Hook: a false start gives the point away, so tension is the game.
- Bot: a 250 ms reactor clears early bots, and equal-frame presses are a draw.

### Batch 9: Cards, dice and solitaire
Shared: one card drawn in code. Black suits are filled and red suits outlined, so no red is needed.

**41. `twenty_ones` TWENTY ONES** · 2D · card puzzle
- Controls: tap a column, or 1–4.
- Loop: place each card in one of four columns. 21 clears a column, and over 21 is a strike.
- Ends: three strikes, or the deck runs out.
- Score: clears, plus streaks and five-card columns.
- Ramp: each new deck removes a strike.
- Hook: one held card gives real planning.
- Bot: a probability bot must finish a deck in most seeds.

**42. `up_down` UP DOWN** · 2D · solitaire
- Controls: tap a card, or arrows and Space.
- Loop: play open cards one higher or lower than the pile.
- Ends: the board or the stock is empty.
- Score: runs grow 1, 2, 3 and so on, and drawing resets them.
- Ramp: fewer stock cards.
- Hook: long chains tempt you past the safe card.
- Bot: depth-first search confirms the dealt seed can be cleared.

**43. `patience` PATIENCE** · 2D · classic solitaire
- Controls: tap to send a card to its best place, drag, or keys.
- Loop: build suits from ace to king.
- Ends: you win, or give up.
- Score: wins, with stars for moves.
- Ramp: draw one, then draw three.
- Hook: every deal is known to be winnable, with undo.
- Bot: a move-search bot runs offline. Ship only seeds it has won, and replay the wins in tests.

**44. `pocket_dice` POCKET DICE** · 3D · dice placement
- Controls: tap a cell to place the rolled die, or arrows and Space. Tap the hold slot, or press H, to swap.
- Loop: a die tumbles in and shows its face. Place it in a 3x3 tray. When the tray is full, all eight lines score and the tray empties.
- Ends: a tray scores below its target.
- Score: line total. Pairs, runs and triples pay 2, 5 and 10, and a triple of sixes pays 20.
- Ramp: the target rises with each tray, then one cell per tray starts blocked.
- Hook: the centre cell counts in four lines, and the one hold slot lets you wait for the die you need.
- Bot: places by expected line value. It must pass the first five targets in most seeds and beat random placement. Choose the face first and animate to it, so physics can't bias it.

**45. `last_peg` LAST PEG** · 2D · solitaire
- Controls: tap a peg and then a hole.
- Loop: jump pegs to remove them until one is left.
- Ends: no jumps are left.
- Score: board reached, with stars for finishing in the centre.
- Ramp: 4 pegs up to the full 32-peg cross.
- Hook: small boards teach the tricks that solve the big one.
- Bot: build boards by reverse jumps, and replaying them forward wins.

### Batch 10: Memory and attention

**46. `blackout` BLACKOUT** · 2D · memory
- Controls: swipe, arrows, or tap the next tile.
- Loop: a safe path flashes, then the board goes dark. Walk it.
- Ends: three wrong steps.
- Score: steps, doubled if you start before the flash ends.
- Ramp: longer paths and shorter views.
- Hook: each wrong step shows the path again briefly, so failure teaches.
- Bot: replays the stored path.

**47. `turntable` TURNTABLE** · 3D · spatial attention
- Controls: swipe or arrows to turn the sculpture a quarter turn, sideways or up and over. Tap to lock in your answer.
- Loop: a sculpture of joined cubes floats before a wall showing a target shadow. Turn it until its outline would match, then lock.
- Ends: the clock empties. A right answer adds time and a wrong one takes some away.
- Score: 1 per match, doubled if you use the fewest turns.
- Ramp: 4 cubes up to 9, then shadows that are mirrored or shown upside down.
- Hook: your own shadow is hidden until you lock, so you turn it in your head first. The two shadows then slide together.
- Bot: searches the 24 orientations for the fewest turns. Reject sculptures where more than a third of orientations match, or where the start already does.

**48. `ghost_step` GHOST STEP** · 2D · memory and dodging
- Controls: drag, or arrows, to move a dot freely round a small arena.
- Loop: reach the orange ring to finish a lap. Every earlier lap then replays at once as an outlined ghost, and you must reach the next ring without touching one.
- Ends: you touch a ghost.
- Score: 1 per ring, plus 1 for each ghost passed very closely.
- Ramp: one more ghost per lap. After eight, the oldest fades, but ghosts begin to move faster.
- Hook: every route you take is a hazard you must remember later, so a neat lap now makes room for the next.
- Bot: plans through space and time around the recorded paths. Place a ring only where it finds a route, and it must reach 10 laps. Ghosts are harmless for the first half second.

**49. `shifty_pairs` SHIFTY PAIRS** · 2D · memory
- Controls: grid.
- Loop: turn two cards to find matching shapes. A miss makes two face-down cards visibly swap.
- Ends: the board is clear, or moves run out.
- Score: moves left, plus streaks.
- Ramp: more cards and longer swaps.
- Hook: you track movement as well as places.
- Bot: a perfect-memory bot must win with moves to spare.

**50. `odd_shape` ODD SHAPE** · 2D · attention
- Controls: grid.
- Loop: find the one shape that differs by rotation, size or gap.
- Ends: the clock empties. Correct picks add time.
- Score: finds, with a bonus for quick ones.
- Ramp: more shapes and subtler differences.
- Hook: "I saw it!" every two seconds.
- Bot: picks after a fixed delay, and a test keeps differences above a visible minimum size.

**Coverage:** 13 are real 3D: 6, 7, 8, 9, 10, 14, 15, 21, 22, 36, 39, 44 and 47.
