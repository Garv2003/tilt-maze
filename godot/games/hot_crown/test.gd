extends "res://tests/trial.gd"

const Game := preload("res://games/hot_crown/hot_crown.gd")


func _init() -> void:
	id = "hot_crown"


func run(t: RefCounted) -> void:
	dt = 1.0 / 30
	var good: Dictionary = many(t, 5)
	t.check(good.share[0] >= 0.25, "a careful person wins often, %s" % good)
	t.check(good.longest < 240.0, "never too long, %s" % good)
	for way in ["mad", "hold", "idle"]:
		var bad: Dictionary = many(t, 3, way)
		t.check(bad.share[0] <= 0.2, "%s does not win, %s" % [way, bad])
	many(t, 1, "good", ["10", "24", "50", "24"])

	var game: Node = t.open("hot_crown", 3)
	fingers(t, game)
	for seat in 4:
		game.at[seat] = Game.side(seat) * 0.8
		game.by[seat] = Vector2.ZERO
	var before: float = game.look[0]
	game.advance(t.DT)
	t.check(game.look[0] != before, "the arrow turns by itself")
	game.look[0] = -PI / 2
	game.seats._press(0)
	for i in 30:
		game.advance(t.DT)
	t.check(game.at[0].y < 0.5 and absf(game.at[0].x + 0.8) < 0.01, "holding runs where it points")
	var way: float = game.spin[0]
	game.seats._release(0)
	t.check(game.spin[0] == -way, "letting go turns the arrow the other way")
	game.at[0] = Vector2(0, 0.05)
	game.advance(t.DT)
	t.check(game.wearer == 0, "touching the crown takes it")
	t.check(game.body(0) > game.body(1), "the wearer is wider")
	game.at[1] = Vector2(0.1, 0.1)
	game.advance(t.DT)
	t.check(game.wearer == 0, "nobody takes it at once")
	for i in 50:
		game.at[0] = Vector2(0, 0.05)
		game.at[1] = Vector2(-0.8, -0.8)
		game.advance(t.DT)
	game.at[1] = Vector2(0.1, 0.1)
	game.advance(t.DT)
	t.check(game.wearer == 1 and game.dizzy[0] > 0.0, "then a touch steals it")
	for i in 60 * 6:
		game.at[0] = Vector2(-0.8, 0.8)
		if game.wearer >= 0:
			game.at[1] = Vector2(0.8, -0.2)
		game.advance(t.DT)
		if game.wearer < 0:
			break
	t.check(game.wearer < 0 and game.worn[1] > 4.5, "too hot after five seconds")
	game.free()


func pose(game: Node) -> void:
	for i in 60 * 40:
		step(game)
		if game.wearer >= 0 and game.heat > 3.6 and game.phase == Game.PLAY:
			break
