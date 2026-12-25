extends RefCounted

const WalledIn := preload("res://games/walled_in/walled_in.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
var _at := Vector2i.ZERO
var _to := Vector2i.ZERO
var _noise := RandomNumberGenerator.new()


## Looks at each cell, and turns towards the most room.
func step(game: Node) -> void:
	if game.rest <= 0.0 and not game.over:
		var me: Dictionary = game.riders[0]
		if person:
			_as_person(game, me)
		elif me.at != _at:
			_at = me.at
			game.turn(0, roomiest(game, 0, 4))
	game.advance(1.0 / 60)


## A person picks a turn when the wall gets near, and presses early or late.
func _as_person(game: Node, me: Dictionary) -> void:
	var clear: int = game.ahead(me.at, me.way, 6)
	if clear >= 5:
		_to = Vector2i.ZERO
		return
	if _to == Vector2i.ZERO or _to == me.way:
		_to = _by_eye(game, me)
		if _to == me.way:
			return
		if person.slips():
			_to = -_to
	var left: float = (clear - me.go) / game.speed(0) - 0.06
	if person.press_in(left):
		game.turn(0, _to)


## People judge space roughly.
func _by_eye(game: Node, me: Dictionary) -> Vector2i:
	var best := -INF
	var pick: Vector2i = me.way
	for way in [Vector2i(-me.way.y, me.way.x), Vector2i(me.way.y, -me.way.x)]:
		var value: float = game.reach(me.at + way, 150) * (1.0 + _noise.randfn() * person.limits.shake * 2.5) + game.ahead(me.at, way, 8) * 1.5
		if game.is_open(me.at + way) and value > best:
			best = value
			pick = way
	return pick


static func roomiest(game: Node, side: int, see: int, most := 400) -> Vector2i:
	var me: Dictionary = game.riders[side]
	var clear: int = game.ahead(me.at, me.way, see)
	if clear == see:
		return me.way
	var best := -INF
	var pick: Vector2i = me.way
	for way in [me.way, Vector2i(-me.way.y, me.way.x), Vector2i(me.way.y, -me.way.x)]:
		var value: float = game.reach(me.at + way, most) + game.ahead(me.at, way, 8) * 1.5
		if way == me.way and clear < 2:
			value -= 20.0
		if value > best:
			best = value
			pick = way
	return pick


func run(t: RefCounted) -> void:
	var won := 0
	for number in 8:
		var game: Node = t.open("walled_in", number)
		game.duel.rival = 1
		var bot: RefCounted = get_script().new()
		for frame in 60 * 200:
			if game.over:
				break
			bot.step(game)
		t.check(game.over, "match %d ends" % number)
		won += int(game.duel.points[0] == 3)
		game.free()
	t.check(won >= 6, "a good player beats the first rival, %d of 8" % won)

	# Looking for room beats turning at random.
	var game: Node = t.open("walled_in", 1)
	game.duel.two = true
	game.duel.goal = 12
	game.restart()
	var seen := [Vector2i.ZERO, Vector2i.ZERO]
	for frame in 60 * 400:
		if game.over:
			break
		for side in 2:
			var me: Dictionary = game.riders[side]
			if me.at == seen[side]:
				continue
			seen[side] = me.at
			if side == 0:
				game.turn(0, roomiest(game, 0, 4))
			elif not game.is_open(me.at + me.way) or _noise.randf() < 0.1:
				game.turn(1, Vector2i(-me.way.y, me.way.x) * (1 if _noise.randf() < 0.5 else -1))
		game.advance(t.DT)
	t.check(game.duel.points[0] >= 10, "seeing room beats random turns, %s" % [game.duel.points])

	game.duel.goal = 3
	game.duel.two = false
	game.duel.rival = 4
	game.restart()
	for frame in 60 * 60:
		game.advance(t.DT)
	t.check(game.over and game.duel.points[1] == 3 and game.duel.rival == 3, "never turning loses")

	# Late turns, turning back, and speed beside a trail.
	game.restart()
	var me: Dictionary = game.riders[0]
	game.turn(0, Vector2i.DOWN)
	t.check(me.turns.is_empty() and me.way == Vector2i.UP, "no turning back")
	var plain: float = game.speed(0)
	for y in range(1, 20):
		game.grid[game.index(me.at + Vector2i(1, -y))] = 2
	for frame in 90:
		game.advance(t.DT)
	t.check(game.speed(0) > plain * 1.4, "hugging a trail is faster")
	game.grid[game.index(me.at + me.way)] = 2
	while me.stuck < 0.1:
		game.advance(t.DT)
	game.turn(0, Vector2i.LEFT)
	game.advance(t.DT)
	t.check(not me.out and me.way == Vector2i.LEFT, "a turn at the last moment counts")

	game.duel.rival = 30
	var slowest := 0
	for i in 200:
		var began := Time.get_ticks_usec()
		game._think()
		slowest = maxi(slowest, Time.get_ticks_usec() - began)
	print("  walled_in: slowest thought %d us" % slowest)
	t.check(slowest < 12000, "the rival thinks fast enough, %d us" % slowest)
	game.free()
