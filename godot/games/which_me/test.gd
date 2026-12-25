extends RefCounted

const Game := preload("res://games/which_me/which_me.gd")
const Save := preload("res://shared/save.gd")

var how := "good"
var _dt := 1.0 / 60
var _knows := false
var _wait := 1.0
var _body := -1
var _round := 0
var _tries := 0
var _rng := RandomNumberGenerator.new()


## One frame, with a simulated person in the first corner. They have to find
## themselves first, need a moment to react and do not turn exactly.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.WALK and game.seats.human[0]:
		_wait -= _dt
		if _wait <= 0.0:
			_act(game)
	game.advance(_dt)


func _act(game: Node) -> void:
	var seats: Control = game.seats
	if how == "idle":
		return
	if how == "mad":
		_wait = 0.08
		if seats.held[0]:
			seats._release(0)
		else:
			seats._press(0)
		return
	if _body != game.me[0] or _round != game.round_:
		_body = game.me[0]
		_round = game.round_
		_knows = false
		_tries = 0
	var good := how == "good"
	if seats.held[0]:
		seats._release(0)
		_wait = _rng.randf_range(0.6, 1.2)
		if _knows and good:
			_wait = game.at[_body].distance_to(game.door_at()) / Game.SPEED + 0.4
	elif good and _knows and game.in_light(_body):
		_wait = 0.1
	else:
		seats._press(0)
		_tries += 1  # each look rules a few more out
		_knows = _knows or _rng.randf() < (0.1 * _tries if good else 0.1)
		_wait = _rng.randf_range(0.5, 1.2)
		if _knows and good:
			_wait = maxf(0.05, game.turn_left(0) + _rng.randfn(0.0, 0.1))
		elif _knows:
			_wait = maxf(0.05, game.turn_left(0) + _rng.randfn(0.0, 0.35))


## Plays one match. Returns the share of the win per corner, and the seconds.
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 30) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	how = way
	_dt = dt
	_wait = 1.0
	_knows = false
	_rng.seed = number
	var game: Node = t.open("which_me", number)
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
	var good: float = _many(t, "good", 6)[0]
	t.check(good >= 0.25, "a watchful person wins often, %.2f" % good)
	for way in ["idle", "mad"]:
		var bad: float = _many(t, way, 3)[0]
		t.check(bad <= 0.25, "%s does not win, %.2f" % [way, bad])
	_many(t, "bots", 2)
	_many(t, "four", 1)

	var game: Node = t.open("which_me", 5)
	game.seats.start()
	var who: int = game.me[0]
	game.at[who] = game.room().get_center()
	game.seats._press(0)
	var look: float = game.look[who]
	game.at[who] = game.spot + Vector2(300, 0) if game.spot.x < 360 else game.spot - Vector2(300, 0)
	var from: Vector2 = game.at[who]
	for frame in 20:
		game.advance(t.DT)
	t.check(game.at[who] == from and game.look[who] != look, "holding stands still and turns")
	for frame in 60:
		game.at[game.me[0]] = game.spot
		game.advance(t.DT)
	t.check(game.me[0] != who, "standing in the light makes you somebody else")
	t.check(not game.me.has(who) and game.me.count(game.me[0]) == 1, "nobody shares a body")
	game.free()
