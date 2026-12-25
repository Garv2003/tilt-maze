extends RefCounted

const GhostStep := preload("res://games/ghost_step/ghost_step.gd")
const COLS := GhostStep.COLS

## Ghosts whose way a person keeps in mind; the rest are only seen coming.
## Rough estimates, not measurements.
const SPAN := {"10": 2.5, "20": 4.0, "24": 4.0, "50": 3.0}

## Set by tests/ages.gd to play with human limits; null knows every ghost.
var person: RefCounted
var _wait := 0.0
var _path: Array[Vector2] = []
var _lap := -1
var _ghosts := -1
var _blind := 0.0


func step(game: Node) -> void:
	_wait -= 1.0 / 60
	_blind -= 1.0 / 60
	if _wait <= 0.0 or _lap != game.laps or _ghosts != game.ghosts.size():
		_lap = game.laps
		_ghosts = game.ghosts.size()
		_wait = 0.4 if person else 0.2
		if person and person.slips():
			_blind = 0.6  # heads straight for the ring without looking
		_plan(game)
	var target: Vector2 = game.ring
	if not _path.is_empty() and _blind <= 0.0:
		if game.pos.distance_to(_path[0]) < 26.0 and _path.size() > 1:
			_path.pop_front()
		target = _path[0]
	var gap: Vector2 = target - game.pos
	var want := (gap / 40.0).limit_length(1.0)
	if person:
		want = (gap / 60.0 * minf(1.0, person.pace() / 2.0)).limit_length(1.0)
		want = person.steer(_dodge(game, want))
	else:
		want = _dodge(game, want)
	game.advance(1.0 / 60, want)


## Steers off a ghost that is about to be touched.
func _dodge(game: Node, want: Vector2) -> Vector2:
	if game.safe > 0.25:
		return want
	var push := Vector2.ZERO
	for ghost in game.ghosts:
		var away: Vector2 = game.pos - game.ghost_at(ghost, 0.12 if person == null else 0.3)
		if away.length() < 95.0:
			push += away.normalized() * (1.0 - away.length() / 95.0) * 3.0
	return (want + push).limit_length(1.0)


## The quickest route through space and time. A person plans around the newest
## ghosts, as many as they can hold in mind.
func _plan(game: Node) -> void:
	_path.clear()
	var all: Array = game.ghosts
	if person:
		var some: Array[Dictionary] = []
		for i in all.size():
			if all.size() - i <= SPAN[person.age] or game.ghost_at(all[i]).distance_to(game.pos) < 200.0:
				some.append(all[i])
		game.ghosts = some
	var map: Dictionary = game.routes(game.pos, game.ghosts.size())
	game.ghosts = all
	var goal := Vector2i(game.ring / GhostStep.CELL)
	var best := -1
	var least := INF
	for at in map.when.size():
		if map.when[at] > 0:
			var cell := Vector2i(at % COLS, at / COLS)
			var cost: float = Vector2(cell - goal).length() * 10.0 + map.when[at] * 0.1
			if cost < least:
				least = cost
				best = at
	if best == -1:
		return
	var at := Vector2i(best % COLS, best / COLS)
	for beat in range(map.when[best], 0, -1):
		_path.push_front(GhostStep.middle(at))
		at = GhostStep.came_from(map.beats, beat, at)


func run(t: RefCounted) -> void:
	var laps: Array[int] = []
	for number in 5:
		var game: Node = t.play("ghost_step", number, 30.0)
		laps.append(game.laps)
		game.free()
	laps.sort()
	t.check(laps[1] >= 10, "the bot reaches ten rings, got %s" % [laps])

	# Straight at every ring, ghosts or not.
	var lost := 0
	for number in 8:
		var wild: Node = t.open("ghost_step", number)
		for frame in 60 * 60:
			if wild.over:
				break
			wild.advance(t.DT, (wild.ring - wild.pos).normalized())
		lost += int(wild.over)
		wild.free()
	t.check(lost >= 7, "not looking loses, %d of 8" % lost)

	var game: Node = t.open("ghost_step", 3)
	var path := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(20, 0)])
	t.check(GhostStep.spot(path, 0.05).is_equal_approx(Vector2(10, 0)), "a ghost walks its way")
	t.check(GhostStep.spot(path, 0.15).is_equal_approx(Vector2(10, 0)), "and comes back")
	while game.laps < 1:
		game.advance(t.DT, (game.ring - game.pos).normalized())
	t.check(game.ghosts.size() == 1 and game.safe > 0.0, "a ring makes a ghost, harmless at first")
	var spares: int = game.spares
	for frame in 60 * 8:
		game.advance(t.DT, ((game.ghost_at(game.ghosts[0]) if not game.ghosts.is_empty() else game.pos) - game.pos) / 40.0)
	t.check(game.spares == spares - 1 and game.ghosts.is_empty(), "a touch costs a spare and removes the ghost")
	var began := Time.get_ticks_usec()
	for i in 8:
		game.ghosts.append({"way": game._way, "close": false})
	game._new_lap()
	print("      ghost_step: a ring is placed in %.1f ms" % ((Time.get_ticks_usec() - began) / 1000.0))
	game.free()
