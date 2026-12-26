extends RefCounted

const Game := preload("res://games/heavy_feather/heavy_feather.gd")
const Hills := preload("res://games/heavy_feather/hills.gd")

var person: RefCounted
var blind := false  # presses without looking
var _rng := RandomNumberGenerator.new()
var _skip := 0.0
var _err := 0.0
var _look := 0
var _down := false
var _was := false


func _init() -> void:
	_rng.seed = 11  # the same play every time


## Heavy over every way down. In the air, heavy only when that ends along a way
## down.
func step(game: Node) -> void:
	if blind:
		if _rng.randf() < 0.03:
			game.heavy = not game.heavy
		game.advance(1.0 / 60)
		return
	var late: float = 0.02 if person == null else person.limits.track + _err
	_look -= 1
	if _look <= 0:
		_look = 4
		if game.flying:
			_down = _dive(game, maxf(late, 0.0))
		else:
			_down = game.hills.slope(game.at.x + game.speed.x * late) < -0.04
	var down := _down
	if person != null:
		_skip -= 1.0 / 60
		if _skip <= -0.5:
			_skip = 0.55 if person.slips() or _rng.randf() < person.limits.shake * 0.25 else 0.0
		down = person.steer(Vector2(1.0 if down else -1.0, 0)).x > 0.0
		if _skip > 0.0:
			down = false
		if down != _was:
			_was = down
			_err = _rng.randfn() * person.limits.timing * 1.6
	game.heavy = down
	game.advance(1.0 / 60)


func _dive(game: Node, late: float) -> bool:
	var at: Vector2 = game.at + game.speed * late
	var speed: Vector2 = game.speed - Vector2(0, (Game.HEAVY if game.heavy else Game.LIGHT) * late)
	return _lands(game, at, speed, Game.HEAVY) <= minf(_lands(game, at, speed, Game.LIGHT) + 0.02, 0.45)


## The angle between flight and hill where a fall ends.
func _lands(game: Node, at: Vector2, speed: Vector2, pull: float) -> float:
	for i in 60:
		if at.y <= game.hills.height(at.x) + Game.ROUND:
			break
		speed.y -= pull * 0.04
		at += speed * 0.04
	var slope: float = game.hills.slope(at.x)
	return absf(speed.angle_to(Vector2(1, slope))) + (0.3 if slope > 0.0 else 0.0)


func pose(game: Node) -> void:
	for frame in 60 * 60:
		step(game)
		game.refresh()
		if frame > 60 * 13 and game.flying and game.at.y > 8.0 and game._marks.size() == 0:
			break


func run(t: RefCounted) -> void:
	# The slope belongs to the height, and hills never end.
	var hills := Hills.new()
	hills.start(3)
	var off := 0.0
	for i in 2000:
		var x := i * 0.73
		off = maxf(off, absf((hills.height(x + 0.001) - hills.height(x - 0.001)) / 0.002 - hills.slope(x)))
	t.check(off < 0.05, "slopes fit the heights, %.3f off" % off)

	var far: Array = [0, 0, 0]
	for kind in 3:
		for number in 3:
			var game: Node = t.open("heavy_feather", number)
			var bot: RefCounted = get_script().new()
			bot.blind = kind == 1
			bot._rng.seed = number
			var above := true
			for frame in 60 * 100:
				if game.ended:
					break
				if kind == 0:
					game.advance(t.DT)
				else:
					bot.step(game)
				above = above and game.at.y >= game.hills.height(game.at.x) + Game.ROUND - 0.01 and game.speed.x > 0.0
			t.check(above, "never under the hills or backwards")
			t.check(game.ended or kind == 2, "night catches who does not play")
			far[kind] += game.score
			game.free()
	t.check(far[2] > far[1] * 1.5 and far[2] > far[0] * 1.5, "feeling the hills pays: idle, blind, good %s" % [far])

	var game: Node = t.open("heavy_feather", 1)
	game.night = game.at.x - 20.0
	game.speed = Vector2(10, -4)
	game._land(Vector2(10, -4).normalized())
	t.check(game.greats == 1 and is_equal_approx(game.night, game.at.x - 20.0 - Game.HELD_BACK), "a great landing holds the night back")
	game._land(Vector2(1, 0.6).normalized())
	t.check(game.streak == 0, "one across the slope ends the streak")
	game.free()
