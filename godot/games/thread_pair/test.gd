extends RefCounted

const Game := preload("res://games/thread_pair/thread_pair.gd")
const Save := preload("res://shared/save.gd")

var shake := 0.03  # how far off the finger is, in radians
var blind := false
var hurry := false
var _noise := RandomNumberGenerator.new()
var _wait := 0
var _shot: Array = []


func step(game: Node) -> void:
	if game.can_flick():
		_wait += 1
		if _wait == 5:
			_shot = _choose(game)
		if _wait >= 5:
			game.chosen = _shot[0]
			game.pull = _shot[1]
			game._changed = true
		if _wait >= (5 if hurry else 60):
			_wait = 0
			game.flick(_shot[0], _shot[1])
	game.advance(1.0 / 60)


func _choose(game: Node) -> Array:
	if blind:
		return [_noise.randi_range(0, 2), Vector2.from_angle(_noise.randf() * TAU) * 0.7]
	var best: Array = [0, Vector2(0, -0.5)]
	var most := -INF
	for option: Array in game.options():
		var worth: float = game.judge(option)
		if worth > most:
			most = worth
			best = option
	return [best[0], (best[1].rotated(_noise.randfn() * shake) * _noise.randf_range(0.85, 1.15)).limit_length(1.0)]


func pose(game: Node) -> void:
	game.duel.points.assign([2, 1])
	game.duel.hide_switch()
	game.hud.score("2 - 1")
	game.discs.place(0, Vector2(5.4, 10.6))
	game.discs.place(1, Vector2(3.0, 6.6))
	game.discs.place(2, Vector2(6.6, 4.8))
	game.chosen = 0
	game.pull = Vector2(-0.12, -0.72)


## mode "0.05/1": the hand and the rival.
func whole(t: RefCounted, number: int, mode := "0.03/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("thread_pair", number * 7919)
	game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	shake = float(mode.get_slice("/", 0))
	_noise.seed = number
	hurry = true
	var time := 0.0
	var watched := 0.0
	var longest := 0.0
	while game.phase != Game.Phase.OVER and time < 900.0:
		if game.can_flick() and _wait == 4:
			time += 2.5  # a person looks and aims
		step(game)
		time += 1.0 / 60
		watched = watched + 1.0 / 60 if game.turn == 1 and game.phase != Game.Phase.REST else 0.0
		longest = maxf(longest, watched)
	var points: Array = game.duel.points
	var result := {"ended": game.phase == Game.Phase.OVER, "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(points[0]), float(points[1]), longest]}
	game.free()
	return result


func run(t: RefCounted) -> void:
	_check_rules(t)
	var won := 0
	for number in 3:
		var result := whole(t, number + 1, "0.06/1")
		t.check(result.ended, "a match ends")
		won += int(result.won)
	t.check(won >= 2, "a shaky hand beats the first rival, %d of 3" % won)
	blind = true
	t.check(not whole(t, 1, "0/3").won, "flicking anywhere loses")


func _flick(t: RefCounted, game: Node, coin: int, shot: Vector2) -> void:
	game.flick(coin, shot)
	for i in 600:
		if game.phase == Game.Phase.ROLL:
			game.advance(t.DT)


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("thread_pair", 1)
	game.duel.two = true
	game.restart()
	game._begin_turn(0)
	game._lay_out(0)
	_flick(t, game, 0, Vector2(0, -0.6))
	t.check(game.turn == 0 and game.flicks == 1, "between the two, and you go again")
	game._lay_out(0)
	_flick(t, game, 1, Vector2(0, -0.4))
	t.check(game.turn == 1 and game.flicks == 0, "not between them, and the turn passes")
	game._begin_turn(0)
	game._lay_out(0)
	_flick(t, game, 0, Vector2(-1.3, -2.0).normalized() * 0.6)
	t.check(game.turn == 1, "touching a coin passes the turn")

	game._begin_turn(0)
	game.discs.place(0, Vector2(5, 6))
	game.discs.place(1, Vector2(3.4, 4))
	game.discs.place(2, Vector2(6.6, 4))
	_flick(t, game, 0, Vector2(0, -1))
	t.check(game.duel.points == [1, 0], "through the pair and in is a goal")
	for i in 90:
		game.advance(t.DT)
	t.check(game.turn == 1 and game.discs.at[0].y < 5.0, "whoever let it in starts, from their side")
	game._begin_turn(0)
	game.discs.place(0, Vector2(5, 3))
	game.discs.place(1, Vector2(2, 9))
	game.discs.place(2, Vector2(8, 9))
	_flick(t, game, 0, Vector2(0, -1))
	t.check(game.duel.points == [1, 0] and game.turn == 1, "straight in without the pair does not count")
	game.discs.place(0, Vector2(5, 5))
	game.discs.place(1, Vector2(6, 5))
	game.discs.place(2, Vector2(5.5, 6))
	game._begin_turn(0)
	t.check(game.widest() > Game.TIGHT, "coins in a heap are spread out")
	game.flicks = Game.FLICKS - 1
	_flick(t, game, 0, Vector2(0, -0.5))
	t.check(game.turn == 1, "a turn has a last flick")
	game.free()
