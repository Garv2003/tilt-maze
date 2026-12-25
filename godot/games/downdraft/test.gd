extends RefCounted


func step(game: Node) -> void:
	var to: Vector2 = game.floors[0].hole.get_center() - game.ball
	game.advance(1.0 / 60, (to * 1.5).clampf(-1, 1))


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
