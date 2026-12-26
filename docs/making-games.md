# Making a game for Jubako

A game is one folder, `godot/games/<id>/`, holding `<id>.gd` and `test.gd`.
Good examples: `sinkhole` (2D arcade), `downdraft` (3D arcade), `all_white`
(level puzzle). Read those and `shared/hud.gd` first.

## The script

- `extends Node2D` or `Node3D`, with `signal exit_requested`, no `class_name`.
- `var hud := Hud.new()`; in `_ready()` call
  `hud.setup(self, "<id>", "TITLE", "HINT OF AT MOST 8 WORDS")`.
- `var rng := RandomNumberGenerator.new()` for all chance, so tests can seed it.
  Never call `randomize()`: a new generator already has a random seed.
- `restart()` starts a fresh run at once: no countdown, no leftovers.
- `advance(delta, ...)` holds ALL rules and movement and nothing about drawing.
  Pass input in as arguments, or give moves their own methods such as `tap()`.
- `refresh()` updates what is seen (`queue_redraw()`, node positions).
- `_process(delta)` reads input, calls `advance(minf(delta, 0.033), ...)` and
  then `refresh()`. Do nothing in `advance()` once the run is over.
- End an endless run with `hud.finish(score)`, a level with
  `hud.cleared(level, headline, detail)` plus `hud.next`, a match with
  `hud.finish_match(headline, detail, lost)`. Level games start at `Save.best(id) + 1`, use
  the level number as the seed, and must never run out of levels.
- The saved best only goes up. If fewer is better, save level reached or points
  under par.

## The shared kit (do not edit it, and do not copy it)

- `hud`: `score()`, `message`, `show_hint()`, `play(cue, pitch)` with cues tap,
  tick, good, great, hit, bad, win, whoosh; `buzz()`, `burst(screen_point)`,
  `shake()`, `area()`, `fit(proportions)`.
- `ui.gd`: `ACCENT`, `DIM`, `label`, `button`, `is_tap(event)`, and for 3D
  `paint`, `lit`, `light_scene`, `block`, `ball`.
- `tilt.gd` steering, `grid_input.gd` boards and swipes, `aim.gd` slingshot
  shots, `save.gd` best scores.
- `shapes.gd`: discs, rings and rounded tiles that are cheap to draw in numbers.
  Use it whenever a frame has more than about ten of them.
- `seats.gd`: one to four people round one device, a corner and a button each,
  with lobby, computer players, points and the end. `not_me` is the example.
- `card_table.gd`: a table for card games: sliding cards, big buttons, a key
  cursor, and hands only their owner may see. `people.gd`: `pass.gd` for one to
  four people with computers in the empty chairs. `change_suit` is the example.
- `joined.gd`: shapes made of joined squares, drawn as one piece. `signs.gd`:
  six signs that differ by outline, for sorting games. `right_door` uses both.
- `dice.gd`: dice that tumble. `bare_table.gd`: `card_table.gd` for games without
  cards. `chairs.gd`: `people.gd` with a chosen number of people and computers.
  `one_more_roll` is the example.
- `thumb.gd`: how a person or a computer with one button presses late, badly or
  wrongly. `tests/trial.gd` plays whole matches with it, for games round the
  table. `hot_crown` uses both.
- `page.gd`: pages for games that pass the phone: text that shrinks to fit, a
  player's mark, a table of points. `tests/watch.gd` checks that no secret
  leaks, by playing two matches that differ only in it. See `blank_one`.
- `mascot.gd`: the smiling box, with moods. Pop-ups show it by themselves.
- `crew.gd`: on top of `seats.gd`, for people on the same side: shared lives and
  score, or two against two. `crossroads` is the example.
- `board_race.gd`: dice games for four seats: turns, the die, extra throws and
  moving pieces. `ludo` is the example.
- `discs.gd`: round pieces that slide, bump and stop, the same every time.
  `carrom` is the example.
- `sides.gd`: a duel with one person on the left and one on the right.
- `fine_aim.gd`: slow, exact aiming with the keyboard.
- `board_duel.gd` with `mind.gd`: turn-based boards for two, or one against the
  computer. `four_fall` is the example.
- `pass.gd`: three to ten people passing one device: cover screen, secret views
  and votes, turn clock, teams, points. `sketch.gd` is a sheet to draw on,
  `marks.gd` ten player marks, `words.gd` things to draw. `one_line_each` is the
  example, and `tests/pass_bot.gd` plays any of them.
- `duel.gd`: two people in real time, half the screen each, or one against a
  ladder of rivals. `face_off` is the example.
- `hands.gd`: a hand showing any number of fingers. `hand_cricket` is the example.
- `cards.gd`: decks and how cards are drawn. `patience` is the example.

If the kit lacks something, keep a small private version in your own folder and
say so in your report.

## Look

Black background, white shapes, `Ui.DIM` for quiet things. `Ui.ACCENT` only for
what the player controls or chases, and it must differ in shape too.

- The accent is the colour of the game's category (orange, yellow, blue, green,
  violet, pink, cream or lime). Read `Ui.ACCENT` when drawing or in `_ready`,
  never in a `const` or a `static var`, and never write the hex value.
- Every accent is weak on white. Where one can touch a white shape, put a black
  edge at least 5 px wide around it.
- Whatever moves or can hurt the player must stand out from the black. Never
  draw it darker than `Ui.DIM`, and give a black shape a white outline.
- Extra buttons use `Ui.Kind.OUTLINE`. `Ui.Kind.ACCENT` is for the one main
  action on a screen.

