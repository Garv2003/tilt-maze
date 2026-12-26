extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const Watch := preload("res://tests/watch.gd")
const Plank := preload("res://games/loose_plank/loose_plank.gd")

var bot := new_bot()


## Picks anyone and agrees two times in three. A spoiler cracks a plank as often as
## `spite`; a sly one leads with a friend, and cracks only when one is there.
static func new_bot(spite := 0.8, sly := true) -> Watch:
	var made := Watch.new()
	made.think = func(game: Node) -> float:
		match game.phase:
			Plank.Phase.PICK: return 6.0 if game.crew.is_empty() else 1.5
			Plank.Phase.AGREE: return 25.0
			_: return 3.0
	made.act = func(game: Node) -> void:
		var pass_: Control = game.pass_round
		if pass_.choices.is_empty():
			return
		var what := 0
		var luck := made.rng.randf()
		if game.phase == Plank.Phase.PICK:
			what = made.rng.randi_range(0, pass_.people - 1)
			var friends: Array = game.spoilers.filter(func(one: int) -> bool: return one not in game.crew)
			if game.crew.is_empty():
				what = game.leader
			elif sly and game.crew.size() == 1 and game.leader in game.spoilers:
				what = friends[0]
			if what in game.crew:
				return
		elif game.phase == Plank.Phase.AGREE and pass_.choices.size() == 3:
			what = 0 if luck < 0.67 else 1
		elif game.phase == Plank.Phase.LAY:
			var friends: Array = game.crew.filter(func(one: int) -> bool: return one in game.spoilers)
			var often: float = 0.1 if sly and friends.size() < 2 else spite
			var want := "Cracked plank" if luck < often and pass_.player in game.spoilers else "Good plank"
			for i in 2:
				if pass_.choices[i][0] == want:
					what = i
		pass_.pick(what)
	return made


func step(game: Node) -> void:
	bot.step(game, 1.0 / 60, ["spoiler", "builder"] if game.phase == Plank.Phase.LAY else [])
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	for count in [5, 7, 10]:
		var one := new_bot()
		var game: Node = one.match_of(t, "loose_plank", count, count)
		print("  loose_plank: %2d people %3.0f s, %d hand-overs, %d bridges" % [count, one.time, one.covers, game.past.size()])
		t.check(maxi(game.fallen(), game.past.size() - game.fallen()) == Plank.GOAL, "three of a kind end it")
		game.free()

	# Other spoilers, who lay the same good planks: nobody can tell.
	var traces: Array = []
	for shift in 2:
		var one := new_bot(0.0, false)
		one.match_of(t, "loose_plank", 6, 21, Callable(), func(game: Node) -> void:
			if game.phase == Plank.Phase.ROLE and game.pass_round.covering:
				game.spoilers.assign([[0, 1], [3, 5]][shift])).free()
		traces.append(one.trace)
	var gap := Watch.same(traces[0], traces[1], "The spoilers|")
	t.check(gap == "", "nothing gives a spoiler away: %s" % gap)
	# The same spoilers, cracking or not: only the walk tells.
	traces.clear()
	for spite in [0.0, 1.0]:
		var one := new_bot(spite, false)
		one.stop = "Will it hold?"
		one.match_of(t, "loose_plank", 6, 21).free()
		traces.append(one.trace)
	gap = Watch.same(traces[0], traces[1], "Will it hold?")
	t.check(gap == "", "nor a cracked plank before the walk: %s" % gap)

	for count in range(5, 11):
		var game: Node = t.open("loose_plank", count)
		var pass_: Control = game.pass_round
		pass_.people = count
		pass_.start()
		t.check(game.spoilers.size() * 2 < count and game.spoilers.size() >= 2, "%d spoilers among %d" % [game.spoilers.size(), count])
		for who in count:
			pass_._open()
			t.check(("spoiler" in pass_._big.text) == (who in game.spoilers), "each learns their own side")
			game._seen()
		for need: int in Plank.CREWS[count]:
			t.check(need >= 3 and need < count, "a crew of %d of %d" % [need, count])
		game.free()

	var game: Node = t.open("loose_plank", 2)
	var pass_: Control = game.pass_round
	pass_.people = 5
	pass_.start()
	game.spoilers.assign([1, 4])
	game._lead()
	var led: int = game.leader
	game.toggle(0)
	game.toggle(0)
	t.check(game.crew.is_empty(), "a second tap takes somebody off")
	_crew(game, [0, 1, 4])
	game._refuse()
	t.check(game.leader == (led + 1) % 5 and game.phase == Plank.Phase.PICK, "no: the next one leads")
	_crew(game, [0, 1, 4])
	game._refuse()
	_crew(game, [0, 1, 4])
	t.check(pass_.choices.size() == 2, "the third is not voted on")
	_bridge(t, game, [true, false, true])
	t.check(game.fallen() == 0 and game.past[0][1] == 1, "one cracked plank holds but shows")
	game._lead()
	_crew(game, [0, 1, 4])
	_bridge(t, game, [true, false, false])
	t.check(game.fallen() == 1, "two bring it down")
	# A builder's two buttons are the same, whatever is pressed.
	game._lead()
	_crew(game, [0, 1, 4])
	game._build()
	var first := 0
	for number in 200:
		pass_.player = 0
		game._opened()
		t.check(pass_.choices[0][0] == pass_.choices[1][0], "a builder has two good planks")
		pass_.player = 1
		game._opened()
		first += int(pass_.choices[0][0] == "Good plank")
	t.check(absi(first - 100) < 35, "the good plank has no fixed place, %d of 200 left" % first)
	pass_.choices[0][1].call()
	game.free()


func _crew(game: Node, who: Array) -> void:
	for one in who:
		game.toggle(one)


func _bridge(t: RefCounted, game: Node, planks: Array) -> void:
	game._build()
	for good in planks:
		game.pass_round._open()
		game.lay(good)
	game._walk()
	for frame in 60 * 8:
		game.advance(t.DT)
	t.check(game.phase == Plank.Phase.BUILT, "the walk ends")


func pose(game: Node) -> void:
	var white := Color.WHITE
	Doodle.show(game, [
		[[Vector2(8, 60), Vector2(8, 88)], white, 14],
		[[Vector2(92, 60), Vector2(92, 88)], white, 14],
		[[Vector2(21, 56), Vector2(34, 56)], white, 6],
		[[Vector2(42, 56), Vector2(55, 56)], white, 6],
		[[Vector2(65, 66), Vector2(72, 74)], white, 6],
		[[Vector2(74, 67), Vector2(80, 58)], white, 6],
		[[Vector2(43, 39), Vector2(54, 39)], Doodle.Ui.ACCENT, 15],
		[[Vector2(46, 38)], Color.BLACK, 3],
		[[Vector2(52, 38)], Color.BLACK, 3],
		[[Vector2(20, 88), Vector2(30, 84), Vector2(40, 88), Vector2(50, 84), Vector2(60, 88), Vector2(70, 84), Vector2(80, 88)], white, 3],
	])
