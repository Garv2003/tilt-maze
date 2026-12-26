extends RefCounted

const Game := preload("res://games/in_stroke/in_stroke.gd")
const Save := preload("res://shared/save.gd")

var how := ["good", "", "", ""]  # what the people do; "" is a computer
var _dt := 1.0 / 60
var _wait := [0.0, 0.0, 0.0, 0.0]
var _form := 0.0  # people have good and bad days too
var _rng := RandomNumberGenerator.new()


## One frame, with simulated people. A good one keeps a steady beat, a careless
## one does not, and neither listens to the partner.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.ROW:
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
		"good":
			_wait[seat] = maxf(0.1, (0.42 + _form if down else 0.62) + _rng.randfn(0.0, 0.05))
		"careless":
			_wait[seat] = _rng.randf_range(0.2, 1.3)
	if down:
		game.seats._release(seat)
	else:
		game.seats._press(seat)


## Plays one match. `way` names what the people do, such as "good" or
## "good+good". They sit down from the bottom left, clockwise.
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 60) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var people := [] if way == "bots" else Array(way.split("+"))
	how = ["", "", "", ""]
	_dt = dt
	_rng.seed = number
	_wait = [0.1, 0.1, 0.1, 0.1]
	_form = _rng.randf_range(-0.06, 0.06)
	var game: Node = t.open("in_stroke", number)
	for seat in 4:
		if seat < people.size():
			how[seat] = people[seat]
		game.seats.human[seat] = how[seat] != ""
	var time := 0.0
	while time < 400.0 and not game.hud.is_open():
		step(game)
		time += dt
	var found := {"ended": game.hud.is_open(), "seconds": time, "score": 1.0 if game.winner == 0 else 0.5 if game.winner < 0 else 0.0}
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
	t.check(_average(t, "good", 7) >= 0.3, "a steady rower wins often")
	for way in ["idle", "mad", "careless"]:
		t.check(_average(t, way, 3) <= 0.4, "%s does not" % way)
	_average(t, "bots", 2)
	_average(t, "good+good+good+idle", 2)

	# Two boats: one pulls together, the other by turns.
	var game: Node = t.open("in_stroke", 3)
	game.seats.human.fill(true)
	game.seats.start()
	while game.phase != Game.ROW:
		game.advance(t.DT)
	for round_ in 8:
		for seat in [0, 3, 1]:
			game.seats._press(seat)
		for frame in 36:
			game.advance(t.DT)
		for seat in [0, 3, 1]:
			game.seats._release(seat)
		game.seats._press(2)
		for frame in 36:
			game.advance(t.DT)
		game.seats._release(2)
	t.check(game.along[0] > game.along[1] * 1.15, "pulling together is faster, %.0f and %.0f" % [game.along[0], game.along[1]])
	t.check(game.streak[0] == 8 and game.streak[1] == 0, "and is counted")
	game.free()
