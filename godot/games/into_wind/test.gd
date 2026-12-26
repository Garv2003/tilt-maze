extends RefCounted

const Game := preload("res://games/into_wind/into_wind.gd")
const Boat := preload("res://games/into_wind/boat.gd")

var person: RefCounted
var blind := false  # points straight at the buoy, whatever the wind does


## Zigzags up and sails straight down.
func step(game: Node) -> void:
	var goal: Vector2 = game.goals[mini(game.rounded, 3)]
	var steer: float = game.boat.helm(goal, game.rocks)
	if blind:
		var to: Vector2 = goal - game.boat.at
		steer = clampf(wrapf(atan2(to.x, to.y) - game.boat.way, -PI, PI) * 2.0, -1, 1)
	elif person != null:
		steer = clampf(steer * person.pace() / 2.6, -1, 1)
	game.advance(1.0 / 60, person.steer(Vector2(steer, 0)).x if person != null else steer)


func pose(game: Node) -> void:
	game.open_level(4)
	for frame in 60 * 6:
		step(game)
	game.refresh()


func run(t: RefCounted) -> void:
	t.check(Boat.filled(0.3) == 0.0 and Boat.filled(-0.3) == 0.0, "no sailing into the wind")
	t.check(Boat.filled(1.6) > Boat.filled(0.8) and Boat.filled(0.8) > 0.6, "bearing away is faster")
	var game: Node = t.open("into_wind", 1)
	var wins := 0
	var most := 0.0
	for level in range(1, 11):
		game.open_level(level)
		t.check(game.pace_time < 90.0, "the other boat finishes race %d, %.0f s" % [level, game.pace_time])
		most = maxf(most, game.pace_time)
		while not game.over:
			step(game)
		wins += int(game.won)
		game.hud._close_panel(true)
	t.check(wins >= 9, "a good sailor wins %d of 10, longest %.0f s" % [wins, most])

	# After a win one's own run is the boat to beat.
	game.open_level(1)
	while not game.over:
		step(game)
	var own: float = game.pace_time
	game.hud._close_panel(true)
	game.restart()
	t.check(game._mine and own == game.pace_time and game._ghost.size() > 100, "the ghost is the best run")
	while not game.over:
		game.advance(t.DT, 0.0)
	t.check(not game.won, "doing nothing loses")
	game.free()

	game = t.open("into_wind", 2)
	blind = true
	game.open_level(1)
	while not game.over:
		step(game)
	blind = false
	t.check(not game.won, "pointing at the buoy loses")
	game.free()
