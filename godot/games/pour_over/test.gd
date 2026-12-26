extends RefCounted

const Rules := preload("res://games/pour_over/rules.gd")

var _wait := 0


## Pours the way the solver found.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 40 == 0 and not game.done and game.pours < game.way.size():
		var next: Vector2i = game.way[game.pours]
		if game.picked != next.x:
			game.tap(next.x)
		else:
			game.tap(next.y)
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	game.open_level(16)
	for i in 15:
		game.pour(game.way[i].x, game.way[i].y)
	game.advance(0.19)


func run(t: RefCounted) -> void:
	# Every level can be won without the spare glass: follow the way found, with
	# the rules written out again here.
	var bad := []
	var longest := 0
	for level in range(1, 151):
		var deal := Rules.deal(level)
		var glasses: Array = deal.glasses.duplicate(true)
		var counts := {}
		for glass in glasses:
			for kind in glass:
				counts[kind] = counts.get(kind, 0) + 1
		var fine: bool = counts.size() == Rules.size_of(level).x and counts.values().all(func(count: int) -> bool: return count == 4)
		for move: Vector2i in deal.way:
			var from: Array = glasses[move.x]
			var to: Array = glasses[move.y]
			var kind: int = from[-1] if not from.is_empty() else -1
			fine = fine and kind >= 0 and to.size() < 4 and (to.is_empty() or to[-1] == kind) and move.x != move.y
			if not fine:
				break
			while not from.is_empty() and from[-1] == kind and to.size() < 4:
				to.append(from.pop_back())
		for glass in glasses:
			fine = fine and (glass.is_empty() or glass.size() == 4 and glass.count(glass[0]) == 4)
		if not fine:
			bad.append(level)
		longest = maxi(longest, deal.way.size())
	t.check(bad.is_empty(), "every level can be won, not %s" % [bad])
	t.check(longest <= 60, "the longest way is %d pours" % longest)

	t.check(Rules.amount([[1, 2, 2], [2, 2, 2], []], 0, 1) == 1 and Rules.amount([[1, 2, 2], [2, 2, 2], []], 0, 2) == 2, "only as much as there is room for")
	t.check(Rules.amount([[1], [2]], 0, 1) == 0 and Rules.amount([[1], [1]], 0, 0) == 0, "never onto another kind")

	var game: Node = t.play("pour_over", 1, 60.0)
	t.check(game.hud.is_open() and game.done and not game.spare, "a level is cleared with its star")
	game.free()
	game = t.open("pour_over", 1)
	var before: Array = game.glasses.duplicate(true)
	game.tap(game.way[0].x)
	game.tap(game.way[0].y)
	game.advance(0.05)
	t.check(game.glasses != before and game.past.size() == 1, "two taps pour")
	game.undo()
	t.check(game.glasses == before and game.past.is_empty(), "undo while it still flows")
	game.take_spare()
	t.check(game.spare and game.glasses.size() == before.size() + 1, "the spare glass comes out")
	game.undo()
	t.check(not game.spare and game.glasses.size() == before.size(), "and goes back with its star")
	game.open_level(121)
	game.take_spare()
	game.refresh()
	var found := true
	var room: Rect2 = game.hud.area()
	for i in game.glasses.size():
		found = found and game.glass_at(game._glass(i).get_center()) == i and room.encloses(game._glass(i))
	t.check(found and game.glasses.size() == 12, "twelve glasses fit")
	game.free()
