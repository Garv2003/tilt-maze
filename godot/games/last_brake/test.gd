extends RefCounted

const Game := preload("res://games/last_brake/last_brake.gd")
const Save := preload("res://shared/save.gd")

var how := "good"
var _dt := 1.0 / 60
var _wait := 0.0
var _slide := 0
var _aim := 0.0
var _rng := RandomNumberGenerator.new()


## One frame, with a simulated person in the first corner who misjudges the
## distance by about a metre and leaves a little room for that.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.seats.human[0]:
		_act(game)
	game.advance(_dt)


func _act(game: Node) -> void:
	var seats: Control = game.seats
	if seats.held[0]:
		seats._release(0)
	if game.phase != Game.RIDE or how == "idle":
		return
	if how == "mad":
		_wait -= _dt
		if _wait <= 0.0:
			_wait = 0.15
			seats._press(0)
		return
	if _slide != game.slide:
		_slide = game.slide
		var glide: float = Game.GLIDE[game.ground]
		if how == "careless":
			# Brakes by feeling, as if the ground were always the same.
			_aim = game.edge - 5.5 + _rng.randfn(0.0, 1.8)
		else:
			_aim = game.edge - glide - 0.9 + _rng.randfn(0.0, 0.9)
	if game.at[0] >= _aim and game.braked[0] < 0.0:
		seats._press(0)


## Plays one match. Returns the share of the win per corner, and the seconds.
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 30) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	how = way
	_dt = dt
	_slide = 0
	_rng.seed = number
	var game: Node = t.open("last_brake", number)
	if way == "bots":
		game.seats.human.fill(false)
	elif way == "four":
		# Four people who all walked away from the table.
		game.seats.human.fill(true)
		how = "idle"
	var time := 0.0
	while time < 300.0 and not game.hud.is_open():
		step(game)
		time += dt
	var points: Array = game.seats.points.duplicate()
	var top: int = points.max()
	var found := {"ended": game.hud.is_open(), "seconds": time, "points": points,
		"share": points.map(func(p: int) -> float: return 1.0 / points.count(top) if p == top else 0.0)}
	game.free()
	return found


func _many(t: RefCounted, way: String, count: int) -> Array:
	var sums := [0.0, 0.0, 0.0, 0.0]
	for number in count:
		var one := whole(t, number + 1, way)
		t.check(one.ended, "%s match %d ends in 5 minutes" % [way, number])
		for seat in 4:
			sums[seat] += one.share[seat] / count
	return sums


func run(t: RefCounted) -> void:
	var good: float = _many(t, "good", 20)[0]
	t.check(good >= 0.25, "a person who looks wins often, %.2f" % good)
	for way in ["idle", "mad"]:
		var bad: float = _many(t, way, 6)[0]
		t.check(bad <= 0.1, "%s does not win, %.2f" % [way, bad])
	_many(t, "bots", 4)
	_many(t, "four", 1)

	# The same tap stops at the same place whatever the frame rate.
	var stops: Array[float] = []
	for dt in [1.0 / 30, 1.0 / 144]:
		var game: Node = t.open("last_brake", 5)
		game.seats.human.fill(true)
		game.seats.start()
		while game.phase != Game.RIDE:
			game.advance(dt)
		game.at[0] = 5.0
		game.at[1] = 5.0
		game.at[2] = game.edge - Game.GLIDE[game.ground] - 0.2
		for seat in 3:
			game.seats._press(seat)
			game.seats._release(seat)
		game.advance(dt)
		game.seats._press(0)
		while game.phase == Game.RIDE:
			game.advance(dt)
		stops.append(game.at[0])
		t.check(game.fallen[3] and game.seats.points[3] == 0, "who never brakes falls and gets nothing")
		t.check(game.seats.points[2] == 4, "hanging over the edge is worth one more")
		t.check(game.seats.points[0] == 2 and game.seats.points[1] == 2, "equal distances share a place")
		game.free()
	t.check(absf(stops[0] - stops[1]) < 0.01, "braking does not depend on the frame rate")
