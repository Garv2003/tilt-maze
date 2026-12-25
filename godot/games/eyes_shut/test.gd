extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const PassBot := preload("res://tests/pass_bot.gd")
const EyesShut := preload("res://games/eyes_shut/eyes_shut.gd")

var bot := PassBot.new()
## Cells a second. People with their eyes shut also stray and stop to listen.
var pace := 1.1
var _stray := Vector2.ZERO


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60)
	var by := Vector2.ZERO
	if game.phase in [EyesShut.Phase.WAIT, EyesShut.Phase.DRIVE]:
		var path: Array = game.route(Vector2i(game.at.floor()))
		var to: Vector2 = Vector2(path[mini(1, path.size() - 1)]) + Vector2(0.5, 0.5)
		if bot.rng.randf() < 0.02:
			_stray = Vector2.from_angle(bot.rng.randf() * TAU) * bot.rng.randf_range(0.0, 1.2)
		by = ((to - game.at).normalized() + _stray).limit_length() * pace / 60.0
	game.advance(1.0 / 60, by)


func run(t: RefCounted) -> void:
	for count in [3, 5, 10]:
		print("  eyes_shut: %2d people %3.0f s" % [count, PassBot.new().play(t, "eyes_shut", count, count)])

	var game: Node = t.open("eyes_shut", 1)
	for size in EyesShut.SIZES:
		game.size = size
		for number in 12:
			game.build()
			var steps: int = game.route(game.start).size() - 1
			t.check(steps >= size.x + size.y - 2 and steps <= size.x + size.y + 6, "mazes are equally long, %d in %s" % [steps, size])
			# Blind dragging never leaves the maze or passes a wall.
			for i in 60:
				var before := Vector2i(game.at.floor())
				game._move(Vector2.from_angle(bot.rng.randf() * TAU) * 0.1)
				var now := Vector2i(game.at.floor())
				if now != before and not game.open.has([before, now - before]):
					t.check(false, "nobody passes a wall")

	game.pass_round.people = 3
	game.pass_round.start()
	game._wait()
	for frame in 60 * 5:
		game.advance(t.DT)
	t.check(game.phase == EyesShut.Phase.WAIT, "the clock waits for the first move")
	game.advance(t.DT, Vector2(0, 0.01))
	for frame in 30:
		game.advance(t.DT, Vector2(0, 0.1))
	t.check(game.touches == 1, "leaning on a wall costs once, not every frame, %d" % game.touches)
	t.check(game.pass_round.time_left < 43.6, "a wall costs a second, %.1f" % game.pass_round.time_left)
	for frame in 60 * 46:
		game.advance(t.DT)
	t.check(game.phase == EyesShut.Phase.END and game.results[0] > EyesShut.LIMIT, "time runs out")
	game.free()

	game = t.open("eyes_shut", 2)
	game.pass_round.people = 5
	game.pass_round.start()
	var drivers := []
	for i in 4:
		drivers.append(game.driver)
		game._wait()
		game.advance(t.DT, Vector2(0, -0.01))
		if i % 2 == 1:
			game.at = Vector2(game.goal) + Vector2(0.5, 0.5)
			game.advance(t.DT, Vector2(0, 0.001))
		else:
			for frame in 60 * 46:
				game.advance(t.DT)
		if i < 3:
			game._next()
	t.check(drivers == [0, 1, 2, 3], "teams and drivers take turns, %s" % [drivers])
	t.check(game.pass_round.points == [0, 2], "the quicker team takes the round")
	game.free()


func pose(game: Node) -> void:
	Doodle.show(game, [
		[Doodle.arc(Vector2(28, 44), Vector2(15, 11), 15, 165), Color.WHITE, 5.5],
		[Doodle.arc(Vector2(72, 44), Vector2(15, 11), 15, 165), Color.WHITE, 5.5],
		[[Vector2(17, 54), Vector2(12, 61)], Color.WHITE, 4],
		[[Vector2(28, 57), Vector2(28, 65)], Color.WHITE, 4],
		[[Vector2(39, 54), Vector2(44, 61)], Color.WHITE, 4],
		[[Vector2(61, 54), Vector2(56, 61)], Color.WHITE, 4],
		[[Vector2(72, 57), Vector2(72, 65)], Color.WHITE, 4],
		[[Vector2(83, 54), Vector2(88, 61)], Color.WHITE, 4],
		[[Vector2(34, 80), Vector2(66, 80)], Doodle.Ui.ACCENT, 5.5],
	])
