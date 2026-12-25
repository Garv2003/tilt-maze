extends RefCounted

const Rules := preload("res://games/fenced_in/rules.gd")
const Mind := preload("res://shared/mind.gd")

var _wait := 0
var _mind := Mind.new()


func step(game: Node) -> void:
	_wait += 1
	if _wait >= 40 and game.can_act() and not game.busy():
		_wait = 0
		game.choose(game.rules.quick(game.pos, Rules.LEVELS[1], game.rng))
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	_rules(t)
	_chains(t)
	_matches(t)
	_table(t)


func _rules(t: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var rules := Rules.new()
	for number in 24:
		var pos := rules.start(number % 4, number % 2)
		var side: int = rules.size
		t.check(rules.lines == 2 * side * (side + 1), "the right number of lines")
		var turns := 0
		while rules.turn(pos) >= 0:
			var list := rules.moves(pos)
			t.check(list.size() == rules.lines - turns, "every line not drawn is legal")
			var idea := rules.ideas(pos)
			for move in idea:
				t.check(move in list, "the computer looks at legal lines only")
			var move := list[rng.randi_range(0, list.size() - 1)]
			var full := 0
			for box in side * side:
				var sides := 0
				for line in rules.box_lines[box]:
					sides += (pos[0] | 1 << move) >> line & 1
				if sides == 4:
					full |= 1 << box
			var next := rules.play(pos, move)
			t.check(next[1] | next[2] == full and next[1] & next[2] == 0, "a box with four sides has one owner")
			var gained := full & ~(pos[1] | pos[2])
			t.check(next[1 + pos[3]] == pos[1 + pos[3]] | gained, "it goes to whoever closed it")
			t.check(next[3] == (pos[3] if gained else 1 - pos[3]), "closing a box means another turn")
			t.check(next[4] == side * side - Rules.count(full), "boxes left")
			pos = next
			turns += 1
		t.check(Rules.count(pos[1]) + Rules.count(pos[2]) == side * side, "every box is owned at the end")


## The best net result for the side on move, by trying every line.
func _exact(rules: Rules, pos: PackedInt64Array, seen: Dictionary) -> int:
	if pos[4] == 0:
		return 0
	if seen.has(pos[0]):
		return seen[pos[0]]
	var best := -99
	for move in rules.moves(pos):
		var next := rules.play(pos, move)
		var gain := pos[4] - next[4]
		var rest := _exact(rules, next, seen)
		best = maxi(best, gain + rest if gain > 0 else -rest)
	seen[pos[0]] = best
	return best


## Late positions: the short list of ideas must be as good as every line.
func _chains(t: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var rules := Rules.new()
	var level := {"depth": 40, "nodes": 100000, "slip": 0.0, "spread": 0}
	var right := 0
	for number in 36:
		var pos := rules.start(0 if number % 2 else 1, 0)
		var left := 10
		while rules.moves(pos).size() > left:
			var list := rules.moves(pos)
			pos = rules.play(pos, rules.quick(pos, Rules.LEVELS[1], rng) if number % 3 else list[rng.randi_range(0, list.size() - 1)])
		if pos[4] == 0:
			right += 1
			continue
		var seen := {}
		var best := _exact(rules, pos, seen)
		_mind.begin(rules, pos, level, rng)
		_mind.run(100000000)
		var next := rules.play(pos, _mind.choice())
		var gain := pos[4] - next[4]
		var rest := _exact(rules, next, seen)
		right += int((gain + rest if gain > 0 else -rest) == best)
	t.check(right >= 35, "hard plays the end perfectly, %d of 36" % right)


func _match(rules: Rules, kind: int, levels: Array, number: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var pos := rules.start(kind, number % 2)
	while rules.turn(pos) >= 0:
		_mind.begin(rules, pos, levels[pos[3]], rng)
		_mind.run(10000000)
		pos = rules.play(pos, _mind.choice())
	return rules.result(pos)


func _matches(t: RefCounted) -> void:
	var rules := Rules.new()
	var won := 0
	for number in 30:
		won += int(_match(rules, 1, [Rules.LEVELS[1], Rules.LEVELS[0]], number) == 0)
	t.check(won >= 22, "medium beats easy, %d of 30" % won)
	won = 0
	var hard := {"depth": 40, "nodes": 300, "slip": 0.0, "spread": 0}
	for number in 8:
		won += int(_match(rules, 1, [hard, Rules.LEVELS[1]], number) == 0)
	t.check(won >= 5, "knowing chains beats taking every box, %d of 8" % won)


func _table(t: RefCounted) -> void:
	var game: Node = t.play("fenced_in", 3, 200.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("fenced_in", 2)
	game.select(3)
	game.refresh()
	for line in game.rules.lines:
		var ends: Array = game._ends(line)
		var middle: Vector2 = (game._dot(ends[0].x, ends[0].y) + game._dot(ends[1].x, ends[1].y)) / 2.0
		t.check(game.spot_at(middle) == line, "a tap on a line finds it")
	for line in [game.rules.box_lines[0][0], game.rules.box_lines[0][1], game.rules.box_lines[0][2]]:
		game.choose(line)
	t.check(game.turn() == 1, "turns alternate")
	game.choose(game.rules.box_lines[0][3])
	t.check(game.turn() == 1 and game.plate_score(1) == 1, "closing a box counts and gives another turn")
	game.choose(game.rules.box_lines[0][3])
	t.check(game.past.size() == 4, "a drawn line cannot be drawn again")
	game.undo()
	t.check(game.plate_score(1) == 0, "undo gives the box back")
	game.free()
