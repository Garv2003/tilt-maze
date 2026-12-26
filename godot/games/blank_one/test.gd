extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const Watch := preload("res://tests/watch.gd")
const Blank := preload("res://games/blank_one/blank_one.gd")
const Words := preload("res://games/blank_one/words.gd")

var bot := new_bot()


static func new_bot() -> Watch:
	var made := Watch.new()
	made.think = func(game: Node) -> float:
		match game.phase:
			Blank.Phase.TALK: return 8.0
			Blank.Phase.ARGUE: return 30.0
			Blank.Phase.GUESS: return 8.0
			_: return 3.0
	made.act = func(game: Node) -> void:
		if not game.pass_round.choices.is_empty():
			game.pass_round.pick(made.rng.randi_range(0, game.pass_round.choices.size() - 1))
	return made


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60, [game.word])
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	for count in [3, 5, 10]:
		var one := new_bot()
		one.match_of(t, "blank_one", count, count, func(game: Node) -> Array: return [game.word]).free()
		print("  blank_one: %2d people %3.0f s, %d hand-overs" % [count, one.time, one.covers])
	_secret(t)

	var all := {}
	var count_of := 0
	for kind: String in Words.KINDS:
		t.check(Words.KINDS[kind].size() >= Blank.CHOICES, "enough words of the kind %s" % kind)
		for one: String in Words.KINDS[kind]:
			all[one] = true
			count_of += 1
	t.check(all.size() == count_of and count_of >= 150, "%d different words" % count_of)

	var game: Node = t.open("blank_one", 3)
	var pass_: Control = game.pass_round
	pass_.people = 4
	pass_.start()
	for who in 4:
		t.check(pass_.covering and pass_.player == who, "player %d looks alone" % (who + 1))
		pass_._open()
		t.check(pass_.choices.size() == 1 and pass_.choices[0][0] == "Hide it", "the same button for all")
		game._seen()
	game._next_clue()
	var spoken := [pass_._face.who[0]]
	while game.phase == Blank.Phase.TALK:
		game._next_clue()
		if game.phase == Blank.Phase.TALK:
			spoken.append(pass_._face.who[0])
	t.check(spoken.size() == 8 and spoken.slice(0, 4) == spoken.slice(4), "two clues each, in the same order: %s" % [spoken])

	game.accuse((game.blank + 1) % 4)
	_wait(t, game, 1.0)
	t.check(game.phase == Blank.Phase.FLIP and pass_.points.max() == 0, "the card takes its time")
	_wait(t, game, 3.0)
	t.check(game.phase == Blank.Phase.END and pass_.points[game.blank] == 3, "an innocent card lets the blank one win")
	pass_.points.fill(0)
	game.accuse(-1)
	t.check(pass_.points[game.blank] == 3 and pass_.points.count(0) == 3, "so does a tie")
	pass_.points.fill(0)
	game.accuse(game.blank)
	_wait(t, game, 2.5)
	t.check(game.phase == Blank.Phase.GUESS and pass_.choices.size() == 8, "a caught one may guess")
	t.check(pass_.choices.filter(func(item: Array) -> bool: return item[0] == game.word).size() == 1, "and the word is there once")
	game._guess("wrong")
	t.check(pass_.points.count(1) == 3 and pass_.points[game.blank] == 0, "wrong: the others score")
	pass_.points.fill(0)
	game._guess(game.word)
	t.check(pass_.points[game.blank] == 2 and pass_.points.count(0) == 3, "right: only the blank one does")
	game.free()

	game = t.open("blank_one", 9)
	game.pass_round.people = 5
	game.pass_round.start()
	var seen := {}
	var first := 0
	var each := [0, 0, 0, 0, 0]
	for number in count_of:
		seen[game.word] = true
		first += int(game.order[0] == game.blank)
		each[game.blank] += 1
		game._begin()
	t.check(seen.size() == count_of, "no word comes twice before all were used, %d" % seen.size())
	t.check(first > 5 and first < 35, "the blank one seldom begins, %d of %d" % [first, count_of])
	t.check(each.min() > 18, "anyone may be blank, %s" % [each])
	game.free()


## Three matches alike but for who is blank and which word it is: whoever does
## not hold the device sees and hears the same until all have pointed.
func _secret(t: RefCounted) -> void:
	var traces: Array = []
	for who in 3:
		var one := new_bot()
		one.stop = "Turn it over"
		one.match_of(t, "blank_one", 5, 11, Callable(), func(game: Node) -> void:
			if game.phase == Blank.Phase.LOOK and game.pass_round.covering:
				game.blank = who * 2
				game.word = ["Cat", "Hide and seek", "Sun"][who]).free()
		traces.append(one.trace)
	for other in [1, 2]:
		var gap := Watch.same(traces[0], traces[other], "Turn it over")
		t.check(gap == "", "nothing gives the blank one away: %s" % gap)


func _wait(t: RefCounted, game: Node, seconds: float) -> void:
	for frame in int(seconds / t.DT):
		game.advance(t.DT)


func pose(game: Node) -> void:
	var white := Color.WHITE
	Doodle.show(game, [
		[[Vector2(10, 24), Vector2(38, 24), Vector2(38, 66), Vector2(10, 66), Vector2(10, 24), Vector2(38, 24)], white, 4],
		[[Vector2(62, 24), Vector2(90, 24), Vector2(90, 66), Vector2(62, 66), Vector2(62, 24), Vector2(90, 24)], white, 4],
		[[Vector2(17, 38), Vector2(31, 38)], white, 4],
		[[Vector2(17, 47), Vector2(27, 47)], white, 4],
		[[Vector2(69, 38), Vector2(83, 38)], white, 4],
		[[Vector2(69, 47), Vector2(79, 47)], white, 4],
		[[Vector2(34, 34), Vector2(66, 34), Vector2(66, 82), Vector2(34, 82), Vector2(34, 34), Vector2(66, 34)], Color.BLACK, 12],
		[[Vector2(34, 34), Vector2(66, 34), Vector2(66, 82), Vector2(34, 82), Vector2(34, 34), Vector2(66, 34)], Doodle.Ui.ACCENT, 5],
	])
