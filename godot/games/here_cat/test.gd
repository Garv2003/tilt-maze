extends RefCounted

const Game := preload("res://games/here_cat/here_cat.gd")
const Save := preload("res://shared/save.gd")

var how := "good"
var _dt := 1.0 / 60
var _wait := 1.0
var _rng := RandomNumberGenerator.new()


## One frame, with a simulated person in the first corner who watches the
## others' breath and looks up about three times a second.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.PLAY and game.seats.human[0]:
		_wait -= _dt
		if _wait <= 0.0:
			_act(game)
	game.advance(_dt)


func _act(game: Node) -> void:
	var seats: Control = game.seats
	_wait = _rng.randf_range(0.25, 0.45)
	var down := false
	var others: Array = game.callers()
	others.erase(0)
	match how:
		"idle":
			return
		"always":
			down = true
		"mad":
			_wait = 0.08
			down = not seats.held[0]
		"careless":
			# Calls whenever there is breath, whoever else is calling.
			down = not game.hoarse[0] and (seats.held[0] or game.breath[0] > 1.0)
		"good":
			if seats.held[0]:
				down = not game.hoarse[0] and others.is_empty()
			elif others.is_empty():
				# In one breath it can come all the way: worth a try.
				down = game.breath[0] > game.needs(0) + 0.3 and _rng.randf() < 0.6
			elif others.size() == 1 and game.breath[0] > 0.4:
				down = game.needs(others[0]) < minf(game.breath[others[0]], 0.8)
	if down and not seats.held[0]:
		seats._press(0)
	elif not down and seats.held[0]:
		seats._release(0)


## Plays one match. Returns the share of the win per corner, and the seconds.
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 30) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	how = way
	_dt = dt
	_wait = 1.0
	_rng.seed = number
	var game: Node = t.open("here_cat", number)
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
	var good: float = _many(t, "good", 12)[0]
	t.check(good >= 0.25, "a watchful person wins often, %.2f" % good)
	for way in ["idle", "mad", "always"]:
		var bad: float = _many(t, way, 4)[0]
		t.check(bad <= 0.25, "%s does not win, %.2f" % [way, bad])
	_many(t, "bots", 4)
	_many(t, "four", 1)

	var game: Node = t.open("here_cat", 5)
	game.seats.human.fill(true)
	game.seats.start()
	game.seats._press(1)
	for frame in 40:
		game.advance(t.DT)
	var near: float = game.cats[0].at.distance_to(Game.HOMES[1])
	t.check(near < 1.2, "the cat comes to a lone voice")
	game.seats._press(3)
	for frame in 30:
		game.advance(t.DT)
	t.check(game.cats[0].sulk > 0.0, "two voices make it sulk")
	t.check(game.cats[0].at.distance_to(Game.HOMES[1]) > near, "and it runs back")
	for frame in 200:
		game.advance(t.DT)
	t.check(game.hoarse[1] and not game.calls(1), "breath runs out")
	game.seats._release(1)
	game.seats._release(3)
	for frame in 120:
		game.advance(t.DT)
	t.check(not game.hoarse[1], "and comes back in silence")
	game.free()
