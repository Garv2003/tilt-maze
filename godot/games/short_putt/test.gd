extends RefCounted

const Golf := preload("res://games/short_putt/short_putt.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted

var _wait := 0
var _shot := Vector2.ZERO
var _posts := PackedVector2Array()  # places to turn a corner
var _far := PackedFloat32Array()  # their distance to the cup
var _for := {}


## Looks at the ball, aims for a moment, then putts.
func step(game: Node) -> void:
	if game.can_putt():
		_wait += 1
		if _wait == 10:
			_shot = think(game)
		elif _wait > 10:
			game._aim.pull = _shot
		if _wait == 55:
			_wait = 0
			game._aim.pull = Vector2.ZERO
			game.putt(_by_hand(_shot) if person else _shot)
	else:
		_wait = 0
	game.advance(1.0 / 60)


func _by_hand(shot: Vector2) -> Vector2:
	var shake: float = person.limits.shake
	var off: float = person._rng.randfn() * shake * 0.15
	if person.slips():
		off += 0.3
	return (shot.rotated(off) * (1.0 + person._rng.randfn() * shake * 0.4)).limit_length(1.0)


func clear_line(game: Node, from: Vector2, to: Vector2) -> bool:
	for wall in game.walls:
		var grown: Rect2 = wall.grow(0.21)
		if grown.has_point(from) or grown.has_point(to):
			return false
		var way := to - from
		var low := 0.0
		var high := 1.0
		for axis in 2:
			if absf(way[axis]) < 1e-6:
				if from[axis] <= grown.position[axis] or from[axis] >= grown.end[axis]:
					low = 2.0
				continue
			var a := (grown.position[axis] - from[axis]) / way[axis]
			var b := (grown.end[axis] - from[axis]) / way[axis]
			low = maxf(low, minf(a, b))
			high = minf(high, maxf(a, b))
		if low < high:
			return false
	return true


## Works out the shortest way to the cup from every corner.
func _study(game: Node) -> void:
	if _for == game.data:
		return
	_for = game.data
	_posts = PackedVector2Array([game.cup])
	for wall in game.walls:
		var out: Rect2 = wall.grow(0.5)
		for corner in [out.position, out.end, Vector2(out.position.x, out.end.y), Vector2(out.end.x, out.position.y)]:
			if Rect2(Vector2.ZERO, Golf.SIZE).grow(-0.25).has_point(corner):
				_posts.append(corner)
	_far.resize(_posts.size())
	_far.fill(1e9)
	_far[0] = 0.0
	var open: Array[int] = []
	open.assign(range(_posts.size()))
	while not open.is_empty():
		var near := open[0]
		for i in open:
			if _far[i] < _far[near]:
				near = i
		open.erase(near)
		if _far[near] > 1e8:
			break
		for i in open:
			var by := _far[near] + _posts[near].distance_to(_posts[i])
			if by < _far[i] and clear_line(game, _posts[near], _posts[i]):
				_far[i] = by


## Distance to the cup along the ground, and the corner to head for.
func _way(game: Node, from: Vector2) -> Array:
	var best := 1e9
	var to: Vector2 = game.cup
	for i in _posts.size():
		var by := _far[i] + from.distance_to(_posts[i]) + (0.0 if i == 0 else 1.5)
		if by < best and clear_line(game, from, _posts[i]):
			best = by
			to = _posts[i]
	return [best, to]


## A plain shot: towards the cup or the next corner, never off a wall on purpose.
func think(game: Node) -> Vector2:
	_study(game)
	var to: Vector2 = _way(game, game.ball)[1]
	var by: Vector2 = to - game.ball
	var length := by.length() + (1.0 if to == game.cup else 0.4)
	var speed := sqrt(2.0 * Golf.GRASS * length) / Golf.FAST
	var best := Vector2.ZERO
	var least := 1e9
	var turns := [0.0, -0.14, 0.14, -0.28, 0.28] if not game.slopes.is_empty() else [0.0]
	for turn in turns:
		for more in [1.0, 1.3, 1.7]:
			var shot: Vector2 = by.normalized().rotated(turn) * minf(speed * more, 1.0)
			var end: Dictionary = game.foresee(shot)
			var cost: float = -1.0 if end.sunk else _way(game, end.at)[0]
			if cost < least:
				least = cost
				best = shot
			if end.sunk:
				return best
	return best


## Strokes taken by the plain player, or 99.
func play_hole(game: Node) -> int:
	while not game.sunk and game.strokes < Golf.MOST:
		var shot := think(game)
		if not game.gates.is_empty():
			for go in 12:
				if game.foresee(shot).sunk or _way(game, game.foresee(shot).at)[0] < _way(game, game.ball)[0] - 1.0:
					break
				game._clock += 0.4
				shot = think(game)
		game.strokes += 1
		var end: Dictionary = game.foresee(shot)
		game._clock += end.seconds
		game.ball = end.at
		game.sunk = end.sunk
	return game.strokes if game.sunk else 99


func run(t: RefCounted) -> void:
	var game: Node = t.open("short_putt", 1)
	t.check(game._all.size() >= 36, "holes are shipped")
	for number in game._all.size():
		var from: Dictionary = game._all[number]
		game.load_hole(from)
		game.putt(Vector2.from_angle(from.ace[0]) * from.ace[1])
		for frame in 60 * 9:
			if not game.moving():
				break
			game.advance(t.DT)
		t.check(game.sunk and game.strokes == 1, "hole %d can be done in one" % number)
		t.check(from.par >= 2 and from.par <= 5, "hole %d has a fair par" % number)
	game.free()

	var scores: Array[int] = []
	for number in 4:
		var run_: Node = t.play("short_putt", number, 300.0)
		t.check(run_.over, "round %d ends" % number)
		scores.append(run_.score)
		run_.free()
	scores.sort()
	t.check(scores[0] >= 12, "a plain player scores near par, %s" % [scores])

	var wild: Node = t.open("short_putt", 2)
	for go in 200:
		if wild.can_putt():
			wild.putt(Vector2.from_angle(go * 2.4))
		for frame in 60:
			wild.advance(t.DT)
	t.check(wild.score < scores[0], "wild hitting scores less, %d" % wild.score)
	wild.free()
	t.check(Golf.worth(1, 3) == 6 and Golf.worth(3, 3) == 2 and Golf.worth(8, 3) == 0, "points")
