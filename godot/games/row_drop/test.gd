extends RefCounted

const Game := preload("res://games/row_drop/row_drop.gd")

## Set by tests/ages.gd to play with human limits; null plays quickly and well.
var person: RefCounted

var _noise := RandomNumberGenerator.new()
var _plan := []  # [turns, column]
var _for := -1  # number of the crate the plan is for
var _wait := 0.0


## Looks at every place once for each crate, then turns, moves and drops, one
## action at a time. People think longer, act slower and judge less exactly.
func step(game: Node) -> void:
	if game.can_move():
		if _for != game._count:
			_for = game._count
			_plan = _choose(game)
			_wait = person.limits.track * 4.5 if person else 0.1
		_wait -= 1.0 / 60
		if _wait <= 0.0:
			_wait = person.limits.track * 1.1 if person else 0.05
			if game.turned != _plan[0] and _plan[2] > 0:
				_plan[2] -= 1
				game.turn()
			elif game.at.x == _plan[1] or not game.move(signi(_plan[1] - game.at.x)):
				game.drop()
	game.advance(1.0 / 60)


func _choose(game: Node) -> Array:
	var best := [0, game.at.x, 5]
	var most := -INF
	var wrong: bool = person != null and person.slips()
	for turn in 4:
		var cells: Array[Vector2i] = game.cells_of(game.crate, turn)
		for x in Game.WIDE - Game.size_of(cells).x + 1:
			var worth := _worth(game, cells, x)
			if person:
				worth += _noise.randfn() * person.limits.shake * 16.0
			if wrong:
				worth = _noise.randf()
			if worth > most:
				most = worth
				best = [turn, x, 5]
	return best


## Low, flat and without holes is good, full rows are better.
func _worth(game: Node, cells: Array[Vector2i], x: int) -> float:
	var wide := Game.WIDE
	var y := -Game.ABOVE
	while _free(game, cells, Vector2i(x, y + 1)):
		y += 1
	var grid: PackedInt32Array = game.grid.duplicate()
	for cell in cells:
		grid[(y + cell.y + Game.ABOVE) * wide + x + cell.x] = 1
	var full := 0
	for row in grid.size() / wide:
		full += int(not grid.slice(row * wide, row * wide + wide).has(0))
	var holes := 0
	var sum := 0
	var rough := 0
	var before := -1
	for column in wide:
		var top := -1
		for row in grid.size() / wide:
			if grid[row * wide + column]:
				if top < 0:
					top = row
			elif top >= 0:
				holes += 1
		var high := 0 if top < 0 else grid.size() / wide - top
		sum += high
		rough += absi(high - before) if before >= 0 else 0
		before = high
	return full * 7.6 - holes * 5.0 - sum * 0.51 - rough * 1.8 + (y * 0.3)


func _free(game: Node, cells: Array[Vector2i], place: Vector2i) -> bool:
	for cell in cells:
		var to := place + cell
		if to.y >= Game.HIGH or game.grid[(to.y + Game.ABOVE) * Game.WIDE + to.x]:
			return false
	return true


## A pile with a jack in it and a crate on its way.
func pose(game: Node) -> void:
	game.rng.seed = 11
	game.restart()
	var rows := ["....11...", "2..111.33", "2..22.J33", "11122.J.4"]
	for y in 4:
		for x in 9:
			if rows[y][x] != ".":
				var bits := 0
				for way: Vector2i in Game.Joined.WAYS:
					var to := Vector2i(x, y) + way
					if to.x >= 0 and to.x < 9 and to.y >= 0 and to.y < 4 and rows[to.y][to.x] == rows[y][x]:
						bits |= Game.Joined.WAYS[way]
				game.grid[(y + Game.ABOVE + 7) * 9 + x] = Game.FULL | bits | {"1": 0, "2": 1, "3": 2, "J": 1, "4": 1}[rows[y][x]] << 4 | (Game.JACK if rows[y][x] == "J" else 0)
	game._send([5, -1])
	game.at = Vector2i(3, 3)
	game._redraw()


func run(t: RefCounted) -> void:
	_rules(t)
	_fingers(t)
	var scores: Array[int] = []
	for number in 2:
		var game: Node = t.play("row_drop", number + 1, 25.0)
		scores.append(game.score)
		t.check(game.packed > 5, "the bot packs rows, seed %d: %d" % [number + 1, game.packed])
		game.free()
	var careless: Node = t.open("row_drop", 3)
	for i in 60:
		careless.drop()
		for frame in 20:
			careless.advance(t.DT)
	t.check(careless.over and careless.score < 80, "dropping without looking loses, %d" % careless.score)
	careless.restart()
	t.check(not careless.over and careless.score == 0 and not 1 in Array(careless.grid), "a new run is clean")
	careless.free()


func _fill(game: Node, y: int, but: Array, what := Game.FULL) -> void:
	for x in Game.WIDE:
		if not x in but:
			game.grid[(y + Game.ABOVE) * Game.WIDE + x] = what


func _wait_for(game: Node, t: RefCounted) -> void:
	for i in 20:
		game.advance(t.DT)


