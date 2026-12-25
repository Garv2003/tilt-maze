extends RefCounted

const Game := preload("res://games/low_tide/low_tide.gd")
const Save := preload("res://shared/save.gd")

var how := "good"
var _dt := 1.0 / 60
var _wait := 1.0
var _seen := 0
var _leave := INF
var enough := 7  # shells worth running for
var plenty := 30
var _rng := RandomNumberGenerator.new()


## One frame, with a simulated person in the first corner who needs
## a moment to see the sea swell, and then thinks of what there is to lose.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.OUT and game.seats.human[0]:
		_wait -= _dt
		if _wait <= 0.0:
			_act(game)
	game.advance(_dt)


func _act(game: Node) -> void:
	var seats: Control = game.seats
	_wait = 0.0
	var down: bool = seats.held[0]
	match how:
		"idle":
			return
		"always":
			down = true
		"mad":
			_wait = 0.08
			down = not down
		_:
			if game.clock < Game.JOIN:
				if not down:
					_seen = 0
					_leave = INF
				down = game.clock > 0.6 or down
				if how == "careless":
					# Goes home whenever they feel like it, and never minds the sea.
					_leave = minf(_leave, Game.JOIN + _rng.randf_range(0.0, 20.0)) if _leave == INF else _leave
			else:
				if how == "good" and game.swells > _seen:
					_seen = game.swells
					# Not worth running for one or two shells.
					if game.hand[0] >= enough:
						_leave = game.clock + _rng.randf_range(0.25, 0.5)
				if how == "good" and game.hand[0] >= plenty:
					_leave = minf(_leave, game.clock + 0.3)
				down = down and game.clock < _leave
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
	var game: Node = t.open("low_tide", number)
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

	var game: Node = t.open("low_tide", 5)
	game.seats.human.fill(true)
	game.seats.start()
	game._next_swell = 99.0
	for seat in 3:
		game.seats._press(seat)
	for frame in 185:
		game.advance(t.DT)
	t.check(game.hand[0] == 1 and game.hand[1] == 1 and game.hand[3] == 0, "shells are shared by those who are out")
	game.seats._press(3)
	game.advance(t.DT)
	t.check(not game.out[3], "nobody joins later")
	game.seats._release(1)
	for frame in 50:
		game.advance(t.DT)
	t.check(game.seats.points[1] == 1, "going home keeps them")
	t.check(game.seats.points[0] == 0, "staying does not")
	t.tree.paused = true
	t.tree.paused = false
	for frame in 30:
		game.advance(t.DT)
	game.seats._press(0)
	game.seats._press(2)
	game.advance(t.DT)
	t.check(game.out[0] and game.out[2], "a pause does not send people home")
	game._crash()
	t.check(game.hand[0] == 0 and game.drowned[0] and not game.drowned[1], "the wave takes the rest")
	game.free()
