extends RefCounted

const Game := preload("res://games/corner_flip/corner_flip.gd")
const Save := preload("res://shared/save.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var how := "good"  # or "idle", "mad"
var people := 1
var _rng := RandomNumberGenerator.new()
var _plans: Array = [{}, {}, {}, {}]  # ball -> seconds the press is off
var _was: Array = [{}, {}, {}, {}]


func step(game: Node) -> void:
	if game.seats.waiting:
		for seat in 4:
			game.seats.human[seat] = seat < people
		game.seats.start()
	if game.phase == Game.PLAY:
		for seat in 4:
			if game.seats.human[seat]:
				_act(game, seat)
	game.advance(1.0 / 60)


func _act(game: Node, seat: int) -> void:
	if game.seats.held[seat]:
		game.seats._release(seat)
	if how == "idle":
		return
	if how == "mad":
		if _rng.randf() < 0.12:
			game.seats._press(seat)
		return
	for i in 3:
		var time: float = game.due(i, seat)
		if time > 0.6:
			_plans[seat].erase(i)
		elif not _plans[seat].has(i):
			var spread: float = person.limits.timing if person else 0.03
			_plans[seat][i] = 9.0 if person and person.slips() else _rng.randfn() * spread
		elif _plans[seat][i] < 5.0 and time <= Game.FLIP * 0.6 + _plans[seat][i]:
			game.seats._press(seat)
			_plans[seat][i] = 9.0


func pose(game: Node) -> void:
	people = 1
	for i in 60 * 50:
		step(game)
	game.discs.place(0, Vector2(2.6, 6.2))
	game.flips[0] = 0.06
	game.flips[2] = 0.1


## mode "10/0": an age (0 for the plain bot, or a way to play) and matches won before.
func whole(t: RefCounted, number: int, mode := "0/0") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	Save.submit("corner_flip", int(mode.get_slice("/", 1)))
	var game: Node = t.open("corner_flip", number * 7919)
	var who := mode.get_slice("/", 0)
	person = load("res://tests/person.gd").new(who, number) if who in ["10", "24", "50"] else null
	how = who if who in ["idle", "mad"] else "good"
	people = 1
	_rng.seed = number
	_plans = [{}, {}, {}, {}]
	var time := 0.0
	while time < 300.0 and not game.hud.is_open():
		step(game)
		time += 1.0 / 60
	var points: Array = game.seats.points
	var won: bool = points[0] == points.max()
	var found := {"ended": game.hud.is_open(), "seconds": time, "won": won,
		"share": [float(won), float(points[0]), float(points.max()), float(points.min())]}
	game.free()
	return found


func run(t: RefCounted) -> void:
	var won := {}
	for mode: String in ["10/0", "idle/0", "mad/0"]:
		won[mode] = 0
		for number in (3 if mode == "10/0" else 2):
			var result := whole(t, number + 1, mode)
			t.check(result.ended, "a match ends")
			won[mode] += int(result.won)
	t.check(won["10/0"] >= 1, "a child wins often enough, %s" % won)
	t.check(won["idle/0"] <= 1, "doing nothing does not, %s" % won)
	person = null

	var game: Node = t.open("corner_flip", 3)
	game.seats.human.fill(true)
	game.seats.start()
	# The same ball at the root and at the tip.
	var speeds := []
	for part: float in [0.35, 0.95]:
		game.out.fill(99.0)
		game.flips.fill(-1.0)
		var goal: Array = game._goals[0]
		game.discs.place(0, goal[0] + goal[1] * Game.LONG * part + goal[2] * 0.1)
		game.out[0] = 0.0
		game.discs.velocity[0] = -goal[2] * 0.5
		game.flip(0)
		for i in 8:
			game.advance(t.DT)
		speeds.append(game.discs.velocity[0].dot(goal[2]))
	t.check(speeds[0] > 2.0 and speeds[1] > speeds[0] * 1.6, "the tip hits harder, %s" % [speeds])
	# A held button does not keep the goal shut.
	game.discs.take(0)
	game.out.fill(99.0)
	game.seats._press(1)
	for i in 60:
		game.advance(t.DT)
	t.check(game.flips[1] < 0.0, "a flip ends by itself")
	var goal: Array = game._goals[2]
	game.discs.place(1, goal[0] + goal[1] * 2.2 + goal[2])
	game.out[1] = 0.0
	game.discs.velocity[1] = -goal[2] * 4.0
	for i in 60:
		game.advance(t.DT)
	t.check(game.left[2] == 6 and game.seats.points[2] == 6, "an unguarded ball goes in")
	# Balls stay on the table.
	game.restart()
	game.seats.start()
	var fine := true
	for i in 60 * 25:
		if game.phase != Game.PLAY:
			break
		if i % 20 == 0:
			game.flip(i / 20 % 4)
		game.advance(t.DT)
		for b in 3:
			fine = fine and (not game.discs.in_play(b) or Rect2(0, 0, 10, 10).has_point(game.discs.at[b]))
	t.check(fine, "balls stay on the table")
	game.free()
