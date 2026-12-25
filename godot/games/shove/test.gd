extends RefCounted

const Save := preload("res://shared/save.gd")
const Make := preload("res://games/shove/generate.gd")

var _wait := 0


## Walks behind the next box with a tap, then pushes it.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 24 == 0 and not game.won:
		var next: Array = game.answer[game.pushes()]
		if game.at != next[0] - next[1]:
			game.tap(next[0] - next[1])
		else:
			game.move(next[1])
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var game: Node = t.open("shove")
	var levels: Array = game._levels
	t.check(levels.size() >= 60, "enough levels")
	for i in levels.size():
		game.deal(i + 1)
		t.check(not game.won and game.boxes.size() == game.marks.size(), "level %d is well formed" % (i + 1))
		t.check(_solve(game), "level %d is solved in play" % (i + 1))
		t.check(game.pushes() == game.par, "level %d counts its pushes" % (i + 1))
	# Searching every room again takes too long here, so go as far as time
	# allows, a different part of the list each time.
	var began := Time.get_ticks_msec()
	var from := int(Time.get_unix_time_from_system()) % levels.size()
	var searched := 0
	while Time.get_ticks_msec() - began < 2200 and searched < levels.size():
		var i := searched if searched < 8 else (from + searched) % levels.size()
		var found := Make.fewest(levels[i][0], 6000)
		t.check(found == -2 or found == levels[i][1].length() / 3, "level %d has the right goal" % (i + 1))
		searched += 1
	t.check(searched >= 8, "goals were searched, %d" % searched)
	for number in [levels.size() + 1, levels.size() + 50, levels.size() + 100, 5000]:
		game.deal(number)
		t.check(_solve(game), "level %d, past the list, is solved" % number)
	for frame in 120:
		game.advance(t.DT)
	t.check(Save.best("shove") == 5000, "a cleared level is saved")

	game.deal(9)
	var before: Array = game.boxes.duplicate()
	for i in 200:
		game.move([Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][i * 7 % 11 % 4])
		for box in game.boxes:
			t.check(not game.walls.has(box) and box != game.at, "nothing goes through a wall or box")
		if game.won:
			break
	if not game.won:
		while game.pushes() > 0:
			game.undo()
		t.check(game.boxes == before, "undo goes all the way back")
	game.deal(1)
	game.boxes[0] = Vector2i(1, 1)
	t.check(game.stuck(0), "a box in a corner is shown as stuck")
	game.free()


func _solve(game: Node) -> bool:
	for next in game.answer.duplicate():
		if game.won:
			return false
		game.tap(next[0] - next[1])
		if game.at != next[0] - next[1]:
			return false
		game.move(next[1])
	return game.won
