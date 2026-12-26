extends RefCounted

const Game := preload("res://games/through_gap/through_gap.gd")
const Save := preload("res://shared/save.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var pace := 0.9  # seconds between flings
var shake := 0.05
var _noise := RandomNumberGenerator.new()
var _wait := 0.8
var _pick := -1


func step(game: Node) -> void:
	_wait -= 1.0 / 60
	if game.rest <= 0.0 and not game.over and _wait <= 0.0:
		if _pick >= 0:
			game.let_go(0)
			_pick = -1
			_wait = pace * _noise.randf_range(0.7, 1.3)
		else:
			_take(game)
	game.advance(1.0 / 60)


func _take(game: Node) -> void:
	var mine: Array = range(game.discs.at.size()).filter(func(i: int) -> bool:
		return game.side_of(i) == 0 and game.discs.velocity[i].length() < 2.0)
	if mine.is_empty():
		return
	var free := mine.filter(func(i: int) -> bool: return not game.blocked(i))
	if not free.is_empty() and not (person and person.slips()):
		mine = free
	_pick = mine[_noise.randi_range(0, mine.size() - 1)]
	game.grab(0, _pick, 0)
	if game.holds.has(0):
		var off: float = person.limits.shake * 0.6 if person else shake
		game.holds[0].pull = game.shot_for(_pick).rotated(_noise.randfn() * off)
	_wait = 0.35 + (person.limits.track if person else 0.1)


func pose(game: Node) -> void:
	game.duel.two = true
	game.restart()
	game.duel.hide_switch()
	var spots := [Vector2(2.2, 12.4), Vector2(5.6, 11.2), Vector2(8.2, 13.2), Vector2(3.4, 9.3), Vector2(5.2, 6.2),
		Vector2(2.0, 2.0), Vector2(4.6, 3.4), Vector2(8.0, 5.0), Vector2(7.2, 1.4), Vector2(1.6, 5.4)]
	for i in 10:
		game.discs.place(i, spots[i])
	game.grab(0, 1, 0)
	game.holds[0].pull = Vector2(-0.1, -0.75)
	game.grab(1, 6, 1)
	game.holds[1].pull = Vector2(0.08, 0.6)


## mode "10/1": an age (0 for the plain bot) against a rival.
func whole(t: RefCounted, number: int, mode := "0/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("through_gap", number * 7919)
	game.duel.rival = int(mode.get_slice("/", 1))
	game.restart()
	var bot: RefCounted = get_script().new()
	bot._noise.seed = number
	bot.pace = pace
	bot.shake = shake
	if not mode.begins_with("0"):
		bot.person = load("res://tests/person.gd").new(mode.get_slice("/", 0), number)
		bot.pace = 1.2 if mode.begins_with("10") else 0.8
	var time := 0.0
	while not game.over and time < 400.0:
		bot.step(game)
		time += 1.0 / 60
	var points: Array = game.duel.points
	var result := {"ended": game.over, "seconds": time, "won": points[0] > points[1],
		"share": [float(points[0] > points[1]), float(points[0]), float(points[1]), 0.0]}
	game.free()
	return result


func run(t: RefCounted) -> void:
	var won := 0
	for number in 3:
		var result := whole(t, number + 1, "10/1")
		t.check(result.ended, "a match ends")
		won += int(result.won)
	t.check(won >= 2, "a child beats the first rival, %d of 3" % won)
	pace = 99.0
	t.check(not whole(t, 3, "0/1").won, "doing nothing loses")

	var game: Node = t.open("through_gap", 2)
	game.duel.two = true
	game.restart()
	# Discs thrown about at random stay on the table and never sit in the wall.
	var noise := RandomNumberGenerator.new()
	noise.seed = 5
	var fine := true
	for frame in 60 * 14:
		if frame % 10 == 0:
			game.fling(noise.randi_range(0, 9), Vector2.from_angle(noise.randf() * TAU))
		game.advance(t.DT)
		for at: Vector2 in game.discs.at:
			fine = fine and Rect2(Vector2.ZERO, Game.SIZE).has_point(at)
			fine = fine and (absf(at.y - Game.MIDDLE) > 0.6 or absf(at.x - 5.0) < game.gap() + 0.1)
	t.check(fine, "discs stay on the table and out of the wall")
	game.restart()
	game.grab(0, 7, 3)
	t.check(game.holds.is_empty(), "the other side's discs cannot be taken")
	for i in 5:
		game.discs.place(i, Vector2(1.5 + i * 1.7, 4.0))
	game.advance(t.DT)
	t.check(game.duel.points == [1, 0], "an empty half takes the round")
	game.restart()
	game.clock = Game.LONGEST + 1.0
	game.discs.place(0, Vector2(5, 4))
	game.advance(t.DT)
	t.check(game.duel.points == [1, 0], "when time is up, fewer discs wins")
	game.free()
