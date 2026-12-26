extends RefCounted

const Game := preload("res://games/table_lift/table_lift.gd")
const Save := preload("res://shared/save.gd")

var how := ["good", "", "", ""]  # what the people do; "" is a computer
var _dt := 1.0 / 60
var _wait := [0.0, 0.0, 0.0, 0.0]
var _rng := RandomNumberGenerator.new()


## One frame, with simulated people. They look up a few times a second, are
## sometimes wrong, and careless ones often are.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.ROLL:
		for seat in 4:
			if game.seats.human[seat]:
				_act(game, seat)
	game.advance(_dt)


func _act(game: Node, seat: int) -> void:
	_wait[seat] -= _dt
	if _wait[seat] > 0.0 or how[seat] == "idle":
		return
	_wait[seat] = _rng.randf_range(0.15, 0.35)
	var down: bool = game.helps(seat, game.wish())
	match how[seat]:
		"mad":
			_wait[seat] = 0.1
			down = not game.seats.held[seat]
		"always":
			down = true
		"careless":
			# Slow, and forgets that the ball keeps rolling.
			_wait[seat] = _rng.randf_range(0.4, 0.9)
			down = game.helps(seat, game.hollow - game.ball)
	if down != game.seats.held[seat]:
		if down:
			game.seats._press(seat)
		else:
			game.seats._release(seat)


## Plays one run. `way` names what the people do, such as "good" or "good+mad".
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 60) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var people := [] if way == "bots" else Array(way.split("+"))
	how = ["", "", "", ""]
	_dt = dt
	_rng.seed = number
	_wait = [0.0, 0.0, 0.0, 0.0]
	var game: Node = t.open("table_lift", number)
	for seat in 4:
		if seat < people.size():
			how[seat] = people[seat]
		game.seats.human[seat] = how[seat] != ""
	var time := 0.0
	while time < 400.0 and not game.hud.is_open():
		step(game)
		time += dt
	var found := {"ended": game.hud.is_open(), "seconds": time, "score": game.crew.score}
	game.free()
	return found


func _average(t: RefCounted, way: String, count: int) -> float:
	var sum := 0.0
	for number in count:
		var one := whole(t, number + 1, way)
		t.check(one.ended, "%s run %d ends" % [way, number])
		sum += float(one.score) / count
	return sum


func run(t: RefCounted) -> void:
	var good := _average(t, "good", 4)
	var idle := _average(t, "idle", 3)
	var mad := _average(t, "mad", 3)
	t.check(good > 15.0, "a person and three computers get far, %.0f" % good)
	t.check(idle < good * 0.4 and mad < good * 0.7, "doing nothing %.0f or tapping madly %.0f does not" % [idle, mad])
	t.check(_average(t, "good+good+idle", 2) > good * 0.4, "somebody asleep does not ruin it")

	var game: Node = t.open("table_lift", 3)
	game.seats.human.fill(true)
	game.seats.start()
	game.hollow = Vector2(3, 3)
	game.seats._press(0)
	for frame in 30:
		game.advance(t.DT)
	t.check(game.ball.x > 0.1 and game.ball.y < -0.1, "the ball rolls away from a raised corner")
	for seat in [1, 2, 3]:
		game.seats._press(seat)
	for frame in 30:
		game.advance(t.DT)
	t.check(game.slope().length() < 0.01, "all four up is level again")
	game.ball = Vector2(-4.0, 0)
	game.by = Vector2(-3, 0)
	for frame in 20:
		game.advance(t.DT)
	t.check(game.phase == Game.ROLL and game.by.x > 0.0, "rails stop the ball")
	game.rails[0] = false
	game.ball = Vector2(-4.4, 0)
	game.by = Vector2(-3, 0)
	for frame in 20:
		game.advance(t.DT)
	t.check(game.phase == Game.FELL and game.crew.lives == 2, "without one it falls")
	game.free()
