extends RefCounted

const Game := preload("res://games/ski_line/ski_line.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
## True takes the fast lane beside the inner pole.
var greedy := true


func step(game: Node) -> void:
	var way := _steer(game)
	game.advance(1.0 / 60, person.steer(Vector2(way, 0)).x if person else way)


## Follows the clear line, a little ahead of the skier.
func _steer(game: Node) -> float:
	var before: Vector2 = game._from
	before.x += _lane(game.gates[0].x - before.x, game.gates[0].half) if game.passed > 0 else 0.0
	# People look further ahead, by as much as they are late.
	var ahead: float = game.speed * (0.22 + (person.limits.track * 1.5 if person else 0.0))
	var target := 0.0
	for i in 2:
		var gate: Dictionary = game.gates[i]
		var way: float = game.gates[i + 1].x - gate.x
		var here := Vector2(gate.x + _lane(way, gate.half), gate.at)
		target = Game.line_between(before, here, game.at + ahead)
		if game.at + ahead < here.y:
			break
		before = here
	return clampf(atan((target - game.x) / ahead) / Game.MOST_TURN, -1, 1)


func _lane(way: float, half: float) -> float:
	return signf(way) * (half - 0.45) if greedy and not person else 0.0


func run(t: RefCounted) -> void:
	var safe: Array[int] = []
	var bold: Array[int] = []
	for number in 20:
		greedy = number % 2 == 1
		var game: Node = t.open("ski_line", number)
		for frame in 60 * (70 if number < 2 else 25):
			step(game)
		t.check(not game.over and game.missed == 0, "run %d greedy %s: %d gates, %d missed" % [number, greedy, game.passed, game.missed])
		if number >= 2:
			(bold if greedy else safe).append(game.score)
		game.free()
	t.check(bold.min() > safe.max() * 1.5, "fast lanes pay: %s against %s" % [bold, safe])

	for number in 10:
		var idle: Node = t.open("ski_line", number)
		for frame in 60 * 60:
			idle.advance(t.DT, 0.0)
		t.check(idle.over, "never steering loses")
		idle.free()

	var game: Node = t.open("ski_line", 2)
	game.x = game.gates[0].x + game.gates[0].half + 0.2
	game.at = game.gates[0].at - 0.01
	game.advance(t.DT, 0.0)
	t.check(game.passed == 1 and game.chain == 1, "brushing a pole counts")
	game.x = game.gates[0].x + game.gates[0].half + 0.6
	game.at = game.gates[0].at - 0.01
	game.advance(t.DT, 0.0)
	t.check(game.missed == 1 and not game.over, "one miss is allowed")
	game.speed = 20.0
	for frame in 30:
		game.advance(t.DT, 1.0)
	t.check(game.speed < 20.0, "a hard turn costs speed")
	game.free()

