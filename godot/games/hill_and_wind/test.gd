extends RefCounted

const Game := preload("res://games/hill_and_wind/hill_and_wind.gd")
const Save := preload("res://shared/save.gd")

var first := 0.16  # how wrong the first shot is
var learns := 0.62  # what is left of that after each miss
var hurry := false
var _noise := RandomNumberGenerator.new()
var _wait := 0
var _tries := 0
var _lives := 3
var _shot := Vector2.ZERO


## Guesses, and does better after every miss.
func step(game: Node) -> void:
	if game.can_shoot():
		_wait += 1
		if _wait == 5:
			if game.lives[1 - game.turn] != _lives:
				_lives = game.lives[1 - game.turn]
				_tries = 0
			var wrong := first * pow(learns, _tries)
			_tries += 1
			_shot = (game.best_shot(game.turn) * (1.0 + _noise.randfn() * wrong)).rotated(_noise.randfn() * wrong * 0.4).limit_length(1.0)
		if _wait >= 5:
			game._aim.pull = _shot
			game._changed = true
		if _wait >= (5 if hurry else 60):
			_wait = 0
			game._aim.pull = Vector2.ZERO
			game.shoot(_shot)
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.duel.hide_switch()
	game.lives = [2, 1] as Array[int]
	game.wind = 60.0
	game.shell = Vector2(300, game.ground(300.0))
	game.turn = 1
	game._explode()
	game._boom = 0.0
	game._hurt = -1
	game.turn = 0
	game.phase = Game.Phase.AIM
	game.hud.score("2 - 1")
	game._aim.pull = game.best_shot(0)


## mode "0.16/1": the first error and the rival.
func whole(t: RefCounted, number: int, mode := "0.16/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("hill_and_wind", number * 7919)
	game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	first = float(mode.get_slice("/", 0))
	_noise.seed = number
	_tries = 0
	_lives = 3
	hurry = true
	var time := 0.0
	var watched := 0.0
	while game.phase != Game.Phase.OVER and time < 900.0:
		if game.can_shoot() and _wait == 4:
			time += 4.0  # a person looks and aims
		step(game)
		time += 1.0 / 60
		watched += 1.0 / 60 if game.turn == 1 else 0.0
	var points: Array = game.duel.points
	var result := {"ended": game.phase == Game.Phase.OVER, "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(game.shots[0]), float(points[1]), watched / maxi(game.shots[1], 1)]}
	game.free()
	return result


func run(t: RefCounted) -> void:
	_check_rules(t)
	var won := 0
	for number in 6:
		var result := whole(t, number + 1, "0.16/1")
		t.check(result.ended, "a match ends")
		won += int(result.won)
	t.check(won >= 3, "a beginner beats the first rival, %d of 6" % won)
	learns = 1.0
	t.check(not whole(t, 2, "0.5/4").won, "never learning loses")


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("hill_and_wind", 1)
	var reached := 0
	for number in 25:
		game.rng.seed = number
		game.duel.rival = 1 + number % 20
		game.restart()
		game._new_wind()
		for side in 2:
			var end: Vector2 = game.foresee(side, game.best_shot(side))
			reached += int(end.distance_to(game.fort_at(1 - side)) < Game.NEAR)
	t.check(reached == 50, "every fort can be hit on every hill, %d of 50" % reached)

	game.duel.two = true
	game.restart()
	game.turn = 0
	game._begin_turn()
	var before: float = game.ground(332.0)
	for i in 3:
		game.turn = 0
		game.phase = Game.Phase.FLY
		game.shell = Vector2(332, game.ground(332.0))
		game._explode()
	t.check(game.ground(332.0) > before + 100.0, "the hill can be dug away")
	t.check(game.lives == [3, 3], "that hurts nobody")
	game.heights.fill(Game.LEVEL)
	game.wind = 0.0
	var plain: Vector2 = game.foresee(0, Vector2(0.3, -0.5))
	game.wind = 100.0
	t.check(game.foresee(0, Vector2(0.3, -0.5)).x > plain.x, "the wind carries a shell along")
	game.shell = game.fort_at(1)
	game.phase = Game.Phase.FLY
	game._explode()
	var where: float = game.forts[1]
	for i in 90:
		game.advance(t.DT)
	t.check(game.lives[1] == 2 and absf(game.forts[1] - where) > 40.0, "a fort that is hit moves")
	t.check(game.turn == 1 and game.can_shoot(), "then it is the other side's turn")
	game.free()
