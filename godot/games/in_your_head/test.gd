extends RefCounted

const Game := preload("res://games/in_your_head/in_your_head.gd")
const Save := preload("res://shared/save.gd")

## Set by tests/ages.gd. Counting is not reacting: ages differ only a little.
var person: RefCounted
var wrong := 0.08  # spread of a guess, as a part of the time
var people := 1
var _rng := RandomNumberGenerator.new()
var _round := -1
var _plan := [0.0, 0.0, 0.0, 0.0]


func step(game: Node) -> void:
	if game.seats.waiting:
		for seat in 4:
			game.seats.human[seat] = seat < people
		game.seats.start()
	if game.phase == Game.RUN:
		if _round != game.round_number:
			_round = game.round_number
			var spread: float = 0.06 + person.limits.shake * 0.25 if person else wrong
			for seat in 4:
				_plan[seat] = maxf(0.5, game.target * (1.0 - spread * 0.8 + _rng.randfn() * spread))
		for seat in 4:
			if game.seats.human[seat] and game.presses[seat] < 0.0 and game.clock >= _plan[seat]:
				game.seats._press(seat)
				game.seats._release(seat)
	game.advance(1.0 / 60)


func pose(game: Node) -> void:
	people = 4
	for i in 60 * 60:
		step(game)
		if game.round_number == 3 and game.phase == Game.SHOW and game.clock > 1.0:
			break


func whole(t: RefCounted, number: int, mode := "0.08/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	Save.submit("in_your_head", int(mode.get_slice("/", 1)))
	var game: Node = t.open("in_your_head", number * 7919)
	wrong = float(mode.get_slice("/", 0))
	people = 1
	_rng.seed = number
	_round = -1
	var time := 0.0
	while time < 600.0 and not game.hud.is_open():
		step(game)
		time += 1.0 / 60
	var points: Array = game.seats.points
	var won: bool = points[0] == points.max()
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": won,
		"share": [float(won), float(points[0]), float(points.max()), float(points.min())]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var steady := 0
	var wild := 0
	for number in 16:
		var result := whole(t, number + 1, "0.06/0")
		t.check(result.ended, "a match ends")
		steady += int(result.won)
		wild += int(whole(t, number + 1, "0.4/0").won)
	t.check(steady >= 7 and wild < steady - 3, "steady counting wins, %d and %d of 16" % [steady, wild])

	var game: Node = t.open("in_your_head", 3)
	game.seats.human.fill(true)
	game.seats.start()
	while game.phase != Game.RUN:
		game.advance(t.DT)
	var goal: float = game.target
	game.press(0, goal - 0.5)
	game.press(0, goal)
	game.press(1, goal - 0.1)
	game.press(2, goal + 0.01)
	game.press(3, goal - 1.0)
	game.advance(t.DT)
	t.check(game.presses[0] == goal - 0.5, "only the first press counts")
	t.check(game.gains == [1, 4, 0, 0], "nearest 3 and 1 for spot on, second 1, late nothing, %s" % [game.gains])

	# Slow and fast phones: the same real time gives the same clock.
	game.restart()
	game.seats.start()
	var began := Time.get_ticks_usec()
	game._process(0.0)
	var pauses := [3, 180, 7, 90, 240]
	for i in 40:
		if game.phase == Game.RUN:
			break
		OS.delay_msec(pauses[i % 5])
		game._process(0.001)  # whatever the engine says, only real time counts
	var real := (Time.get_ticks_usec() - began) / 1e6 - Game.READY_TIME
	t.check(absf(game.now() - real) < 0.01, "the clock runs in real time, %.3f and %.3f" % [game.now(), real])
	var before: float = game.now()
	var asked := Time.get_ticks_usec()
	OS.delay_msec(70)
	# A busy computer waits longer than asked, so compare with what really passed.
	var waited := (Time.get_ticks_usec() - asked) / 1e6
	t.check(waited >= 0.06 and absf(game.now() - before - waited) < 0.01, "even between two frames")
	game.notification(Node.NOTIFICATION_PAUSED)
	t.check(game.phase == Game.READY and game.clock == 0.0, "a pause starts the round again")
	game.free()
