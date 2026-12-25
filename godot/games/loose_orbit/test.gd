extends RefCounted

## 0 takes only the next ring, 1 also takes long shots it happens to see.
var greed := 1
## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
var _seen := 0
var _on := -1  # the landing already planned for
var _aim := 1
var _ready := false
var _off := 0.0
var _noise := RandomNumberGenerator.new()
var _wait := 3


## Lets go a few frames after a hit comes into line, as a person would.
func step(game: Node) -> void:
	game.advance(1.0 / 60)
	if game.over or game.flying:
		_seen = 0
		_on = -1
		return
	if person:
		_play_as_person(game)
		return
	var hit: int = game.predict()
	_seen = _seen + 1 if hit == 1 or (greed > 0 and hit > 1) else 0
	if _seen >= _wait:
		_seen = 0
		_wait = _noise.randi_range(2, 5)
		game.tap()


## Picks a ring after landing, then lets go when its middle lines up.
func _play_as_person(game: Node) -> void:
	if _on != game.landings:
		_on = game.landings
		_ready = false
		_aim = 2 if _on > 2 and _noise.randf() < 0.25 and _clear(game) else 1
		_off = _noise.randf_range(0.15, 0.4) if person.slips() else 0.0
	var left: float = _until(game, _aim)
	if not _ready:
		# Too soon after landing to react, so take the next lap.
		_ready = left > person.limits.track + 0.1
	elif person.press_in(left + _off):
		game.tap()


func _lap(game: Node) -> float:
	return TAU * game.rings[0].r / game.pace()


## Seconds until the way out points at the middle of a ring.
func _until(game: Node, index: int) -> float:
	var way: Vector2 = game.centre(index, 0.4) - game.centre(0, 0.2)
	var wanted: float = way.angle() - game.spin * acos(clampf(game.rings[0].r / way.length(), -1, 1))
	var turn: float = fposmod(game.spin * (wanted - game.angle) + 0.9, TAU) - 0.9
	return turn * game.rings[0].r / game.pace()


## True when the ring after next can be seen past the next one.
func _clear(game: Node) -> bool:
	var way: Vector2 = game.centre(2) - game.pos
	var near: Vector2 = game.centre(1) - game.pos
	return absf(near.cross(way.normalized())) > game.rings[1].r + 30.0


func run(t: RefCounted) -> void:
	var landed: Array[int] = []
	var points: Array[int] = []
	for number in 14:
		var game: Node = t.play("loose_orbit", number, 25.0)
		landed.append(game.landings)
		points.append(game.score)
		game.free()
	landed.sort()
	points.sort()
	t.check(landed[1] >= 12, "a fair player gets going, landings %s score %s" % [landed, points])

	var idle: Node = t.open("loose_orbit")
	for frame in 60 * 30:
		idle.advance(t.DT)
	t.check(not idle.over, "the first ring waits")
	while idle.predict() != 1:
		idle.advance(t.DT)
	idle.tap()
	for frame in 60 * 30:
		idle.advance(t.DT)
	t.check(idle.landings >= 1 and idle.over, "a later ring closes on an idle player")
	idle.free()

	var back: Node = t.open("loose_orbit")
	for miss in 2:
		while back.predict() != 0:
			back.advance(t.DT)
		back.tap()
		while back.flying and not back.over:
			back.advance(t.DT)
		t.check(back.over == (miss == 1), "only the first early miss is taken back")
	back.free()

	var fell := 0
	for number in 10:
		var wild: Node = t.open("loose_orbit", number)
		for frame in 60 * 12:
			wild.advance(t.DT)
			if frame % 37 == 36:
				wild.tap()
		fell += int(wild.over)
		wild.free()
	t.check(fell == 10, "careless tapping loses, %d of 10" % fell)

	# Every ring can be reached from the one before, and predict() tells the truth.
	var tour: Node = t.open("loose_orbit", 4)
	for hop in 60:
		var frames := 0
		while tour.predict() != 1 and frames < 600 and not tour.over:
			tour.advance(t.DT)
			frames += 1
		var before: int = tour.landings
		tour.tap()
		while tour.flying and not tour.over:
			tour.advance(t.DT)
		t.check(tour.landings == before + 1, "ring %d can be reached" % hop)
		if tour.over:
			break
	tour.free()
