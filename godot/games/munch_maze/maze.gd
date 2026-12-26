extends RefCounted
## The mazes: 9 by 13 cells, the same left and right, without dead ends, and
## a different one for every number. Walls are thin lines between cells.

const SIZE := Vector2i(9, 13)
const WAYS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const COUNT := SIZE.x * SIZE.y

var ways := PackedByteArray()  # per cell, a bit for each open way
var far := PackedByteArray()  # steps between two cells: from * COUNT + to


func _init(number: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("munch %d" % number)
	ways.resize(COUNT)
	_carve(rng)
	_open_ends(rng)
	_measure()


static func index(cell: Vector2i) -> int:
	return cell.y * SIZE.x + cell.x


static func inside(cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, SIZE).has_point(cell)


func is_open(cell: Vector2i, way: Vector2i) -> bool:
	var i := WAYS.find(way)
	return i >= 0 and ways[index(cell)] >> i & 1 == 1


func open_ways(cell: Vector2i) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for i in 4:
		if ways[index(cell)] >> i & 1:
			found.append(WAYS[i])
	return found


func steps(from: Vector2i, to: Vector2i) -> int:
	return far[index(from) * COUNT + index(to)]


## Opens a gap, and the same one on the other side.
func _link(cell: Vector2i, way: Vector2i) -> void:
	for flip in 2:
		var from := cell if flip == 0 else Vector2i(SIZE.x - 1 - cell.x, cell.y)
		var along := way if flip == 0 else Vector2i(-way.x, way.y)
		ways[index(from)] |= 1 << WAYS.find(along)
		ways[index(from + along)] |= 1 << WAYS.find(-along)


func _carve(rng: RandomNumberGenerator) -> void:
	# The left half with the middle column; the right half is its mirror.
	var half := Rect2i(0, 0, SIZE.x / 2 + 1, SIZE.y)
	var at := Vector2i(SIZE.x / 2, SIZE.y / 2)
	var seen := {at: true}
	var path: Array[Vector2i] = [at]
	while not path.is_empty():
		var here: Vector2i = path[-1]
		var free := WAYS.filter(func(way: Vector2i) -> bool: return half.has_point(here + way) and not seen.has(here + way))
		if free.is_empty():
			path.pop_back()
			continue
		var way: Vector2i = free[rng.randi_range(0, free.size() - 1)]
		_link(here, way)
		seen[here + way] = true
		path.append(here + way)


## Every dead end gets a second way out, so nobody is ever trapped by the maze
## alone, and the middle and the start get more.
func _open_ends(rng: RandomNumberGenerator) -> void:
	for y in SIZE.y:
		for x in SIZE.x / 2 + 1:
			var cell := Vector2i(x, y)
			var least := 3 if cell in [Vector2i(SIZE.x / 2, SIZE.y / 2), Vector2i(SIZE.x / 2, SIZE.y - 1)] else 2
			while open_ways(cell).size() < least:
				var shut := WAYS.filter(func(way: Vector2i) -> bool: return inside(cell + way) and not is_open(cell, way))
				# Rather join two dead ends than open up a crossing.
				shut.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return open_ways(cell + a).size() < open_ways(cell + b).size())
				_link(cell, shut[0] if rng.randf() < 0.7 else shut[rng.randi_range(0, shut.size() - 1)])


func _measure() -> void:
	far.resize(COUNT * COUNT)
	far.fill(255)
	var next: Array[PackedInt32Array] = []
	for i in COUNT:
		var cell := Vector2i(i % SIZE.x, i / SIZE.x)
		var beside := PackedInt32Array()
		for way in open_ways(cell):
			beside.append(index(cell + way))
		next.append(beside)
	for from in COUNT:
		var queue := PackedInt32Array([from])
		var base := from * COUNT
		far[base + from] = 0
		var at := 0
		while at < queue.size():
			var here := queue[at]
			at += 1
			for to in next[here]:
				if far[base + to] == 255:
					far[base + to] = far[base + here] + 1
					queue.append(to)
