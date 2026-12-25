extends RefCounted

const Save := preload("res://shared/save.gd")
const Make := preload("res://games/safe_steps/generate.gd")

var _wait := 0


## Reads only what a player sees, and flags or opens what must follow.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 24 == 0 and not game.won and not game.over:
		var found := _deduce(game)
		for i in game.traps.size():
			var at := Vector2i(i % game.size.x, i / game.size.x)
			if found[1] >> i & 1:
				game.flag(at)
				break
			if found[0] >> i & 1:
				game.tap(at)
				break
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var game: Node = t.open("safe_steps")
	var boards: Array = game._boards
	t.check(boards.size() >= 60, "enough boards")
	for i in boards.size():
		t.check(Make.rate(boards[i]) >= 0, "board %d needs no guess" % (i + 1))
	# Past the last board too, where mirrored ones come back.
	for number in [1, 2, 3, 20, 60, boards.size(), boards.size() + 1, boards.size() + 130, 5000]:
		game.deal(number)
		t.check(not game.won, "board %d starts unsolved" % number)
		t.check(_solve(game), "board %d is solved in play" % number)
	t.check(game.shield, "the bot never needs the shield")
	for frame in 90:
		game.advance(t.DT)
	t.check(Save.best("safe_steps") == 5000, "a cleared board is saved")

	game.deal(30)
	var trap: int = game.traps.find(true)
	var other: int = game.traps.rfind(true)
	var at := Vector2i(trap % game.size.x, trap / game.size.x)
	game.flag(at)
	game.tap(at)
	t.check(not game.flags[trap] and game.shield, "tapping a flag only removes it")
	game.tap(at)
	t.check(not game.shield and not game.over, "the shield forgives one trap")
	t.check(_solve(game), "the board can still be cleared after a slip")
	game.deal(30)
	game.tap(at)
	game.tap(Vector2i(other % game.size.x, other / game.size.x))
	t.check(game.over, "the second trap ends it")
	var before: Array = game.traps.duplicate()
	game.restart()
	t.check(game.traps != before and game.shield, "a retry turns the board round")
	game.free()

	var lost := 0
	for number in 20:
		var careless: Node = t.open("safe_steps", number)
		careless.deal(20)
		var rng := RandomNumberGenerator.new()
		rng.seed = number
		for i in 60:
			careless.tap(Vector2i(rng.randi_range(0, careless.size.x - 1), rng.randi_range(0, careless.size.y - 1)))
		lost += int(careless.over)
		careless.free()
	t.check(lost >= 17, "random taps lose, %d of 20" % lost)


func _solve(game: Node) -> bool:
	for turn in 80:
		if game.won or game.over:
			break
		var found := _deduce(game)
		if found[0] == 0 and found[1] == 0:
			break
		for i in game.traps.size():
			var at := Vector2i(i % game.size.x, i / game.size.x)
			if found[1] >> i & 1:
				game.flag(at)
			elif found[0] >> i & 1 and not game.open[i]:
				game.tap(at)
	return game.won


func _deduce(game: Node) -> Array[int]:
	var open := 0
	var known := 0
	var total := 0
	for i in game.traps.size():
		total += int(game.traps[i])
		if game.flags[i] or (game.open[i] and game.traps[i]):
			known |= 1 << i
		elif game.open[i]:
			open |= 1 << i
	return Make.deduce(game.traps.size(), open, known, Make.neighbours(game.size.x, game.size.y), game.count, total)
