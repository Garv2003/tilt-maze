extends RefCounted

const Rules := preload("res://games/kingmaker/rules.gd")
const Mind := preload("res://shared/mind.gd")

var _wait := 0
var _mind := Mind.new()


func step(game: Node) -> void:
	_wait += 1
	if _wait >= 45 and game.can_act() and not game.busy():
		_wait = 0
		_mind.begin(game.rules, game.pos, {"depth": 5, "nodes": 1500, "slip": 0.0, "spread": 0}, game.rng)
		_mind.run(1000000)
		game.pressed(_mind.choice() / 64)
		game.choose(_mind.choice() % 64)
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	_counts(t)
	_rules(t)
	_matches(t)
	_table(t)


## Lines of play of this length. A whole run of jumps counts as one move.
func _lines(rules: Rules, pos: PackedInt64Array, depth: int) -> int:
	if depth == 0:
		return 1
	var total := 0
	if rules.turn(pos) < 0:
		return 0
	for move in rules.moves(pos):
		var next := rules.play(pos, move)
		total += _lines(rules, next, depth if next[4] >= 0 else depth - 1)
	return total


func _counts(t: RefCounted) -> void:
	var rules := Rules.new()
	var pos := rules.start(2, 0)
	# The published numbers for English draughts.
	for pair in [[1, 7], [2, 49], [3, 302], [4, 1469], [5, 7361]]:
		var found := _lines(rules, pos, pair[0])
		t.check(found == pair[1], "%d lines of %d moves, found %d" % [pair[1], pair[0], found])
	pos = rules.start(2, 1)
	t.check(_lines(rules, pos, 4) == 1469, "the same for the other side")
	pos = rules.start(0, 0)
	t.check(Rules.count(pos[0]) == 6 and Rules.count(pos[1]) == 6 and rules.moves(pos).size() == 5, "the small board")


## A position on the 8x8 board from lists of [x, y] places.
func _place(a: Array, b: Array, kings: Array, side: int) -> PackedInt64Array:
	var pos := PackedInt64Array([0, 0, 0, side, -1, 0, -1, 0])
	for at in a:
		pos[0] |= 1 << (at[1] * 8 + at[0])
	for at in b:
		pos[1] |= 1 << (at[1] * 8 + at[0])
	for at in kings:
		pos[2] |= 1 << (at[1] * 8 + at[0])
	return pos


func _go(x: int, y: int, to_x: int, to_y: int) -> int:
	return (y * 8 + x) * 64 + to_y * 8 + to_x


func _rules(t: RefCounted) -> void:
	var rules := Rules.new()
	rules.start(2, 0)
	var pos := _place([[2, 5], [7, 6]], [[3, 4], [3, 2]], [], 0)
	t.check(rules.moves(pos) == PackedInt32Array([_go(2, 5, 4, 3)]), "a jump must be taken")
	pos = rules.play(pos, _go(2, 5, 4, 3))
	t.check(pos[3] == 0 and pos[4] == 28, "and the same piece must go on")
	t.check(rules.moves(pos) == PackedInt32Array([_go(4, 3, 2, 1)]), "with its next jump only")
	pos = rules.play(pos, _go(4, 3, 2, 1))
	t.check(pos[6] == 0, "taking the last piece wins")
	# A man reaches the far row by a jump: crowned, and the turn ends.
	pos = _place([[3, 2]], [[4, 1], [6, 1], [0, 1]], [], 0)
	pos = rules.play(pos, _go(3, 2, 5, 0))
	t.check(pos[2] == 1 << 5 and pos[3] == 1 and pos[4] == -1, "a new king stops")
	pos = _place([[4, 3]], [[5, 4], [0, 1]], [], 0)
	t.check(rules.moves(pos).size() == 2, "men do not jump backwards")
	pos = _place([[4, 3]], [[5, 4], [0, 1]], [[4, 3]], 0)
	t.check(rules.moves(pos) == PackedInt32Array([_go(4, 3, 6, 5)]), "kings do")
	pos = rules.play(_place([[1, 2]], [[1, 0], [5, 4]], [[5, 4]], 0), _go(1, 2, 0, 1))
	t.check(pos[6] == -1, "the match goes on")
	# A blocked side has lost.
	pos = rules.play(_place([[1, 6], [3, 6], [3, 4]], [[0, 5]], [], 0), _go(3, 4, 4, 3))
	t.check(pos[6] == -1, "a jump over the edge row is still a move")
	pos = rules.play(_place([[1, 6], [2, 7], [7, 4]], [[0, 5]], [], 0), _go(7, 4, 6, 3))
	t.check(pos[6] == 0, "a side with no moves loses")
	# Quiet moves by kings only.
	pos = _place([[2, 7]], [[7, 0]], [[2, 7], [7, 0]], 0)
	var ways := [_go(2, 7, 1, 6), _go(7, 0, 6, 1), _go(1, 6, 2, 7), _go(6, 1, 7, 0)]
	for turn in Rules.QUIET:
		t.check(pos[6] == -1, "no draw before %d quiet moves" % Rules.QUIET)
		pos = rules.play(pos, ways[turn % 4])
	t.check(pos[6] == 2, "then a draw")


func _match(rules: Rules, kind: int, levels: Array, number: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var pos := rules.start(kind, number % 2)
	while rules.turn(pos) >= 0:
		var level: int = levels[pos[3]]
		var list := rules.moves(pos)
		if level < 0:
			pos = rules.play(pos, list[rng.randi_range(0, list.size() - 1)])
		else:
			_mind.begin(rules, pos, Rules.LEVELS[level], rng)
			_mind.run(10000000)
			pos = rules.play(pos, _mind.choice())
	return rules.result(pos)


func _matches(t: RefCounted) -> void:
	var rules := Rules.new()
	var won := 0
	for number in 12:
		won += int(_match(rules, 1, [1, -1], number) == 0)
	t.check(won >= 10, "medium beats a random player, %d of 12" % won)


func _table(t: RefCounted) -> void:
	var game: Node = t.play("kingmaker", 3, 300.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("kingmaker", 2)
	game.select(3)
	var move: int = game.rules.moves(game.pos)[0]
	game.choose(move % 64)
	t.check(game.past.is_empty(), "nothing moves before a piece is picked")
	game.pressed(move / 64)
	game.choose(move / 64)
	game.choose(move % 64)
	t.check(game.past.size() == 1 and game.turn() == 1, "tap a piece, then a square")
	game.undo()
	t.check(game.turn() == 0 and game.past.is_empty(), "undo takes it back")
	game.free()
