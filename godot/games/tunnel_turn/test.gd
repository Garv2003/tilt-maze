extends RefCounted

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
## True aims for the orange edges instead of the middle.
var greedy := true


func step(game: Node) -> void:
	var way := _steer(game)
	game.advance(1.0 / 60, person.steer(Vector2(way, 0)).x if person else way)


func _steer(game: Node) -> float:
	for wall in game.walls:
		if wall.done:
			continue
		var off := wrapf(wall.arrive - game.angle, -PI, PI)
		if person:
			return clampf(off * person.pace() / 4.2, -1, 1)
		if greedy:
			off -= signf(off) * (wall.gap / 2.0 - 0.17)
		return clampf(off * 7.0, -1, 1)
	return 0.0


func run(t: RefCounted) -> void:
	var safe: Array[int] = []
	var bold: Array[int] = []
	for number in 20:
		var game: Node = t.open("tunnel_turn", number)
		greedy = number % 2 == 1
		for frame in 60 * (70 if number < 2 else 25):
			step(game)
		t.check(not game.over, "run %d greedy %s ended at wall %d" % [number, greedy, game.passed])
		if number >= 2:
			(bold if greedy else safe).append(game.score)
		game.free()
	t.check(bold.min() > safe.max() * 2, "edges pay: %s against %s" % [bold, safe])

	for number in 10:
		var idle: Node = t.open("tunnel_turn", number)
		for frame in 60 * 30:
			idle.advance(t.DT, 0.0)
			if idle.over:
				break
		t.check(idle.over, "never steering loses")
		t.check(idle.passed >= 1, "the first wall forgives")
		idle.free()

	var game: Node = t.open("tunnel_turn", 3)
	var wall: Dictionary = game.walls[0]
	wall.depth = 0.01
	game.angle = wrapf(wall.arrive + PI, -PI, PI)
	game.advance(t.DT, 0.0)
	t.check(game.over, "a wall ends the run")
	game.restart()
	wall = game.walls[0]
	wall.depth = 0.01
	game.angle = wall.arrive + wall.gap / 2.0 - 0.1
	game.advance(t.DT, 0.0)
	t.check(not game.over and game.chain == 1 and game.score == 2, "an edge starts a chain")
	game.free()

