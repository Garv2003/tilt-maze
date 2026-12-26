extends RefCounted

const Rules := preload("res://games/sent_there/rules.gd")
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
	for i in 25:
		_mind.begin(game.rules, game.pos, {"depth": 1, "nodes": 200, "slip": 0.0, "spread": 0}, game.rng)
		_mind.run(1000000)
		game.commit(_mind.choice())
		if game.over:
			break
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
	t.check(rules.moves(pos).size() == 81, "the first mark goes anywhere")
	pos = rules.play(pos, 4 * 9 + 2)
	t.check(rules.moves(pos) == PackedInt32Array(range(18, 27)), "square 2 sends the rival to board 2")

	var set_up := rules.start(0, 0)
	set_up[0] = 3
	set_up[Rules.GOAL] = 0
	var won := rules.play(set_up, 2)
	t.check(won[Rules.WON_0] == 1 and won[Rules.GOAL] == 2, "three in a row win a small board")
	won[2] = 0
	var back := rules.play(won, 18)
	t.check(back[Rules.GOAL] == -1 and rules.moves(back).size() == 71, "sent to a finished board: play anywhere else")

	var full := rules.start(0, 0)
	full[Rules.WON_0] = 3
	full[Rules.DONE] = 3
	full[2] = 3
	full[Rules.GOAL] = 2
	t.check(rules.result(rules.play(full, 20)) == 0, "three small boards in a row win")
	# All boards done, nobody in a row: more boards win, as many each is a draw.
	for own in [[0b011100000, 0b000011011, 1], [0b010100001, 0b001010000, 2]]:
		var end := rules.start(0, 0)
		end[Rules.WON_0] = own[0]
		end[Rules.WON_1] = own[1]
		end[Rules.DONE] = Rules.FULL & ~4
		end[2] = 3
		end[Rules.GOAL] = 2
		end = rules.play(end, 20)
		var ahead := Rules.count(end[Rules.WON_0]) - Rules.count(end[Rules.WON_1])
		var wanted := 0 if ahead > 0 or Rules.wins(end[Rules.WON_0]) else 1 if ahead < 0 else 2
		t.check(rules.result(end) == wanted, "with every board finished somebody wins or it is a draw")

	var fine := true
	var rng := RandomNumberGenerator.new()
	var ends := [0, 0, 0]
	for number in 16:
		pos = rules.start(0, number % 2)
		while rules.turn(pos) >= 0:
			var all := rules.moves(pos)
			fine = fine and not all.is_empty() and rules.ideas(pos).size() == all.size()
			pos = rules.play(pos, all[rng.randi_range(0, all.size() - 1)])
		ends[rules.result(pos)] += 1
	t.check(fine, "always a move until the end, %s" % [ends])
	_levels(t, rules, [10, 10, 3])
	_slices(t, rules, rules.start(2, 0))

	var game: Node = t.play("sent_there", 3, 300.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("sent_there", 1)
	game.select(3)
	game.refresh()
	game.choose(40)
	game.choose(40)
	game.choose(0)
	t.check(game.past.size() == 1, "a taken square and another board are refused")
	game.choose(36)
	t.check(game.past.size() == 2 and game.pos[Rules.GOAL] == 0, "the bright board takes the mark")
	game.undo()
	t.check(game.past.size() == 1, "undo takes one mark back")
	game.refresh()
	for spot in 81:
		fine = fine and game.spot_at(game._square(spot).get_center()) == spot
	t.check(fine, "every square is where it is drawn")
	game.free()
