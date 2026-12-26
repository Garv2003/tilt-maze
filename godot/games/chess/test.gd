extends RefCounted

const Core := preload("res://games/chess/core.gd")
const Rules := preload("res://games/chess/rules.gd")
const Thinker := preload("res://games/chess/mind.gd")

## A newcomer: sees what can be taken now, not what comes back.
const CHILD := {"depth": 2, "nodes": 3000, "slip": 0.25, "spread": 40, "calm": false}
const GOOD := {"depth": 3, "nodes": 4000, "slip": 0.0, "spread": 10, "calm": true}

var _wait := 0
var _mind := Thinker.new()


func step(game: Node) -> void:
	_wait += 1
	if _wait >= 45 and game.can_act() and not game.busy():
		_wait = 0
		_mind.begin(game.rules, game.pos, GOOD, game.rng)
		_mind.run(10000000)
		var move := _mind.choice()
		game.pressed(move & 63)
		game.choose(move >> 6 & 63)
		if move >> 12 > 0:
			game.choose(game._offer(game.PROMOTE.find(move >> 12)))
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.pos = game.rules.read("r3k2r/pp1q1ppp/2n1pn2/3p4/3P4/2N1PN2/PP1Q1PPP/R3K2R w KQkq - 0 12")
	game.turned()
	game.pressed(45)
	game.dirty = true


func _count(core: Core, depth: int) -> int:
	var list := Rules.legal(core)
	if depth == 1:
		return list.size()
	var total := 0
	for move in list:
		core.make(move)
		total += _count(core, depth - 1)
		core.take_back(move)
	return total


func run(t: RefCounted) -> void:
	_counts(t)
	_rules(t)
	_thinking(t)
	_table(t)


