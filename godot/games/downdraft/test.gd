extends RefCounted

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted


func step(game: Node) -> void:
	var to: Vector2 = game.floors[0].hole.get_center() - game.ball
	var way: Vector2 = (to * (person.pace() / 8.0 if person else 1.5)).clampf(-1, 1)
	game.advance(1.0 / 60, person.steer(way) if person else way)


func run(t: RefCounted) -> void:
	for number in 10:
		var game: Node = t.play("downdraft", number, 90.0)
		t.check(not game.over, "run %d can go on, ended at floor %d" % [number, game.score])
		game.free()
	var idle: Node = t.open("downdraft", 3)
	for frame in 60 * 60:
		idle.advance(t.DT, Vector2.ZERO)
	t.check(idle.over, "never steering loses")
	idle.free()
