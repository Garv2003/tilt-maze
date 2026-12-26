extends "res://tests/trial.gd"

const Game := preload("res://games/land_loop/land_loop.gd")


func _init() -> void:
	id = "land_loop"


func _go(game: Node, cells: int) -> void:
	for i in cells:
		game._step()


func run(t: RefCounted) -> void:
	dt = 1.0 / 30
	var good: Dictionary = many(t, 4)
	t.check(good.share[0] >= 0.25, "a careful person wins often, %s" % good)
	for way in ["mad", "idle"]:
		var bad: Dictionary = many(t, 2, way)
		t.check(bad.share[0] <= 0.3, "%s does not win, %s" % [way, bad])
	many(t, 1, "good", ["10", "24", "50", "24"])

	var game: Node = t.open("land_loop", 3)
	fingers(t, game)
	for seat in 4:
		t.check(game.land.count(seat + 1) == 9, "everybody begins with nine cells")
		t.check(game.cell[seat] == Game.home(seat), "at home")
		game._send_home(seat)
	game.resting.fill(99.0)
	game.resting[0] = 0.0
	game.go = 0.0
	# A loop of five by five, out of the top of the home and back into its side.
	_go(game, 5)
	game.tap(0)
	_go(game, 5)
	t.check(game.trail[0].size() == 9, "outside a line is drawn, %d" % game.trail[0].size())
	game.tap(0)
	_go(game, 5)
	game.tap(0)
	_go(game, 4)
	t.check(game.trail[0].is_empty() and game.land.count(1) > 25, "back home all inside is yours, %d" % game.land.count(1))
	# Somebody crosses the line.
	var had: int = game.land.count(1)
	game._send_home(0)
	game.resting[0] = 0.0
	_go(game, 12)
	t.check(not game.trail[0].is_empty(), "out again")
	var middle: int = game.trail[0][2]
	game.cell[1] = Vector2i(middle % Game.N - 1, middle / Game.N)
	game.way[1] = Vector2i.RIGHT
	game.resting[1] = 0.0
	_go(game, 1)
	t.check(game.trail[0].is_empty() and game.cell[0] == Game.home(0), "a cut line sends you home")
	t.check(game.land.count(1) == had, "but no land is lost")
	# The own line is harmless, and walls turn you.
	game.resting.fill(99.0)
	game._send_home(0)
	game.resting[0] = 0.0
	_go(game, 12)
	for i in 4:
		game.tap(0)
		_go(game, 2)
	t.check(game.resting[0] == 0.0, "crossing your own line is no harm")
	for i in 200:
		_go(game, 1)
		if not Game.inside(game.cell[0]):
			t.check(false, "nobody leaves the board")
			break
	game.free()


func pose(game: Node) -> void:
	for i in 60 * 40:
		step(game)
		if game.clock > 24.0 and game.star.x >= 0 and game.trail[0].size() > 6:
			break
