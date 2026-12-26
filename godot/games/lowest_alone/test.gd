extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const Watch := preload("res://tests/watch.gd")
const Lowest := preload("res://games/lowest_alone/lowest_alone.gd")

var bot := new_bot()


## People pick low numbers more often, but not only.
static func new_bot(shift := 0) -> Watch:
	var made := Watch.new()
	made.think = func(_game: Node) -> float: return 3.0
	made.act = func(game: Node) -> void:
		var choices: Array = game.pass_round.choices
		if choices.size() == Lowest.TOP:
			var number := mini(made.rng.randi_range(0, 11), made.rng.randi_range(0, 11))
			game.pass_round.pick((number + shift) % Lowest.TOP)
		elif not choices.is_empty():
			game.pass_round.pick(0)
	return made


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60)
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	for count in [3, 6, 10]:
		var one := new_bot()
		one.match_of(t, "lowest_alone", count, count).free()
		print("  lowest_alone: %2d people %3.0f s, %d hand-overs" % [count, one.time, one.covers])

	# The picks differ, and nobody can tell before the climb.
	var a := new_bot()
	a.stop = "Who is alone?|"
	a.match_of(t, "lowest_alone", 4, 7).free()
	var b := new_bot(5)
	b.stop = a.stop
	b.match_of(t, "lowest_alone", 4, 7).free()
	var gap := Watch.same(a.trace, b.trace, a.stop)
	t.check(gap == "", "nothing gives a number away: %s" % gap)

	var game: Node = t.open("lowest_alone", 1)
	var pass_: Control = game.pass_round
	pass_.people = 5
	pass_.start()
	_round(t, game, [2, 2, 5, 9, 5])
	t.check(game.winner == 3 and pass_.points == ([0, 0, 0, 9, 0] as Array[int]), "2 and 5 are shared, so 9 wins: %s" % [pass_.points])
	game._begin()
	_round(t, game, [12, 4, 5, 1, 1])
	t.check(game.winner == 1 and pass_.points[1] == 4, "the lowest alone wins, not the lowest")
	game._begin()
	_round(t, game, [3, 3, 7, 7, 7])
	t.check(game.winner == -1 and pass_.points == ([0, 4, 0, 9, 0] as Array[int]), "nobody alone, no points")
	game.played = game.rounds() - 1
	game._begin()
	_round(t, game, [6, 3, 3, 3, 3])
	t.check(pass_.points[0] == 12, "the last round counts twice")
	t.check(pass_.choices[0][0] == "See the points", "and then it ends")
	game.free()


func _round(t: RefCounted, game: Node, numbers: Array) -> void:
	for i in numbers.size():
		game.pass_round._open()
		game.choose(numbers[game.pass_round.player])
	game._climb()
	for frame in 60 * 20:
		game.advance(t.DT)
	t.check(game.phase == Lowest.Phase.END, "the climb ends")


func pose(game: Node) -> void:
	var white := Color.WHITE
	var lines := []
	for i in 4:
		lines.append([[Vector2(14, 82 - i * 21), Vector2(86, 82 - i * 21)], Doodle.Ui.DIM, 2.5])
	for at in [Vector2(36, 73), Vector2(54, 73), Vector2(28, 31), Vector2(46, 31), Vector2(64, 31)]:
		lines.append([[at], white, 13])
	lines.append([[Vector2(50, 52)], Doodle.Ui.ACCENT, 17])
	for way in [Vector2(-1, -0.2), Vector2(1, -0.2), Vector2(-1, 0.5), Vector2(1, 0.5)]:
		lines.append([[Vector2(50, 50) + way * 14, Vector2(50, 50) + way * 21], Doodle.Ui.ACCENT, 3])
	Doodle.show(game, lines)
