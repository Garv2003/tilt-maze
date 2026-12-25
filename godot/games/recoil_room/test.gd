extends RefCounted

const Game := preload("res://games/recoil_room/recoil_room.gd")
const Save := preload("res://shared/save.gd")

var how := "good"
var _dt := 1.0 / 60
var _miss := 0.0
var _calm := 0.0
var _rng := RandomNumberGenerator.new()


## One frame, with a simulated person in the first corner who aims with an
## error of about a tenth of a second, and thinks of the kick.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.FIGHT and game.seats.human[0]:
		_act(game)
	game.advance(_dt)


func _act(game: Node) -> void:
	var seats: Control = game.seats
	if seats.held[0]:
		seats._release(0)
		return
	if how == "mad":
		_calm -= _dt
		if _calm <= 0.0:
			_calm = 0.12
			seats._press(0)
		return
	if game.load_[0] > 0.0:
		_miss = _rng.randfn(0.0, 0.2 if how == "good" else 0.7)
		_calm = _rng.randf_range(0.0, 0.5)
		return
	_calm -= _dt
	match how:
		"good":
			var danger: bool = game.at[0].length() > game.wall(game.clock + 0.5) - 0.3
			if (_calm <= 0.0 or danger) and game.good_shot(0, _miss, 0.08):
				seats._press(0)
		"careless":
			# Fires at people and forgets about the kick.
			for other in [1, 2, 3]:
				var gap: Vector2 = game.at[other] - game.at[0]
				if game.alive[other] and absf(angle_difference(game.look[0] + _miss, gap.angle())) < 0.2:
					seats._press(0)
					return


## Plays one match. Returns the share of the win per corner, and the seconds.
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 30) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	how = way
	_dt = dt
	_calm = 0.5
	_rng.seed = number
	var game: Node = t.open("recoil_room", number)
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
		var bad: float = _many(t, way, 5)[0]
		t.check(bad <= 0.25, "%s does not win, %.2f" % [way, bad])
	_many(t, "bots", 2)
	_many(t, "four", 1)

	var game: Node = t.open("recoil_room", 5)
	game.seats.human.fill(true)
	game.seats.start()
	for frame in 30:
		game.advance(t.DT)
	game.at[0] = Vector2.ZERO
	game.at[2] = Vector2(0.6, 0)
	game.at[1] = Vector2(0, -0.6)
	game.look[0] = 0.0
	game.seats._press(0)
	game.seats._release(0)
	game.seats._press(0)
	t.check(game.balls.size() == 1, "no second shot before it is loaded")
	for frame in 20:
		game.advance(t.DT)
	t.check(game.at[0].x < -0.1, "the kick moves you back")
	t.check(game.by[2].x > 0.5, "a hit throws the other one")
	game.at[1] = Vector2(0, -0.99)
	game.advance(t.DT)
	t.check(not game.alive[1] and game.phase == Game.FIGHT, "spikes put you out")
	for frame in 90:
		game.advance(t.DT)
	var shots: int = game.balls.size()
	game.seats._press(1)
	t.check(game.balls.size() == shots + 1, "but you still fire from the corner")
	game.free()
