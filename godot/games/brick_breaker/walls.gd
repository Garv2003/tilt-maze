extends RefCounted
## Walls of bricks, drawn up from the level number. Every wall is a mirror image
## of itself. Blocks that cannot be broken never close off a brick.

const COLUMNS := 8
const DEEPEST := 10

## What a cell holds: nothing, bricks that need one, two or three hits, a block.
const EMPTY := 0
const BLOCK := 9


## Rows of cells, top first.
static func build(level: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("wall %d" % level)
	var rows := mini(3 + floori(level / 3.0), DEEPEST)
	var shape := (level - 1) % 10 if level <= 10 else rng.randi_range(0, 9)
	var wall: Array = []
	for row in rows:
		var line: Array[int] = []
		for column in COLUMNS:
			var side := mini(column, COLUMNS - 1 - column)  # 0 at the edge, 3 in the middle
			line.append(1 if _filled(shape, side, row, rows) else EMPTY)
		wall.append(line)
	_harden(wall, level, rng)
	if level >= 6:
		_block(wall, mini(1 + floori(level / 8.0), 4), rng)
	return wall


static func _filled(shape: int, side: int, row: int, rows: int) -> bool:
	var middle := (rows - 1) / 2.0
	match shape:
		0:  # a plain wall
			return true
		1:  # steps down to the middle
			return row <= side + maxi(0, rows - 4)
		2:  # columns
			return side % 2 == 0 or row == 0
		3:  # chessboard
			return (side + row) % 2 == 0
		4:  # an arch
			return side < 2 or row < 2
		5:  # diamond
			return absf(row - middle) / maxf(middle, 1.0) <= (side + 1.0) / 4.0
		6:  # stripes with a gap in each
			return row % 2 == 0 or side == 0
		7:  # a box in a box
			return side == 0 or row == 0 or row == rows - 1 or (side >= 2 and absf(row - middle) <= 1.0)
		8:  # teeth
			return row < rows - 1 - side % 2 * 2
	return (side + row) % 3 != 0  # slanting lines


## Some rows, or one shape in the middle, take more hits.
static func _harden(wall: Array, level: int, rng: RandomNumberGenerator) -> void:
	if level < 3:
		return
	var share := minf(0.1 + level * 0.02, 0.45)
	var by_row := rng.randf() < 0.5
	for row in wall.size():
		var hard_row := rng.randf() < share
		for side in COLUMNS / 2:
			if hard_row if by_row else rng.randf() < share:
				var hits := 3 if level >= 12 and rng.randf() < 0.3 else 2
				for column: int in [side, COLUMNS - 1 - side]:
					if wall[row][column] != EMPTY:
						wall[row][column] = hits


## Adds pairs of blocks where every brick can still be reached from below.
static func _block(wall: Array, pairs: int, rng: RandomNumberGenerator) -> void:
	for go in pairs * 4:
		if pairs == 0:
			return
		var row := rng.randi_range(0, wall.size() - 1)
		var side := rng.randi_range(0, 3)
		var kept := [wall[row][side], wall[row][COLUMNS - 1 - side]]
		if BLOCK in kept:
			continue
		wall[row][side] = BLOCK
		wall[row][COLUMNS - 1 - side] = BLOCK
		if open(wall):
			pairs -= 1
		else:
			wall[row][side] = kept[0]
			wall[row][COLUMNS - 1 - side] = kept[1]


## Can a ball get to every brick once those in the way are gone?
static func open(wall: Array) -> bool:
	var seen := {}
	var queue: Array[Vector2i] = []
	for column in COLUMNS:
		queue.append(Vector2i(column, wall.size()))
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		if seen.has(at) or at.x < 0 or at.x >= COLUMNS or at.y < 0 or at.y > wall.size():
			continue
		if at.y < wall.size() and wall[at.y][at.x] == BLOCK:
			continue
		seen[at] = true
		for way: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			queue.append(at + way)
	for row in wall.size():
		for column in COLUMNS:
			if wall[row][column] != BLOCK and not seen.has(Vector2i(column, row)):
				return false
	return true


## Bricks that have to go.
static func count(wall: Array) -> int:
	var many := 0
	for line: Array in wall:
		for cell: int in line:
			many += int(cell != EMPTY and cell != BLOCK)
	return many
