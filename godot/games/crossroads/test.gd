extends RefCounted

const Game := preload("res://games/crossroads/crossroads.gd")
const Save := preload("res://shared/save.gd")

var how := ["good", "", "", ""]  # what the people do; "" is a computer
var _dt := 1.0 / 60
var _wait := [0.0, 0.0, 0.0, 0.0]
var _rng := RandomNumberGenerator.new()


## One frame, with simulated people. They stop their road when the other street
## should go, a moment late; careless ones very late, and often not at all.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.DRIVE:
		for seat in 4:
			if game.seats.human[seat]:
				_act(game, seat)
	game.advance(_dt)


func _act(game: Node, seat: int) -> void:
	_wait[seat] -= _dt
	if _wait[seat] > 0.0 or how[seat] == "idle":
		return
	var down: bool = game.seats.held[seat]
	# What people see: the other lights blink or are open, and cars come.
	var other := (seat + 1) % 4
	var across := (seat + 3) % 4
	var they: bool = not game.crew.held[other] or not game.crew.held[across] or game._asks[other] > 0.0 or game._asks[across] > 0.0
	if game.seats.human[other] and game.seats.human[across]:
		they = game._turn != seat % 2
	match how[seat]:
		"mad":
			_wait[seat] = 0.1
			down = not down
		"always":
			down = true
		"good":
			_wait[seat] = _rng.randf_range(0.2, 0.45)
			down = they or game.busy(seat)
		"careless":
			_wait[seat] = _rng.randf_range(0.6, 1.4)
			down = they and _rng.randf() < 0.8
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
	var game: Node = t.open("crossroads", number)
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
	var good := _average(t, "good", 3)
	var idle := _average(t, "idle", 2)
	var always := _average(t, "always", 2)
	var mad := _average(t, "mad", 2)
	t.check(good > 40.0, "a person and three computers get far, %.0f" % good)
	t.check(maxf(idle, always) < good * 0.5 and mad < good * 0.6, "never %.0f, always %.0f or madly %.0f is worse" % [idle, always, mad])

	var game: Node = t.open("crossroads", 3)
	game.seats.human.fill(true)
	game.seats.start()
	for seat in 4:
		game.seats._press(seat)
	for frame in 240:
		game.advance(t.DT)
	t.check(game.passed == 0 and game.queue(0) > 0, "held lights stop the cars")
	game.seats._release(0)
	game.seats._release(2)
	for frame in 150:
		game.advance(t.DT)
	t.check(game.passed > 0 and game.phase == Game.DRIVE, "one street goes, and both its lanes")
	game.seats._release(1)
	game.seats._release(3)
	for frame in 1200:
		if game.phase == Game.CRASH:
			break
		game.advance(t.DT)
	t.check(game.phase == Game.CRASH and game.crew.lives == 2, "all open ends in a crash")
	game.free()
