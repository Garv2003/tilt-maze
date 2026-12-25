extends RefCounted

const LongTail := preload("res://games/long_tail/long_tail.gd")
const TURNS := [0.0, -0.5, 0.5, -1.0, 1.0]
const LOOK := 34  # steps to look ahead, each 0.18 units

## Set by tests/ages.gd to play like a person.
var person: RefCounted
## Circles dots first when there is room.
var greedy := false

var _wait := 0
var _turn := 0.0


func step(game: Node) -> void:
	if _wait <= 0:
		_wait = 5
		_turn = _choose(game)
	_wait -= 1
	var turn := _turn
	if person != null:
		turn = person.steer(Vector2(_turn * minf(1.0, person.pace() * 0.45), 0)).x
	game.advance(1.0 / 60, turn)


## Tries a few turns in the mind and takes the one that stays free the longest
## and ends closest to the dot. Knows that the tail will have moved on by then.
func _choose(game: Node) -> float:
	var body := {}
	for i in range(0, maxi(0, game.tail.size() - 8), 2):
		body[Vector2i(game.tail[i] / 0.4)] = i * LongTail.GAP + game._grow + 0.3
	var goal: Vector2 = game.dot
	if greedy and not game.looped and game.length < 16.0:
		# Aim beside the dot, always a little further round it.
		var out: Vector2 = game.head - game.dot
		var way := 1.0 if game.turned >= 0.0 else -1.0
		if out.length() < 3.0:
			goal = game.dot + out.normalized().rotated(way * 0.9) * 1.45
	var best := 0.0
	var top := -INF
	for plan in 7:
		var turn: float = TURNS[plan % 5]
		var hold := plan > 4  # keep circling instead of heading for the dot
		if hold:
			turn = -1.0 if plan == 5 else 1.0
		var at: Vector2 = game.head
		var angle: float = game.angle
		var free := 0
		var near := 20.0
		var reached := false
		for i in LOOK:
			if i < 6 or hold:
				angle += turn * 0.18 / LongTail.TURN
			else:
				var want := angle_difference(angle, (goal - at).angle())
				angle += clampf(want * 2.0, -1.0, 1.0) * 0.18 / LongTail.TURN
			at += Vector2.from_angle(angle) * 0.18
			# Close to a wall already: only what leads away from it counts.
			var edge := 0.35 if i > 4 else 0.05
			if at.x < edge or at.y < edge or at.x > LongTail.FIELD.x - edge or at.y > LongTail.FIELD.y - edge:
				break
			if _hits(body, at, i * 0.18):
				break
			free += 1
			if not reached:
				near = minf(near, at.distance_to(goal) + i * 0.05)
				if goal == game.dot and at.distance_to(goal) < 0.55:
					reached = true
					near = i * 0.1  # sooner is better, or it would circle forever
		var value := free * 1.0 - near * 1.2 - absf(turn) * 0.05 + (12.0 if reached and free > 12 else 0.0)
		if value > top:
			top = value
			best = turn
	return best


func _hits(body: Dictionary, at: Vector2, gone: float) -> bool:
	for off in [Vector2(0.2, 0), Vector2(-0.2, 0), Vector2(0, 0.2), Vector2(0, -0.2)]:
		if body.get(Vector2i((at + off) / 0.4), 0.0) > gone:
			return true
	return false


func run(t: RefCounted) -> void:
	var plain := _scores(t, false)
	t.check(plain[1] >= 18, "a careful bot eats well, scores %s" % [plain])
	t.check(plain[0] >= 8, "no careful run ends early, scores %s" % [plain])
	var bold := _scores(t, true)
	t.check(bold[0] + bold[1] + bold[2] > plain[0] + plain[1] + plain[2], "circling pays over whole runs, %s against %s" % [bold, plain])

	var idle: Node = t.open("long_tail", 3)
	for frame in 60 * 20:
		idle.advance(t.DT, 0.0)
	t.check(idle.over, "never steering loses")
	idle.free()

	var game: Node = t.open("long_tail", 4)
	game.dot = game.head + Vector2(LongTail.TURN + 0.6, 0)
	game.turned = 0.0
	for frame in 60 * 4:
		game.advance(t.DT, 0.57)
		if game.looped:
			break
	t.check(game.looped and game.worth() == 5 and not game.over, "a full circle makes the dot pay 5")

	# A wall touched for an instant is forgiven.
	game.restart()
	game.eaten = 3
	game.head = Vector2(LongTail.FIELD.x / 2, 0.1)
	for frame in 4:
		game.advance(t.DT, 0.0)
	t.check(not game.over, "touching a wall for an instant is safe")
	for frame in 60:
		game.advance(t.DT, 0.0)
	t.check(game.over, "staying at it is not")
	game.free()


func _scores(t: RefCounted, bold: bool) -> Array[int]:
	var scores: Array[int] = []
	for number in 3:
		var game: Node = t.open("long_tail", number)
		var bot: RefCounted = get_script().new()
		bot.greedy = bold
		for frame in 60 * 80:
			if game.over:
				break
			bot.step(game)
		scores.append(game.score)
		game.free()
	scores.sort()
	return scores
