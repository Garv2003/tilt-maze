extends RefCounted

const Rules := preload("res://games/borrowed_moves/rules.gd")
const Mind := preload("res://shared/mind.gd")

const CARD_FIRST := 32
const PERSON := {"depth": 2, "nodes": 1500, "slip": 0.15, "spread": 6}
const BRIEF := 800  # positions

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
	game.rules.fixed = [0, 7, 4, 8, 5]
	game.select(3)
	game.refresh()
	for i in 6:
		_mind.begin(game.rules, game.pos, {"depth": 3, "nodes": 1200, "slip": 0.0, "spread": 0}, game.rng)
		_mind.run(1000000)
		game.commit(_mind.choice())
	game.settle()
	for square in 25:
		if game.pos[0] >> square & 1 and game._options(square).size() > 2:
			game.pressed(square)
			break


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
	var known := {}
	var balanced := true
	for card in Rules.CARDS:
		var steps: Array = card[1].duplicate()
		steps.sort()
		known[steps] = true
		balanced = balanced and steps.any(func(step: Array) -> bool: return step[1] > 0) and steps.any(func(step: Array) -> bool: return step[1] <= 0)
	t.check(known.size() == Rules.CARDS.size() and balanced, "every card differs, goes forward and has a way back or aside")

	rules.fixed = [0, 5, 1, 4, 9]
	var pos := rules.start(0, 0)
	# Fork from square 21: 15 and 17 are free or own men? Row 4 holds the men.
	t.check(Rules.targets(0, 0, 21) == PackedInt32Array([15, 17]), "a card shows where a man goes")
	t.check(Rules.targets(1, 0, 3) == PackedInt32Array([9, 7]), "and turned round for the other side")
	pos = rules.play(pos, 0 << 10 | 21 << 5 | 15)
	t.check(pos[4] == 9 and pos[8] == 0 and pos[5] == 5 and rules.turn(pos) == 1, "the card waits and the waiting one is taken")
	pos = rules.play(pos, rules.moves(pos)[-1])
	t.check(pos[6] == 0 or pos[7] == 0, "then the rival gets it")

	var end := rules.start(0, 0)
	end[1] = 1 << 15 | 1 << 2
	end[3] = 15
	t.check(Rules.can_win(end, 0) and rules.result(rules.play(end, 0 << 10 | 21 << 5 | 15)) == 0, "taking the leader wins")
	end = PackedInt64Array([1 << 8, 1, 8, 0, 0, 1, 2, 3, 4, 0, -1, 0, 0])
	end[4] = 0
	t.check(rules.result(rules.play(end, 0 << 10 | 8 << 5 | 2)) == 0, "so does the leader in the far gate")
	end[2] = 22
	end[0] |= 1 << 22
	t.check(rules.result(rules.play(end, 0 << 10 | 8 << 5 | 2)) == -1, "another man in the gate does not")
	end[11] = Rules.QUIET - 1
	t.check(rules.result(rules.play(end, 0 << 10 | 8 << 5 | 2)) == 2, "too long without a capture is a draw")
	# A board so full that nobody can step.
	var stuck := PackedInt64Array([(1 << 25) - 1, 0, 0, 24, 0, 1, 5, 6, 7, 0, -1, 0, 0])
	var gifts := rules.moves(stuck)
	t.check(gifts.size() == 2 and gifts[0] & 31 == Rules.HAND, "no card fits: one is handed over")
	stuck = rules.play(stuck, gifts[1])
	t.check(stuck[8] == 1 and stuck[0] == (1 << 25) - 1 and rules.turn(stuck) == 1, "and nobody moves")

	rules.fixed = []
	var fine := true
	var rng := RandomNumberGenerator.new()
	for number in 80:
		pos = rules.start(0, number % 2)
		while rules.turn(pos) >= 0:
			var all := rules.moves(pos)
			var cards := Array(pos.slice(4, 9))
			cards.sort()
			for i in 4:
				fine = fine and cards[i] != cards[i + 1]
			pos = rules.play(pos, all[rng.randi_range(0, all.size() - 1)])
			fine = fine and pos[0] & pos[1] == 0
	t.check(fine, "five different cards, no two men on one square")
	_levels(t, rules, [30, 30, 6])
	_slices(t, rules, rules.start(2, 0))

	var game: Node = t.play("borrowed_moves", 3, 200.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("borrowed_moves", 1)
	game.rules.fixed = [2, 3, 1, 4, 9]
	game.select(3)
	game.refresh()
	game.choose(17)
	t.check(game.past.is_empty(), "pick a man first")
	game.pressed(22)
	game.choose(22)
	game.choose(17)
	t.check(game.past.is_empty() and game._asking == 17, "both hooks lead there, so it asks which")
	game.choose(33)
	t.check(game.past.size() == 1 and game.pos[8] == 3, "the card tapped is the one used")
	game.undo()
	game.choose(32)
	game.pressed(22)
	game.choose(17)
	t.check(game.past.size() == 1 and game.pos[8] == 2, "a card picked first settles it")
	game.refresh()
	for spot in range(CARD_FIRST, CARD_FIRST + 5):
		t.check(game.spot_at(game._card_rect(spot).get_center()) == spot, "card %d is where it is drawn" % spot)
	game.free()
