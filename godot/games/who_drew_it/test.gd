extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const PassBot := preload("res://tests/pass_bot.gd")
const WhoDrewIt := preload("res://games/who_drew_it/who_drew_it.gd")

var bot := PassBot.new()


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60)
	game.advance(1.0 / 60)
	if game.pass_round.covering and not game.sketch.strokes.is_empty():
		bot.leaks.append("a drawing is on the sheet")


func run(t: RefCounted) -> void:
	for count in [3, 5, 10]:
		print("  who_drew_it: %2d people %3.0f s" % [count, PassBot.new().play(t, "who_drew_it", count, count)])

	for count in [3, 4, 7, 10]:
		var game: Node = t.open("who_drew_it", count)
		game.pass_round.people = count
		game.pass_round.start()
		var follows := 0
		for number in 12:
			game._line_up()
			for i in count:
				t.check(game.line_up[i] != game.guessers[i], "nobody guesses their own")
				t.check(game.guessers.count(i) == 1 and game.line_up.count(i) == 1, "everyone guesses once")
				follows += int(i > 0 and game.guessers[i] == game.line_up[i - 1])
		t.check(count == 3 or follows < 12 * count * 0.6, "the order gives nothing away, %d of %d" % [follows, 12 * count])
		game.free()

	var game: Node = t.open("who_drew_it", 1)
	game.pass_round.people = 3
	game.pass_round.start()
	game.pass_round._open()
	for frame in 60 * 5:
		game.advance(t.DT)
	t.check(game.phase == WhoDrewIt.Phase.READY, "the clock waits for the first line")
	game.sketch.pen_down(Vector2(100, 100))
	for frame in 60 * 7:
		game.advance(t.DT)
	t.check(game.phase == WhoDrewIt.Phase.DRAW, "then eight seconds")
	for frame in 90:
		game.advance(t.DT)
	t.check(game.pass_round.covering and game.drawings.size() == 1, "and it is taken away")
	for i in 2:
		game.pass_round._open()
		game.keep()
	game._show()
	var artist: int = game.line_up[0]
	var guesser: int = game.guessers[0]
	game.guess(artist)
	t.check(game.pass_round.points[guesser] == 2 and game.pass_round.points[artist] == 1, "a right guess pays both")
	game.pass_round.points.fill(0)
	game._show()
	game.guess(game.guessers[1])
	t.check(game.pass_round.points[game.line_up[1]] == 2 and game.pass_round.points.count(0) == 2, "a wrong one pays the artist")
	game.free()


func pose(game: Node) -> void:
	Doodle.show(game, [
		[Doodle.arc(Vector2(42, 58), Vector2(26, 16), 0, 360), Color.WHITE, 5],
		[[Vector2(66, 56), Vector2(84, 44), Vector2(84, 72), Vector2(66, 60)], Color.WHITE, 5],
		[[Vector2(28, 54)], Color.WHITE, 6],
		[Doodle.arc(Vector2(44, 58), Vector2(6, 10), -70, 70), Color.WHITE, 4],
		[Doodle.arc(Vector2(50, 18), Vector2(9, 9), 180, 400), Doodle.Ui.ACCENT, 5.5],
		[[Vector2(51, 28), Vector2(51, 31)], Doodle.Ui.ACCENT, 5.5],
		[[Vector2(51, 38)], Doodle.Ui.ACCENT, 6.5],
	])
