extends RefCounted

const Game := preload("res://games/keep_them_up/keep_them_up.gd")

var person: RefCounted
var mash := 0.0  # seconds between taps of both hands, without looking
var _rng := RandomNumberGenerator.new()
var _plans := {}  # hand: {ball, at, early, miss}


func _init() -> void:
	_rng.seed = 4


## Decides for each ball how low to take it, and keeps to that.
func step(game: Node) -> void:
	if mash > 0.0:
		if fmod(game.time, mash) < 1.0 / 60:
			game.tap(0)
			game.tap(1)
		game.advance(1.0 / 60)
		return
	for hand in 2:
		var ball: Dictionary = game._lowest(hand)
		if ball.is_empty():
			continue
		if not _plans.has(hand) or not is_same(_plans[hand].ball, ball) or _plans[hand].since > game._since[hand]:
			_plans[hand] = _plan(game, ball)
		_plans[hand].since = game._since[hand]
		var plan: Dictionary = _plans[hand]
		if plan.skip:
			continue
		var gap: float = plan.at - ball.at.y
		var left: float = gap / maxf(ball.by.y, 60.0)
		if left <= plan.early and ball.at.y > Game.REACH - 40.0:
			game.tap(hand)
			plan.skip = game._since[hand] > 0.0
	game.advance(1.0 / 60)


func _plan(game: Node, ball: Dictionary) -> Dictionary:
	var many: int = game.count()
	var plan := {"ball": ball, "since": game._since[ball.hand], "early": 0.0, "skip": false}
	# With more balls most people throw higher, to have time.
	var height := 0.45 + 0.12 * (many - 2)
	if person == null:
		height = 0.35 + 0.1 * (many - 2)
	elif person.age == "10":
		height += 0.1
	height += _rng.randfn() * 0.08
	if game.star != Vector2.ZERO and _rng.randf() < (0.8 if person == null else 0.5):
		height = clampf((Game.LOWEST - game.star.y) / (Game.LOWEST - Game.HIGHEST), 0.1, 0.9)
	# Do not let two balls come down into one hand together.
	var best := -1.0
	var chosen := height
	for i in 7:
		var try := clampf(height + (i - 3) * 0.1, 0.06, 0.88)
		var y := lerpf(Game.REACH, Game.GROUND, try)
		var land := _seconds(game, ball.at.y, ball.by.y, y) + _flight(game, y)
		var near := 9.0
		for other in game.balls:
			if not is_same(other, ball) and other.hand != ball.hand:
				near = minf(near, absf(_seconds(game, other.at.y, other.by.y, 760.0) - land))
		var good := minf(near, 0.45) - absf(try - height) * 0.35
		if good > best or i == 0:
			best = good
			chosen = try
	plan.at = lerpf(Game.REACH, Game.GROUND, chosen)
	if ball.gift:
		plan.skip = many >= (4 if person == null else 3) or person != null and _rng.randf() < 0.5
	if person:
		# More balls to watch, less exact hands.
		plan.early = _rng.randfn() * person.limits.timing * (0.9 + 0.55 * (many - 2))
		if _rng.randf() < person.limits.slip * (0.35 + 0.45 * (many - 2)):
			plan.skip = true
	return plan


func _seconds(game: Node, y: float, speed: float, to: float) -> float:
	var pull: float = game.pull()
	return (-speed + sqrt(maxf(0.0, speed * speed + 2.0 * pull * (to - y)))) / pull


func _flight(game: Node, y: float) -> float:
	return _seconds(game, y, -sqrt(2.0 * game.pull() * (y - game.top_for(y))), 760.0)


func pose(game: Node) -> void:
	for frame in 60 * 90:
		step(game)
		if game.count() == 3 and game.star != Vector2.ZERO and frame > 60 * 20 and game._push[0] > 0.6 and game.balls.all(func(ball: Dictionary) -> bool: return ball.at.y < 860.0):
			break


func run(t: RefCounted) -> void:
	for number in 5:
		var game: Node = t.play("keep_them_up", number, 60.0)
		t.check(not game.over and game.score >= 60, "a good juggler lasts, %d in run %d" % [game.score, number])
		game.free()
	for every: float in [0.08, 0.15, 0.25, 0.4]:
		var game: Node = t.open("keep_them_up", 3)
		var bot: RefCounted = get_script().new()
		bot.mash = every
		for frame in 60 * 60:
			bot.step(game)
		t.check(game.over, "tapping every %.2f s loses" % every)
		game.free()

	var game: Node = t.open("keep_them_up", 1)
	# A low hand throws high and a high hand throws low.
	var tops: Array[float] = []
	var got: Array[int] = []
	for y: float in [Game.REACH + 10.0, Game.GROUND - 10.0]:
		game.restart()
		game.balls[0].at = Vector2(Game.HANDS[0], y)
		game.balls[0].by = Vector2(0, 300)
		game.tap(0)
		got.append(game.score)
		var top := 999.0
		for frame in 200:
			game.advance(t.DT)
			top = minf(top, game.balls[0].at.y)
			if game.balls[0].by.y > 0.0 and game.balls[0].at.y > 700.0:
				break
		tops.append(top)
		t.check(absf(game.balls[0].at.x - Game.HANDS[1]) < 80.0, "it comes down by the other hand")
	t.check(tops[0] > tops[1] + 250.0, "high catch %d, low catch %d" % [tops[0], tops[1]])
	t.check(got == [3, 1], "a high catch is worth more")

	game.restart()
	game.balls[0].at = Vector2(Game.HANDS[0], Game.REACH - 25.0)
	game.balls[0].by = Vector2(0, 500)
	game.tap(0)
	for i in 6:
		game.advance(t.DT)
	t.check(game.score == 3 and game.shut[0] == 0.0, "a tap a little early still counts")
	game.tap(1)
	t.check(game.shut[1] > 0.0, "an empty tap closes the hand")

	game.restart()
	game._toss(1, true)
	game.balls[1].at = Vector2(Game.HANDS[1], Game.GROUND + 40.0)
	game.balls[1].by = Vector2(0, 400)
	game.advance(t.DT)
	game.advance(t.DT)
	t.check(game.drops == 3 and game.balls.size() == 1, "a ball that was only offered may fall")
	for i in 3:
		game.balls[0].at = Vector2(Game.HANDS[0], Game.GROUND + 41.0)
		game.balls[0].by = Vector2(0, 400)
		game.advance(t.DT)
		if game.balls.is_empty() and not game.over:
			game._toss(0, false)
	t.check(game.over and game.hud.is_open(), "three drops end the run")
	game.hud._close_panel(true)

	game.restart()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(600, 900)
	game._unhandled_input(touch)
	t.check(game.shut[1] > 0.0 and game.shut[0] == 0.0, "the right half is the right hand")
	var key := InputEventKey.new()
	key.keycode = KEY_LEFT
	key.pressed = true
	game._unhandled_input(key)
	t.check(game.shut[0] > 0.0, "the left key is the left hand")
	game.free()
