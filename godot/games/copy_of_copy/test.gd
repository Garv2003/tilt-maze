extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const PassBot := preload("res://tests/pass_bot.gd")
const Pass := preload("res://shared/pass.gd")
const Sketch := preload("res://shared/sketch.gd")
const Pictures := preload("res://games/copy_of_copy/pictures.gd")

var bot := PassBot.new()


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60, [game.original.name] if game.original != null else [])
	game.advance(1.0 / 60)
	if game.pass_round.covering:
		if not game.sketch.strokes.is_empty():
			bot.leaks.append("a drawing is on the sheet")


func run(t: RefCounted) -> void:
	for count in [3, 5, 10]:
		print("  copy_of_copy: %2d people %3.0f s" % [count, PassBot.new().play(t, "copy_of_copy", count, count)])
	_sketch(t)
	_pass(t)
	for number in Pictures.count():
		var picture := Pictures.new(number)
		for line in picture.strokes:
			for at in line:
				if not Rect2(0, 0, 600, 600).has_point(at):
					t.check(false, "%s fits the sheet, %s" % [picture.name, at])
					break

	var game: Node = t.open("copy_of_copy", 2)
	game.pass_round._age = 1.0
	game.pass_round.start()
	game.pass_round._age = 1.0
	game.pass_round.hold(true)
	for frame in 60:
		game.advance(t.DT)
	t.check(game.phase == game.Phase.LOOK and not game.sketch.enabled, "first look, without drawing")
	for frame in 60 * 5:
		game.advance(t.DT)
	t.check(game.phase == game.Phase.DRAW and game.sketch.strokes.is_empty(), "then the picture is gone")
	game.sketch.pen_down(Vector2(100, 100))
	game.sketch.pen_move(Vector2(300, 100))
	for frame in 60 * 40:
		game.advance(t.DT)
	t.check(game.drawings.size() == 1 and game.drawings[0].size() == 1, "time up keeps a line still being drawn")
	t.check(game.pass_round.covering and game.sketch.strokes.is_empty(), "and covers it")
	game.free()


func _sketch(t: RefCounted) -> void:
	var sketch := Sketch.new()
	t.tree.root.add_child(sketch)
	sketch.pen_down(Vector2(10, 10))
	t.check(sketch.strokes.is_empty(), "a closed sheet takes no lines")
	sketch.enabled = true
	for number in 3:
		sketch.pen_down(Vector2(10, 10 + number * 50))
		for i in 130:
			sketch.pen_move(Vector2(10 + i * 7, 10 + number * 50))
		sketch.pen_up()
	t.check(sketch.strokes.size() == 3 and sketch.strokes[0][-1].x <= 600.0, "lines stay on the sheet")
	var size: Vector2i = sketch._wet.size()
	var kept: Array[PackedVector2Array] = sketch.strokes.duplicate()
	sketch.pen_down(Vector2(300, 500))
	sketch.pen_up()
	t.check(sketch.strokes.size() == 4, "a dot is a line")
	sketch.undo()
	t.check(sketch.strokes == kept and sketch._wet.size() == size, "undo leaves no trace")
	sketch.replay(kept, 1.0)
	for frame in 90:
		sketch.advance(t.DT)
	t.check(not sketch.replaying and sketch.strokes == kept, "a replay ends with the same drawing")
	sketch.clear()
	sketch.longest = 200.0
	sketch.most_strokes = 1
	sketch.pen_down(Vector2(0, 0))
	sketch.pen_move(Vector2(500, 0))
	t.check(not sketch.drawing() and is_equal_approx(sketch.strokes[0][-1].x, 200.0), "the ink runs dry")
	sketch.pen_down(Vector2(0, 0))
	t.check(sketch.strokes.size() == 1, "no more lines than allowed")
	sketch.free()


func _pass(t: RefCounted) -> void:
	var game: Node = t.open("copy_of_copy", 1)
	var pass_: Pass = game.pass_round
	pass_.change(20)
	t.check(pass_.people == 10, "ten at most")
	pass_.change(-20)
	t.check(pass_.people == 3, "three at least")
	pass_.change(4)
	pass_.start()
	# A tap, or a finger already down, never opens a cover.
	pass_.hold(true)
	for frame in 60:
		pass_.advance(t.DT)
	t.check(pass_.covering, "a press as the cover appears does not open it")
	for tap in 20:
		pass_.hold(true)
		for frame in 10:
			pass_.advance(t.DT)
		pass_.hold(false)
		pass_.advance(t.DT)
	t.check(pass_.covering, "tapping does not open a cover")
	pass_.hold(true)
	for frame in 50:
		pass_.advance(t.DT)
	t.check(not pass_.covering, "holding does")

	var got := []
	pass_.voted.connect(func(votes: Array[int]) -> void: got.assign(votes))
	pass_.vote("Who?", [0, 1, 2], [0, 1, 2])
	for voter in 3:
		t.check(pass_.covering and pass_.player == voter, "each votes behind a cover")
		pass_._open()
		t.check(pass_.choices.size() == 2, "nobody votes for themselves")
		pass_.pick(0)
		t.check(not pass_.covering, "a stray press does not vote")
		pass_._age = 1.0
		pass_.pick(0)
	t.check(got == [1, 0, 0], "votes come back in order, %s" % [got])
	t.check(Pass.most_voted([1, 0, 0] as Array[int]) == 0 and Pass.most_voted([1, 0, 2] as Array[int]) == -1, "a tie names nobody")
	game.free()
	var again: Node = t.open("copy_of_copy", 1)
	t.check(again.pass_round.people == 7, "the number of people is remembered")
	again.free()


func pose(game: Node) -> void:
	Doodle.show(game, [
		[[Vector2(12, 42), Vector2(12, 64), Vector2(38, 64), Vector2(38, 42), Vector2(12, 42)], Color.WHITE, 5],
		[[Vector2(8, 43), Vector2(25, 26), Vector2(42, 43)], Color.WHITE, 5],
		[[Vector2(62, 44), Vector2(62, 69.8), Vector2(85.4, 63.8), Vector2(79.4, 44), Vector2(62, 44)], Doodle.Ui.ACCENT, 5],
		[[Vector2(58.4, 45), Vector2(79.7, 29.6), Vector2(89, 51)], Doodle.Ui.ACCENT, 5],
		[[Vector2(20, 54), Vector2(20, 64), Vector2(28, 64)], Color.WHITE, 4],
		[[Vector2(70, 55), Vector2(74, 62), Vector2(80, 53)], Doodle.Ui.ACCENT, 4],
	])
