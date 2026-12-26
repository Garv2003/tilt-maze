extends RefCounted

const Rules := preload("res://games/nowhere_left/rules.gd")
const Mind := preload("res://shared/mind.gd")

const PERSON := {"depth": 2, "nodes": 1500, "slip": 0.15, "spread": 6}
const BRIEF := 1200  # positions

var _wait := 0
var _mind := Mind.new()


func step(game: Node) -> void:
	_wait += 1
	if _wait >= 40 and game.can_act() and not game.busy():
		_wait = 0
		_mind.begin(game.rules, game.pos, PERSON, game.rng)
		_mind.run(1000000)
		game.commit(_mind.choice())
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.select(3)
	game.refresh()
	for move in [35, 91, 10, 98, 26, 81, 19, 90, 25, 82, 20, 97]:
		var made: int = move
		if game.pos[4] == 0 and not game.rules.moves(game.pos).has(made):
			made = game.rules.moves(game.pos)[0]
		if game.pos[4] == 1 and not game.rules.moves(game.pos).has(made):
			made = game.rules.moves(game.pos)[9]
		game.commit(made)
	game.settle()


func match_of(rules: Rules, levels: Array, number: int) -> PackedInt64Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var pos := rules.start(0, number % 2)
	while rules.turn(pos) >= 0:
		_mind.begin(rules, pos, levels[rules.turn(pos)], rng)
		_mind.run(10000000)
		pos = rules.play(pos, _mind.choice())
	return pos


## The same person against each level: later ones must be harder. The best one
## gets less time here than in the game, so the test stays short.
func _levels(t: RefCounted, rules: Rules, plan: Array) -> void:
	var share := []
	var best: Dictionary = rules.LEVELS[2].duplicate()
	best.nodes = BRIEF
	for level in 3:
		var won := 0
		for number: int in plan[level]:
			won += int(rules.result(match_of(rules, [PERSON, best if level == 2 else rules.LEVELS[level]], number)) == 0)
		share.append(100 * won / plan[level])
	t.check(share[0] >= 50 and share[0] > share[1] and share[1] > share[2], "rivals get better, a person wins %s of 100" % [share])


## Thinking is cut in slices, so no frame waits for it.
func _slices(t: RefCounted, rules: Rules, pos: PackedInt64Array) -> void:
	var rng := RandomNumberGenerator.new()
	_mind.begin(rules, pos, rules.LEVELS[2], rng)
	var took := []
	while not _mind.done and took.size() < 60:
		var began := Time.get_ticks_usec()
		_mind.run(5000)
		took.append(Time.get_ticks_usec() - began)
	took.sort()
	t.check(took[took.size() / 2] < 12000, "a slice of thinking is short, %d us" % took[took.size() / 2])


func run(t: RefCounted) -> void:
	var rules := Rules.new()
	var pos := rules.start(0, 0)
	t.check(rules.moves(pos).size() == 5, "five steps from the edge")
	t.check(Rules.steps(PackedInt64Array([Rules.ALL, 8, 21, 0, 0, -1, 0]), 0) == (1 | 2 | 1 << 9 | 1 << 16 | 1 << 17), "no step round the edge")
	pos = rules.play(pos, 4 * 8 + 2)
	t.check(rules.turn(pos) == 0 and rules.moves(pos).size() == 34, "the same player knocks out any empty tile")
	pos = rules.play(pos, Rules.KNOCK + 11)
	t.check(rules.turn(pos) == 1 and not rules.moves(pos).has(11) and rules.moves(pos).size() == 4, "the tile is gone")

	# Side 1 sits in the corner with one tile left beside it.
	var tight := PackedInt64Array([1 | 2 | 1 << 45 | 1 << 44 | 1 << 37, 45, 0, 0, 0, -1, 0])
	tight = rules.play(rules.play(tight, 44), Rules.KNOCK + 1)
	t.check(rules.result(tight) == 0 and rules.turn(tight) == -1, "who cannot step has lost")
	# The mover may shut itself in and still win if the rival is stuck first.
	var both := PackedInt64Array([1 | 2 | 1 << 45 | 1 << 44, 45, 0, 0, 0, -1, 0])
	both = rules.play(rules.play(both, 44), Rules.KNOCK + 1)
	t.check(rules.result(both) == 0, "the player to move loses first")

	var fine := true
	var longest := 0
	var rng := RandomNumberGenerator.new()
	for number in 30:
		pos = rules.start(0, number % 2)
		while rules.turn(pos) >= 0:
			var all := rules.moves(pos)
			fine = fine and not all.is_empty()
			for move in rules.ideas(pos):
				fine = fine and all.has(move)
			pos = rules.play(pos, all[rng.randi_range(0, all.size() - 1)])
			fine = fine and pos[0] >> pos[1] & 1 == 1 and pos[0] >> pos[2] & 1 == 1 and pos[1] != pos[2]
		longest = maxi(longest, pos[6])
	t.check(fine and longest <= 70, "never stuck, never a draw, over in %d moves" % longest)
	_levels(t, rules, [30, 40, 6])
	_slices(t, rules, rules.start(2, 0))

	var game: Node = t.play("nowhere_left", 3, 200.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("nowhere_left", 1)
	game.select(3)
	game.refresh()
	game.choose(0)
	t.check(game.past.is_empty(), "a tile far off cannot be stepped on")
	game.choose(4 * 8 + 2)
	game.choose(4 * 8 + 2)
	t.check(game.past.size() == 1, "the tile below a piece stays")
	game.choose(9)
	t.check(game.past.size() == 2 and game.turn() == 1, "step, knock, next player")
	game.undo()
	t.check(game.past.size() == 1 and game.pos[4] == 1, "undo gives the tile back")
	game.free()
