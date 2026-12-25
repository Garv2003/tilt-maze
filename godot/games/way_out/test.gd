extends RefCounted

const Save := preload("res://shared/save.gd")
const WayOut := preload("res://games/way_out/way_out.gd")
const Make := preload("res://games/way_out/generate.gd")

var _wait := 0


func step(game: Node) -> void:
	_wait += 1
	if _wait % 45 == 0 and not game.won:
		_follow(game, game.moves())
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var game: Node = t.open("way_out")
	var levels: Array = game._levels
	t.check(levels.size() >= 60, "enough levels")
	var searched := 0
	var began := Time.get_ticks_msec()
	for i in levels.size():
		game.deal(i + 1)
		t.check(not game.won and game.par >= 2, "level %d starts unsolved" % (i + 1))
		t.check(_solve(game), "level %d is solved by its answer" % (i + 1))
		t.check(game.moves() == game.par, "level %d counts its moves" % (i + 1))
	# Searching every yard takes too long here, so go as far as time allows,
	# a different part of the list each time.
	var at := int(Time.get_unix_time_from_system()) % levels.size()
	while Time.get_ticks_msec() - began < 2600 and searched < levels.size():
		var i := searched if searched < 3 else (at + searched) % levels.size()
		t.check(Make.fewest(levels[i][0]) == WayOut.steps(levels[i][1]).size(), "level %d has the right goal" % (i + 1))
		searched += 1
	t.check(searched >= 3, "some goals were searched, %d" % searched)
	for number in [levels.size() + 1, levels.size() * 2, 1000, 5001]:
		game.deal(number)
		t.check(_solve(game), "level %d, past the list, is solved" % number)
	for frame in 90:
		game.advance(t.DT)
	t.check(Save.best("way_out") == 5001, "a cleared level is saved")

	game.deal(3)
	var before: Array = game.places.duplicate()
	_follow(game, 0)
	t.check(game.moves() == 1 and game.places != before, "a slide is one move")
	game.undo()
	t.check(game.moves() == 0 and game.places == before, "undo takes it back")
	for block in game.letters.size():
		var range: Vector2i = game.reach(block)
		game.slide(block, 99)
		t.check(game.places[block] == range.y, "a block stops at the first thing in its way")
		game.undo()
	for number in [5, 20, 60, 90, 91]:
		game.deal(number)
		for turn in 30:
			var block: int = turn * 7 % game.letters.size()
			game.slide(block, 0 if turn % 2 else 5)
		var presses := 0
		while not game.won and presses < 80:
			game.hint()
			presses += 1
		t.check(game.won, "level %d can be finished with hints" % number)
	game.deal(20)
	_drag_first(game, t)
	game.free()


## The first answer step made with a finger instead of a call.
func _drag_first(game: Node, t: RefCounted) -> void:
	game.refresh()
	var first: Array = WayOut.steps(game.answer)[0]
	var block: int = game.letters.find(first[0])
	var to: int = game.places[block] + first[1]
	var at: Vector2 = game._point(game._cell(block).x + 0.5, game._cell(block).y + 0.5)
	var by := Vector2.DOWN if game.down[block] else Vector2.RIGHT
	game._press(0, at)
	game._drag(at + by * first[1] * game._board.size.x / 6.0 * 0.9)
	game._release()
	t.check(game.places[block] == to, "a drag slides the block and snaps")


func _solve(game: Node) -> bool:
	for turn in game.par:
		_follow(game, turn)
	return game.won


func _follow(game: Node, turn: int) -> void:
	var step: Array = WayOut.steps(game.answer)[turn]
	var block: int = game.letters.find(step[0])
	game.slide(block, game.places[block] + step[1])
