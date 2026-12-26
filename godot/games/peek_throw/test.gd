extends RefCounted

const Game := preload("res://games/peek_throw/peek_throw.gd")
const Save := preload("res://shared/save.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var how := "good"  # or "hide", "wild"
var people := 1
var _rng := RandomNumberGenerator.new()
var _wait := [0.6, 0.6, 0.6, 0.6]
var _stay := [0.0, 0.0, 0.0, 0.0]


func step(game: Node) -> void:
	if game.seats.waiting:
		for seat in 4:
			game.seats.human[seat] = seat < people
		game.seats.start()
	if game.phase == Game.PLAY:
		for seat in 4:
			if game.seats.human[seat] and how != "hide":
				_act(game, seat)
	game.advance(1.0 / 60)


func _act(game: Node, seat: int) -> void:
	var seats: Node = game.seats
	if seats.held[seat]:
		_stay[seat] -= 1.0 / 60
		var late: float = person.limits.track if person else 0.2
		# A ball is seen some time after it leaves; then there is time to duck, or not.
		for ball: Dictionary in game.balls:
			if not ball.has("noticed"):
				# With an eye on the own aim, not every ball is noticed.
				ball["noticed"] = _rng.randf() < 0.6
			if ball.to == seat and ball.gone / Game.SPEED > late and how == "good" and ball.noticed:
				_stay[seat] = 0.0
		if _stay[seat] <= 0.0:
			seats._release(seat)
			_wait[seat] = _rng.randf_range(0.4, 1.0) if how == "good" else 0.1
		return
	_wait[seat] -= 1.0 / 60
	if _wait[seat] > 0.0 or game.dizzy[seat] > 0.0 or how == "good" and game.danger(seat) < 0.9:
		return
	seats._press(seat)
	# Now and then a tap for another target.
	_stay[seat] = 0.08 if _rng.randf() < 0.3 else _rng.randf_range(0.8, 1.3) if how == "good" else 0.25


func pose(game: Node) -> void:
	people = 1
	for i in 60 * 40:
		step(game)
		if game.clock > 12.0 and game.standing(0) and game.up[0] > 0.6 and not game.balls.is_empty():
			break


## mode "10/0": an age (0 for the plain bot, or a way to play) and matches won before.
func whole(t: RefCounted, number: int, mode := "0/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	Save.submit("peek_throw", int(mode.get_slice("/", 1)))
	var game: Node = t.open("peek_throw", number * 7919)
	var who := mode.get_slice("/", 0)
	person = load("res://tests/person.gd").new(who, number) if who in ["10", "24", "50"] else null
	how = who if who in ["hide", "wild"] else "good"
	people = 1
	_rng.seed = number
	_wait = [0.6, 0.6, 0.6, 0.6]
	var time := 0.0
	while time < 300.0 and not game.hud.is_open():
		step(game)
		time += 1.0 / 60
	var points: Array = game.seats.points
	var won: bool = points[0] == points.max()
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": won,
		"share": [float(won), float(points[0]), float(points.max()), float(game.hats[0])]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["10/0", "hide/0", "wild/0"]:
		won[mode] = 0
		for number in 6:
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			won[mode] += int(result.won)
	t.check(won["10/0"] >= 2, "a child wins often enough, %s of 6" % won)
	t.check(won["hide/0"] < won["10/0"] and won["wild/0"] < won["10/0"], "hiding or throwing wildly is worse %s" % won)
	person = null

	var game: Node = t.open("peek_throw", 3)
	game.seats.human.fill(true)
	game.seats.start()
	game.seats._press(0)
	for i in 5:
		game.advance(t.DT)
	game.seats._release(0)
	t.check(game.target[0] == 2 and game.balls.is_empty(), "a short tap only changes the target")
	game.seats._press(0)
	for i in 100:
		game.advance(t.DT)
	t.check(game.standing(0) and game.spread(0) < 0.05, "standing makes the aim true")
	game.seats._press(2)
	for i in 20:
		game.advance(t.DT)
	game.seats._release(0)
	t.check(not game.standing(0) and game.balls.size() == 1, "letting go throws and ducks")
	for i in 80:
		game.advance(t.DT)
	t.check(game.hats[2] == 2 and game.seats.points[0] == 1, "a true throw takes a hat")
	t.check(not game.standing(2) and game.dizzy[2] > 0.0, "and knocks them down")
	game.seats._release(2)
	game.balls.append({"at": game.fort(3), "way": Vector2.ZERO, "from": 0, "to": 3, "far": 1.0, "gone": 0.0})
	game.advance(t.DT)
	t.check(game.hats[3] == 3, "whoever ducks is safe")
	game.free()
