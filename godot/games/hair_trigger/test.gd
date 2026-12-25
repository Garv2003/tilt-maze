extends RefCounted

const HairTrigger := preload("res://games/hair_trigger/hair_trigger.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var _was := HairTrigger.NOTHING
var _press_at := INF
var _noise := RandomNumberGenerator.new()


## Presses a little after the star, and a person now and then at the wrong shape.
func step(game: Node) -> void:
	if game.rest > 0.0 or game.shown != _was:
		_was = game.shown
		_press_at = INF
		if game.rest <= 0.0 and game.shown == HairTrigger.STAR:
			_press_at = 0.3
			if person:
				_press_at = maxf(0.2, person.limits.track * 1.7 + 0.05 + _noise.randfn() * person.limits.timing * 1.5)
				if person.slips():
					_press_at += 0.3
		elif person and game.rest <= 0.0 and game.shown != HairTrigger.NOTHING and person.slips():
			_press_at = 0.4
	game.advance(1.0 / 60)
	if game.rest <= 0.0 and game.shown == _was and game.since >= _press_at:
		_press_at = INF
		game.press(0)


func run(t: RefCounted) -> void:
	var won := 0
	for number in 12:
		var game: Node = t.open("hair_trigger", number)
		game.duel.rival = 1
		var bot: RefCounted = get_script().new()
		for frame in 60 * 200:
			if game.over:
				break
			bot.step(game)
		t.check(game.over, "match %d ends" % number)
		won += int(game.duel.points[0] == 5)
		game.free()
	t.check(won >= 11, "a quick player beats the first rival, %d of 12" % won)

	var game: Node = t.open("hair_trigger", 2)
	game.duel.rival = 3
	game.restart()
	for frame in 60 * 60:
		if frame % 20 == 0:
			game.press(0)
		game.advance(t.DT)
	t.check(game.over and game.duel.points[1] == 5, "pressing all the time loses")
	t.check(game.duel.rival == 2, "losing brings an easier rival")

	game.duel.rival = 1
	game.restart()
	game.press(0)
	t.check(game.duel.points == [0, 0], "a new player's first false start is free")
	game.press(0)
	t.check(game.duel.points == [0, 1], "the second is not")

	# Two people: each side can win, lose by a false start, or both wait.
	game.duel.two = true
	game.restart()
	game._show(HairTrigger.STAR)
	game.advance(t.DT)
	game.press(1)
	game.press(0)
	t.check(game.duel.points == [0, 1], "only the first press counts")
	while game.rest > 0.0:
		game.advance(t.DT)
	game._show(HairTrigger.CROSS)
	game.press(1)
	t.check(game.duel.points == [1, 1], "hitting the wrong shape gives the point away")
	for frame in 60 * 60:
		game.advance(t.DT)
	t.check(game.duel.points == [1, 1] and not game.over, "nobody pressing scores nothing")

	# The star always comes, and never at a fixed moment.
	var waits := {}
	for round_number in 40:
		game._deal()
		t.check(game.plan[-1] == HairTrigger.STAR and game.plan.count(HairTrigger.STAR) == 1, "one star, at the end")
		waits[game.plan.size()] = true
	t.check(waits.size() >= 3, "the number of shapes varies")
	game.free()
