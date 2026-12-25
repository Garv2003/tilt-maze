extends RefCounted

const Rules := preload("res://games/seedlings/rules.gd")
const Mind := preload("res://shared/mind.gd")

var _wait := 0
var _mind := Mind.new()


func step(game: Node) -> void:
	_wait += 1
	if _wait >= 45 and game.can_act() and not game.busy():
		_wait = 0
		_mind.begin(game.rules, game.pos, {"depth": 4, "nodes": 1500, "slip": 0.0, "spread": 0}, game.rng)
		_mind.run(1000000)
		game.choose(_mind.choice())
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	_rules(t)
	_known(t)
	_matches(t)
	_table(t)


func _total(pos: PackedInt64Array) -> int:
	var total := 0
	for place in 14:
		total += pos[place]
	return total


func _rules(t: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var rules := Rules.new()
	var again := 0
	var stolen := 0
	for number in 80:
		var pos := rules.start(number % 4, number % 2)
		var all := _total(pos)
		t.check(all == 12 * Rules.SEEDS[number % 4], "seeds at the start")
		while rules.turn(pos) >= 0:
			var side := rules.turn(pos)
			var list := rules.moves(pos)
			var ideas := Array(rules.ideas(pos))
			ideas.sort()
			t.check(ideas == Array(list) and not list.is_empty(), "every pit with seeds, and only those")
			var pit := list[rng.randi_range(0, list.size() - 1)]
			var next := rules.play(pos, pit)
			t.check(_total(next) == all, "no seed is lost or made")
			# The same move done seed by seed.
			var slow := pos.duplicate()
			slow[pit] = 0
			var way := rules.path(pos, pit)
			for place in way:
				slow[place] += 1
			t.check(not (13 - side * 7) in way and way.size() == pos[pit], "one seed each, never in their store")
			var end := way[-1]
			var got := rules.takes(pos, pit)
			if got > 0:
				stolen += 1
				t.check(slow[end] == 1 and end / 7 == side and slow[12 - end] == got, "stealing needs an own empty pit")
				slow[6 + side * 7] += got + 1
				slow[end] = 0
				slow[12 - end] = 0
			if rules.turn(next) >= 0:
				t.check(next.slice(0, 14) == slow.slice(0, 14), "sowing seed by seed agrees")
				t.check((rules.turn(next) == side) == (end == 6 + side * 7), "ending in the store is another turn")
				again += int(rules.turn(next) == side)
			pos = next
		t.check(pos[6] + pos[13] == all, "every seed is stored at the end")
	t.check(again > 100 and stolen > 50, "extra turns %d and steals %d came up" % [again, stolen])


func _known(t: RefCounted) -> void:
	var rules := Rules.new()
	var pos := PackedInt64Array([0, 0, 0, 0, 0, 8, 10, 1, 1, 1, 1, 1, 1, 0, 0, 0])
	var next := rules.play(pos, 5)
	t.check(next[13] == 0 or rules.turn(next) == -1, "a long sowing skips their store")
	pos = PackedInt64Array([13, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0])
	next = rules.play(pos, 0)
	t.check(rules.takes(pos, 0) == 2 and next[6] == 4 and next[0] == 0, "a full lap ends in its own empty pit")
	pos = PackedInt64Array([0, 0, 0, 0, 0, 1, 9, 2, 0, 0, 0, 0, 3, 5, 0, 0])
	next = rules.play(pos, 5)
	t.check(rules.turn(next) == -1 and next[13] == 10 and next[6] == 10, "the rest goes to the side that owns it")
	t.check(rules.result(next) == 2, "equal stores are a draw")


func _match(rules: Rules, levels: Array, number: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var pos := rules.start(1, number % 2)
	while rules.turn(pos) >= 0:
		_mind.begin(rules, pos, levels[rules.turn(pos)], rng)
		_mind.run(10000000)
		pos = rules.play(pos, _mind.choice())
	return rules.result(pos)


func _matches(t: RefCounted) -> void:
	var rules := Rules.new()
	var greedy := {"depth": 1, "nodes": 500, "slip": 0.0, "spread": 0}
	var deep := {"depth": 5, "nodes": 1500, "slip": 0.0, "spread": 0}
	var won := 0
	for number in 20:
		won += int(_match(rules, [deep, greedy], number) == 0)
	t.check(won >= 15, "looking ahead beats greed, %d of 20" % won)


func _table(t: RefCounted) -> void:
	var game: Node = t.play("seedlings", 3, 300.0)
	t.check(game.hud.is_open(), "a match against the computer ends")
	game.free()
	game = t.open("seedlings", 2)
	game.select(0)
	game.refresh()
	for place in 13:
		if place != 6:
			t.check(game.spot_at(game._place(place).get_center()) == place, "a tap finds its pit")
	var first: PackedInt64Array = game.pos
	game.choose(8)
	t.check(game.pos == first, "their pits are not yours")
	game.choose(3)
	t.check(game.can_act() and game.turn() == 0, "three seeds from the fourth pit earn another turn")
	for frame in 90:
		game.advance(t.DT)
	t.check(not game.busy() and game._shown == game.pos, "the picture catches up")
	game.undo()
	t.check(game.pos == first, "undo takes it back")
	game.free()
