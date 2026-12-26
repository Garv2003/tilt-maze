extends RefCounted

const Game := preload("res://games/drop_and_double/drop_and_double.gd")
const Jar := preload("res://games/drop_and_double/jar.gd")

var person: RefCounted
var blind := false
var _rng := RandomNumberGenerator.new()
var _wait := 0.0
var _to := -1.0


func _init() -> void:
	_rng.seed = 11  # the same play every time


## Looks where the ball would land and likes its equals best.
func step(game: Node) -> void:
	if game.can_drop():
		_wait -= 1.0 / 60
		if _to < 0.0:
			_to = _choose(game)
			_wait = 0.55 if person == null else 0.5 + person.limits.track * 2.0
		game.aim(move_toward(game.hand, _to, 0.2))
		if _wait <= 0.0 and absf(game.hand - _to) < 0.01 or _wait < -1.5:
			game.drop()
			_to = -1.0
	game.advance(1.0 / 60)


func _choose(game: Node) -> float:
	var wide: float = Jar.RADIUS[game.ball]
	if blind or (person != null and person.slips()):
		return _rng.randf_range(wide, Jar.WIDE - wide)
	var best := 5.0
	var most := -INF
	for i in 25:
		var x := lerpf(wide, Jar.WIDE - wide, i / 24.0)
		var land: Array = game.jar.landing(x, wide)
		var worth: float = land[0]
		if land[1] >= 0:
			var under: int = game.jar.power[land[1]]
			if under == game.ball:
				worth += 12.0 + absf(game.jar.at[land[1]].x - x) * -1.0
			elif under < game.ball:
				worth -= 2.5
			else:
				worth -= (under - game.ball) * 0.35
		# Beside its equal is nearly as good: a push may join them.
		for ball in game.jar.count():
			if game.jar.power[ball] == game.ball and ball != land[1]:
				var gap: float = game.jar.at[ball].distance_to(Vector2(x, land[0])) - wide * 2.0
				worth += maxf(0.0, 6.0 - gap * 4.0)
			elif game.jar.power[ball] > 4 and absf(game.jar.at[ball].x - x) < game.jar.radius[ball] and game.jar.at[ball].y > land[0]:
				worth -= 0.6  # do not bury the big ones
		if worth > most:
			most = worth
			best = x
	if person != null:
		best += _rng.randfn() * person.limits.shake * 2.2
	return clampf(best, wide, Jar.WIDE - wide)


func pose(game: Node) -> void:
	for frame in 60 * 55:
		step(game)
		if game.ended:
			break
	game.refresh()


func run(t: RefCounted) -> void:
	# Two equal balls join into the double, wherever they meet.
	var jar := Jar.new()
	jar.add(Vector2(4.0, 11.0), 3)
	jar.add(Vector2(4.4, 8.0), 3)
	for i in 240:
		jar.run(1)
	t.check(jar.count() == 1 and jar.power[0] == 4 and jar.joined.size() == 1, "two eights make one sixteen")
	jar = Jar.new()
	jar.add(Vector2(4.0, 11.0), Jar.TOP)
	jar.add(Vector2(6.0, 5.0), Jar.TOP)
	for i in 400:
		jar.run(1)
	t.check(jar.count() == 0, "two of the largest vanish")

	# A full jar: nothing leaves it, nothing sinks into another, and it comes to rest.
	jar = Jar.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 45:
		jar.add(Vector2(1.0 + i % 8 * 1.1, 11.0 - i / 8 * 1.5), 1 + (i * 5 + i / 8 * 2) % 7)
	var slowest := []
	for frame in 300:
		var began := Time.get_ticks_usec()
		jar.run(2)
		slowest.append(Time.get_ticks_usec() - began)
	var deep := 0.0
	var inside := true
	for i in jar.count():
		inside = inside and Rect2(0, -9, Jar.WIDE, Jar.TALL + 9).grow(0.01).encloses(Rect2(jar.at[i], Vector2.ZERO).grow(jar.radius[i] - 0.02))
		for j in range(i + 1, jar.count()):
			deep = maxf(deep, jar.radius[i] + jar.radius[j] - jar.at[i].distance_to(jar.at[j]))
	slowest.sort()
	t.check(inside and deep < 0.2, "nothing leaves the jar or sinks in, %.2f deep" % deep)
	t.check(slowest[150] < 4000, "45 balls are cheap, %d us a frame" % slowest[150])

	# Same drops, same end.
	var ends := []
	for i in 2:
		var twin: Node = t.open("drop_and_double", 5)
		for frame in 900:
			if frame % 40 == 0:
				twin.aim(fmod(frame * 0.37, 10.0))
				twin.drop()
			twin.advance(1.0 / 60)
		ends.append([twin.score, twin.jar.at])
		twin.free()
	t.check(ends[0] == ends[1], "the same drops end the same")

	var scores := [0, 0]
	var drops := [0, 0]
	var most := 0
	for way in 2:
		for number in 2:
			var game: Node = t.open("drop_and_double", number)
			var bot: RefCounted = get_script().new()
			bot.blind = way == 0
			bot._rng.seed = number
			for frame in 60 * 400:
				if game.ended:
					break
				bot.step(game)
				most = maxi(most, game.jar.count())
			t.check(game.ended and game.hud.is_open(), "a full jar ends the run")
			scores[way] += game.score
			drops[way] += game.drops
			game.free()
	t.check(drops[1] > drops[0] * 1.15, "aiming keeps the jar open longer: %s drops, score %s" % [drops, scores])
	t.check(most <= Jar.MOST, "never more than %d balls, %d here" % [Jar.MOST, most])
