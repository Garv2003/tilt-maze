extends RefCounted

const Game := preload("res://games/gathering_snow/gathering_snow.gd")
const Things := preload("res://games/gathering_snow/things.gd")

var person: RefCounted
var blind := false  # wanders about
var _rng := RandomNumberGenerator.new()
var _goal := -1
var _look := 0
var _way := Vector2.RIGHT
var _was := Vector2.ZERO
var _still := 0


func _init() -> void:
	_rng.seed = 11  # the same play every time


## Rolls to what is worth most for its distance, round what is too big.
func step(game: Node) -> void:
	_look -= 1
	if blind:
		if _look <= 0:
			_look = 50
			_way = Vector2.from_angle(_rng.randf() * TAU)
		game.advance(1.0 / 60, _way)
		return
	if _look <= 0:
		_look = 12 if person == null else int(person.limits.track * 90.0)
		_way = _choose(game)
		_still = _still + 1 if game.at.distance_to(_was) < game.size * 1.5 else 0
		_was = game.at
		if _still > 5:
			# Going nowhere: a person tries another way.
			_way = Vector2.from_angle(_rng.randf() * TAU)
			_look = 50
			_still = 0
	game.advance(1.0 / 60, person.steer(_way) if person != null else _way)


func _choose(game: Node) -> Vector2:
	var best := 0.0
	var way: Vector2 = game.lead if game.lead != Vector2.ZERO else -game.at.normalized()
	var off := Vector2.ZERO
	var quick: float = game.speed.length()
	var sharp: bool = person == null or not person.slips()
	var walls := []
	var goods := []
	# Who has a steady hand also charges at what is a little too big.
	var bold: bool = person == null or person.limits.shake < 0.18
	for i in game.near(game.at, 5.0 + game.size * 4.0):
		var kind: int = game.kinds[i]
		if kind < 0:
			continue
		var wide: float = Things.KINDS[kind][1]
		if wide <= game.size or bold and wide <= game.size * Game.CHARGE and quick > game.top_speed() * 0.85:
			goods.append([game.places[i] - game.at, wide])
		elif sharp:
			walls.append([game.places[i] - game.at, wide + game.size * 0.9])
	for good in goods:
		var to: Vector2 = good[0]
		var far := maxf(to.length(), 0.01)
		var worth: float = pow(good[1] / game.size, 1.6) / (maxf(far - game.size, 0.1) + game.size + 0.5) * (1.3 + to.dot(game.speed) / far / maxf(quick, 0.1))
		if worth <= best:
			continue
		for wall in walls:
			# Something too big lies on the way.
			if wall[0].distance_to(to * clampf(wall[0].dot(to) / far / far, 0.0, 1.0)) < wall[1]:
				worth = 0.0
				break
		if worth > best:
			best = worth
			way = to / far
	for wall in walls:
		var gap: float = wall[0].length() - wall[1]
		if gap < 0.3 + quick * 0.25:
			off -= wall[0].normalized() * 0.4 / maxf(gap, 0.2)
	return (way + off).normalized()


func pose(game: Node) -> void:
	for frame in 60 * 45:
		step(game)
		if frame % 6 == 0:
			game.refresh()


func run(t: RefCounted) -> void:
	var game: Node = t.open("gathering_snow", 1)
	var sizes: Array[int] = []
	for number in 2:
		var bot: RefCounted = get_script().new()
		bot.blind = number == 1
		game.restart()
		var frames: int = 0
		while not game.ended and frames < 60 * 130:
			bot.step(game)
			frames += 1
		t.check(game.ended and game.hud.is_open(), "sunset ends the run")
		sizes.append(game.score)
		game.hud._close_panel(true)
	t.check(sizes[0] > 200 and sizes[0] > sizes[1] * 1.3, "looking where to roll pays: %s" % [sizes])

	game.restart()
	for kind in Things.KINDS.size():
		var wide: float = Things.KINDS[kind][1]
		game.size = wide * 1.01
		t.check(game.takes(wide, 0.0), "%s fit a ball of their size" % Things.KINDS[kind][0])
		game.size = wide / 1.2
		t.check(not game.takes(wide, 0.0) and game.takes(wide, game.top_speed()), "a bigger one needs speed")
		game.size = wide / 1.5
		t.check(not game.takes(wide, game.top_speed()), "far too big never works")
	game.size = 1.0
	var house: int = game.starts[6]
	game.at = game.places[house] + Vector2(0, 3.2)
	game.speed = Vector2(0, -5)
	game.advance(1.0 / 60, Vector2(0, -1))
	t.check(game.bumps == 1 and game.size < 1.0 and game.speed.y > 0.0, "a house knocks the ball back")
	game.free()
