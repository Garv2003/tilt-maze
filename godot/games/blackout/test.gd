extends RefCounted

const Blackout := preload("res://games/blackout/blackout.gd")

## Straight stretches of path a person holds in mind, and seconds per step.
## Rough estimates, not measurements.
const SPAN := {"10": 4.5, "20": 6.5, "24": 6.5, "50": 5.5}
const PACE := {"10": 0.46, "20": 0.32, "24": 0.32, "50": 0.42}

## Set by tests/ages.gd to play with human limits; null remembers everything.
var person: RefCounted
var _rng := RandomNumberGenerator.new()
var _span := 0.0
var _known: Array[bool] = []  # per step of the path
var _for: Array[Vector2i] = []
var _lives := 0
var _wait := 0.0
var _bold := false


func step(game: Node) -> void:
	game.advance(1.0 / 60)
	if game.over or not game.ready_to_walk():
		return
	if person and _span == 0.0:
		_rng.seed = hash([person.age, game.path, "blackout"])
		_span = maxf(3.0, _rng.randfn(SPAN[person.age], 0.8))
	if _for != game.path or _lives != game.lives:
		var again: bool = _for == game.path
		_for = game.path.duplicate()
		_lives = game.lives
		_learn(game, again)
	if game.phase == Blackout.LIT and not _bold:
		return
	_wait -= 1.0 / 60
	if _wait > 0.0:
		return
	_wait = PACE[person.age] if person else 0.2
	var to: Vector2i = game.path[game.at + 1]
	if not _known[game.at + 1]:
		to = _guess(game)
	game.move(to - game.here())


## What stays in mind after a look at the rest of the path. Later stretches go
## first, and a slip can take any of them.
func _learn(game: Node, again: bool) -> void:
	if again:
		for i in range(game.at + 1, game.shown + 1):
			_known[i] = true
		_wait = 0.5
		return
	_known.clear()
	_known.resize(game.path.size())
	_known.fill(true)
	_wait = 0.5 if person else 0.2
	_bold = true
	if person == null:
		return
	var stretch := 0
	var way := Vector2i.ZERO
	var sure := true
	for i in range(game.at + 1, game.path.size()):
		var now: Vector2i = game.path[i] - game.path[i - 1]
		if now != way:
			way = now
			stretch += 1
			sure = not person.slips() and (stretch <= _span or _rng.randf() < pow(0.6, stretch - _span))
			_known[i] = sure
	# Sets off early only when the path feels easy.
	_bold = stretch <= _span - 2.0


## Someone unsure heads for the goal, which stays marked.
func _guess(game: Node) -> Vector2i:
	var best: Vector2i = game.path[game.at + 1]
	var least := INF
	for way: Vector2i in Blackout.WAYS:
		var to: Vector2i = game.here() + way
		if not game.inside(to) or to in game.path.slice(0, game.at + 1):
			continue
		var far: float = Vector2(to).distance_to(Vector2(game.path[-1])) + _rng.randf() * 1.6
		if far < least:
			least = far
			best = to
	return best


func run(t: RefCounted) -> void:
	for number in 10:
		var game: Node = t.play("blackout", number, 60.0)
		t.check(not game.over and game.level >= 8, "run %d goes on, level %d" % [number, game.level])
		game.free()

	var lost := 0
	for number in 8:
		var wild: Node = t.open("blackout", number)
		for frame in 60 * 60:
			wild.advance(t.DT)
			if frame % 20 == 0:
				wild.move(Blackout.WAYS[wild.rng.randi() % 4])
		lost += int(wild.over)
		wild.free()
	t.check(lost == 8, "guessing loses, %d of 8" % lost)

	var game: Node = t.open("blackout", 4)
	for number in range(1, 40):
		game.level = number
		game._deal()
		var want := Blackout.steps_at(number)
		t.check(game.path.size() == want + 1, "path %d has %d steps" % [number, game.path.size() - 1])
		for i in range(1, game.path.size()):
			t.check(Vector2(game.path[i]).distance_to(Vector2(game.path[i - 1])) == 1.0, "path %d is joined up" % number)
			t.check(game.path.find(game.path[i]) == i, "path %d never crosses itself" % number)

	# Early is double, late is not, and one mistake never costs two lives.
	game.restart()
	while game.phase != Blackout.LIT:
		game.move(Vector2i.UP)
		game.advance(t.DT)
	t.check(game.lives == Blackout.LIVES and game.at == 0, "moves during the show do nothing")
	game.move(game.path[1] - game.path[0])
	t.check(game.score == 2 and game.phase == Blackout.DARK, "an early start pays double and darkens the board")
	var bad := Vector2i.ZERO
	for way: Vector2i in Blackout.WAYS:
		if game.inside(game.here() + way) and not game.here() + way in game.path:
			bad = way
	for i in 4:
		game.move(bad)
	t.check(game.lives == Blackout.LIVES - 1 and game.phase == Blackout.LIT, "a flurry costs one life and shows the path")
	t.check(game.path[game.at + 1] - game.here() != bad, "the walker stays put")
	game.free()
