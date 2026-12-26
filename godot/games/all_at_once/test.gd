extends "res://tests/trial.gd"

const Game := preload("res://games/all_at_once/all_at_once.gd")


func _init() -> void:
	id = "all_at_once"


func run(t: RefCounted) -> void:
	dt = 1.0 / 30
	var good: Dictionary = many(t, 5)
	t.check(good.share[0] >= 0.2, "a careful person wins often, %s" % good)
	t.check(good.longest < 300.0, "never too long, %s" % good)
	for way in ["mad", "idle"]:
		var bad: Dictionary = many(t, 3, way)
		t.check(bad.share[0] <= 0.34, "%s does not win, %s" % [way, bad])
	many(t, 1, "good", ["10", "24", "50", "24"])

	var game: Node = t.open("all_at_once", 3)
	fingers(t, game)
	t.check(game.phase == Game.AIM and game.stage.count(Game.LOCKED) == 4, "a press and a release lock an arrow")
	game._aim()
	game.seats._press(1)
	game.get_tree().paused = true
	game.seats._release(1)
	game.get_tree().paused = false
	t.check(game.stage[1] == Game.TURNING, "a pause does not lock it")
	# The arrow is as long as the slide.
	game._aim()
	game.owner_of.assign([0, 1, 2, 3])
	game.thrown.assign([false, false, false, false])
	game.board.at.clear()
	game.board.velocity.clear()
	for at: Vector2 in [Vector2(-0.5, 0), Vector2(0.75, -0.45), Vector2(0.75, 0.45), Vector2(0, 0.7)]:
		game.board.at.append(at + Game.MIDDLE)
		game.board.velocity.append(Vector2.ZERO)
	game.board.radius.resize(4)
	game.board.mass.resize(4)
	game.look = PackedFloat32Array([0, 0, 0, 0])
	game.power = PackedFloat32Array([0.4, 0.3, 0, 0])
	for seat in 4:
		game._lock(seat)
	game.advance(t.DT)
	t.check(game.phase == Game.SLIDE, "all ready: off they go")
	while game.phase == Game.SLIDE:
		game.advance(t.DT)
	t.check(absf(game.at(0).x - (-0.5 + 0.4 * Game.FAR)) < 0.04, "it stops at the arrow's tip, %s" % game.at(0))
	t.check(not game.board.in_play(1), "over the edge is gone")
	while game.phase == Game.CRUMBLE:
		game.advance(t.DT)
	t.check(not game.alive[1] and game.alive[0], "without pieces you are out")
	t.check(game.floor_now() < 1.0, "the floor gets smaller")
	var many_discs: int = game.owner_of.size()
	for seat in 4:
		game.power[seat] = 0.5
		game._lock(seat)
	game.advance(t.DT)
	t.check(game.owner_of.size() == many_discs + 1, "but you still throw balls")
	game.free()


func pose(game: Node) -> void:
	for i in 60 * 40:
		step(game)
		if game.facts.turns == 1 and game.phase == Game.AIM and game.stage.count(Game.GROWING) >= 1 and game.stage.count(Game.LOCKED) == 0:
			break
	for seat in 4:
		game.stage[seat] = Game.GROWING
		game.power[seat] = 0.3 + 0.1 * seat
