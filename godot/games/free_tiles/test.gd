extends RefCounted

const Rules := preload("res://games/free_tiles/rules.gd")

var _wait := 0
var _next := 0


## Takes the pairs in the order the table was built.
func step(game: Node) -> void:
	_wait += 1
	if game.past.is_empty():
		_next = 0
	if _wait % 30 == 0 and not game.done and _next < game.rules.answer.size():
		var pair: Vector2i = game.rules.answer[_next]
		if game.picked != pair.x:
			game.tap(pair.x)
		else:
			game.tap(pair.y)
			_next += 1
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.open_level(8)
	game.refresh()
	for i in 9:
		game.take(game.rules.answer[i])
	game._leaving.clear()
	game.tap(game.rules.answer[9].x)


func run(t: RefCounted) -> void:
	# Every table can be won: play the way it was built, by the rules.
	var bad := []
	var sizes := []
	for level in range(1, 201):
		var rules := Rules.new()
		rules.deal(level)
		if level <= Rules.LAYOUTS.size():
			sizes.append(rules.at.size())
		var fine := rules.at.size() % 2 == 0 and rules.left == rules.at.size()
		for pair in rules.answer:
			fine = fine and pair.x != pair.y and rules.kind[pair.x] == rules.kind[pair.y] and rules.is_open(pair.x) and rules.is_open(pair.y)
			rules.take(pair)
		if not fine or rules.left != 0:
			bad.append(level)
	t.check(bad.is_empty(), "every table can be won, not %s" % [bad])
	t.check(sizes[0] < 30 and sizes.max() <= 110, "tables of %s tiles" % [sizes])

	# Free means nothing on top and a free long side, counted here by hand.
	var rules := Rules.new()
	rules.deal(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var same := true
	while rules.left > 0:
		for i in rules.at.size():
			if rules.gone[i] == 1:
				continue
			var held := [false, false, false]
			for j in rules.at.size():
				if rules.gone[j] == 1 or j == i or absi(rules.at[i].y - rules.at[j].y) >= 2:
					continue
				var by := rules.at[j].x - rules.at[i].x
				if rules.at[j].z > rules.at[i].z and absi(by) < 2:
					held[0] = true
				elif rules.at[j].z == rules.at[i].z and absi(by) == 2:
					held[1 if by < 0 else 2] = true
			same = same and rules.is_open(i) == not (held[0] or held[1] and held[2])
		var next := rules.advice(rng)
		same = same and next.x >= 0
		if next.x < 0:
			break
		rules.take(next)
	t.check(same and rules.left == 0, "free tiles are right, and hints lead to the end")

	var stuck := 0
	for number in 60:
		rules.deal(1 + number % 10)
		while rules.left > 0:
			var all := rules.pairs()
			if all.is_empty():
				stuck += 1
				break
			rules.take(all[rng.randi_range(0, all.size() - 1)])
	t.check(stuck > 10 and stuck < 58, "taking any pair often gets stuck, %d of 60" % stuck)

	var game: Node = t.play("free_tiles", 1, 60.0)
	t.check(game.hud.is_open() and game.rules.left == 0, "a table is cleared")
	game.free()
	game = t.open("free_tiles", 1)
	game.refresh()
	var shut := -1
	for i in game.rules.at.size():
		if not game.rules.is_open(i):
			shut = i
	game.tap(shut)
	t.check(game.picked == -1, "a held tile cannot be picked")
	var pair: Vector2i = game.rules.answer[0]
	game.tap(pair.x)
	game.tap(pair.y)
	t.check(game.rules.left == game.rules.at.size() - 2 and game.past.size() == 1, "two alike go")
	game.undo()
	t.check(game.rules.left == game.rules.at.size() and game.past.is_empty(), "undo puts them back")
	var found := true
	for i in game.rules.open():
		found = found and game.tile_at(game._face(i).get_center()) == i
	t.check(found, "a free tile is where it is drawn")
	game.free()
