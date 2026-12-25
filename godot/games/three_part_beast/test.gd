extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const PassBot := preload("res://tests/pass_bot.gd")
const Beast := preload("res://games/three_part_beast/three_part_beast.gd")

var bot := PassBot.new()


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60)
	game.advance(1.0 / 60)
	if game.pass_round.covering and not game.sketch.strokes.is_empty():
		bot.leaks.append("a drawing is on the sheet")


func run(t: RefCounted) -> void:
	for count in [3, 5, 10]:
		print("  three_part_beast: %2d people %3.0f s" % [count, PassBot.new().play(t, "three_part_beast", count, count)])

	for count in range(3, 11):
		var game: Node = t.open("three_part_beast", count)
		game.pass_round.people = count
		game.pass_round.start()
		var jobs := {}
		for i in game.order.size():
			jobs[[game.order[i], i % 3]] = true
			t.check(i % 3 == 0 or game.order[i] != game.order[i - 1], "%d people: nobody draws twice running" % count)
		for who in count:
			t.check(game.order.has(who), "%d people: everyone draws" % count)
		t.check(count > 3 or jobs.size() == 6, "three people draw different parts the second time")
		game.free()

	var lines: Array[PackedVector2Array] = [PackedVector2Array([Vector2(100, 10), Vector2(120, 395)]), PackedVector2Array([Vector2(500, 390)])]
	t.check(Beast.ends(lines) == [120.0, 500.0], "joins are where lines reach the bottom")
	lines = [PackedVector2Array([Vector2(300, 100)])]
	t.check(Beast.ends(lines) == [240.0, 360.0], "or in the middle if none does")
	lines = [PackedVector2Array([Vector2(0, 399)])]
	var pair := Beast.ends(lines)
	t.check(pair[0] >= 0.0 and pair[1] - pair[0] >= 50.0, "never on top of each other")

	# Empty sheets are fine too.
	var game: Node = t.open("three_part_beast", 1)
	game.pass_round.people = 3
	game.pass_round.start()
	for i in 6:
		t.check(game.pass_round.covering, "covered between parts")
		game.pass_round._open()
		game.keep()
	game._wake(0)
	for frame in 200:
		game.advance(t.DT)
	t.check(game.phase == Beast.Phase.NAME and game.pass_round.choices.size() == 3, "three names to choose from")
	game.free()


func pose(game: Node) -> void:
	Doodle.show(game, [
		[Doodle.arc(Vector2(50, 20), Vector2(15, 11), 0, 360), Color.WHITE, 5],
		[[Vector2(44, 18)], Color.WHITE, 5],
		[[Vector2(56, 18)], Color.WHITE, 5],
		[[Vector2(40, 11), Vector2(34, 3)], Color.WHITE, 4],
		[[Vector2(60, 11), Vector2(66, 3)], Color.WHITE, 4],
		[[Vector2(8, 34), Vector2(92, 34)], Doodle.Ui.DIM, 2],
		[[Vector2(44, 38), Vector2(30, 50), Vector2(44, 62)], Color.WHITE, 5],
		[[Vector2(56, 38), Vector2(70, 50), Vector2(56, 62)], Color.WHITE, 5],
		[[Vector2(30, 50), Vector2(14, 42)], Doodle.Ui.ACCENT, 5],
		[[Vector2(70, 50), Vector2(86, 42)], Doodle.Ui.ACCENT, 5],
		[[Vector2(8, 66), Vector2(92, 66)], Doodle.Ui.DIM, 2],
		[[Vector2(44, 70), Vector2(38, 90), Vector2(26, 92)], Color.WHITE, 5],
		[[Vector2(56, 70), Vector2(62, 90), Vector2(74, 92)], Color.WHITE, 5],
	])
