extends RefCounted

const Carrom := preload("res://games/carrom/carrom.gd")
const Discs := preload("res://shared/discs.gd")
const Save := preload("res://shared/save.gd")

var shake := 0.022  # how far off the aim is, in radians
var blind := false  # shoots anywhere
var _noise := RandomNumberGenerator.new()
var _wait := 0
var _shot := []


func step(game: Node) -> void:
	if game.can_strike():
		_wait += 1
		if _wait == 6:
			_shot = _choose(game)
			game.slide(_shot[0])
		elif _wait > 6:
			game.pull = _shot[1]
			game._changed = true
		if _wait >= 40:
			_wait = 0
			game.strike(_shot[1])
	else:
		_wait = 0
	game.advance(1.0 / 60)


func _choose(game: Node) -> Array:
	var all: Array = [] if blind else game.ideas(game.turn)
	var best: Array = all[0] if not all.is_empty() else [5.0, Vector2(0, -1 if game.turn == 0 else 1).rotated(_noise.randf_range(-0.6, 0.6)) * 0.9]
	return [best[0], best[1].rotated(_noise.randfn() * shake) * _noise.randf_range(0.9, 1.1)]


## The pack just broken, with a shot lined up.
func pose(game: Node) -> void:
	game.duel.two = true
	game.breaker = 1
	game.restart()
	game.duel.hide_switch()
	game.slide(4.4)
	game.strike(Vector2(0.06, -0.8))
	while game.phase == Carrom.Phase.ROLL:
		game.advance(1.0 / 60)
	game.turn = 0
	game._begin_turn()
	var all: Array = game.ideas(0)
	if not all.is_empty():
		game.slide(all[0][0])
		game.pull = all[0][1]


## Plays a match quickly; who won: 1 below, -1 above, 0 a tie.
func whole(t: RefCounted, number: int, mode := "") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	if mode != "":  # such as "0.03/5": the hand and the rival
		shake = float(mode.get_slice("/", 0))
		Save.submit("carrom", int(mode.get_slice("/", 1)) - 1)
	var game: Node = t.open("carrom", number)
	_noise.seed = number
	var result := _match(game)
	game.free()
	return result


func _match(game: Node) -> Dictionary:
	var frames := 0
	var strikes := 0
	while game.phase != Carrom.Phase.OVER and frames < 60000:
		if game.can_strike():
			var shot := _choose(game)
			game.slide(shot[0])
			game.strike(shot[1])
			strikes += 1
			frames += 210  # a person looks and aims
		game.advance(1.0 / 60)
		frames += 1
	return {"ended": game.phase == Carrom.Phase.OVER, "seconds": frames / 60.0, "strikes": strikes,
		"share": [float(game.duel.points[0] > game.duel.points[1]), float(game.duel.points[0] == game.duel.points[1]), strikes, game.turns[0]],
		"won": signi(game.duel.points[0] - game.duel.points[1]), "turns": game.turns[0]}


func run(t: RefCounted) -> void:
	_check_discs(t)
	_check_rules(t)
	var won := 0
	for number in 2:
		var result := whole(t, number + 1)
		t.check(result.ended and result.turns <= Carrom.TURNS, "a match ends in time")
		won += result.won
	t.check(won > -2, "a steady hand is not hopeless against the first rival")
	blind = true
	t.check(whole(t, 5).won < 0, "shooting anywhere loses")


func _check_discs(t: RefCounted) -> void:
	var ends := []
	for go in 2:
		var game: Node = t.open("carrom", 1 + go)
		game.strike(Vector2(0.03, -1.0))
		var board: Discs = game.discs
		var steps := 0
		while board.step() and steps < 3000:
			steps += 1
		ends.append(board.at)
		t.check(steps < 1200, "everything comes to rest")
		var apart := true
		var inside := true
		for i in board.at.size():
			if board.in_play(i):
				inside = inside and Rect2(0, 0, 10, 10).has_point(board.at[i])
				for j in i:
					apart = apart and board.at[i].distance_to(board.at[j]) > (board.radius[i] + board.radius[j]) * 0.9
		t.check(apart, "no piece ends on top of another")
		t.check(inside, "no piece leaves the board")
		game.free()
	t.check(ends[0] == ends[1], "the same shot always ends the same")


## Puts just these pieces on the board, then one at a pocket's edge is knocked in.
func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("carrom", 3)
	_only(game, {1: Vector2(9, 1), 2: Vector2(3, 5), 10: Vector2(5, 3), 11: Vector2(6, 3), 19: Vector2(5, 5)})
	_drop(game, [1])
	t.check(game.turn == 0 and game.score(0) == 8, "your own piece scores and you go again")
	_drop(game, [10])
	t.check(game.turn == 1 and game.score(1) == 8, "their piece counts for them and ends your turn")
	game.duel.two = true
	_only(game, {1: Vector2(9, 1), 2: Vector2(3, 5), 10: Vector2(5, 3), 11: Vector2(6, 3), 19: Vector2(5, 5)})
	_drop(game, [19])
	t.check(game.turn == 0 and game.due and game.queen == -1, "the queen has to be covered")
	_drop(game, [])
	t.check(game.turn == 1 and game.discs.in_play(19) and not game.due, "not covered, she comes back")
	game.turn = 0
	_drop(game, [19])
	_drop(game, [1])
	t.check(game.queen == 0 and game.score(0) == 11 and game.turn == 0, "covered, she counts three")
	_drop(game, [0, 2])
	t.check(game.turn == 1 and game.left(0) == 2, "a foul gives back what fell and one more")
	t.check(not game.discs.in_play(19), "a covered queen stays won")

	_only(game, {1: Vector2(9, 1), 10: Vector2(5, 3), 19: Vector2(5, 5)})
	_drop(game, [1])
	t.check(game.left(0) == 1 and game.phase != Carrom.Phase.OVER, "the last piece waits for the queen")
	_only(game, {1: Vector2(9, 1), 10: Vector2(5, 3), 11: Vector2(6, 3), 19: Vector2(5, 5)})
	_drop(game, [19, 1])
	t.check(game.phase == Carrom.Phase.OVER and game.duel.points == [12, 7], "first to clear wins, and the queen counts three")

	game.restart()
	_drop(game, [0])
	t.check(game.debt.max() == 1 or game.debt.min() == 0, "a foul with nothing won is owed")
	var side: int = 1 - game.turn
	t.check(game.debt[side] == 1, "the debt is kept")
	game.turn = side
	_drop(game, [game.pieces(side)[0]])
	t.check(game.left(side) == 9 and game.debt[side] == 0, "and paid with the next piece")
	game.free()


func _only(game: Node, spots: Dictionary) -> void:
	game.restart()
	game.breaker = 0
	game.turn = 0
	for disc in range(1, 20):
		if spots.has(disc):
			game.discs.place(disc, spots[disc])
		else:
			game.discs.take(disc)
	game._begin_turn()


## Ends a shot in which these fell.
func _drop(game: Node, fallen: Array) -> void:
	game.discs.clear()
	for disc: int in fallen:
		game.discs.take(disc)
		game.discs.dropped.append(disc)
	game._settle()
