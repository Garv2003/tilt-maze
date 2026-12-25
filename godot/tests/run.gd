extends SceneTree
## Headless checks. Run: godot --headless --path godot -s tests/run.gd

const Tilt := preload("res://shared/tilt.gd")
const Level := preload("res://games/maze/level.gd")
const Marble := preload("res://games/maze/physics.gd")
const Stack := preload("res://games/stack/stack.gd")

var _failed := 0


func _init() -> void:
	_test_tilt()
	_test_stack()
	_test_levels()
	print("FAILED: %d" % _failed if _failed else "ALL PASSED")
	quit(1 if _failed else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FAIL  ", what)


## A 5 degree lean must read as 5 degrees however the phone is held.
func _test_tilt() -> void:
	var small := deg_to_rad(5)
	for degrees in [0, 45, 75, 90, 135, 180]:
		var pitch := deg_to_rad(degrees)
		var rest := Vector3(0, -sin(pitch), -cos(pitch))
		var side := rest * cos(small) + Vector3.RIGHT * sin(small)
		var forward := Vector3(0, -sin(pitch + small), -cos(pitch + small))
		_check(Tilt.lean(rest, side).is_equal_approx(Vector2(small, 0)), "right lean at %d" % degrees)
		_check(Tilt.lean(rest, forward).is_equal_approx(Vector2(0, small)), "down lean at %d" % degrees)
	for x in [-1.0, 1.0]:
		var rest := Vector3(x, 0, 0)
		var down := Vector3(x * cos(small), -sin(small), 0)
		var right := Vector3(x * cos(small), 0, x * sin(small))
		_check(Tilt.lean(rest, down).is_equal_approx(Vector2(0, small)), "down lean on side %d" % x)
		_check(Tilt.lean(rest, right).is_equal_approx(Vector2(small, 0)), "right lean on side %d" % x)
	_check(Tilt.lean(Vector3.DOWN, Vector3.DOWN) == Vector2.ZERO, "no lean at rest")


func _test_stack() -> void:
	var under := Rect2(0, 0, 3, 3)
	_check(Stack.landed(Rect2(1, 0, 3, 3), under) == Rect2(1, 0, 2, 3), "overhang is cut")
	_check(Stack.landed(Rect2(-1, 0, 3, 3), under) == Rect2(0, 0, 2, 3), "overhang is cut on the left")
	_check(Stack.landed(Rect2(0.05, 0, 3, 3), under).is_equal_approx(under), "near miss snaps")
	_check(not Stack.landed(Rect2(3.5, 0, 3, 3), under).has_area(), "miss is a miss")


## Every level must be finished by an autopilot, inside par, without a fall or
## the marble sinking into a wall.
func _test_levels() -> void:
	var sources := Level.load_all()
	_check(sources.size() == 100, "100 levels")
	var slowest := 0.0
	for source in sources:
		var level := Level.new(source)
		var result := _solve(level)
		_check(result.ended == "won", "%s: %s" % [level.id, result.ended])
		_check(result.seconds <= level.par, "%s: %.1fs is over par %.1f" % [level.id, result.seconds, level.par])
		_check(result.overlap < 0.02, "%s: sank %.3f into a wall" % [level.id, result.overlap])
		slowest = maxf(slowest, result.seconds)
	print("levels: %d driven, slowest %.1fs" % [sources.size(), slowest])


func _solve(level: Level) -> Dictionary:
	var route := _route(level)
	var marble := Marble.new()
	marble.pos = level.start
	var overlap := 0.0
	var next := 0
	for frame in 120 * 60:
		var target := route[mini(next, route.size() - 1)]
		marble.step_frame(level.walls, (target - marble.pos).normalized() * 0.55, 1.0 / 60)
		for wall in level.walls:
			var gap := marble.pos.distance_to(marble.pos.clamp(wall.position, wall.end))
			overlap = maxf(overlap, Marble.RADIUS - gap)
		if marble.pos.distance_to(target) < 0.45:
			next += 1
		var ended := "won" if level.won(marble.pos) else "fell" if level.fell(marble.pos) else ""
		if ended != "":
			return {"ended": ended, "seconds": (frame + 1) / 60.0, "overlap": overlap}
	return {"ended": "timed out", "seconds": 120.0, "overlap": overlap}


## Shortest pit-free path, as cell centres.
func _route(level: Level) -> Array[Vector2]:
	var from := Vector2i(level.start)
	var goal := Vector2i(level.goal)
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty() and not came.has(goal):
		var at: Vector2i = queue.pop_front()
		for way in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var to: Vector2i = at + way
			if not came.has(to) and level.grid[to.y][to.x] not in ["#", "O"]:
				came[to] = at
				queue.append(to)
	var route: Array[Vector2] = [level.goal]
	if came.has(goal):
		var at: Vector2i = came[goal]
		while at != from:
			route.push_front(Vector2(at) + Vector2(0.5, 0.5))
			at = came[at]
	return route
