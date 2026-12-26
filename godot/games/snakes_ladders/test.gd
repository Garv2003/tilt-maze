extends RefCounted

const Race := preload("res://shared/board_race.gd")
const Snakes := preload("res://games/snakes_ladders/snakes_ladders.gd")

var people := 1
var frame := 1.0 / 60
var pace := 0.25  # seconds a step in whole matches
var _wait := 0


func step(game: Node) -> void:
	if game.seats.waiting:
		for who in 4:
			game.seats.human[who] = who < people
		game.seats.start()
	_wait += 1
	if _wait * frame > 0.5 and game.seats.human[game.seat] and game.phase == Race.Phase.THROW:
		_wait = 0
		game.throw()
	game.advance(frame)


func pose(game: Node) -> void:
	game.seats.human.fill(true)
	game.seats.start()
	game.square.assign([53, 77, 36, 14])
	game.seat = 0
	game.roll = 5
	game._changed = true


func _match(t: RefCounted, game: Node, number: int) -> Array:
	game.rng.seed = number
	game.restart()
	game.hud._close_panel(true)
	var bot: RefCounted = get_script().new()
	bot.people = people
	bot.frame = pace
	var seconds := 0.0
	while not game.hud.is_open() and seconds < 2000.0:
		bot.step(game)
		seconds += pace
	t.check(game.winner >= 0 and game.square[game.winner] == 100, "match %d ends on 100" % number)
	return [game.winner, seconds, game.throws]


func run(t: RefCounted) -> void:
	var ends := Snakes.LADDERS.keys() + Snakes.LADDERS.values() + Snakes.SNAKES.keys() + Snakes.SNAKES.values()
	for number in ends:
		t.check(ends.count(number) == 1, "one end only on square %d" % number)
		t.check(number > 1 and number < 100, "the first and last squares are free")
	for foot in Snakes.LADDERS:
		t.check(Snakes.LADDERS[foot] > foot, "ladders go up")
	for head in Snakes.SNAKES:
		t.check(Snakes.SNAKES[head] < head, "snakes go down")
	for number in range(1, 100):
		t.check(Snakes.middle(number).distance_to(Snakes.middle(number + 1)) == 1.0, "squares follow each other")

	var game: Node = t.open("snakes_ladders", 1)
	game.seats.start()
	game.square[0] = 97
	t.check(game.moves(0, 4).is_empty() and game.moves(0, 3) == [0], "100 needs the exact number")
	game.square[0] = 1
	game.move(0, 0, 2)
	t.check(game.square[0] == Snakes.LADDERS[3], "a ladder takes you up")
	game.square[0] = 94
	game.move(0, 0, 1)
	t.check(game.square[0] == Snakes.SNAKES[95], "a snake takes you down")
	for count in [1, 4]:
		people = count
		var time := 0.0
		for number in 8:
			time += _match(t, game, number)[1] / 8.0
		t.check(time < 400.0, "a match is short, %.0f s" % time)
	game.free()