No image, font or sound files. Default font, few words. The kit turns capitals
in titles, hints and panels into normal writing. For `hud.message.text` and
text you draw yourself, write it that way: "Chain x3", not "CHAIN X3". No emoji or
unusual symbols: the font may lack them. Text at least 24 px, touch targets at
least 96 px (`Ui.TOUCH`) where the board allows it.

2D: draw inside `hud.area()` or `hud.fit()`, worked out again every frame. The
canvas is 720 to 960 wide and 1280 to 1600 high. 3D: `KEEP_WIDTH` camera, and
keep the action between the score at the top and the hint at the bottom.

## Feel

1. The first 20 seconds, or the first 3 levels, are easy for a newcomer.
2. Forgive: hazards slightly smaller than drawn, pickups slightly larger, a tap
   up to 0.1 s early or late still counts.
3. Every action gets a sound and a small response; big effects are for big
   moments. Raise the pitch along a streak.
4. There is a safe way and a greedier way worth more.
5. Random runs are made of pieces that can always be passed.
6. Difficulty rises from the run or the level, never from slow controls.

## Speed: it must run on a cheap phone

- No shadows, transparency layers, real-time lights beyond `light_scene`,
  shaders, or per-frame allocation of nodes and meshes. Reuse nodes and share
  materials and meshes. Under 150 visible mesh nodes; use MultiMesh above that.
- 2D: under about 200 draw calls per frame. Do not redraw a still puzzle:
  call `queue_redraw()` only when something changed or is moving. In Think,
  Numbers, Versus, Cards and Remember the app then stops drawing altogether,
  which saves the battery. In 3D, set a position only when it differs.
- Smooth circles, style boxes with changing corners and `draw_string` are slow.
  `tests/speed.gd` must show under 1 ms of drawing, 1.5 ms for a full board.
- No search or level generation longer than about 30 ms on this PC in one frame.
  Slow generation is done ahead by a script and shipped as text in the folder.
- Write plain circle and rectangle maths. Use engine physics only if the design
  truly needs it.

## Input

Everything must work with touch, mouse, and keyboard (arrows or WASD, Space).
Handle presses in `_unhandled_input`, never `_input`. Escape and P are taken.

## test.gd

`extends RefCounted` with two functions:

- `step(game)`: one 1/60 s frame of a competent bot. It calls `advance()` and
  the same public moves a player has. The picture tool uses it too.
- `run(t)`: the checks. Use `t.check(ok, what)`, `t.open(id, seed)`,
  `t.play(id, seed, seconds)` and `t.DT`. Free every game you open.

Check that the bot does well on many seeds, that a careless player loses, that
every level tried can be solved, and the rules that are easy to get wrong. The
whole file should take under 5 seconds. A failing check means fix the game, not
loosen the check.

`pose(game)` is optional: it sets up a good moment for the menu picture, or draws
one with `tests/doodle.gd` when the screens are mostly words.

## Commands

From `godot/`, with `G="$LOCALAPPDATA/Programs/Godot/4.8/Godot_v4.8-stable_win64_console.exe"`:

    timeout 60 "$G" --headless --path . -s tests/run.gd -- <id>
    timeout 100 "$G" --path . --position -4000,0 -s tests/shot.gd -- --out=<dir> <id>

    timeout 100 "$G" --path . --position -4000,0 -s tests/speed.gd -- <id>
    timeout 100 "$G" --headless --path . -s tests/fun.gd -- <id>

Run one Godot process at a time: the PC has little memory. `fun.gd` needs
`person` in the bot (see below) and lists the usual reasons a game is dull. Fix
what it names, or say why it does not apply.

The second plays the bot and saves one strip of pictures: start, 3 s, 10 s,
25 s and the end. Look at it, and fix what is ugly, cramped or unclear.

## Games for several people

- Use `seats.gd` for people playing at once. One button each, nothing else.
  Tell players apart by `Seats.mark()`, never by colour. The accent marks what
  everyone wants, or whose turn it is.
- Rounds of 20 to 90 s, a match under 5 minutes. Anyone knocked out waits 15 s
  at most. Tapping fast must never win. Presses in one frame are a draw.
- Give the computer players human faults: a reaction time of 0.25 to 0.5 s and
  some wrong guesses, fewer as `seats.skill()` rises. With one person, that
  person should win about 40 to 60 % of matches at first (chance is 25 %).
- The tests play whole matches with one person and with four, and check that no
  corner has an advantage and that a match always ends.

## Players of every age

Jubako is for a 10-year-old, a 20- or 24-year-old and a 50-year-old alike.
`tests/person.gd` gives a bot human limits. Action games must support it: put
`var person: RefCounted` in `test.gd`, and in `step()`, when it is set,

- steer with `person.steer(ideal)`, scaling the ideal by `person.pace()` so the
  bot does not overshoot (see `downdraft` and `sinkhole`);
- press with `person.press_in(seconds_until_ideal_press)` (see `stack`);
- ask `person.slips()` once per decision, and get it wrong when true
  (see `overunder`).

Then run, one process per age at the same time:

    timeout 100 "$G" --headless --path . -s tests/ages.gd -- <id> --age=10

Targets: the middle run at age 10 lasts at least 25 s, few runs of any age end
under 10 s, and ages 20 to 24 last clearly longer. Reach them with an easier
start or one early rescue, not by flattening the later difficulty. The seconds
depend on the bot's tactics, so trust comparisons more than exact values.

Puzzles have no such bot. Their first three levels must be solvable by a child
in under a minute each, nothing may be timed at the start, and undo or retry is
always free. Use short, plain words a 10-year-old knows, and text of at least
28 px for older eyes.
