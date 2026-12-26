extends RefCounted

const Table := preload("res://games/two_flippers/table.gd")

var person: RefCounted
var blind := false  # flips all the time without looking
var _aim := RandomNumberGenerator.new()
var _down := [0.0, 0.0]
var _skip := false
var _coming := -1
var _spot := 0.7  # where along the flipper to meet the ball
var _wait := 0.0
var _left := 0.0
var _look_again := 0


func _init() -> void:
	_aim.seed = 11  # the same play every time


## Waits until the ball rolls over a spot on the flipper, then hits it.
func step(game: Node) -> void:
	for side in 2:
		if _down[side] > 0.0:
			_down[side] -= 1.0 / 60
			if _down[side] <= 0.0:
				game.press(side, false)
	if game.waiting:
		_wait += 1.0 / 60
		if _wait > 0.8:
			_wait = 0.0
			_press(game, 1)
	elif blind:
		if _aim.randf() < 0.05:
			_press(game, _aim.randi() % 2)
	elif game.table.live:
		_look(game)
	game.advance(1.0 / 60)


func _press(game: Node, side: int) -> void:
	game.press(side, true)
	_down[side] = 0.16


func _look(game: Node) -> void:
	var at: Vector2 = game.table.at
	var way: Vector2 = game.table.speed
	if at.y < 9.5 or way.y < -2.0:
		_coming = -1
		return
	_left -= 1.0 / 60
	_look_again -= 1
	if _look_again > 0 and _left > 0.1:
		return
	_look_again = 4
	var found := _follow(game.table.copy())
	if found.x >= 0.0:
		if _coming != int(found.y) or found.x > 0.03:
			_left = found.x
		if _coming != int(found.y):
			_coming = int(found.y)
			_spot = _aim.randf_range(0.45, 0.8)
			# Asleep, or misjudged where it would come down.
			_skip = person != null and (person.slips() or _aim.randf() < person.limits.shake)
	if _coming < 0 or _skip or _down[_coming] > 0.0:
		return
	if person.press_in(_left - 0.02) if person != null else _left < 0.03:
		_press(game, _coming)
		_coming = -1


## Follows the ball with the flippers at rest: seconds until it lies ready to
## be hit, and on which side.
func _follow(ghost: Table) -> Vector2:
	ghost.up = [false, false]
	for i in 100:
		for k in 4:
			ghost.step()
		if not ghost.live:
			break
		var side := int(ghost.at.x > 5.0)
		if absf(ghost.at.x - 5.0) < 0.75 and ghost.at.y > 12.1:
			return Vector2((i + 1) * 4 * Table.DT, side)  # down the middle: just reachable
		var along: float = (ghost.at.x - Table.HINGES[side].x) * (1.0 if side == 0 else -1.0)
		if along > Table.LONG * _spot and ghost.at.y > Table.HINGES[side].y + along * 0.55 - 0.62:
			return Vector2((i + 1) * 4 * Table.DT, side)
	return Vector2(-1, 0)


func pose(game: Node) -> void:
	for frame in 60 * 25:
		step(game)
		if game.ended:
			break
	game.refresh()


func run(t: RefCounted) -> void:
	# The hardest shots at every wall from everywhere stay on the table.
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var inside := true
	var table := Table.new()
	for shot in 60:
		table.serve(Vector2(rng.randf_range(2.0, 8.0), rng.randf_range(8.6, 9.4)), Vector2.from_angle(rng.randf() * TAU) * Table.FASTEST)
		for i in 400:
			table.step()
			if not table.live:
				break
			var at := table.at
			inside = inside and at.x > 0.2 and at.x < 9.8 and at.y > 0.2 and (at.y < 11.5 or at.x > 1.0 and at.x < 9.0)
	t.check(inside, "no wall lets the ball through")

	# A ball falling at full speed on a flipper that is still, or on its way up.
	var held := true
	var lifted := 0
	for shot in 60:
		table = Table.new()
		var side := shot % 2
		var along := 0.3 + 1.2 * (shot / 60.0)
		var x: float = Table.HINGES[side].x + (along if side == 0 else -along)
		table.serve(Vector2(x, 9.0 + shot % 7 * 0.1), Vector2(0, Table.FASTEST))
		for i in 200:
			if i == 40 + shot % 30:
				table.up[side] = true
			table.step()
			var hinge: Vector2 = Table.HINGES[side]
			var under := hinge + (table.tip(side) - hinge) * clampf(along / Table.LONG, 0.0, 1.0)
			if absf(table.at.x - x) < 0.3 and table.at.y > under.y + 0.25:
				held = false
		lifted += int(table.at.y < 11.0 or table.speed.y < 0.0)
	t.check(held, "no ball goes through a flipper")
	t.check(lifted > 40, "a raised flipper sends it up, %d of 60" % lifted)

	# Left alone anywhere, the ball always comes down.
	var worst := 0.0
	var nudged := 0
	for number in 24:
		var game: Node = t.open("two_flippers", number)
		game.press(0, true)
		game.press(0, false)
		game.table.serve(Vector2(rng.randf_range(0.4, 9.6), rng.randf_range(5.0, 10.0)), Vector2.ZERO)
		game._saved = true
		var seconds := 0.0
		while game.balls == 3 and seconds < 60.0:
			game.advance(1.0 / 60)
			seconds += 1.0 / 60
		worst = maxf(worst, seconds)
		nudged += game.nudges
		game.free()
	t.check(worst < 45.0, "a ball left alone comes down, after %.0f s at most, helped %d times" % [worst, nudged])

	var game: Node = t.open("two_flippers", 1)
	game.press(0, true)
	for i in 5:
		game._happened("over", i, Vector2(5, 5))
	t.check(game.table.open and game.lit == 31, "five lamps open the hole")
	var before: int = game.score
	game._happened("hole", 0, Table.HOLE)
	t.check(game.score == before + 500 and game.round_no == 2 and game.lit == 0, "the hole pays, and then all pays double")
	game._lost()
	t.check(game.balls == 3 and game.waiting, "a ball lost at once comes back")
	for i in 3:
		game._seen = 99.0
		game._lost()
	t.check(game.ended and game.hud.is_open(), "three balls and it ends")
	game.free()

	# How long the three balls last, at most 60 s each time.
	var lasted := [0, 0]
	for kind in 2:
		for number in 3:
			var match_game: Node = t.open("two_flippers", number)
			var bot: RefCounted = get_script().new()
			bot.blind = kind == 0
			bot._aim.seed = number
			for frame in 60 * 60:
				if match_game.ended:
					break
				bot.step(match_game)
				lasted[kind] += 1
			match_game.free()
	t.check(lasted[1] > lasted[0] * 1.3, "watching the ball keeps it longer: %s frames" % [lasted])
