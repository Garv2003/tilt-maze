extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const PassBot := preload("res://tests/pass_bot.gd")
const FiveStrokes := preload("res://games/five_strokes/five_strokes.gd")

var bot := PassBot.new()


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60, [game.word])
	game.advance(1.0 / 60)
	if game.phase == FiveStrokes.Phase.BID and game.word.to_lower() in (game.pass_round._big.text + game.pass_round._small.text).to_lower():
		bot.leaks.append("the bidding shows the word")


func run(t: RefCounted) -> void:
	for count in [4, 5, 10]:
		print("  five_strokes: %2d people %3.0f s" % [count, PassBot.new().play(t, "five_strokes", count, count)])

	for count in range(4, 11):
		var game: Node = t.open("five_strokes", count)
		game.pass_round.people = count
		game.pass_round.start()
		var drew := {}
		for number in 10:
			game.played = number
			for team in 2:
				var who: int = game._artist(team)
				drew[who] = true
				t.check(who < count and who % 2 == team, "artists come from their team")
		t.check(drew.size() == count, "%d people: everyone gets to draw" % count)
		game.free()

	var game: Node = t.open("five_strokes", 3)
	var pass_: Control = game.pass_round
	pass_.people = 4
	pass_.start()
	pass_._open()
	t.check(pass_._big.text == game.word, "the artists see the word")
	game._bidding()
	t.check(game.side == 0 and game.bid == 5, "the first team opens with five")
	game._lower()
	t.check(game.side == 1 and game.bid == 4, "a lower bid takes over")
	game._lower()
	game._settle()
	game._start()
	for i in 5:
		game.sketch.pen_down(Vector2(100, 100 + i * 50))
		game.sketch.pen_move(Vector2(400, 100 + i * 50))
		game.sketch.pen_up()
	t.check(game.side == 0 and game.sketch.strokes.size() == 3, "three strokes and no more")
	game._guessed()
	t.check(pass_.points == [1, 0], "guessed: a point for them")
	game._begin()
	t.check(game.side == 1, "the other team opens the next round")
	pass_._open()
	game._bidding()
	for i in 4:
		game._lower()
	t.check(game.bid == 1 and game.phase == FiveStrokes.Phase.NONE, "one stroke ends the bidding")
	game._start()
	for frame in 60 * 41:
		game.advance(t.DT)
	t.check(game.phase == FiveStrokes.Phase.END and pass_.points[1 - game.side] == [1, 0][1 - game.side] + 1, "time up: a point for the others")
	game.free()


func pose(game: Node) -> void:
	Doodle.show(game, [
		[[Vector2(16, 64), Vector2(28, 84), Vector2(72, 84), Vector2(84, 64), Vector2(16, 64)], Color.WHITE, 5.5],
		[[Vector2(50, 62), Vector2(50, 14)], Color.WHITE, 5],
		[[Vector2(54, 18), Vector2(80, 54), Vector2(54, 54)], Doodle.Ui.ACCENT, 5.5],
		[[Vector2(46, 28), Vector2(26, 54), Vector2(46, 54)], Color.WHITE, 5],
		[[Vector2(6, 94), Vector2(94, 94)], Doodle.Ui.DIM, 4],
	])
