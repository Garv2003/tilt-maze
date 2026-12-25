extends RefCounted

const Game := preload("res://games/low_pass/low_pass.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
## True hugs the ground, false stays high.
var low := true


func step(game: Node) -> void:
	var row: Dictionary = game.rows[0]
	if row.depth < -Game.THICK * 0.36:
		row = game.rows[1]
	var to: Vector2 = row.low if low else row.high
	if person:
		# People fly at a middling height and go over the gates.
		if row.kind == Game.Kind.GATE:
			to = row.high
		elif row.kind == Game.Kind.TOWERS:
			to.y = 2.5
		else:
			to.y += 0.5
	elif low and row.kind != Game.Kind.GATE and row.depth > Game.speed_at(game.passed) * 0.7:
		to.y = Game.FLOOR
	if to.x == INF:
		to.x = game.at.x
	var off: Vector2 = to - game.at
	var pace: float = person.pace() if person else 8.0
	var steer := Vector2(off.x / Game.ACROSS, -off.y / Game.CLIMB) * pace
	game.advance(1.0 / 60, person.steer(steer) if person else steer.clampf(-1, 1))


func run(t: RefCounted) -> void:
	var safe: Array[int] = []
	var bold: Array[int] = []
	for number in 20:
		low = number % 2 == 1
		var game: Node = t.open("low_pass", number)
		for frame in 60 * (90 if number < 4 else 30):
			step(game)
		t.check(not game.over, "run %d low %s ended at row %d" % [number, low, game.passed])
		if number >= 4:
			(bold if low else safe).append(game.score())
		game.free()
	t.check(bold.min() > safe.max() * 2, "flying low pays: %s against %s" % [bold, safe])

	for steer in [Vector2.ZERO, Vector2(0, 1), Vector2(0, -1)]:
		for number in 5:
			var idle: Node = t.open("low_pass", number)
			for frame in 60 * 60:
				idle.advance(t.DT, steer)
			t.check(idle.over, "holding %s loses" % steer)
			idle.free()

	t.check(Game.times_at(0.4) == 5 and Game.times_at(6.0) == 1, "low is worth five times high")
	var game: Node = t.open("low_pass", 1)
	for frame in 60:
		game.advance(t.DT, Vector2(0, 1))
	t.check(not game.over and game.at.y < 0.41, "the ground can be skimmed")
	game.free()
