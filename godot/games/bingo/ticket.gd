extends RefCounted
## One ticket: rows of numbers, 0 where a cell is empty, and what is marked.
## Bingo is five by five with a free middle, Tambola three by nine.

const FREE := -1

var cells: Array = []  # rows of numbers
var marked := {}  # Vector2i(column, row) -> true
var tambola := false


static func bingo(rng: RandomNumberGenerator) -> RefCounted:
	var made := new()
	made.cells = [[], [], [], [], []]
	for column in 5:
		var pool := _some(rng, column * 15 + 1, column * 15 + 15, 5)
		for row in 5:
			made.cells[row].append(pool[row])
	made.cells[2][2] = FREE
	made.marked[Vector2i(2, 2)] = true
	return made


## Five numbers in each row and one to three in each column, smaller ones above.
static func housie(rng: RandomNumberGenerator) -> RefCounted:
	var made := new()
	made.tambola = true
	made.cells = [[0, 0, 0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0, 0, 0]]
	var many: Array[int] = [1, 1, 1, 1, 1, 1, 1, 1, 1]
	var spare := 6
	while spare > 0:
		var column := rng.randi_range(0, 8)
		if many[column] < 3:
			many[column] += 1
			spare -= 1
	var room: Array[float] = [5.0, 5.0, 5.0]
	for column in 9:
		# The rows with the most room left, by chance when equal.
		var rows := [0, 1, 2]
		var luck := [rng.randf() * 0.5, rng.randf() * 0.5, rng.randf() * 0.5]
		rows.sort_custom(func(a: int, b: int) -> bool: return room[a] + luck[a] > room[b] + luck[b])
		rows = rows.slice(0, many[column])
		rows.sort()
		var pool := _some(rng, maxi(1, column * 10), 90 if column == 8 else column * 10 + 9, many[column])
		pool.sort()
		for i in rows.size():
			made.cells[rows[i]][column] = pool[i]
			room[rows[i]] -= 1.0
	return made


static func _some(rng: RandomNumberGenerator, low: int, high: int, count: int) -> Array:
	var pool: Array = []
	while pool.size() < count:
		var number := rng.randi_range(low, high)
		if number not in pool:
			pool.append(number)
	return pool


func columns() -> int:
	return cells[0].size()


func number(cell: Vector2i) -> int:
	return cells[cell.y][cell.x]


## Where a number is, or (-1, -1).
func find(wanted: int) -> Vector2i:
	for row in cells.size():
		var column: int = cells[row].find(wanted)
		if column >= 0:
			return Vector2i(column, row)
	return Vector2i(-1, -1)


## Numbers of a row that are not marked.
func row_left(row: int) -> int:
	var missing := 0
	for column in columns():
		if cells[row][column] > 0 and not marked.has(Vector2i(column, row)):
			missing += 1
	return missing


## The lines of a Bingo ticket: five down, five across, two corner to corner.
static func lines() -> Array:
	var all: Array = []
	for i in 5:
		all.append(range(5).map(func(j: int) -> Vector2i: return Vector2i(j, i)))
		all.append(range(5).map(func(j: int) -> Vector2i: return Vector2i(i, j)))
	all.append(range(5).map(func(j: int) -> Vector2i: return Vector2i(j, j)))
	all.append(range(5).map(func(j: int) -> Vector2i: return Vector2i(4 - j, j)))
	return all


## How many more marks the best line needs, or the whole ticket in Tambola.
func to_go() -> int:
	if tambola:
		return row_left(0) + row_left(1) + row_left(2)
	var least := 5
	for line in lines():
		least = mini(least, line.filter(func(cell: Vector2i) -> bool: return not marked.has(cell)).size())
	return least


## What this ticket has earned so far.
func earned() -> Array[String]:
	var got: Array[String] = []
	if not tambola:
		if to_go() == 0:
			got.append("Bingo")
		return got
	if marked.size() >= 5:
		got.append("Five")
	for row in 3:
		if row_left(row) == 0:
			got.append(["Top", "Middle", "Bottom"][row])
	if to_go() == 0:
		got.append("House")
	return got
