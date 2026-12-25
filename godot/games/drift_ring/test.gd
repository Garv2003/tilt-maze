extends RefCounted

const DriftRing := preload("res://games/drift_ring/drift_ring.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
## Where across the road it aims before letting go: higher drifts longer.
var greed := 0.0
var _hold := false
var _want := false
var _odd := false
var _to_change := INF  # seconds until the finger follows


func _decide(game: Node) -> bool:
	if greed == 0.0 and person == null:
		return wants(game, 0, 0.0)
	return daring(game, greed if person == null else 0.45)


func step(game: Node) -> void:
	# Thinks thirty times a second.
	_odd = not _odd
	if _odd:
		_want = _decide(game)
	var want := _want
	if person == null:
		_hold = want
	elif want != _hold:
		if _to_change == INF:
			_to_change = 0.05 + (0.25 if person.slips() else 0.0)
		_to_change -= 1.0 / 60
		if person.press_in(_to_change):
			_hold = want
			_to_change = INF
	else:
		_to_change = INF
	game.advance(1.0 / 60, _hold)


## Looks a little ahead: turn when going straight would drift outwards.
static func wants(game: Node, side: int, longer: float) -> bool:
	var car: Dictionary = game.cars[side]
	var ahead: float = 0.75 + 0.22 * game.speed() * 0.6
	var to: Vector2 = car.at + DriftRing.heading(car.way) * ahead
	var place: Dictionary = game.where(to)
	return place.off > (-longer if car.last else 0.12)


## Keeps drifting while there is road left to drift on.
static func daring(game: Node, spare: float) -> bool:
	var car: Dictionary = game.cars[0]
	var edge: float = game.half_width() - spare
	if not car.last:
		# Waits for the points of the last drift, if there is time.
		return drives(game, car, 0.0, 1.0) > edge * (0.35 if car.bank == 0 else 0.75)
	var on := drives(game, car, 0.35, 0.6)
	if on < -edge:
		return false
	# Sliding wide with the bend not yet over: let go and turn in again.
	return not (on > edge and car.held > 2.0)


## How far off the middle the car ends after holding and then going straight.
static func drives(game: Node, car: Dictionary, holding: float, straight: float) -> float:
	var at: Vector2 = car.at
	var way: float = car.way
	var bend: float = car.bend
	var held: float = car.held
	var gone := 0.0
	while gone < holding + straight:
		gone += 0.25
		held += 0.25
		var to: float = DriftRing.sharpness(held) if gone <= holding else 0.0
		bend = lerpf(bend, to, 1.0 - exp(-0.25 / DriftRing.EASE))
		way -= bend * 0.25
		if gone > holding:
			way += maxf(0.0, DriftRing.heading(way).angle_to(game.where(at).way)) * (1.0 - exp(-0.25 / DriftRing.BACK))
		at += DriftRing.heading(way) * 0.25
	return game.where(at).off


func run(t: RefCounted) -> void:
	var laps: Array[int] = []
	for number in 1:
		var game: Node = t.play("drift_ring", number, 62.0)
		laps.append(game.laps)
		game.free()
	print("  drift_ring: laps %s" % [laps])
	t.check(laps.min() >= 10, "a good player drives ten laps, %s" % [laps])

	# Longer drifts pay more.
	var scores := [0, 0, 0]
	for style in [0, 2]:
		var game: Node = t.open("drift_ring", 1)
		var bot: RefCounted = get_script().new()
		bot.greed = [0.0, 0.1, 0.25, 0.4][style]
		while game.laps < 6 and not game.over and game.clock < 100.0:
			bot.step(game)
		scores[style] = game.score
		game.free()
	print("  drift_ring: short and long drifts score %s" % [scores])
	t.check(scores.max() > scores[0], "drifting longer scores more, %s" % [scores])

	for hold in [false, true]:
		var game: Node = t.open("drift_ring", 1)
		for frame in 60 * 12:
			game.advance(t.DT, hold)
		t.check(not game.over and game.spares == DriftRing.SPARES, "going off costs nothing in the first laps")
		game.laps = DriftRing.LESSON
		for frame in 60 * 30:
			game.advance(t.DT, hold)
		t.check(game.over, "never changing loses later")
		game.free()

	var game: Node = t.open("drift_ring", 3)
	for which in DriftRing.TRACKS.size():
		game._lay(which)
		t.check(absf(game.where(Vector2(2.75, 0)).off) < 0.02, "track %d passes the start" % which)
		t.check(game.where(Vector2(2.75, 0)).way.y < -0.99, "and runs the right way there")
	game.duel.two = true
	game.restart()
	for frame in 60 * 90:
		if game.over:
			break
		game.advance(t.DT, wants(game, 0, 0.0), wants(game, 1, 0.0) and frame % 5 > 0)
	t.check(game.over and game.duel.points.max() == DriftRing.RACE, "a race of two ends, %s" % [game.duel.points])
	game.free()
