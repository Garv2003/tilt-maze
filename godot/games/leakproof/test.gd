extends RefCounted

const Save := preload("res://shared/save.gd")
const Make := preload("res://games/leakproof/generate.gd")

var _wait := 0


## Turns the pipes that need it, nearest the tap first.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 14 == 0 and not game.won:
		var best := -1
		for tile in game.tiles.size():
			if _left(game, tile) > 0 and (best < 0 or _gap(game, tile) < _gap(game, best)):
				best = tile
		game.turn(best)
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var game: Node = t.open("leakproof")
	var boards: Array = game._boards
	t.check(boards.size() >= 60, "enough boards")
	var began := Time.get_ticks_msec()
	for number in range(1, boards.size() + 1):
		game.deal(number)
		t.check(not game.won and game.wet_count() < game.tiles.size(), "board %d starts unsolved" % number)
		t.check(_solve(game), "board %d is solved in play" % number)
		t.check(game.turns == game.par, "board %d has the right goal" % number)
		# The reasoning solver proves there is one answer and no guess.
		var home: Array[int] = game.tiles.duplicate()
		t.check(Make.rate(home, game.size, game.wrap) > 0, "board %d needs no guess" % number)
	print("      leakproof: %d boards in %d ms" % [boards.size(), Time.get_ticks_msec() - began])
	for number in [boards.size() + 1, boards.size() + 60, 1000, 5000]:
		game.deal(number)
		t.check(_solve(game), "board %d, past the list, is solved" % number)
	for frame in 400:
		game.advance(t.DT)
	t.check(Save.best("leakproof") == 5000, "a cleared board is saved")

	game.deal(10)
	var before: Array = game.tiles.duplicate()
	for i in 4:
		game.turn(0)
	t.check(game.tiles == before, "four turns bring a pipe back")
	game.turn(3)
	game.undo()
	t.check(game.tiles == before and game.turns == 4, "undo turns it back")
	game.lock(3)
	game.turn(3)
	t.check(game.tiles == before, "a locked pipe does not turn")
	game.free()


func _solve(game: Node) -> bool:
	for tile in game.tiles.size():
		for i in game.needs[tile]:
			if game.won:
				return false
			game.turn(tile)
	return game.won


func _left(game: Node, tile: int) -> int:
	return game.needs[tile] - game._trail.count(tile)


func _gap(game: Node, tile: int) -> int:
	var off: Vector2i = (Vector2i(tile % game.size.x, tile / game.size.x) - Vector2i(game.source % game.size.x, game.source / game.size.x)).abs()
	return off.x + off.y
