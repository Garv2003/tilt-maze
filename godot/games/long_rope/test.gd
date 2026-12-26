extends RefCounted

const Game := preload("res://games/long_rope/long_rope.gd")
const Save := preload("res://shared/save.gd")

var how := ["good", "", "", ""]  # what the people do; "" is a computer
var _dt := 1.0 / 60
var _aim := [0.27, 0.27, 0.27, 0.27]
var _wait := [0.0, 0.0, 0.0, 0.0]
var _rng := RandomNumberGenerator.new()


## One frame, with simulated people. They tap a little early or late, and
## sometimes dream.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.TURN:
		for seat in 4:
			if game.seats.human[seat]:
				_act(game, seat)
	game.advance(_dt)


func _act(game: Node, seat: int) -> void:
	if game.seats.held[seat]:
		game.seats._release(seat)
	match how[seat]:
		"mad":
			_wait[seat] -= _dt
			if _wait[seat] <= 0.0:
				_wait[seat] = 0.12
				game.seats._press(seat)
		"good", "careless":
			if game.air[seat] <= 0.0 and game._land[seat] <= 0.0 and absf(game.due(seat) - _aim[seat]) < 0.05:
				game.seats._press(seat)
				_aim[seat] = _rng.randfn(0.25, 0.07 if how[seat] == "good" else 0.2)
				if _rng.randf() < 0.01:
					_aim[seat] = 0.7


## Plays one run. `way` names what the people do, such as "good" or "good+mad".
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 60) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var people := [] if way == "bots" else Array(way.split("+"))
	how = ["", "", "", ""]
	_dt = dt
	_rng.seed = number
	_aim = [0.27, 0.27, 0.27, 0.27]
	var game: Node = t.open("long_rope", number)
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
	var good := _average(t, "good", 5)
	var idle := _average(t, "idle", 3)
	var mad := _average(t, "mad", 4)
	t.check(good > 40.0, "a person and three computers get far, %.0f" % good)
	t.check(idle < good * 0.3 and mad < good * 0.5, "doing nothing %.0f or tapping madly %.0f does not" % [idle, mad])
	var weak := _average(t, "good+good+mad", 3)
	t.check(weak > 25.0, "one weak player does not end it at once, %.0f" % weak)

	var game: Node = t.open("long_rope", 3)
	game.seats.human.fill(true)
	game.seats.start()
	# Late by a hair still counts, and pays double.
	while game._slack[0] <= 0.0 and game.phase == Game.TURN:
		for seat in [1, 2, 3]:
			if game.due(seat) < 0.2 and game.air[seat] <= 0.0:
				game.seats._press(seat)
				game.seats._release(seat)
		game.advance(t.DT)
	var before: int = game.crew.score
	game.seats._press(0)
	game.seats._release(0)
	t.check(game.crew.score == before + 2, "a tap just too late still counts")
	while game.phase == Game.TURN:
		game.advance(t.DT)
	t.check(game.crew.lives == 2, "a fall costs a life")
	t.check(game.sits[game.tripped] and not game.seats.human.has(false), "and that one sits out")
	# A pause keeps the buttons held until people press again.
	game.seats._press(1)
	t.tree.paused = true
	t.tree.paused = false
	t.check(game.crew.held[1] and game.crew.waits(t.DT), "a pause waits for the fingers")
	game.seats._press(1)
	t.check(not game.crew.waits(t.DT) and game.crew.held[1], "and goes on when they are back")
	game.free()
