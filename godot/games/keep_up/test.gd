extends "res://tests/trial.gd"

const Game := preload("res://games/keep_up/keep_up.gd")


func _init() -> void:
	id = "keep_up"


func run(t: RefCounted) -> void:
	dt = 1.0 / 30
	var good: Dictionary = many(t, 5)
	t.check(good.share[0] >= 0.25, "a careful person wins often, %s" % good)
	t.check(good.longest < 200.0, "never too long, %s" % good)
	for way in ["mad", "idle"]:
		var bad: Dictionary = many(t, 3, way)
		t.check(bad.share[0] <= 0.2, "%s does not win, %s" % [way, bad])
	many(t, 1, "good", ["10", "24", "50", "24"])
	many(t, 1, "idle", ["10", "24", "50", "24"])
	_steady(t)

	var game: Node = t.open("keep_up", 3)
	fingers(t, game)
	for seat in 4:
		game._stand(seat, 0.0, 0.0)
	game.advance(t.DT)
	game.advance(t.DT)
	game.seats._press(0)
	for i in 10:
		game.advance(t.DT)
	t.check(game.y[0] > 60.0 and game.y[1] == 0.0, "a tap jumps")
	game.seats._release(0)
	var hurdle: float = game.hurdles[0].at
	for seat in 4:
		game._stand(seat, hurdle - 20.0 - seat * 200.0, 0.0)
		game.safe[seat] = 0.0
	game.camera = hurdle - 700.0
	for i in 5:
		game.advance(t.DT)
	t.check(game.trip[0] > 0.0, "a hurdle trips you")
	game.x[3] = game.camera - 20.0
	game.advance(t.DT)
	t.check(game.bubble[3], "off the back is a bubble")
	game.x[1] = game.gate - 2.0
	game.y[1] = 0.0
	game.advance(t.DT)
	t.check(game.seats.points[1] == 1, "the first at the gate gets it")
	t.check(not game.bubble[3], "and bubbles burst")
	game.free()


## Somebody with a perfect thumb gets through every track without a scratch.
func _steady(t: RefCounted) -> void:
	for number in 6:
		how = "good"
		ages = ["24", "24", "24", "24"]
		var game: Node = t.open("keep_up", number + 50)
		step(game)
		for thumb: RefCounted in game.thumbs:
			thumb.timing = 0.0
			thumb.slip = 0.0
		while not game.hud.is_open() and game.clock < 90.0 and game.phase != Game.LOBBY:
			step(game)
			for seat in [1, 2, 3]:
				game.bubble[seat] = true  # alone, so nobody lands on their head
		t.check(game.facts.pits == 0 and game.facts.stumbles == 0, "every track can be run, %s" % game.facts)
		game.free()


func pose(game: Node) -> void:
	for i in 60 * 60:
		step(game)
		if game.gates > 0 and game.bubble.count(true) == 1 and game.pads.any(func(pad: Dictionary) -> bool: return pad.from > game.camera + 200.0 and pad.to < game.camera + 560.0):
			break
