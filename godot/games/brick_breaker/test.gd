extends RefCounted

const Game := preload("res://games/brick_breaker/brick_breaker.gd")
const Walls := preload("res://games/brick_breaker/walls.gd")
const Save := preload("res://shared/save.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted

var _noise := RandomNumberGenerator.new()
var _place := 0.0  # where on the bat this ball should land
var _rising := true
var _wait := 0.0


func step(game: Node) -> void:
	if game.held:
		_wait += 1.0 / 60
		if _wait > 0.7:
			_wait = 0.0
			game.launch()
	game.advance(1.0 / 60, _steer(game))


## Under the ball that comes down first, a little off its middle to aim.
func _steer(game: Node) -> float:
	var soonest := 1e9
	var goal := 332.0
	for i in game.ball_at.size():
		var way: Vector2 = game.ball_way[i]
		if way.y <= 0.05:
			continue
		var time: float = (Game.BAT_Y - 28.0 - game.ball_at[i].y) / way.y
		if time > 0.0 and time < soonest:
			soonest = time
			var inner := Game.FIELD.x - Game.BALL * 2.0
			goal = inner - absf(fposmod(game.ball_at[i].x - Game.BALL + way.x * time, inner * 2.0) - inner) + Game.BALL
	if soonest > 1e8:
		_rising = true
		goal = lerpf(game.ball_at[0].x if not game.ball_at.is_empty() else 332.0, 332.0, 0.5)
	elif _rising:
		_rising = false
		_place = _noise.randf_range(-0.55, 0.55)
		if person and person.slips():
			_place = 1.7
	goal -= _place * game.half()
	if person:
		return person.steer(Vector2((goal - game.bat) * person.pace() * 1.5 / 800.0, 0)).x * 800.0
	return clampf((goal - game.bat) * 12.0, -1400.0, 1400.0)


## Mid-game: some bricks gone, a help on its way.
func pose(game: Node) -> void:
	game.deal(6)
	_noise.seed = 3
	var frames := 0
	while (game.bricks > 22 or game.helps.is_empty() or game.helps[0][0].y < 520.0 or game.ball_at[0].y < 420.0) and frames < 4000 and not game.over:
		step(game)
		frames += 1


## mode "10/7": an age (0 for the plain bot) at a level.
func whole(t: RefCounted, number: int, mode := "0/1") -> Dictionary:
	DirAccess.remove_absolute(Save.path)
	var game: Node = t.open("brick_breaker", number * 7919)
	var bot: RefCounted = get_script().new()
	bot._noise.seed = number
	if not mode.begins_with("0"):
		bot.person = load("res://tests/person.gd").new(mode.get_slice("/", 0), number)
	game._failed = int(mode.get_slice("/", 2)) if mode.count("/") == 2 else 0
	game.deal(int(mode.get_slice("/", 1)))
	var time := 0.0
	while not game.over and time < 600.0:
		bot.step(game)
		time += 1.0 / 60
	var result := {"ended": game.over, "seconds": time, "won": game.bricks == 0,
		"share": [float(game.bricks == 0), float(game.lives), float(game.bricks), 0.0]}
	game.free()
	return result


func run(t: RefCounted) -> void:
	_check_walls(t)
	_check_rules(t)
	for level: int in [1, 7, 40]:
		var result := whole(t, level, "0/%d" % level)
		t.check(result.won, "level %d can be cleared" % level)
		t.check(result.seconds < 240.0, "level %d does not drag" % level)
	var still: Node = t.open("brick_breaker", 5)
	var time := 0.0
	while not still.over and time < 120.0:
		still.launch()
		still.advance(t.DT)
		time += t.DT
	t.check(still.over and still.bricks > 0, "a bat that never moves loses")
	still.free()


func _check_walls(t: RefCounted) -> void:
	var fair := true
	var even := true
	var sizes := true
	for level in range(1, 201):
		var wall := Walls.build(level)
		fair = fair and Walls.open(wall)
		sizes = sizes and Walls.count(wall) >= 14
		for line: Array in wall:
			var back := line.duplicate()
			back.reverse()
			even = even and back.map(func(cell: int) -> bool: return cell == 9) == line.map(func(cell: int) -> bool: return cell == 9)
	t.check(fair, "every brick of 200 walls can be reached")
	t.check(even, "blocks are the same on both sides")
	t.check(sizes, "no wall is nearly empty")
	t.check(Walls.build(9) == Walls.build(9), "a level is always the same")


func _check_rules(t: RefCounted) -> void:
	var game: Node = t.open("brick_breaker", 1)
	game.launch()
	t.check(not game.held and game.ball_way[0].y < 0.0, "the ball starts upwards")
	game.wall = [[2, 9, 0, 0, 0, 0, 0, 1]]
	game.bricks = 2
	for hits in 2:
		game.ball_at[0] = game.brick(0, 0).get_center() + Vector2(0, 50)
		game.ball_way[0] = Vector2.UP
		for i in 6:
			game.advance(t.DT)
		t.check(game.wall[0][0] == 1 - hits, "a hard brick takes two hits")
	t.check(game.bricks == 1 and game.ball_way[0].y > 0.0, "and the ball comes back down")
	game.ball_at[0] = game.brick(1, 0).get_center() + Vector2(0, 50)
	game.ball_way[0] = Vector2.UP
	for i in 6:
		game.advance(t.DT)
	t.check(game.wall[0][1] == 9, "a block never breaks")

	# Left end of the bat sends it left, right end right.
	for side: float in [-1.0, 1.0]:
		var way: Vector2 = game._off_bat(side * 0.9)
		t.check(signf(way.x) == side and way.y < 0.0, "the bat steers the ball")
	t.check(game.net, "the first level starts with a net")
	game.net = true
	game.bat = 600.0
	game.ball_at[0] = Vector2(100, 930)
	game.ball_way[0] = Vector2.DOWN
	for i in 20:
		game.advance(t.DT)
	t.check(game.lives == 3 and not game.net, "the net saves one ball")
	game._take(Game.Help.BALLS)
	t.check(game.ball_at.size() == 3, "two more balls")
	var before: float = game.half()
	game._take(Game.Help.WIDE)
	t.check(game.half() > before, "a wide bat")
	for i in 3:
		game.ball_at[i] = Vector2(100, 975)
		game.ball_way[i] = Vector2.DOWN
	for i in 10:
		game.advance(t.DT)
	t.check(game.lives == 2 and game.held, "a ball is lost only when all are gone")
	game.free()
