extends RefCounted

const Turntable := preload("res://games/turntable/turntable.gd")

## How slowly a person turns a shape in the mind, against a 20-year-old, and
## how often a harder one is misjudged. Rough estimates, not measurements.
const SLOW := {"10": 1.45, "20": 1.0, "24": 1.0, "50": 1.35}
const MUDDLE := {"10": 0.10, "20": 0.05, "24": 0.05, "50": 0.07}

## Set by tests/ages.gd to play with human limits; null sees the answer at once.
var person: RefCounted
var _rng := RandomNumberGenerator.new()
var _plan: Array[Vector2i] = []
var _for := -1
var _wait := 0.0


## Turns that bring the nearest fitting stand to the front.
static func solve(game: Node) -> Array[Vector2i]:
	var came := {game.stand: null}
	var queue: Array[int] = [game.stand]
	while not queue.is_empty():
		var at: int = queue.pop_front()
		if game.fits(at):
			var path: Array[Vector2i] = []
			while came[at] != null:
				path.push_front(came[at][1])
				at = came[at][0]
			return path
		for way: Vector2i in Turntable.WAYS:
			var to := Turntable.turned(at, way)
			if not came.has(to):
				came[to] = [at, way]
				queue.append(to)
	return []


func step(game: Node) -> void:
	game.advance(1.0 / 60)
	if game.over or game.phase != Turntable.READY:
		return
	var turn: int = game.solved * 100 + game.misses * 10 + game.level * 10000
	if _for != turn:
		_for = turn
		_plan = solve(game)
		_wait = 0.5
		if person:
			var count: int = game.cubes.size()
			_wait = (1.3 + 0.22 * count + 0.8 * _plan.size()) * SLOW[person.age] * _rng.randf_range(0.7, 1.4)
			if person.slips() or _rng.randf() < MUDDLE[person.age] * (count + _plan.size()) / 6.0:
				_plan.append(Turntable.WAYS[_rng.randi() % 4])
	_wait -= 1.0 / 60
	if _wait > 0.0:
		return
	_wait = 0.35 if person else 0.25
	if _plan.is_empty():
		game.lock()
	else:
		game.turn(_plan.pop_front())


func run(t: RefCounted) -> void:
	t.check(Turntable.stands().size() == 24, "24 stands")
	for way: Vector2i in Turntable.WAYS:
		for how in 24:
			t.check(Turntable.turned(Turntable.turned(how, way), -way) == how, "a turn can be undone")

	for number in 6:
		var game: Node = t.play("turntable", number, 60.0)
		t.check(not game.over and game.score == game.solved * 2, "run %d goes on, %d points for %d" % [number, game.score, game.solved])
		game.free()

	var game: Node = t.open("turntable", 9)
	var slowest := 0
	for number in range(1, 41):
		game.level = number
		var began := Time.get_ticks_usec()
		game._deal()
		slowest = maxi(slowest, Time.get_ticks_usec() - began)
		var ways := 0
		for how in 24:
			ways += int(game.fits(how))
		t.check(ways >= 1 and ways <= 8, "sculpture %d fits %d ways" % [number, ways])
		t.check(not game.fits(game.stand), "sculpture %d needs a turn" % number)
		t.check(solve(game).size() == game.fewest, "sculpture %d has a true fewest" % number)
		t.check(game.cubes.size() == Turntable.size_at(number), "sculpture %d has its cubes" % number)
	print("      turntable: slowest deal %.1f ms" % (slowest / 1000.0))

	# A wrong answer costs time but not the puzzle; two bring an easier one.
	game.restart()
	game.level = 6
	game.solved = 5
	game._deal()
	var before: Array = game.cubes.duplicate()
	for i in 2:
		for frame in 30:
			game.advance(t.DT)
		game.lock()
		for frame in 90:
			game.advance(t.DT)
		if i == 0:
			t.check(game.cubes == before and game.misses == 1, "a miss keeps the sculpture")
	t.check(game.level == 4 and game.misses == 0, "two misses bring an easier one")
	t.check(game.score == 0, "misses pay nothing")
	for frame in 60 * 50:
		game.advance(t.DT)
	t.check(game.over, "doing nothing runs out the clock")
	game.free()
