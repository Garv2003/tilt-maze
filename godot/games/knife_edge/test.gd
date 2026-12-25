extends RefCounted

const Game := preload("res://games/knife_edge/knife_edge.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
## True waits for the gems, false turns in the middle of each corner.
var greedy := true

var _turn := -1
var _extra := 0.0


func step(game: Node) -> void:
	var gems: bool = greedy and person == null and game._here().gem
	var target: float = game.gem_at() + 0.05 if gems else 0.0
	var left: float = (target - game.past_corner()) / Game.speed_at(game.on)
	if person:
		if _turn != game.on:
			_turn = game.on
			# A slip is a turn far too late.
			_extra = 0.6 if person.slips() else 0.0
		if person.press_in(left + _extra):
			game.tap()
	elif left <= 0.0:
		game.tap()
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var safe: Array[int] = []
	var bold: Array[int] = []
	for number in 20:
		greedy = number % 2 == 1
		var game: Node = t.open("knife_edge", number)
		for frame in 60 * (70 if number < 2 else 25):
			step(game)
		t.check(not game.over, "run %d greedy %s ended at turn %d" % [number, greedy, game.on])
		if number >= 2:
			(bold if greedy else safe).append(game.score)
		game.free()
	t.check(bold.min() > safe.max() * 2, "gems pay: %s against %s" % [bold, safe])

	var idle: Node = t.open("knife_edge", 1)
	for frame in 60 * 5:
		idle.advance(t.DT)
	t.check(idle.over and idle.score == 0 and idle.on == 1, "the ring saves once, then never turning loses")
	idle.restart()
	for frame in 60 * 10:
		if frame % 6 == 0:
			idle.tap()
		idle.advance(t.DT)
	t.check(idle.over, "tapping all the time loses")

	for late in [[-0.09, true], [0.09, true], [-0.13, false], [0.13, false]]:
		idle.restart()
		idle.safe = false
		var edge: float = idle.rim() * signf(late[0]) + late[0] * Game.speed_at(0)
		idle.ball = Game._end_of(idle.segments[0]) + Vector2(edge - 0.001, 0)
		idle.advance(0.00001)
		idle.tap()
		t.check((idle.on == 1) == late[1], "a tap %s s off counts: %s" % late)
	idle.free()
