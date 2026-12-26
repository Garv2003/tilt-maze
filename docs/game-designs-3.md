# Game designs, part 3: what people play now

Six kinds of game that lead the charts in 2026 and that we did not have yet.
Only the kind is taken. Names, looks, boards, levels and sounds are our own.

What the search showed (December 2026):
- Block, arrow, conveyor, bus and sorting puzzles lead the downloads among
  puzzles: [Q3 puzzle ranking](https://mobidictum.com/hybridcasual-puzzle-report-q3-2026-pixel-flow/),
  [puzzle statistics](https://www.genzopia.com/blog/puzzle-games-statistics-2026),
  [market review](https://www.gamerefinery.com/mobile-game-market-review-april-2026/).
- Small daily logic puzzles keep growing: [NPR on daily games](https://www.npr.org/2026/09/03/nx-s1-5954057/beyond-worlde-fun-daily-games-you-must-play).
- Rules of a falling-block game are free to use, its look is not:
  [Tetris Holding v. Xio](https://en.wikipedia.org/wiki/Tetris_Holding,_LLC_v._Xio_Interactive,_Inc.).
  So `row_drop` must not look like that game (see below).

Levels are made by code and proven by a solver. Every colour also has a shape,
because our games show one colour and because some people do not see colours.

## Batch 36

**201. `row_drop` ROW DROP** · Classics · 1 · 2D · live
Crates fall into a wide tray. Drag to steer, tap to turn, flick down to drop. A full row is packed away and the rest comes down.
*Choice:* pack single rows now, or build for three at once, which pays far more.
*Own look, required:* a tray 9 wide and 13 high, never 10 by 20. Our own set of pieces of 2, 3 and 5 squares and only a few of 4. Each piece is one joined crate with a drawn lid, not separate bevelled squares, in white, greys and the accent, never a colour for each shape. No outline of the landing place in the shape of the piece: show a soft beam on the columns instead. No Russian music, no use of the famous name anywhere, also not in code comments.
*Our twist:* one crate in eight is a jack-in-the-box. Pack its row and the lid springs: it clears the squares beside it too.
*Ages:* starts slow enough for age 10 and 50, and speeds up by rows packed. One may be put aside for later.
*Ends:* the pile passes the rim. Best is points.

**202. `arrow_tangle` ARROW TANGLE** · Think · 1 · 2D · levels
The board is full of bent arrows lying like snakes. Tap one and it slides out the way it points, if nothing is in front.
*Choice:* which one is really free, and which only looks free.
*Ages:* a wrong tap only bumps and costs one of three hearts; hearts return with each board.
*Ends:* the board is empty. Built backwards, so every board can be solved. Unlike `way_out`, everything leaves.

**203. `right_door` RIGHT DOOR** · Think · 1 · 2D · levels
Slide blocks around a crowded room. Each leaves only through the door with its own sign, and only if it fits.
*Choice:* clear the easy one, or use its place first to turn the big one round.
*Ages:* no clock. Undo is free; a star for few moves.
*Ends:* the room is empty. A solver proves each room.

**204. `picture_belt` PICTURE BELT** · Think · 1 · 2D · levels
A picture made of small squares stands in the middle and a belt runs round it. Send out a cart: it takes only squares with its own sign that lie open on the side it passes, as many as its number says.
*Choice:* the cart that is useful now, or the one that opens the next layer. Carts that are not full wait in five places.
*Ages:* one tap each. Three signs at first, six later.
*Ends:* the picture is taken apart, or all five places are full.

**205. `bus_queue` BUS QUEUE** · Think · 1 · 2D · levels
A crowd stands in a square and a bus with a sign waits. Tap somebody who can walk out. They board if the sign matches, otherwise they wait on the bench.
*Choice:* who opens a way for others, with only five seats on the bench.
*Ages:* starts with two signs. The next bus is always shown.
*Ends:* all have left, or the bench is full. A solver proves each board.

**206. `one_crown` ONE CROWN EACH** · Numbers · 1 · 2D · levels
Put one crown in every row, every column and every fenced area. No two crowns touch, not even at a corner.
*Choice:* tap once for a cross you are sure of, twice for a crown.
*Ages:* 5 by 5 at first, up to 9 by 9. A hint shows the next certain step and why.
*Ends:* all crowns stand. One proven answer, found without guessing.
