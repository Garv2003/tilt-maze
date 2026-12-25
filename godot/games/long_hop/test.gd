extends RefCounted

const Game := preload("res://games/long_hop/long_hop.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
## True lands on the side discs.
var greedy := true


func step(game: Node) -> void:
	var disc: Dictionary = game.discs[1]
	if person:
		# People follow the disc they see, not where it will be.
		var way: float = (game.disc_x(disc) - game.x) * person.pace() / Game.STEER
		game.advance(1.0 / 60, person.steer(Vector2(way, 0)).x)
		return
	var to: float = disc.side if greedy and disc.side != INF else disc.x
	game.advance(1.0 / 60, clampf((to - game.x) * 2.0, -1, 1))


func run(t: RefCounted) -> void:
	var safe: Array[int] = []
	var bold: Array[int] = []
	for number in 20:
		greedy = number % 2 == 1
		var game: Node = t.open("long_hop", number)
		for frame in 60 * (80 if number < 4 else 30):
			step(game)
		t.check(not game.over, "run %d greedy %s ended at disc %d" % [number, greedy, game.landed])
		if number >= 4:
			(bold if greedy else safe).append(game.score)
		game.free()
	t.check(bold.min() > safe.max(), "side discs pay: %s against %s" % [bold, safe])

	for number in 10:
		var idle: Node = t.open("long_hop", number)
		for frame in 60 * 30:
			idle.advance(t.DT, 0.0)
		t.check(idle.over, "never steering loses")
		t.check(idle.landed >= 1, "the first hop forgives")
		idle.free()

	var game: Node = t.open("long_hop", 1)
	for case in [[0.0, 1, 1], [0.8, 0, 1], [1.0, 0, 1]]:
		game.restart()
		game.discs[1].side = INF
		game.x = game.discs[1].x + game.discs[1].wide * case[0]
		game.beat = 0.999
		game.advance(t.DT, 0.0)
		t.check(game.streak == case[1] and game.score == case[2], "landing %s out" % case[0])
	game.free()
