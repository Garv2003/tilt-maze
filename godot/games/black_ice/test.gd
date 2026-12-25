extends RefCounted

const Save := preload("res://shared/save.gd")
const BlackIce := preload("res://games/black_ice/black_ice.gd")
const Make := preload("res://games/black_ice/generate.gd")

var _wait := 0


func step(game: Node) -> void:
	_wait += 1
	if _wait % 45 == 0 and not game.won:
		game.swipe(BlackIce.WAYS[game.answer[game.moves()]])
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var game: Node = t.open("black_ice")
	var levels: Array = game._levels
	t.check(levels.size() >= 60, "enough levels")
	for i in levels.size():
		game.deal(i + 1)
		t.check(Make.solve(levels[i][0]).moves == game.par, "level %d has the right goal" % (i + 1))
		t.check(_solve(game), "level %d is solved in play" % (i + 1))
	for number in [levels.size() + 1, levels.size() + 60, levels.size() + 100, 5000]:
		game.deal(number)
		t.check(_solve(game), "level %d, past the list, is solved" % number)
	for frame in 150:
		game.advance(t.DT)
	t.check(Save.best("black_ice") == 5000, "a cleared level is saved")

	# Sliding over the ring is not enough, and thin ice rises behind you.
	game.deal(1)
	game.size = Vector2i(5, 1)
	game.rock = {}
	game.thin = {Vector2i(1, 0): true}
	game.at = Vector2i.ZERO
	game.ring = Vector2i(2, 0)
	game.swipe(Vector2i.RIGHT)
	t.check(game.at == Vector2i(4, 0) and not game.won, "passing the ring does not win")
	t.check(game.rock.has(Vector2i(1, 0)), "thin ice turns to rock once crossed")
	game.swipe(Vector2i.RIGHT)
	t.check(game.moves() == 1, "pushing at a wall costs nothing")
	game.swipe(Vector2i.LEFT)
	t.check(game.won, "the new rock stops you on the ring")
	game.won = false
	game.undo()
	game.undo()
	t.check(game.at == Vector2i.ZERO and game.rock.is_empty(), "undo lowers the rock again")
	game.free()


func _solve(game: Node) -> bool:
	for letter in game.answer:
		if game.won:
			return false
		game.swipe(BlackIce.WAYS[letter])
	return game.won
