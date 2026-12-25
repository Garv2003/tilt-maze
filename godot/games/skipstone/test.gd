extends RefCounted

const Skip := preload("res://games/skipstone/skipstone.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
## Seconds after the ideal moment that this bot taps.
var late := 0.0
var power := 0.8
var hoops := true

var _wait := 0
var _hop := -1
var _skip_it := false


func step(game: Node) -> void:
	if game.state == Skip.AIM:
		_wait += 1
		_hop = -1
		var way: float = game.hoop_bearing / Skip.TURN if hoops else 0.0
		if _wait > 15:
			game._aim.pull = Vector2.from_angle(way - PI / 2.0) * power
		if _wait >= 60:
			_wait = 0
			game._aim.pull = Vector2.ZERO
			if person:
				way += person._rng.randfn() * person.limits.shake * 0.15
			game.throw(Vector2.from_angle(way - PI / 2.0) * power)
	elif game.state != Skip.DONE:
		if game.hop != _hop and _wait != -1:
			_hop = game.hop
			_wait = -1
			_skip_it = person != null and person.slips()
		if _wait == -1:
			var left: float = game.touch_in()
			if (person.press_in(left) if person else left <= -late):
				_wait = 0
				if not _skip_it:
					game.tap()
	else:
		_wait = 0
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	var sharp := _middle(t, 0.0, 0.8, true)
	var slow := _middle(t, 0.09, 0.8, true)
	var never := _middle(t, 9.0, 0.8, true)
	t.check(sharp > slow * 2 and slow > never * 2, "timing pays, %d / %d / %d" % [sharp, slow, never])
	t.check(sharp > _middle(t, 0.0, 0.3, true), "a hard throw is worth more")
	t.check(sharp > _middle(t, 0.0, 0.8, false), "the hoops are worth more")

	var game: Node = t.open("skipstone", 2)
	game.throw(Vector2(0, -0.8))
	for frame in 60:
		if game.touch_in() < 0.4:
			break
		game.advance(t.DT)
	game.tap()
	t.check(game._spent, "a tap far too early is wasted")
	for frame in 60 * 30:
		game.advance(t.DT)
	t.check(game.state == Skip.AIM and game.throw_number == 2, "no taps sinks the stone")
	game.restart()
	t.check(game.throw_number == 1 and game.score == 0 and game.far == 0.0, "restart is clean")
	# The planned touch is the real one, waves included.
	game.throw(Vector2(0, -1.0))
	var worst := 0.0
	for frame in 60 * 12:
		if game.state != Skip.FLY:
			break
		game.advance(t.DT)
		if game.touch_in() <= 0.0 and game._tapped == 9.0:
			game.tap()
		elif game.state == Skip.FLY and game.touch_in() < 0.02:
			worst = maxf(worst, absf(game._high - game.water(game.far, game._clock)))
	t.check(worst < 0.25, "the stone is at the water when it touches, off by %.2f" % worst)
	t.check(game.skips > 5, "exact taps keep it going")
	game.free()


## The middle score of a few runs.
func _middle(t: RefCounted, lateness: float, strength: float, at_hoops: bool) -> int:
	var scores: Array[int] = []
	for number in 5:
		var game: Node = t.open("skipstone", number)
		var bot: RefCounted = get_script().new()
		bot.late = lateness
		bot.power = strength
		bot.hoops = at_hoops
		for frame in 60 * 150:
			if game.hud.is_open():
				break
			bot.step(game)
		t.check(game.over, "run %d ends" % number)
		scores.append(game.score)
		game.free()
	scores.sort()
	return scores[2]
