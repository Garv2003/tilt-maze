extends RefCounted

const Rules := preload("res://games/corner_only/rules.gd")
const Mind := preload("res://shared/mind.gd")

const PERSON := {"depth": 1, "nodes": 400, "slip": 0.25, "spread": 8}
const BRIEF := 250  # positions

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
	for i in 10:
		_mind.begin(game.rules, game.pos, {"depth": 1, "nodes": 300, "slip": 0.0, "spread": 4}, game.rng)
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


## 0 when a place keeps every rule, found square by square without rules.gd.
func _plain(owner: Array, side: int, squares: PackedInt32Array, first: bool) -> bool:
	var hooked := false
	for square in squares:
		if owner[square] >= 0:
			return false
		if first and square == Rules.STARTS[side]:
			hooked = true
		for y in [-1, 0, 1]:
			for x in [-1, 0, 1]:
				var at := Vector2i(square % 10 + x, square / 10 + y)
				if x == 0 and y == 0 or not Rect2i(0, 0, 10, 10).has_point(at) or owner[at.y * 10 + at.x] != side:
					continue
				if x == 0 or y == 0:
					return false
				hooked = true
	return hooked


func run(t: RefCounted) -> void:
	var rules := Rules.new()
	var total := 0
	var ways := []
	for which in Rules.PIECES.size():
		total += Rules.shapes[which][0].size()
		ways.append(Rules.shapes[which].size())
	t.check(total == Rules.SQUARES and ways == [1, 2, 4, 4, 4, 8, 4, 4, 1, 8], "ten pieces, 38 squares, turned %s ways" % [ways])

	var fine := true
	var same := true
	var rng := RandomNumberGenerator.new()
	for number in 2:
		var pos := rules.start(0, number % 2)
		var owner := []
		owner.resize(100)
		owner.fill(-1)
		while rules.turn(pos) >= 0:
			var side := rules.turn(pos)
			var all := rules.moves(pos)
			var allowed := 0
			for place in Rules.piece.size():
				if not Rules.used(pos, side, Rules.piece[place]) and _plain(owner, side, Rules.squares(place), pos[10 + side] == 0):
					allowed += 1
					same = same and Rules.trouble(pos, side, place) == 0
			same = same and allowed == all.size()
			for place in rules.ideas(pos):
				fine = fine and all.has(place)
			var pick := all[rng.randi_range(0, all.size() - 1)]
			for square in Rules.squares(pick):
				owner[square] = side
			pos = rules.play(pos, pick)
		fine = fine and rules.places(pos, 0).is_empty() and rules.places(pos, 1).is_empty()
		for side in 2:
			fine = fine and owner.count(side) == Rules.SQUARES - pos[12 + side]
	t.check(same, "the same places as counted square by square")
	t.check(fine, "it ends when neither can lay, and the squares add up")

	# Side 1 has no corner left: side 0 goes again.
	var alone := rules.start(0, 0)
	alone[8] = 0
	alone[9] = 0
	alone[11] = 1
	alone = rules.play(alone, rules.moves(alone)[0])
	t.check(rules.turn(alone) == 0, "who has no room sits out")
	_levels(t, rules, [20, 20, 4])
	_slices(t, rules, rules.start(2, 0))

	var game: Node = t.play("corner_only", 3, 200.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("corner_only", 1)
	game.select(3)
	game.refresh()
	game.choose(72)
	t.check(game.past.is_empty(), "pick a piece first")
	game.pressed(105)
	game.choose(105)
	var turned: int = game._way[5]
	game.pressed(105)
	game.choose(105)
	t.check(game._way[5] != turned, "a second tap turns the piece")
	game.pressed(0)
	game.choose(0)
	t.check(game.past.is_empty(), "the first piece covers the ring")
	game.choose(72)
	t.check(game.past.size() == 1 and game.pos[12] == Rules.SQUARES - 4, "it snaps to the nearest place that fits")
	game.undo()
	t.check(game.past.is_empty() and game.pos[12] == Rules.SQUARES, "undo puts it back in the tray")
	game.free()