func _counts(t: RefCounted) -> void:
	var rules := Rules.new()
	var core := Core.new()
	# Published numbers. The second has castling, taking in passing and promotion.
	var plans := [
		["rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", [20, 400, 8902]],
		["r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039]],
		["8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812]],
		["r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]],
	]
	for plan in plans:
		for i in plan[1].size():
			Rules.load_into(core, rules.read(plan[0]))
			var key := core.key
			var score := core.score
			var found := _count(core, i + 1)
			t.check(found == plan[1][i], "%d lines of %d from %s, found %d" % [plan[1][i], i + 1, plan[0], found])
			t.check(core.key == key and core.score == score, "all taken back")
	Rules.load_into(core, rules.start(0, 1))
	t.check(_count(core, 1) == 20 and _count(core, 2) == 400, "the same when the top begins")
	# What is kept along the way equals what is worked out afresh.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for number in 6:
		Rules.load_into(core, rules.read(plans[number % 4][0]))
		for i in 30:
			var list := Rules.legal(core)
			if list.is_empty():
				break
			core.make(list[rng.randi_range(0, list.size() - 1)])
			var kept := [core.key, core.score, core.force, core.kings.duplicate()]
			var depth := core._depth
			core.settle()
			core._depth = depth
			t.check(kept == [core.key, core.score, core.force, core.kings], "the sums stay right")


func _go(name: String, promoted := 0) -> int:
	var at := func(i: int) -> int: return (8 - int(name[i + 1])) * 8 + "abcdefgh".find(name[i])
	return at.call(0) | at.call(2) << 6 | promoted << 12


func _after(rules: Rules, pos: PackedInt64Array, names: Array) -> PackedInt64Array:
	for name in names:
		assert(rules.moves(pos).has(_go(name)))
		pos = rules.play(pos, _go(name))
	return pos


func _rules(t: RefCounted) -> void:
	var rules := Rules.new()
	var pos := _after(rules, rules.start(0, 0), ["f2f3", "e7e5", "g2g4", "d8h4"])
	t.check(pos[Rules.WINNER] == 1 and pos[Rules.REASON] == Rules.Reason.MATE, "the shortest mate")
	pos = _after(rules, rules.read("7k/5K2/8/6Q1/8/8/8/8 w - - 0 1"), ["g5g6"])
	t.check(pos[Rules.REASON] == Rules.Reason.STALEMATE and rules.result(pos) == 2, "stalemate is a draw")
	pos = _after(rules, rules.start(0, 0), ["g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1"])
	t.check(rules.turn(pos) == 1, "twice is not three times")
	pos = _after(rules, pos, ["f6g8"])
	t.check(pos[Rules.REASON] == Rules.Reason.THREE_TIMES, "the same position three times")
	pos = rules.read("7k/8/8/8/8/8/R7/K7 w - - 98 90")
	pos = _after(rules, pos, ["a2b2"])
	t.check(rules.turn(pos) == 1, "99 quiet half moves")
	pos = _after(rules, pos, ["h8g8"])
	t.check(pos[Rules.REASON] == Rules.Reason.FIFTY, "fifty moves each")
	pos = _after(rules, rules.read("7k/8/8/8/8/8/1p6/KN6 w - - 0 1"), ["a1b2"])
	t.check(pos[Rules.REASON] == Rules.Reason.TOO_LITTLE, "one knight cannot win")
	for plan in [["7k/8/8/8/8/8/8/KBB5 w - - 0 1", false], ["6bk/8/8/8/8/8/8/KB6 w - - 0 1", false], ["5b1k/8/8/8/8/8/8/KB6 w - - 0 1", null], ["7k/8/8/8/8/8/8/KNN5 w - - 0 1", false], ["7k/7p/8/8/8/8/8/K7 w - - 0 1", false]]:
		if plan[1] != null:
			var same: bool = plan[0].begins_with("6bk")
			t.check(Rules.too_little(rules.read(plan[0])) == same, "enough to win? %s" % plan[0])
	# Castling out of, through and into check; and after the rook has moved.
	for plan in [["4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1", true, true], ["4k3/8/8/8/4r3/8/8/R3K2R w KQ - 0 1", false, false],
			["4k3/8/8/8/5r2/8/8/R3K2R w KQ - 0 1", false, true], ["4k3/8/8/8/1r6/8/8/R3K2R w KQ - 0 1", true, true],
			["4k3/8/8/8/8/8/8/R3K2R w Q - 0 1", false, true], ["4k3/8/8/8/8/8/8/RN2K2R w KQ - 0 1", true, false]]:
		var list := rules.moves(rules.read(plan[0]))
		t.check(list.has(_go("e1g1")) == plan[1] and list.has(_go("e1c1")) == plan[2], "castling in %s" % plan[0])
	pos = _after(rules, rules.read("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1"), ["e1g1"])
	t.check(pos[62] == Core.KING and pos[61] == Core.ROOK and pos[63] == 0, "the rook jumps over")
	# In passing: only at once.
	pos = _after(rules, rules.read("4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1"), ["d7d5"])
	t.check(rules.moves(pos).has(_go("e5d6")), "taking in passing")
	t.check(_after(rules, pos, ["e5d6"])[27] == 0, "takes the pawn beside")
	t.check(not rules.moves(_after(rules, pos, ["e1e2", "e8e7"])).has(_go("e5d6")), "but not later")


func _thinking(t: RefCounted) -> void:
	var rules := Rules.new()
	var rng := RandomNumberGenerator.new()
	var hard: Dictionary = Rules.LEVELS[2].duplicate()
	hard.nodes = 6000
	for plan in [["6k1/5ppp/8/8/8/8/8/R3K3 w Q - 0 1", "a1a8", "mate in one"], ["k7/8/2K5/8/8/8/8/1Q6 w - - 0 1", "b1b7", "mate, not stalemate"],
			["4k3/8/8/3q4/4P3/8/8/4K3 w - - 0 1", "e4d5", "a free queen"]]:
		_mind.begin(rules, rules.read(plan[0]), hard, rng)
		_mind.run(20000000)
		t.check(_mind.choice() == _go(plan[1]), "finds %s" % plan[2])
	_mind.begin(rules, rules.read("r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 0 1"), hard, rng)
	_mind.run(20000000)
	t.check(_mind.choice() == _go("h5f7"), "finds the four move mate")
	# The middle slice, as a busy PC can stretch any single one.
	_mind.begin(rules, rules.read("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"), hard, rng)
	var slices := []
	while not _mind.done and slices.size() < 40:
		var began := Time.get_ticks_usec()
		_mind.run(1000)
		slices.append(Time.get_ticks_usec() - began)
	slices.sort()
	t.check(slices[slices.size() / 2] < 16000, "no frame is held up, %d us" % slices[slices.size() / 2])
	var ahead := 0
	for number in 4:
		ahead += int(_lead(rules, [CHILD, Rules.LEVELS[0]], number, 60) > 0)
	t.check(ahead >= 3, "a newcomer gets ahead of the first rival, %d of 4" % ahead)


## Material ahead for side 0 after this many half moves, or 50 for a win.
func _lead(rules: Rules, levels: Array, number: int, most: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var pos := rules.start(0, number % 2)
	for i in most:
		if rules.turn(pos) < 0:
			break
		_mind.begin(rules, pos, levels[pos[Rules.TURN]], rng)
		_mind.run(20000000)
		pos = rules.play(pos, _mind.choice())
	if pos[Rules.WINNER] in [0, 1]:
		return 50 if pos[Rules.WINNER] == 0 else -50
	return Rules.material(pos, 0) - Rules.material(pos, 1)


func _table(t: RefCounted) -> void:
	var game: Node = t.open("chess", 2)
	game.select(3)
	game.pressed(52)
	game.choose(36)
	t.check(game.past.size() == 1 and game.turn() == 1, "tap a piece, then a square")
	game.undo()
	t.check(game.turn() == 0 and game.past.is_empty(), "undo takes it back")
	game.pos = game.rules.read("7k/P7/8/8/8/8/8/K7 w - - 0 1")
	game.turned()
	game.pressed(8)
	game.choose(0)
	t.check(game.past.is_empty() and game._asking == 0, "asks what the pawn becomes")
	game.choose(40)
	t.check(game._asking == -1, "a tap elsewhere cancels")
	game.choose(0)
	game.choose(8)
	t.check(game.pos[0] == Core.KNIGHT, "a knight, for once")
	game.free()
	game = t.open("chess", 3)
	game.select(2)
	game.commit(_go("e2e4"))
	for frame in 60 * 5:
		if game.turn() == 0:
			break
		game.advance(t.DT)
	t.check(game.turn() == 0, "the best rival answers in time")
	game.free()
