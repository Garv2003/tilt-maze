extends RefCounted

const Game := preload("res://games/over_net/over_net.gd")
const Save := preload("res://shared/save.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var _noise := RandomNumberGenerator.new()
var _off := 0.0
var _bold := false
var _seen := -1
var _goals: Array[float] = []


func step(game: Node) -> void:
	game.advance(1.0 / 60, _move(game))


func _move(game: Node) -> Vector2:
	var now: int = game._rally * 2 + game.side
	if now != _seen:
		_seen = now
		_off = _noise.randfn() * (person.limits.shake * 170.0 if person else 6.0)
		if person and person.slips():
			_off += 110.0
		_bold = _noise.randf() < 0.3
	var move: Vector2 = game.think(0, game.ball, game.way, _off, _bold)
	if person:
		# The finger goes to the place the eyes chose a moment ago.
		_goals.append(move.x)
		if _goals.size() > int(person.limits.track * 60.0):
			_goals.pop_front()
		move.x = _goals[0]
	return Vector2(game.run_to(0, move.x), move.y)


func pose(game: Node) -> void:
	game.duel.points.assign([4, 3])
	game.duel.hide_switch()
	game.hud.score("4 - 3")
	game.hang = 0.0
	game.men[0] = Vector2(222, 700)
	game.men[1] = Vector2(480, Game.FLOOR - Game.MAN)
	game.ball = Vector2(272, 600)
	game.way = Vector2(300, 60)
	game.touches = 2


## mode "10/1": an age (0 for the plain bot) against a rival.
func whole(t: RefCounted, number: int, mode := "0/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("over_net", number * 7919)
	game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	var bot: RefCounted = get_script().new()
	bot._noise.seed = number
	if not mode.begins_with("0"):
		bot.person = load("res://tests/person.gd").new(mode.get_slice("/", 0), number)
	var time := 0.0
	var hits := 0
	var rallies := 0
	while not game.over and time < 500.0:
		var before: float = game.rest
		bot.step(game)
		if before <= 0.0 and game.rest > 0.0:
			rallies += 1
			hits += game._rally
		time += 1.0 / 60
	var points: Array = game.duel.points
	var result := {"ended": game.over, "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(points[0]), float(points[1]), float(hits) / maxi(rallies, 1)]}
	game.free()
	return result


func run(t: RefCounted) -> void:
	var won := 0
	for number in 4:
		var result := whole(t, number + 1, "10/1")
		t.check(result.ended, "a match ends")
		won += int(result.won)
	t.check(won >= 2, "a child beats the first rival, %d of 4" % won)
	var game: Node = t.open("over_net", 4)
	game.duel.rival = 9
	game.restart()
	for frame in 60 * 120:
		game.advance(t.DT, Vector2.ZERO)
	t.check(game.duel.points[1] > game.duel.points[0], "standing still loses, %s" % [game.duel.points])

	game.duel.two = true
	game.restart()
	var fine := true
	var stuck := 0
	var worst := 0
	for frame in 60 * 30:
		if game.over:
			game.restart()
		var moves := [Vector2.ZERO, Vector2.ZERO]
		for who in 2:
			moves[who] = game.think(who, game.ball, game.way, _noise.randf_range(-90, 90), true)
			moves[who].x = game.run_to(who, moves[who].x)
		game.advance(t.DT, moves[0], moves[1])
		fine = fine and Rect2(0, -2000, Game.FIELD.x, 4000).has_point(game.ball)
		fine = fine and game.men[0].x < Game.NET and game.men[1].x > Game.NET
		stuck = stuck + 1 if absf(game.ball.x - Game.NET) < 20.0 else 0
		worst = maxi(worst, stuck)
	t.check(fine, "ball and players stay where they should")
	t.check(worst < 180, "the ball never rests on the net")

	game.restart()
	game.hang = 0.0
	for i in 4:
		game.ball = game.men[0] + Vector2(-20, -80)
		game.way = Vector2.ZERO
		game._since = 1.0
		game._fly(0.001)
		t.check(game.duel.points == ([0, 1] if i == 3 else [0, 0]), "touch %d" % (i + 1))
	game.restart()
	game.hang = 0.0
	game.men[1].x = 600.0
	game.ball = Vector2(420, Game.FLOOR - Game.BALL - 1.0)
	game.way = Vector2(0, 200)
	game.advance(t.DT, Vector2.ZERO)
	t.check(game.duel.points == [1, 0], "down on their side is your point")
	game.free()
