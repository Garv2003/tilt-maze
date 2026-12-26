extends RefCounted

const Game := preload("res://games/one_way_each/one_way_each.gd")
const Save := preload("res://shared/save.gd")

var how := ["good", "", "", ""]  # what the people do; "" is a computer
var _dt := 1.0 / 60
var _wait := [0.0, 0.0, 0.0, 0.0]
var _rng := RandomNumberGenerator.new()


## One frame, with simulated people. They push when it is their turn, after a
## moment; careless ones are slow, do not look at the guards and often err.
func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == Game.WALK:
		for seat in 4:
			if game.seats.human[seat]:
				_act(game, seat)
	game.advance(_dt)


func _act(game: Node, seat: int) -> void:
	if game.seats.held[seat]:
		game.seats._release(seat)
	_wait[seat] -= _dt
	if _wait[seat] > 0.0 or how[seat] == "idle":
		return
	_wait[seat] = 0.1
	var tap := false
	match how[seat]:
		"mad":
			tap = true
		"good":
			var next: int = game.advice()
			tap = game.part >= 1.0 and next >= 0 and game.owner_of[next] == seat
			_wait[seat] = _rng.randf_range(0.3, 0.55) if tap else 0.2
		"careless":
			_wait[seat] = _rng.randf_range(0.5, 1.0)
			var way: int = game.way_of(seat)
			var next: int = game.advice()
			tap = next == way or game.open[game.cell][way] and _rng.randf() < 0.12
	if tap:
		game.seats._press(seat)


## Plays one run. `way` names what the people do, such as "good" or "good+mad".
func whole(t: RefCounted, number: int, way: String, dt := 1.0 / 60) -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var people := [] if way == "bots" else Array(way.split("+"))
	how = ["", "", "", ""]
	_dt = dt
	_rng.seed = number
	_wait = [0.0, 0.0, 0.0, 0.0]
	var game: Node = t.open("one_way_each", number)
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
	var good := _average(t, "good", 2)
	var idle := _average(t, "idle", 1)
	var mad := _average(t, "mad", 2)
	t.check(good > 25.0, "a person and three computers get far, %.0f" % good)
	t.check(idle < good * 0.4 and mad < good * 0.7, "doing nothing %.0f or tapping madly %.0f does not" % [idle, mad])
	t.check(_average(t, "good+good+idle", 1) > good * 0.4, "somebody asleep does not ruin it")

	var game: Node = t.open("one_way_each", 3)
	game.seats.human.fill(true)
	game.seats.start()
	for number in 25:
		# Every floor has a way round all guards.
		var shut := {}
		for guard in game.guards:
			for i in 4:
				shut[Vector2i(guard.a.lerp(guard.b, i / 3.0).round())] = true
		t.check(game._reach(game.door, shut)[game.start] < 99, "floor %d has a safe way" % game.level)
		var before: PackedInt32Array = game.owner_of.duplicate()
		game._new_floor()
		for way in 4:
			t.check(game.owner_of[way] != before[way], "everybody gets another way")
	while game.phase != Game.WALK:
		game.advance(t.DT)
	for way in 4:
		if game.open[game.cell][way]:
			var here: Vector2i = game.cell
			game.seats._press(game.owner_of[way])
			game.seats._release(game.owner_of[way])
			for frame in 20:
				game.advance(t.DT)
			t.check(game.cell == here + Game.WAYS[way], "a tap goes one step your way")
			break
	game.free()
