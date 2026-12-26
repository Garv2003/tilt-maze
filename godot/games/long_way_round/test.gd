extends RefCounted

const Rules := preload("res://games/long_way_round/rules.gd")
const Mind := preload("res://shared/mind.gd")

const PERSON := {"depth": 2, "nodes": 1500, "slip": 0.15, "spread": 6}
const BRIEF := 500  # positions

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
	for i in 15:
		_mind.begin(game.rules, game.pos, {"depth": 2, "nodes": 900, "slip": 0.0, "spread": 3}, game.rng)
		_mind.run(1000000)
		game.commit(_mind.choice())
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


## Can this side still get across? Walked square by square, without rules.gd.
func _walk(pos: PackedInt64Array, side: int) -> int:
	var seen := {Vector2i(pos[4 + side] % 8, pos[4 + side] / 8): 0}
	var queue: Array = seen.keys()
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if at.y == (0 if side == 0 else 6):
			return seen[at]
		for way: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var to := at + way
			if not Rect2i(0, 0, 7, 7).has_point(to) or seen.has(to):
				continue
			var first := Vector2i(mini(at.x, to.x), mini(at.y, to.y))
			var shut := false
			for up in 2:
				# A fence at a crossing covers two squares each way.
				var crossing := first - (Vector2i(up, 0) if way.x == 0 else Vector2i(0, up))
				if crossing.x >= 0 and crossing.y >= 0:
					shut = shut or pos[2 if way.x == 0 else 3] >> (crossing.y * 8 + crossing.x) & 1 == 1
			if not shut:
				seen[to] = seen[at] + 1
				queue.append(to)
	return 99


func run(t: RefCounted) -> void:
	var rules := Rules.new()
	var pos := rules.start(0, 0)
	t.check(rules.steps(pos).size() == 3 and rules.moves(pos).size() == 3 + 72, "three steps and 72 places for a fence")
	t.check(Rules.way(pos, 0) == 6 and Rules.way(pos, 1) == 6, "both have six steps to go")
	pos = rules.play(pos, Rules.FENCE + (5 * 8 + 3) * 2)
	t.check(pos[6] == 7 and Rules.way(pos, 0) == 7, "a fence uses one up and makes the way longer")
	t.check(not Rules.fits(pos, 5 * 8 + 3, true) and not Rules.fits(pos, 5 * 8 + 4, false) and not Rules.fits(pos, 5 * 8 + 2, false) and Rules.fits(pos, 5 * 8 + 4, true), "fences do not cross or overlap")

	# Fences lying at 0, 2 and 4 leave only column 6 open; a standing pair shuts it.
	var walls := rules.start(0, 0)
	for x in [0, 2, 4]:
		walls = rules.play(walls, Rules.FENCE + (3 * 8 + x) * 2)
	t.check(Rules.way(walls, 0) == 9 and not Rules.closes(walls, 3 * 8 + 5, true), "the last gap may be narrowed")
	var ring := rules.start(0, 0)
	ring[4] = 6 * 8
	ring = rules.play(ring, Rules.FENCE + (4 * 8) * 2)
	t.check(Rules.closes(ring, 5 * 8 + 1, true) and not rules.moves(ring).has(Rules.FENCE + (5 * 8 + 1) * 2 + 1), "a fence never shuts somebody in")

	# Face to face: over the other one, or round it when a fence is behind.
	var face := rules.start(0, 0)
	face[4] = 4 * 8 + 3
	face[5] = 3 * 8 + 3
	t.check(rules.steps(face).has(2 * 8 + 3) and not rules.steps(face).has(3 * 8 + 3), "hop over the other player")
	face[1] |= 1 << (2 * 8 + 3)
	t.check(rules.steps(face).has(3 * 8 + 2) and rules.steps(face).has(3 * 8 + 4), "or to its side at a fence")

	var fine := true
	var same := true
	var rng := RandomNumberGenerator.new()
	for number in 4:
		pos = rules.start(0, number % 2)
		while rules.turn(pos) >= 0:
			var all := rules.moves(pos)
			for move in rules.ideas(pos):
				fine = fine and all.has(move)
			var fences := all.slice(rules.steps(pos).size())
			var from := fences if not fences.is_empty() and rng.randf() < 0.7 else all
			pos = rules.play(pos, from[rng.randi_range(0, from.size() - 1)])
			for side in 2:
				same = same and _walk(pos, side) == Rules.way(pos, side) and Rules.way(pos, side) < 99
	t.check(fine and same, "a way stays open for both, and its length is right")
	_levels(t, rules, [6, 6, 2])
	_slices(t, rules, rules.start(2, 0))

	var game: Node = t.play("long_way_round", 3, 200.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("long_way_round", 1)
	game.select(3)
	game.refresh()
	for move in [Rules.FENCE + 40, Rules.FENCE + 41, Rules.FENCE + 71]:
		var spot: int = game.spot_at(game._fence(move).get_center() + (Vector2(0, game._cell() * 0.35) if move & 1 else Vector2(game._cell() * 0.35, 0)))
		t.check(spot == move, "a touch between squares finds the fence, %d is %d" % [spot, move])
	game.choose(3)
	t.check(game.past.is_empty(), "one step only")
	game.choose(5 * 8 + 3)
	game.choose(Rules.FENCE + (4 * 8 + 3) * 2)
	t.check(game.past.size() == 2 and game.plate_score(0) == 6, "the plate shows the longer way")
	game.undo()
	t.check(game.past.size() == 1 and game.pos[7] == 8, "undo gives the fence back")
	game.free()
