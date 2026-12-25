extends RefCounted

const BrickEcho := preload("res://games/brick_echo/brick_echo.gd")

## Set by tests/ages.gd to play with human limits; null plays well.
var person: RefCounted
## Furthest from the middle of the paddle it aims for.
var daring := 0.55
var _planned := false
var _to := 330.0
var _noise := RandomNumberGenerator.new()


## Finds where the ball comes down and turns it towards the emptiest row.
func step(game: Node) -> void:
	if game.held:
		_planned = false
		game.tap()
	if game.vel.y < 0.0:
		_planned = false
	elif not _planned and game.pos.y > BrickEcho.TOP + game.rows.size() * BrickEcho.BRICK.y + 20.0:
		_planned = true
		_plan(game)
	var gap: float = _to - game.paddle
	if person:
		var ideal := clampf(gap * person.pace() / BrickEcho.KEY_SPEED * 2.0, -1.0, 1.0)
		game.advance(1.0 / 60, person.steer(Vector2(ideal, 0)).x)
	else:
		game.advance(1.0 / 60, clampf(gap / BrickEcho.KEY_SPEED * 20.0, -1.0, 1.0))


func _plan(game: Node) -> void:
	var land := _landing(game)
	var best := 0.0
	var most := -INF
	for i in 9:
		var offset := (i - 4) * daring / 4.0
		var found := _first_brick(game, Vector2(land, BrickEcho.PADDLE_Y - 20.0), BrickEcho.aim(offset))
		if found.x < 0:
			continue
		var value: float = game.rows[found.y].order.size() * 10.0 + (12.0 if absf(offset) > BrickEcho.END else 0.0) - absf(offset)
		if value > most:
			most = value
			best = offset
	if person:
		# People aim roughly, and sometimes only get the paddle there.
		best = clampf(best + _noise.randfn(0.0, 0.15), -0.8, 0.8)
		if person.slips():
			land += _noise.randf_range(-260.0, 260.0)
	_to = land - best * game.paddle_width() / 2.0


func _landing(game: Node) -> float:
	var span := BrickEcho.FIELD.x - BrickEcho.RADIUS * 2.0
	var x: float = game.pos.x + game.vel.x * (BrickEcho.PADDLE_Y - BrickEcho.RADIUS - game.pos.y) / game.vel.y - BrickEcho.RADIUS
	return pingpong(x, span) + BrickEcho.RADIUS


func _first_brick(game: Node, at: Vector2, by: Vector2) -> Vector2i:
	for i in 130:
		at += by * 14.0
		if at.x < BrickEcho.RADIUS or at.x > BrickEcho.FIELD.x - BrickEcho.RADIUS:
			by.x = -by.x
			at.x = clampf(at.x, BrickEcho.RADIUS, BrickEcho.FIELD.x - BrickEcho.RADIUS)
		if at.y < BrickEcho.RADIUS:
			by.y = -by.y
		if at.y < BrickEcho.TOP + game.rows.size() * BrickEcho.BRICK.y + 30.0:
			var found: Vector2i = game.touching(at)
			if found.x >= 0:
				return found
	return Vector2i(-1, -1)


func run(t: RefCounted) -> void:
	var walls: Array[int] = []
	for number in 5:
		var game: Node = t.open("brick_echo", number)
		_planned = false
		for frame in 60 * 150:
			if game.over or game.wall > 3:
				break
			step(game)
		walls.append(game.wall)
		game.free()
	t.check(walls.min() > 3, "a good player clears three walls, reached %s" % [walls])

	var idle: Node = t.open("brick_echo")
	for frame in 60 * 60:
		if idle.held:
			idle.slide(-1000.0)
			idle.tap()
		idle.advance(t.DT, -1.0)
	t.check(idle.over, "leaving the paddle in a corner loses")
	idle.free()

	var game: Node = t.open("brick_echo")
	game.tap()
	game._break(Vector2i(2, 0))
	game._break(Vector2i(3, 0))
	t.check(not game.rows[0].live[2] and game.score == 2, "bricks break")
	game._grow_back(game.echo_time() + 0.1)
	t.check(game.rows[0].live[2] and not game.rows[0].live[3], "the oldest gap grows back first")
	for x in [0, 1, 2, 4, 5]:
		game._break(Vector2i(x, 0))
	t.check(game.rows[0].done and game.score == 7 + 10, "a whole row pays ten")
	game._grow_back(100.0)
	t.check(true not in game.rows[0].live, "a finished row stays gone")
	for x in BrickEcho.COLUMNS:
		game._break(Vector2i(x, 1))
	t.check(game.wall == 2 and game.held and game.score == 23 + 20, "the next row pays double and a new wall comes")
	game.free()
