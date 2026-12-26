extends RefCounted

const Game := preload("res://games/two_a_side/two_a_side.gd")
const Save := preload("res://shared/save.gd")

var how := ["good", "", "", ""]  # what the people do; "" is a computer
var _dt := 1.0 / 60
var _wait := [0.0, 0.0, 0.0, 0.0]
var _rng := RandomNumberGenerator.new()


## One frame, with simulated people. They trap what they see coming, and shoot
## when there is a gap; careless ones just tap when the ball is about.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.PLAY:
		for seat in 4:
			if game.seats.human[seat]:
				_act(game, seat)
	game.advance(_dt)


func _act(game: Node, seat: int) -> void:
	_wait[seat] -= _dt
	if _wait[seat] > 0.0 or how[seat] == "idle":
		return
	var down: bool = game.seats.held[seat]
	match how[seat]:
		"mad":
			_wait[seat] = 0.08
			down = not down
		"always":
			down = true
		"good":
			if down:
				if game.keeper == seat:
					down = not (game.kept > 0.45 and game.open_shot(seat, 0.115) or game.kept > 1.35)
				elif game._held_for[seat] > 0.6:
					down = false
				if not down:
					_wait[seat] = 0.3
			elif game.keeper < 0 and game.coming(seat) < 0.3:
				if _rng.randf() < 0.25:
					_wait[seat] = 0.5
				else:
					down = true
					_wait[seat] = 0.15
		"careless":
			_wait[seat] = _rng.randf_range(0.35, 0.9)
			down = not down and absf(game.row(seat) - game.ball.y) < 0.25
	if down != game.seats.held[seat]:
		if down:
			game.seats._press(seat)
		else:
			game.seats._release(seat)


## Plays one match. `way` names what the people do, such as "good" or
## "good+good". They sit down from the bottom left, clockwise.
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 60) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var people := [] if way == "bots" else Array(way.split("+"))
	how = ["", "", "", ""]
	_dt = dt
	_rng.seed = number
	_wait = [0.1, 0.1, 0.1, 0.1]
	var game: Node = t.open("two_a_side", number)
	for seat in 4:
		if seat < people.size():
			how[seat] = people[seat]
		game.seats.human[seat] = how[seat] != ""
	var time := 0.0
	while time < 400.0 and not game.hud.is_open():
		step(game)
		time += dt
	var found := {"ended": game.hud.is_open(), "seconds": time, "score": 0.5 + signf(game.seats.points[0] - game.seats.points[1]) / 2.0}
	game.free()
	return found


func _average(t: RefCounted, way: String, count: int) -> float:
	var sum := 0.0
	for number in count:
		var one := whole(t, number + 1, way)
		t.check(one.ended, "%s match %d ends" % [way, number])
		sum += float(one.score) / count
	return sum


func run(t: RefCounted) -> void:
	t.check(_average(t, "good", 4) >= 0.3, "a good player wins often")
	for way in ["idle", "mad", "always"]:
		t.check(_average(t, way, 2) <= 0.5, "%s does not" % way)
	_average(t, "bots", 1)
	_average(t, "idle+idle+idle+idle", 1)

	var game: Node = t.open("two_a_side", 3)
	game.seats.human.fill(true)
	game.seats.start()
	game.ball = game.figure(0, 0) + Vector2(0, -0.12)
	game.by = Vector2(0, 0.4)
	game.swing[0] = 0.0
	game.ball.x = game.figure(0, 0, 0.2).x
	game.seats._press(0)
	for frame in 20:
		game.advance(t.DT)
	t.check(game.keeper == 0, "holding traps the ball")
	for frame in 40:
		game.advance(t.DT)
	game.seats._release(0)
	t.check(game.keeper < 0 and game.by.y < -1.1, "letting go shoots, hard after a while")
	game.ball = Vector2(0.5, -0.02)
	game.by = Vector2(0, -1)
	game.advance(t.DT)
	game.advance(t.DT)
	t.check(game.seats.points[0] == 1 and game.seats.points[3] == 1 and game.seats.points[1] == 0, "a goal counts for both partners")
	var was: bool = game.front[0]
	for frame in 120:
		game.advance(t.DT)
	t.check(game.front[0] != was, "partners swap rows after a goal")
	game.free()
