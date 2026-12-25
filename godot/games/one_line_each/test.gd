extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const PassBot := preload("res://tests/pass_bot.gd")
const OneLine := preload("res://games/one_line_each/one_line_each.gd")

var bot := PassBot.new()


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60, [game.word])
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	for count in [3, 5, 10]:
		print("  one_line_each: %2d people %3.0f s" % [count, PassBot.new().play(t, "one_line_each", count, count)])

	var game: Node = t.open("one_line_each", 4)
	var pass_: Control = game.pass_round
	pass_.people = 4
	pass_.start()
	var told := 0
	for who in 4:
		t.check(pass_.covering and pass_.player == who, "player %d gets it alone" % (who + 1))
		t.check(not game.sketch.visible, "no picture yet")
		pass_._open()
		var knows: bool = pass_._big.text == game.word
		told += int(knows)
		t.check(knows != (who == game.bluffer), "only the bluffer is not told")
		t.check(knows or not game.word.to_lower() in (pass_._big.text + pass_._small.text).to_lower(), "and sees only the kind")
		game._seen()
	t.check(told == 3, "three know the word")
	game._next_line()
	for turn in 8:
		t.check(game.phase == OneLine.Phase.DRAW and pass_.player == game.order[turn % 4], "turn %d goes round" % turn)
		if turn != 5:
			game.sketch.pen_down(Vector2(50 + turn * 60, 50))
			game.sketch.pen_up()
			t.check(game.sketch.strokes.size() == game._starts.size(), "a dot is no line")
			game.sketch.pen_down(Vector2(50 + turn * 60, 50))
			game.sketch.pen_move(Vector2(50 + turn * 60, 300))
			game.sketch.pen_up()
			game.sketch.pen_down(Vector2(10, 10))
			t.check(not game.sketch.drawing(), "one line each")
		if turn == 2:
			game._undo()
			t.check(game.sketch.strokes.size() == 2, "undo takes back your own line")
			game.sketch.pen_down(Vector2(80, 50))
			game.sketch.pen_move(Vector2(80, 300))
			game.sketch.pen_up()
		game._line_done()
	t.check(game.phase == OneLine.Phase.VOTE and game.sketch.strokes.size() == 7, "then the vote, with one turn passed")

	var knower: int = (game.bluffer + 1) % 4
	game.accuse(knower)
	t.check(pass_.points[game.bluffer] == 3 and pass_.points[knower] == 0, "a bluffer who gets away scores")
	pass_.points.fill(0)
	game.accuse(game.bluffer)
	t.check(game.phase == OneLine.Phase.GUESS and pass_.choices.size() == 6, "a caught bluffer may guess")
	game._guess("wrong")
	t.check(pass_.points.count(1) == 3 and pass_.points[game.bluffer] == 0, "the others score")
	pass_.points.fill(0)
	game._guess(game.word)
	t.check(pass_.points[game.bluffer] == 2, "or the win is stolen")
	game.free()

	var first := 0
	var each := [0, 0, 0]
	for number in 60:
		game = t.open("one_line_each", number)
		game.pass_round.people = 3
		game.pass_round.start()
		first += int(game.order[0] == game.bluffer)
		each[game.bluffer] += 1
		game.free()
	t.check(first < 12, "the bluffer rarely begins, %d of 60" % first)
	t.check(each.min() > 8, "anyone may be the bluffer, %s" % [each])


func pose(game: Node) -> void:
	Doodle.show(game, [
		[Doodle.arc(Vector2(50, 54), Vector2(26, 23), 0, 360), Color.WHITE, 5],
		[[Vector2(28, 42), Vector2(28, 18), Vector2(43, 33)], Color.WHITE, 5],
		[[Vector2(57, 33), Vector2(72, 18), Vector2(72, 42)], Doodle.Ui.ACCENT, 5],
		[[Vector2(41, 50)], Color.WHITE, 8],
		[[Vector2(59, 50)], Color.WHITE, 8],
		[Doodle.arc(Vector2(50, 60), Vector2(8, 7), 20, 160), Color.WHITE, 4],
		[[Vector2(14, 56), Vector2(30, 60)], Color.WHITE, 3.5],
		[[Vector2(86, 56), Vector2(70, 60)], Color.WHITE, 3.5],
	])
