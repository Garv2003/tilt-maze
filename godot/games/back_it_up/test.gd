extends RefCounted

const Game := preload("res://games/back_it_up/back_it_up.gd")
const Rig := preload("res://games/back_it_up/rig.gd")
const Yard := preload("res://games/back_it_up/yard.gd")

var person: RefCounted
var _near := 0
var _level := -1
var _job := 0
var _fix := 0.0  # still to pull forward
var _tried := 0.0


## Follows the way in backwards, and pulls forward when it goes wrong.
func step(game: Node) -> void:
	if game.level != _level or game.job != _job or game.backed == 0.0:
		_level = game.level
		_job = game.job
		_near = 0
		_fix = 0.0
		if game.backed == 0.0:
			_tried = 0.0
	_tried += 1.0 / 60
	if game.parked:
		game.advance(1.0 / 60)
		return
	if _tried > 25.0:
		# Hopelessly wedged: a person begins again.
		game.restart()
		return
	var way := _drive(game)
	game.advance(1.0 / 60, person.steer(way) if person != null else way)


func _drive(game: Node) -> Vector2:
	var rig: RefCounted = game.rig
	var path: Array = game.yard.path
	var axle: Vector2 = rig.axle()
	var best := 99.0
	for i in range(maxi(0, _near - 25), mini(path.size(), _near + 25)):
		var gap := Vector2(path[i].x, path[i].y).distance_to(axle)
		if gap < best:
			best = gap
			_near = i
	var goal: Vector4 = path[_near]
	var side := (axle - Vector2(goal.x, goal.y)).dot(Vector2.from_angle(goal.z + PI / 2.0))
	var turn := wrapf(rig.trailer - goal.z, -PI, PI)
	var fold := wrapf(goal.w - goal.z, -PI, PI)
	var last := path.size() - 1 - _near
	if _fix > 0.0:
		_fix -= 1.0 / 60
		if _fix < 1.0 and absf(game.pace) < 0.05:
			_fix = 0.0
		# Forwards the trailer straightens by itself: steer the truck to the line.
		var aim := clampf(goal.z - side * 0.5 - rig.truck, -0.6, 0.6)
		return Vector2(-clampf(aim / Rig.TURN, -1, 1), 1.0)
	if absf(rig.fold()) > 0.92 or last < 40 and (absf(side) > 0.34 or absf(turn) > 0.35) or game._touching or game.off().y < -0.2:
		_fix = 1.3
	var want: float = clampf(fold + Rig.TAIL * 1.2 * (turn - 0.6 * side), -0.75, 0.75)
	var hard: float = 2.6 if person == null else 1.3
	var bend: float = Rig.BASE * (sin(rig.fold()) / Rig.TAIL + hard * (rig.fold() - want))
	var pace := -1.0 if person == null else -0.75
	return Vector2(-clampf(atan(bend) / Rig.TURN, -1, 1), pace)


func pose(game: Node) -> void:
	game.open_level(12)
	for frame in 60 * 4:
		step(game)
	game.refresh()


func run(t: RefCounted) -> void:
	var game: Node = t.open("back_it_up", 1)
	var perfect := 0
	var most := 0.0
	for level in range(1, 13):
		game.open_level(level)
		var time := 0.0
		while not game.done and time < 90.0:
			step(game)
			time += t.DT
		most = maxf(most, time)
		t.check(game.done, "day %d can be reached" % level)
		perfect += game.earned
		game.hud._close_panel(true)
	t.check(perfect >= 100, "one sweep is enough, %d of 108 stars, longest %.0f s" % [perfect, most])

	# Reversing undoes driving forwards.
	var rig := Rig.new()
	rig.wheels = 0.4
	for i in 60:
		rig.roll(0.03)
	for i in 60:
		rig.roll(-0.03)
	t.check(rig.hitch.length() < 0.05 and absf(rig.trailer - PI / 2.0) < 0.03, "the way back is the way there")
	for i in 400:
		rig.roll(-0.03)
	t.check(absf(rig.fold()) <= Rig.FOLD + 0.01, "the trailer folds only so far")

	game.open_level(6)
	game.yard.blocks.append({"at": game.rig.tail() - Vector2.from_angle(game.rig.trailer) * 1.5, "turn": 0.0, "size": Vector2.ONE, "kind": 0})
	for frame in 120:
		game.advance(t.DT, Vector2(0, -1))
	t.check(game.bumps == 1 and game.stars == 2, "leaning on a crate costs one star, not more")
	for frame in 60:
		game.advance(t.DT, Vector2(0, 1))
	t.check(game.stars == 1, "pulling forward costs another")
	game.free()
