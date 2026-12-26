extends RefCounted

const Munch := preload("res://games/munch_maze/munch_maze.gd")
const Maze := preload("res://games/munch_maze/maze.gd")

var person: RefCounted
var _last := Vector2i(-1, -1)
var _again := 0.0
var _noise := RandomNumberGenerator.new()


func step(game: Node) -> void:
	_again -= 1.0 / 60
	# People look at the maze now and then, not every frame.
	if game.phase == Munch.Phase.READY or game.phase == Munch.Phase.PLAY and (_again <= 0.0 or game.mouse.way == Vector2i.ZERO):
		_again = person.limits.track if person else 0.08
		var way := _think(game)
		if person and person.slips():
			var ways: Array = game.maze.open_ways(game.mouse.cell)
			way = ways[_noise.randi_range(0, ways.size() - 1)]
		if way != Vector2i.ZERO:
			game.turn(way)
	game.advance(1.0 / 60)


## To the nearest crumb that can be reached before any robot gets there.
func _think(game: Node) -> Vector2i:
	var maze: Maze = game.maze
	var from: Vector2i = game.mouse.cell
	if game.mouse.way != Vector2i.ZERO and game.mouse.part > 0.24:
		from += game.mouse.way
	var robots: Array = game.robots.filter(func(robot: RefCounted) -> bool: return robot.wait <= 0.5)
	var danger := func(cell: Vector2i) -> int:
		var least := 99
		for robot in robots:
			least = mini(least, maze.steps(robot.cell + robot.way, cell))
		return least
	# First what is surely safe, then what is probably safe.
	for margin in [2, 0]:
		var way := _food(game, from, danger, margin)
		if way != Vector2i.ZERO:
			return way
	# Nothing is safe: run to wherever robots are farthest.
	var best := Vector2i.ZERO
	var most := -1
	for way in maze.open_ways(from):
		var room: int = danger.call(from + way) * 4 + maze.open_ways(from + way).size()
		if room > most:
			most = room
			best = way
	return best


func _food(game: Node, from: Vector2i, danger: Callable, margin: int) -> Vector2i:
	var maze: Maze = game.maze
	var hunting: bool = game.bold > 1.0
	var first := {from: Vector2i.ZERO}
	var gone := {from: 0}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		for way in maze.open_ways(here):
			var to := here + way
			if gone.has(to) or not hunting and danger.call(to) <= gone[here] + margin:
				continue
			gone[to] = gone[here] + 1
			first[to] = way if here == from else first[here]
			queue.append(to)
			var food: bool = game.crumbs.has(to * 2) or game.crumbs.has(here * 2 + way) or game.cheese.has(to) or to == Munch.DOCK and game.treat > gone[to] / 4.0
			if food or hunting and danger.call(to) == 0 and gone[to] < 8:
				return first[to]
	return Vector2i.ZERO


func pose(game: Node) -> void:
	game.turn(game.maze.open_ways(Munch.START)[0])
	for frame in 60 * 9:
		step(game)
		if game.phase != Munch.Phase.PLAY:
			break
	game.phase = Munch.Phase.PLAY
	game.bold = 0.0
	game._angle = Vector2(game.mouse.way).angle()


func run(t: RefCounted) -> void:
	for number in 30:
		var maze := Maze.new(number)
		for y in Maze.SIZE.y:
			for x in Maze.SIZE.x:
				var cell := Vector2i(x, y)
				t.check(maze.open_ways(cell).size() >= 2, "no dead end in maze %d" % number)
				t.check(maze.steps(Munch.START, cell) < 60, "all of maze %d can be reached" % number)
				for way in maze.open_ways(cell):
					t.check(maze.is_open(cell + way, -way), "gaps go both ways")
	t.check(Maze.new(3).ways != Maze.new(4).ways, "mazes differ")

	var game: Node = t.open("munch_maze", 2)
	t.check(game.phase == Munch.Phase.READY, "nothing moves before the first swipe")
	var way: Vector2i = game.maze.open_ways(Munch.START)[0]
	game.turn(way)
	for frame in 10:
		game.advance(t.DT)
	t.check(game.mouse.way == way and game.mouse.part > 0.5, "the mouse sets off")
	game.turn(-way)
	game.advance(t.DT)
	t.check(game.mouse.way == -way, "and turns back at once")
	# A turn is kept for the next corner.
	game.robots.clear()
	game.wish = Vector2i.UP
	for frame in 60 * 6:
		game.advance(t.DT)
		if game.mouse.way == Vector2i.UP:
			break
		if game.mouse.way == Vector2i.ZERO:
			var ways: Array = game.maze.open_ways(game.mouse.cell)
			t.check(not ways.has(Vector2i.UP), "it only stops at a wall")
			break
	# Being caught costs a try; the third ends the run.
	for i in 3:
		game._place()
		game.phase = Munch.Phase.PLAY
		game.robots[0].wait = 0.0
		game.robots[0].cell = game.mouse.cell
		game._meet()
		for frame in 80:
			game.advance(t.DT)
	t.check(game.lives == 0 and game.hud.is_open(), "three tries")
	game.free()

	game = t.open("munch_maze", 2)
	game.phase = Munch.Phase.PLAY
	game._eat(game.cheese.keys()[0] * 2)
	var before: int = game.score
	for robot in game.robots:
		robot.wait = 0.0
		robot.cell = game.mouse.cell
	game._meet()
	t.check(game.score == before + 30 and game.lives == 3, "with cheese the robots tip over, for more each time")
	game.crumbs.clear()
	game.crumbs[Vector2i(2, 2)] = true
	game.cheese.clear()
	game._eat(Vector2i(2, 2))
	t.check(game.phase == Munch.Phase.CLEARED, "the last crumb clears the maze")
	for frame in 100:
		game.advance(t.DT)
	t.check(game.level == 2 and game.robots.size() == 3, "the next has one robot more")
	game.free()

	var levels := 0
	for number in 3:
		game = t.play("munch_maze", number, 300.0)
		levels += game.level
		game.free()
	t.check(levels >= 4, "a good player clears mazes, reached %d in 3 runs" % levels)
	game = t.open("munch_maze", 5)
	game.turn(game.maze.open_ways(Munch.START)[0])
	for frame in 60 * 60:
		game.advance(t.DT)
	t.check(game.lives < 3, "standing about gets you caught")
	game.free()
