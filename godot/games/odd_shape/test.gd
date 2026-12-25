extends RefCounted

const OddShape := preload("res://games/odd_shape/odd_shape.gd")

## Seconds to look at one shape and to react and tap, and how often a hard
## difference is misjudged. Rough estimates, not measurements.
const LOOK := {"10": 0.085, "20": 0.055, "24": 0.055, "50": 0.075}
const REACT := {"10": 0.85, "20": 0.55, "24": 0.55, "50": 0.75}
const BLUR := {"10": 0.07, "20": 0.03, "24": 0.03, "50": 0.055}

## Set by tests/ages.gd to play with human limits; null finds it after 0.6 s.
var person: RefCounted
var _rng := RandomNumberGenerator.new()
var _wait := -1.0
var _helps := 0


## How much harder than a glance: large and plain differences jump out.
func _effort(game: Node) -> float:
	var much := 1.0
	match game.kind:
		OddShape.Odd.TURN: much = 60.0 / absf(game.by_much)
		OddShape.Odd.SIZE: much = 0.34 / game.by_much
		OddShape.Odd.GAP: much = 45.0 / game.by_much
		OddShape.Odd.DOT: much = 0.8
		OddShape.Odd.MIRROR: much = 1.8
	return much * (1.6 if game.mixed else 1.0)


func step(game: Node) -> void:
	game.advance(1.0 / 60)
	if game.over or game._shown > 0.0:
		_wait = -1.0
		return
	if _wait < 0.0:
		_wait = 0.6
		_helps = 0
		if person:
			# On average half the field is looked over before the odd one.
			var count: int = game.size.x * game.size.y
			_wait = REACT[person.age] + LOOK[person.age] * count * _effort(game) * _rng.randf_range(0.2, 1.6)
	if game._helps > _helps:
		_helps = game._helps
		_wait *= 0.6  # fewer left to look at
	_wait -= 1.0 / 60
	if _wait >= 0.0:
		return
	var place: int = game.answer
	if person and (person.slips() or _rng.randf() < BLUR[person.age] * (_effort(game) - 0.5)):
		place = _rng.randi() % (game.size.x * game.size.y)
	game.tap(place)


func run(t: RefCounted) -> void:
	for number in 8:
		var game: Node = t.play("odd_shape", number, 60.0)
		t.check(not game.over and game.found >= 40, "run %d goes on, %d found" % [number, game.found])
		game.free()

	var lost := 0
	for number in 8:
		var wild: Node = t.open("odd_shape", number)
		for frame in 60 * 90:
			wild.advance(t.DT)
			if frame % 12 == 0:
				wild.tap(wild.rng.randi() % (wild.size.x * wild.size.y))
		lost += int(wild.over)
		wild.free()
	t.check(lost == 8, "tapping everywhere loses, %d of 8" % lost)

	var game: Node = t.open("odd_shape", 6)
	var seen := {}
	for number in range(1, 200):
		game.level = 1 + number % 60
		var before: int = game.kind
		game._deal()
		seen[game.kind] = true
		t.check(number == 1 or game.kind != before, "a new kind of difference each time")
		t.check(game.answer >= 0 and game.answer < game.size.x * game.size.y, "the odd one is in the field")
		match game.kind:
			OddShape.Odd.TURN: t.check(absf(game.by_much) >= OddShape.LEAST_TURN - 0.01, "a turn can be seen")
			OddShape.Odd.SIZE: t.check(game.by_much >= OddShape.LEAST_SIZE - 0.001, "a size can be seen")
			OddShape.Odd.GAP: t.check(game.by_much >= OddShape.LEAST_GAP - 0.01, "a gap can be seen")
		if game.mixed:
			t.check(game.kind != OddShape.Odd.TURN, "turns are never mixed")
	t.check(seen.size() == 5, "all five differences turn up")

	game.restart()
	for frame in 60 * 60:
		game.advance(t.DT)
	t.check(game.faded.size() == 4 and not game.answer in game.faded, "help fades wrong shapes only")
	t.check(not game.over, "the clock waits for the first find")
	game.tap(game.answer)
	t.check(game.score == 1, "a slow find pays one")
	for frame in 40:
		game.advance(t.DT)
	game.tap(game.answer)
	t.check(game.score == 3, "a quick find pays two")
	for frame in 40:
		game.advance(t.DT)
	var had: float = game.clock
	var bad: int = (game.answer + 1) % (game.size.x * game.size.y)
	for i in 3:
		game.tap(bad)
	t.check(is_equal_approx(game.clock, had - OddShape.FINE), "the same wrong shape costs once")
	for frame in 60 * 40:
		game.advance(t.DT)
	t.check(game.over, "doing nothing runs out the clock")
	game.free()
