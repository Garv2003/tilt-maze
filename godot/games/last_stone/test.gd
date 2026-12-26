extends RefCounted

const Game := preload("res://games/last_stone/last_stone.gd")
const Save := preload("res://shared/save.gd")

var shake := 0.035  # of angle and power
var blind := false
var hurry := false
var _noise := RandomNumberGenerator.new()
var _wait := 0
var _shot := Vector2.ZERO


func step(game: Node) -> void:
	if game.can_throw():
		_wait += 1
		if _wait == 5:
			_shot = _choose(game)
		if _wait >= 5:
			game.shot = _shot
		if _wait >= (5 if hurry else 60):
			_wait = 0
			game.throw(_shot)
	elif game.can_rub() and game.turn == 0:
		# Too short? Rub.
		var at: Vector2 = game.discs.at[-1]
		var speed: float = game.discs.velocity[-1].length()
		if at.y - speed * speed / (2.0 * Game.ICE) > Game.MIDDLE.y + 0.2:
			game.rub = 0.8
	game.advance(1.0 / 60)


func _choose(game: Node) -> Vector2:
	if blind:
		return Vector2(_noise.randf_range(-0.4, 0.4), _noise.randf_range(0.4, 1.0))
	var best := Vector2(0, 0.7)
	var most := -INF
	for aim: Vector2 in game.ideas():
		var value: float = game.foresee(aim)
		if value > most:
			most = value
			best = aim
	return best + Vector2(_noise.randfn(), _noise.randfn()) * shake


func pose(game: Node) -> void:
	for spot in [[1, Vector2(2.6, 3.0)], [0, Vector2(1.9, 3.9)], [1, Vector2(3.4, 4.6)], [0, Vector2(2.5, 6.4)], [1, Vector2(1.2, 2.6)]]:
		game.discs.place(game.discs.at.size() - 1, spot[1])
		game.sides[-1] = spot[0]
		game.discs.add(Game.START, Game.STONE)
		game.sides.append(0)
	game.turn = 0
	game.phase = Game.Phase.AIM
	game.duel.hide_switch()
	game._count_left()
	game.shot = Vector2(0.17, 0.71)


## mode "0.035/1": the hand and the rival.
func whole(t: RefCounted, number: int, mode := "0.035/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("last_stone", number * 7919)
	game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	shake = float(mode.get_slice("/", 0))
	_noise.seed = number
	hurry = true
	var time := 0.0
	var watched := 0.0
	while game.phase != Game.Phase.OVER and time < 900.0:
		if game.can_throw() and _wait == 4:
			time += 3.0  # a person looks and aims
		step(game)
		time += 1.0 / 60
		watched += 1.0 / 60 if game.turn == 1 and game.phase != Game.Phase.REST else 0.0
	var result := {"ended": game.phase == Game.Phase.OVER, "seconds": time, "won": game.score[0] > game.score[1],
		"share": [float(game.score[0] > game.score[1]), float(game.score[0]), float(game.score[1]), watched / (game.end * 4.0)]}
	game.free()
	return result


func run(t: RefCounted) -> void:
	_check_rules(t)
	var won := 0
	for number in 2:
		var result := whole(t, number + 1)
		t.check(result.ended, "a match ends")
		won += int(result.won)
	t.check(won >= 1, "a steady beginner is a match for the first rival, %d of 2" % won)
	blind = true
	t.check(not whole(t, 1, "0/6").won, "throwing anywhere loses")


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("last_stone", 1)
	game.duel.two = true
	game.restart()
	# A throw stops where the line shows.
	for spot: Vector2 in [Vector2(2.4, 3.2), Vector2(3.2, 4.0), Vector2(1.6, 6.0)]:
		var board: Object = game._start_trial(game.to_reach(spot))
		var bend: float = game._trial_bend
		while bend != INF:
			bend = Game.slide(board, bend)
		t.check(board.at[-1].distance_to(spot) < 0.35, "a stone stops where it should, %.2f off" % board.at[-1].distance_to(spot))
	# It goes round a guard.
	game.discs.place(0, Vector2(2.4, 6.0))
	game.discs.add(Game.START, Game.STONE)
	game.sides.append(1)
	var board: Object = game._start_trial(Vector2(0.24, 0.74))
	var bend: float = game._trial_bend
	while bend != INF:
		bend = Game.slide(board, bend)
	t.check(board.at[0] == Vector2(2.4, 6.0) and board.at[1].distance_to(Game.MIDDLE) < 1.2, "round the guard and into the rings")
	# Rubbing carries it farther.
	var ends: Array[float] = []
	for rubbing in [false, true]:
		game.restart()
		game.rng.seed = 5
		game.throw(Vector2(0, 0.55))
		while game.phase == Game.Phase.SLIDE:
			if rubbing:
				game.rub = 1.0
			game.advance(t.DT)
		ends.append(game.discs.at[0].y)
	t.check(ends[1] < ends[0] - 1.5, "rubbing carries a stone farther, %s" % [ends])

	game.sides.assign([0, 0, 1, 1])
	game.discs = game._board()
	for spot in [Vector2(2.4, 3.3), Vector2(2.4, 4.0), Vector2(2.4, 4.4), Vector2(2.4, 9)]:
		game.discs.add(spot, Game.STONE)
	t.check(game.counting(game.discs) == [0, 2], "two nearer than their best count")
	game.discs.place(2, Vector2(2.4, 3.2))
	t.check(game.counting(game.discs) == [1, 1], "only the nearest side counts")
	for i in 4:
		game.discs.place(i, Vector2(2.4, 6.0 + i))
	t.check(game.counting(game.discs)[1] == 0, "stones outside the rings do not")
	game.free()
