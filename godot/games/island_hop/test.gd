extends RefCounted

const IslandHop := preload("res://games/island_hop/island_hop.gd")

var _wait := 0


## Builds the bridge the hint logic is sure of, one at a time.
func step(game: Node) -> void:
	game.advance(1.0 / 60)
	_wait += 1
	if _wait % 30 == 0 and not game.done:
		game.cycle(game._sure().y)


func run(t: RefCounted) -> void:
	var count := IslandHop.maps().size()
	t.check(count >= 80, "enough maps, got %d" % count)
	var seen := {}
	var guesses: Array[int] = []
	for number in count:
		t.check(not seen.has(IslandHop.maps()[number]), "map %d is new" % (number + 1))
		seen[IslandHop.maps()[number]] = true
		var now := IslandHop.map(number + 1)
		var found: Array = now[0].solve(number >= 12)
		t.check(not found.is_empty() and found[0] == found[1], "map %d has one answer, by logic" % (number + 1))
		if not found.is_empty():
			t.check(found[0] == now[1], "map %d ships that answer" % (number + 1))
		guesses.append(now[0].guesses)
	t.check(IslandHop.map(1)[0].spots.size() <= 4, "the first map is tiny")
	var early := 0
	var late := 0
	for i in 20:
		early += guesses[i]
		late += guesses[count - 1 - i]
	t.check(late > early * 4, "later maps need more thought, %d and %d" % [early, late])

	var game: Node = t.open("island_hop")
	for number in [1, 2, 3, 13, 40, count, count + 1, count + 60, count + 100, count + 500]:
		game.deal(number)
		for frame in 60 * 60:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.done, "bot joins map %d" % number)
		game.hud._close_panel(true)

	# Crossing is refused, and undo takes back every step.
	var tried := false
	for number in range(5, count):
		game.deal(number)
		for link in game.logic.ends.size():
			if not game.logic.crosses[link].is_empty() and not tried:
				tried = true
				game.cycle(link)
				game.cycle(game.logic.crosses[link][0])
				t.check(game.built[game.logic.crosses[link][0]] == 0, "bridges cannot cross")
				game.cycle(link)
				t.check(game.built[link] == 2, "a second drag doubles the bridge")
				game.cycle(link)
				t.check(game.built[link] == 0, "a third takes it away")
				for i in 3:
					game.undo()
				t.check(game.built.count(0) == game.built.size(), "undo goes all the way back")
	t.check(tried, "some map has links that cross")
	# Hints repair a spoilt map and finish it.
	game.deal(30)
	var chance := RandomNumberGenerator.new()
	chance.seed = 4
	for i in 25:
		game.cycle(chance.randi_range(0, game.built.size() - 1))
	for i in 300:
		if not game.done:
			game.hint()
	t.check(game.done, "hints alone get there")
	game.free()
