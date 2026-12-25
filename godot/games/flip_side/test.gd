extends RefCounted

const Rules := preload("res://games/flip_side/rules.gd")
const Mind := preload("res://shared/mind.gd")
const Save := preload("res://shared/save.gd")

var _wait := 0
var _mind := Mind.new()


## Plays like someone who has had a few matches.
func step(game: Node) -> void:
	_wait += 1
	if _wait >= 45 and game.can_act() and not game.busy():
		_wait = 0
		_mind.begin(game.rules, game.pos, {"depth": 3, "nodes": 1500, "slip": 0.0, "spread": 0}, game.rng)
		_mind.run(1000000)
		game.choose(_mind.choice())
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	_rules(t)
	_matches(t)
	_table(t)


## The slow, obvious way to work out flips, to compare with the fast one.
func _slow_flips(pos: PackedInt64Array, side: int, square: int, off: int) -> int:
	var all := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var line := 0
			var x := square % 8 + dx
			var y := square / 8 + dy
			while (dx != 0 or dy != 0) and mini(x, y) >= off and maxi(x, y) <= 7 - off:
				var bit := 1 << (y * 8 + x)
				if pos[side] & bit:
					all |= line
					break
				if not pos[1 - side] & bit:
					break
				line |= bit
				x += dx
				y += dy
	return all


func _rules(t: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rules := Rules.new()
	var passes := 0
	for number in 24:
		var pos := rules.start(number % 2, number / 2 % 2)
		t.check(rules.moves(pos).size() == 4, "four first moves")
		var off := (8 - rules.size) / 2
		while rules.turn(pos) >= 0:
			var side := rules.turn(pos)
			var can := 0
			for square in rules.order:
				if not (pos[0] | pos[1]) & (1 << square) and _slow_flips(pos, side, square, off) != 0:
					can |= 1 << square
			t.check(can == pos[4], "legal squares match the slow count")
			var list := rules.moves(pos)
			var move := list[rng.randi_range(0, list.size() - 1)]
			t.check(rules.flips(pos[side], pos[1 - side], move) == _slow_flips(pos, side, move, off), "flips match the slow count")
			var next := rules.play(pos, move)
			t.check(next[0] & next[1] == 0 and Rules.count(next[0] | next[1]) == next[3], "one more disc, none shared")
			if rules.turn(next) == side:
				passes += 1
				t.check(rules.reach(next[1 - side], next[side]) == 0, "only a side with no move is passed over")
			pos = next
		t.check(rules.reach(pos[0], pos[1]) == 0 and rules.reach(pos[1], pos[0]) == 0, "ends when nobody can move")
	t.check(passes > 0, "passes came up")
	# All of one side's discs gone: over at once.
	rules.start(1, 0)
	var wiped := rules.play(PackedInt64Array([1 << 0, 1 << 1, 0, 2, 1 << 2]), 2)
	t.check(rules.turn(wiped) == -1 and rules.result(wiped) == 0, "taking every disc wins")


## Side 0 plays `first`, side 1 `second`. -1 is a random player.
func _match(rules: Rules, kind: int, levels: Array, number: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var pos := rules.start(kind, number % 2)
	while rules.turn(pos) >= 0:
		var level: int = levels[rules.turn(pos)]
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
	for number in 20:
		won += int(_match(rules, 1, [1, -1], number) == 0)
	t.check(won >= 17, "medium beats a random player, %d of 20" % won)


func _table(t: RefCounted) -> void:
	var game: Node = t.play("flip_side", 3, 200.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	t.check(game.rules.result(game.pos) != 0 or Save.best("flip_side") == 1, "beating Easy is saved")
	game.free()

	game = t.open("flip_side", 2)
	var first: PackedInt64Array = game.pos
	game.choose(27)
	t.check(game.pos == first, "a taken square does nothing")
	game.choose(game.rules.moves(game.pos)[0])
	t.check(game.turn() == 1 and not game.can_act(), "then it is the computer's turn")
	for frame in 200:
		game.advance(t.DT)
	t.check(game.turn() == 0 and game.past.size() == 2, "the computer answers")
	game.undo()
	t.check(game.pos == first and game.can_act(), "undo takes back both moves")
	game.select(3)
	game.choose(game.rules.moves(game.pos)[0])
	t.check(game.can_act() and game.turn() == 1, "two people take turns")
	game.undo()
	t.check(game.turn() == 0 and game.past.is_empty(), "undo takes back one move")
	game.free()
