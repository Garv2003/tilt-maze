extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const Watch := preload("res://tests/watch.gd")
const HowMany := preload("res://games/how_many_of_us/how_many_of_us.gd")
const Questions := preload("res://games/how_many_of_us/questions.gd")
const Page := preload("res://shared/page.gd")

var bot := new_bot()


## `yes` is how likely people say it.
static func new_bot(yes := 0.5) -> Watch:
	var made := Watch.new()
	made.think = func(game: Node) -> float:
		return 5.0 if game.phase == HowMany.Phase.ASK else (6.0 if game.phase == HowMany.Phase.TOLD else 2.5)
	made.act = func(game: Node) -> void:
		var pass_: Control = game.pass_round
		if pass_.choices.is_empty():
			return
		var what: int = pass_.choices.size() - 1
		if game.phase == HowMany.Phase.ANSWER:
			var word := "Yes" if made.rng.randf() < yes else "No"
			what = 0 if pass_.choices[0][0] == word else 1
		elif game.phase == HowMany.Phase.GUESS:
			what = made.rng.randi_range(0, what)
		pass_.pick(what)
	return made


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60)
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	for count in [4, 6, 10]:
		var one := new_bot()
		one.match_of(t, "how_many_of_us", count, count).free()
		print("  how_many_of_us: %2d people %3.0f s, %d hand-overs" % [count, one.time, one.covers])

	# Everybody yes or everybody no: the same until people stand up.
	var a := new_bot(1.0)
	a.stop = "How many?|"
	a.match_of(t, "how_many_of_us", 5, 7).free()
	var b := new_bot(0.0)
	b.stop = a.stop
	b.match_of(t, "how_many_of_us", 5, 7).free()
	var gap := Watch.same(a.trace, b.trace, a.stop)
	t.check(gap == "", "nothing gives an answer away: %s" % gap)

	var all := {}
	for one: String in Questions.LIST:
		all[one.to_lower()] = true
		t.check(one.ends_with("?") and Page.folded(one, 22).size() <= 5, "short enough: %s" % one)
	t.check(all.size() == Questions.LIST.size() and all.size() >= 80, "%d different questions" % all.size())

	var game: Node = t.open("how_many_of_us", 1)
	var pass_: Control = game.pass_round
	pass_.people = 4
	pass_.start()
	_ask(t, game, [true, false, true, false], [2, 1, 4, 3])
	t.check(pass_.points == ([3, 1, 0, 1] as Array[int]), "exact scores 3, one away 1: %s" % [pass_.points])
	game._begin()
	_ask(t, game, [false, false, false, false], [0, 0, 1, 2])
	t.check(game.yes == 0 and pass_.points == ([6, 4, 1, 1] as Array[int]), "nobody is a number too: %s" % [pass_.points])
	for value in ["yes", "_deck", "guesses"]:
		t.check(game.get(value) != null, "%s is there" % value)

	# Over many turns yes is as often on the left as on the right.
	var left := 0
	for turn in 400:
		game._opened()
		left += int(pass_.choices[0][0] == "Yes")
	t.check(absi(left - 200) < 50, "yes has no fixed place, %d of 400 left" % left)

	var seen := {}
	for number in Questions.LIST.size() * 2:
		if game._deck.is_empty():
			seen.clear()
		game._begin()
		t.check(not seen.has(game.question), "no question twice")
		seen[game.question] = true
	game.free()


func _ask(t: RefCounted, game: Node, answers: Array, numbers: Array) -> void:
	game._hand()
	for i in answers.size():
		var who: int = game.pass_round.player
		game.pass_round._open()
		game.answer(answers[who])
		t.check(game.pass_round.choices.size() == answers.size() + 1, "from nobody to all")
		game.guess(numbers[who])
	game._count()
	for frame in 60 * 15:
		game.advance(t.DT)
	t.check(game.phase == HowMany.Phase.TOLD, "the count ends")


func pose(game: Node) -> void:
	var lines := []
	for i in 4:
		var x := 17.0 + i * 22.0
		var ink: Color = Doodle.Ui.ACCENT if i in [0, 2] else Color.WHITE
		var up := 8.0 if i in [0, 2] else 0.0
		lines.append([[Vector2(x, 42 - up)], ink, 14])
		lines.append([[Vector2(x, 60 - up), Vector2(x, 74)], ink, 15])
		if up > 0.0:
			lines.append([[Vector2(x - 5, 54 - up), Vector2(x - 10, 34 - up)], ink, 4])
			lines.append([[Vector2(x + 5, 54 - up), Vector2(x + 10, 34 - up)], ink, 4])
	Doodle.show(game, lines)
