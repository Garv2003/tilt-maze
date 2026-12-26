extends RefCounted
## Free Tiles: tiles lie in layers. Two alike may go when nothing lies on them
## and a long side of each, left or right, is free.
## Places are counted in half tiles, so a layer can sit across the one below.

const KINDS := 24
const WIDE := 16  # half tiles
const TALL := 18

## One picture per layer, each centred over the one below.
const LAYOUTS := [
	[[".####.", "######", ".####."], [".##.", "####"]],
	[["######", "######", "######", "######", "######"], ["####", "####", "####"]],
	[["..##..", ".####.", "######", "######", ".####.", "..##.."], ["##", "####", "####", "##"], ["##"]],
	[["###.###", "###.###", "#######", "#######", "###.###", "###.###"], ["##...##", "##...##", "##...##"], ["#.....#", "#.....#"]],
	[["..####..", ".######.", "########", "########", "######..", ".######.", "..####.."], ["####", "####", "####", "####"], ["##", "##"]],
	[["##..##..", "######..", "########", "########", "########", "######..", "##..##.."], ["####", "####", "####"], ["##", "##"]],
	[["########", "########", "######..", "########", "########", "########"], ["######", "######", "######", "######"], ["####", "####"]],
	[["...##...", "..####..", ".######.", "########", "########", "######..", ".######.", "..####..", "...##..."], ["..##..", "######", "######", "######", "..##.."], ["##", "##", "##"]],
	[["########", "##....##", "##.##.##", "##.##.##", "##.##.##", "##.##.##", "##....##", "########"], ["########", "#......#", "#..##..#", "#..##..#", "#......#", "########"], ["##", "##", "##", "##"]],
	[["########", "########", "######..", "########", "########", "########", "########", "########"], [".####.", "######", "######", "######", ".####."], ["####", "####"], ["##"]],
]

var at: Array[Vector3i] = []  # x and y of the top left corner in half tiles, layer
var kind := PackedInt32Array()
var gone := PackedByteArray()
var left := 0
var answer: Array[Vector2i] = []  # pairs in an order that clears the table

var _above: Array[PackedInt32Array] = []
var _west: Array[PackedInt32Array] = []
var _east: Array[PackedInt32Array] = []


## A table that can be won, as it is built by taking it apart: two free tiles are
## made a pair and removed, until none are left.
func deal(level: int) -> void:
	_place(LAYOUTS[(level - 1) % LAYOUTS.size()])
	var count := at.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = level * 7919
	# The fewer kinds there are, the more choice, so tables grow harder.
	var kinds := clampi(count / 4 + mini(level / LAYOUTS.size(), 4), 6, KINDS)
	while true:
		var names := PackedInt32Array()
		for i in count / 2:
			names.append(i % kinds)
		_shuffle(names, rng)
		var shapes := PackedInt32Array(range(KINDS))
		_shuffle(shapes, rng)
		gone.fill(0)
		answer.clear()
		while answer.size() < count / 2:
			var free := open()
			if free.size() < 2:
				break
			var a := free[rng.randi_range(0, free.size() - 1)]
			var b := a
			while b == a:
				b = free[rng.randi_range(0, free.size() - 1)]
			kind[a] = shapes[names[answer.size()]]
			kind[b] = kind[a]
			gone[a] = 1
			gone[b] = 1
			answer.append(Vector2i(a, b))
		if answer.size() == count / 2:
			break
	gone.fill(0)
	left = count


static func _shuffle(list: PackedInt32Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept := list[i]
		list[i] = list[j]
		list[j] = kept


func _place(layers: Array) -> void:
	at.clear()
	for z in layers.size():
		var rows: Array = layers[z]
		for y in rows.size():
			for x in rows[y].length():
				if rows[y][x] == "#":
					at.append(Vector3i(WIDE / 2 - rows[y].length() + x * 2, TALL / 2 - rows.size() + y * 2, z))
	kind.resize(at.size())
	gone.resize(at.size())
	gone.fill(0)
	_above.clear()
	_west.clear()
	_east.clear()
	for one in at:
		var above := PackedInt32Array()
		var west := PackedInt32Array()
		var east := PackedInt32Array()
		for j in at.size():
			var by := at[j] - one
			if absi(by.y) > 1:
				continue
			if by.z > 0 and absi(by.x) < 2:
				above.append(j)
			elif by.z == 0 and by.x == -2:
				west.append(j)
			elif by.z == 0 and by.x == 2:
				east.append(j)
		_above.append(above)
		_west.append(west)
		_east.append(east)


func _stands(list: PackedInt32Array) -> bool:
	for i in list:
		if gone[i] == 0:
			return true
	return false


func is_covered(tile: int) -> bool:
	return _stands(_above[tile])


func is_open(tile: int) -> bool:
	return gone[tile] == 0 and not _stands(_above[tile]) and not (_stands(_west[tile]) and _stands(_east[tile]))


func open() -> PackedInt32Array:
	var found := PackedInt32Array()
	for i in at.size():
		if is_open(i):
			found.append(i)
	return found


## Every pair that may go now.
func pairs() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var free := open()
	for i in free.size():
		for j in range(i + 1, free.size()):
			if kind[free[i]] == kind[free[j]]:
				found.append(Vector2i(free[i], free[j]))
	return found


func take(pair: Vector2i) -> void:
	gone[pair.x] = 1
	gone[pair.y] = 1
	left -= 2


func put_back(pair: Vector2i) -> void:
	gone[pair.x] = 0
	gone[pair.y] = 0
	left += 2


## A pair to take now that still leads to an empty table, found by playing on by
## chance a few times. (-1, -1) when no way was found.
func advice(rng: RandomNumberGenerator, tries := 10) -> Vector2i:
	var kept := gone.duplicate()
	var count := left
	var found := Vector2i(-1, -1)
	for go in tries:
		var first := Vector2i(-1, -1)
		while left > 0:
			var next := Vector2i(-1, -1)
			if go == 0:
				# First the way it was built, as far as it still holds.
				for pair in answer:
					if is_open(pair.x) and is_open(pair.y):
						next = pair
						break
			else:
				var all := pairs()
				if not all.is_empty():
					next = all[rng.randi_range(0, all.size() - 1)]
			if next.x < 0:
				break
			if first.x < 0:
				first = next
			take(next)
		var won := left == 0
		gone = kept.duplicate()
		left = count
		if won:
			found = first
			break
	return found