func _rules(t: RefCounted) -> void:
	var count := 0
	var fours := 0
	for entry in Game.CRATES:
		var squares := "".join(entry[0]).count("#")
		t.check(squares in [2, 3, 4, 5], "crates of 2 to 5 squares")
		count += entry[1]
		fours += entry[1] if squares == 4 else 0
	t.check(fours * 8 <= count, "few crates of four")
	t.check(Game.WIDE == 9 and Game.HIGH == 13, "the tray is 9 by 13")

	var game: Node = t.open("row_drop", 1)
	for rows in [1, 2, 3]:
		game.restart()
		for i in rows:
			_fill(game, 12 - i, [0, 1, 2] if i == 2 else [0])
		_fill(game, 9, [0, 1, 2, 3])
		game._send([6, -1])  # the big corner: its long side goes down the gap
		for i in 4:
			if game._turns[6][game.turned].count(Vector2i(0, 2)) and game._turns[6][game.turned].count(Vector2i(2, 0)):
				break
			game.turn()
		while game.move(-1):
			pass
		game.drop()
		t.check(game.crate == -1 or rows < 3, "packing takes a moment")
		_wait_for(game, t)
		t.check(game.packed == rows, "%d rows at once, got %d" % [rows, game.packed])
	t.check(Game.PAY[3] >= Game.PAY[1] * 6, "three at once pay far more")

	# A jack clears the squares beside it, above and below too.
	game.restart()
	_fill(game, 12, [0, 1], Game.FULL)
	_fill(game, 11, [0, 1, 8], Game.FULL)
	game.grid[(12 + Game.ABOVE) * 9 + 5] |= Game.JACK
	var before: int = game.score
	game._send([0, -1])
	while game.move(-1):
		pass
	game.drop()
	_wait_for(game, t)
	t.check(game.packed == 1 and game.score == before + 1 + 10 + 3 * Game.JACK_PAY, "a jack clears three above")
	t.check(game.grid[(12 + Game.ABOVE) * 9 + 5] == 0 and game.grid[(12 + Game.ABOVE) * 9 + 3] != 0, "and nothing further off")

	# A chain: the second jack is cleared by the first.
	game.restart()
	_fill(game, 12, [0, 1])
	_fill(game, 11, [0, 1, 8])
	_fill(game, 10, [0, 1, 8])
	game.grid[(12 + Game.ABOVE) * 9 + 4] |= Game.JACK
	game.grid[(11 + Game.ABOVE) * 9 + 5] |= Game.JACK
	game._send([0, -1])
	while game.move(-1):
		pass
	game.drop()
	_wait_for(game, t)
	t.check(Array(game.grid).count(0) == game.grid.size() - 5, "one jack sets off another, %d left" % (game.grid.size() - Array(game.grid).count(0)))

	# Turning beside a wall, and the shelf.
	for which in Game.CRATES.size():
		for side in [-1, 1]:
			game.restart()
			game._send([which, -1])
			for i in 5:
				game.at.y += 1
			for i in 4:
				while game.move(side):
					pass
				t.check(game.turn(), "crate %d turns at the wall" % which)
	game.restart()
	var first: int = game.crate
	var second: int = game.next[0]
	game.put_aside()
	t.check(game.aside[0] == first and game.crate == second, "one goes on the shelf")
	game.put_aside()
	t.check(game.aside[0] == first, "only once for each crate")
	game.drop()
	game.put_aside()
	t.check(game.crate == first, "and comes back")
	# The rim.
	game.restart()
	for y in range(1, 13):
		_fill(game, y, [y % 9])
	game._send([2, -1])
	game.drop()
	t.check(game.over, "a pile over the rim ends it")
	game.free()


func _touch(game: Node, down: bool, at: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.pressed = down
	event.position = at
	game._unhandled_input(event)


## Moves a finger along a line, then lifts it.
func _swipe(game: Node, t: RefCounted, by: Vector2, frames: int, hold := false) -> void:
	var from := Vector2(360, 700)
	_touch(game, true, from)
	for i in frames:
		game.advance(t.DT)
		var event := InputEventScreenDrag.new()
		event.position = from + by * (i + 1) / frames
		game._unhandled_input(event)
	if hold:
		for i in 12:
			game.advance(t.DT)
	_touch(game, false, from + by)


func _fingers(t: RefCounted) -> void:
	var game: Node = t.open("row_drop", 2)
	game._send([2, -1])
	var x: int = game.at.x
	_touch(game, true, Vector2(300, 700))
	game.advance(0.05)
	_touch(game, false, Vector2(304, 706))
	t.check(game.turned == 1 and game.at.x == x, "a tap turns")
	x = game.at.x
	_swipe(game, t, Vector2(150, 20), 18, true)
	t.check(game.at.x == x + 3 and game.turned == 1 and game._count == 0, "a drag steers 3 columns, went %d" % (game.at.x - x))
	_swipe(game, t, Vector2(-400, 0), 8)
	t.check(game.at.x == 0 and game._count == 0, "a wide drag reaches the wall")
	var y: int = game.at.y
	_swipe(game, t, Vector2(0, 200), 40, true)
	t.check(game._count == 0 and game.at.y > y + 1, "a slow drag down lowers it")
	_swipe(game, t, Vector2(15, 260), 7)
	t.check(game._count == 1, "a flick down drops it")
	var shelf: Vector2 = game._shelf(0).get_center()
	_touch(game, true, shelf)
	_touch(game, false, shelf)
	t.check(game.aside.size() == 2, "a tap on the shelf keeps a crate")
	for i in 60:
		game.advance(t.DT, -1)
	t.check(game.at.x == 0, "a held key steers to the wall")
	game.free()
