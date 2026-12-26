extends RefCounted

const Rules := preload("res://games/tic_tac_toe/rules.gd")
const Mind := preload("res://shared/mind.gd")

const PERSON := {"depth": 2, "nodes": 2000, "slip": 0.08, "spread": 1}

var _wait := 0
var _mind := Mind.new()


func step(game: Node) -> void:
	_wait += 1
	if _wait >= 45 and game.can_act() and not game.busy():
		_wait = 0
		_mind.begin(game.rules, game.pos, PERSON, game.rng)
		_mind.run(1000000)
		game.choose(_mind.choice())
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.select(3)
	for square in [4, 1, 0, 8, 6, 3]:
		game.commit(square)
	game.commit(2)
	game.settle()


func match_of(rules: Rules, levels: Array, number: int) -> PackedInt64Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var pos := rules.start(0, number % 2)
	while rules.turn(pos) >= 0:
		_mind.begin(rules, pos, levels[pos[0]], rng)
		_mind.run(10000000)
		pos = rules.play(pos, _mind.choice())
	return pos


func run(t: RefCounted) -> void:
	var rules := Rules.new()
	# Every end from a corner answered in the middle, against a plain count.
	var opened := rules.play(rules.play(rules.start(0, 0), 0), 4)
	var ends := [0, 0, 0]
	_all(rules, opened, ends)
	t.check(ends[0] + ends[1] + ends[2] == _plain([1, 0, 0, 0, 2, 0, 0, 0, 0], 1), "as many ways to play as counted by hand, %s" % [ends])

	rules.moving = true
	var pos := rules.start(0, 0)
	for move in [0, 1, 4, 5, 2, 8]:
		pos = rules.play(pos, move)
	t.check(rules.leaving(pos, 0) == 0 and not rules.moves(pos).has(0), "the oldest mark is still in the way")
	pos = rules.play(pos, 6)
	t.check(Rules.marks(pos, 0) == PackedInt64Array([4, 2, 6]) and pos[1] == 0, "then it goes, and three in a row wins")
	pos = rules.start(0, 0)
	for move in [0, 3, 1, 4, 8]:
		pos = rules.play(pos, move)
	pos = rules.play(rules.play(pos, 7), 2)
	t.check(pos[1] == -1, "a line with the mark that left does not count")

	for moving in [false, true]:
		rules.moving = moving
		var won := [0, 0, 0]
		for level in 3:
			for number in 10:
				won[level] += int(match_of(rules, [PERSON, rules.LEVELS[level]], number)[1] == 0)
		t.check(won[0] > won[2] and won[0] >= 5, "rivals get better, won %s of 10" % [won])

	var game: Node = t.play("tic_tac_toe", 3, 120.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("tic_tac_toe", 1)
	game.set_moving(true)
	game.select(3)
	for square in [0, 1, 0, 4]:
		game.choose(square)
	t.check(game.past.size() == 3, "a taken square cannot be taken")
	game.undo()
	t.check(game.past.size() == 2, "undo takes back one mark")
	game.free()


func _all(rules: Rules, pos: PackedInt64Array, ends: Array) -> void:
	if pos[1] >= 0:
		ends[pos[1]] += 1
		return
	for move in rules.moves(pos):
		_all(rules, rules.play(pos, move), ends)


## The same count without rules.gd.
func _plain(squares: Array, side: int) -> int:
	for line in Rules.LINES:
		if squares[line[0]] != 0 and squares[line[0]] == squares[line[1]] and squares[line[0]] == squares[line[2]]:
			return 1
	if not squares.has(0):
		return 1
	var total := 0
	for square in 9:
		if squares[square] == 0:
			squares[square] = side
			total += _plain(squares, 3 - side)
			squares[square] = 0
	return total
