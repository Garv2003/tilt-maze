extends SceneTree
## Makes boards.json and holds the solver used by the checks. From godot/:
##   godot --headless --path . -s games/leakproof/generate.gd
## Pipes grow from the tap as a random tree. A board is kept only when plain
## reasoning, tile by tile, finds the one way it fits: no guessing needed.

const OUT := "res://games/leakproof/boards.json"
const LEVELS := 100
## Bits of a tile's open sides, in the order a clockwise turn moves them.
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var boards := []
	for i in LEVELS:
		var size := _size(i)
		var wrap := i >= 50 and i % 2 == 0
		var found := []
		var tries := 0
		# Of a few good boards, keep the one that takes the most reasoning
		# (the least, for the first three).
		while found.size() < 6 and (tries < 4000 or found.is_empty()):
			tries += 1
			var tap := Vector2i(rng.randi_range(0, size.x - 1), rng.randi_range(0, size.y - 1))
			var tiles := _grow(rng, size, wrap, tap, i)
			var hard := rate(tiles, size, wrap)
			if hard > 0:
				found.append([hard, tiles, tap])
		found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var best: Array = found[0 if i < 3 else -1]
		var text := ""
		for tile in best[1]:
			text += "%x" % tile
		boards.append([size.x, text, best[2].y * size.x + best[2].x, 1 if wrap else 0])
		prints(i + 1, size, "wrap" if wrap else "", "rounds", best[0], "tries", tries)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(boards, "\t"))
	file.close()
	quit()


static func _size(i: int) -> Vector2i:
	if i < 3:
		return [Vector2i(3, 3), Vector2i(3, 4), Vector2i(4, 4)][i]
	if i >= 50 and i < 56 and i % 2 == 0:
		return Vector2i(4, 5)  # joined edges are new, so start small again
	if i >= 50 and i % 2 == 0:
		i = (i - 56) * 7 / 8 + 12  # big plain boards in between
	var climb := [
		Vector2i(4, 4), Vector2i(4, 5), Vector2i(5, 5), Vector2i(5, 6), Vector2i(5, 7),
		Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 8), Vector2i(7, 9), Vector2i(7, 9),
	]
	return climb[mini((i - 3) / 5, climb.size() - 1)]


static func link(at: Vector2i, way: int, size: Vector2i, wrap: bool) -> int:
	var to: Vector2i = at + STEPS[way]
	if wrap:
		to = (to + size) % size
	elif not Rect2i(Vector2i.ZERO, size).has_point(to):
		return -1
	return to.y * size.x + to.x


## A random tree over every tile. No tile gets four open sides: a cross looks
## the same however it is turned.
static func _grow(rng: RandomNumberGenerator, size: Vector2i, wrap: bool, tap: Vector2i, i: int) -> Array[int]:
	var tiles: Array[int] = []
	tiles.resize(size.x * size.y)
	tiles.fill(0)
	var edge := []
	var add := func(at: Vector2i) -> void:
		for way in 4:
			var to := link(at, way, size, wrap)
			if to >= 0:
				edge.append([at.y * size.x + at.x, way, to])
	add.call(tap)
	var first := tap.y * size.x + tap.x
	while not edge.is_empty():
		# Mostly from the newest tile, which makes long winding pipes.
		var pick := edge.size() - 1 - rng.randi_range(0, mini(3, edge.size() - 1)) if rng.randf() < 0.7 else rng.randi_range(0, edge.size() - 1)
		var step: Array = edge[pick]
		edge.remove_at(pick)
		if tiles[step[2]] != 0 or step[2] == first or tiles[step[0]] | 1 << step[1] == 15:
			continue
		tiles[step[0]] |= 1 << step[1]
		tiles[step[2]] |= 1 << ((step[1] + 2) % 4)
		add.call(Vector2i(step[2] % size.x, step[2] / size.x))
	return tiles


static func turned(tile: int) -> int:
	return (tile << 1 | tile >> 3) & 15


## Rounds of reasoning until every tile has one way left, or 0 if that never
## happens. Knows two facts: neighbours must agree on the side between them, and
## a finished group of pipes may not close before it holds every tile.
static func rate(tiles: Array[int], size: Vector2i, wrap: bool) -> int:
	if tiles.has(0):
		return 0
	var options := []
	for tile in tiles:
		var ways: Array[int] = []
		for i in 4:
			if tile not in ways:
				ways.append(tile)
			tile = turned(tile)
		options.append(ways)
	var links := []
	for at in tiles.size():
		var near: Array[int] = []
		for way in 4:
			near.append(link(Vector2i(at % size.x, at / size.x), way, size, wrap))
		links.append(near)
	for round in range(1, 60):
		var changed := false
		var left := 0
		for at in tiles.size():
			if options[at].size() == 1:
				continue
			var keep: Array[int] = []
			for tile in options[at]:
				if _fits(tile, at, options, links):
					keep.append(tile)
			if keep.is_empty():
				return 0
			if keep.size() < options[at].size():
				options[at] = keep
				changed = true
			if keep.size() > 1:
				left += 1
		if left == 0:
			return round
		if not changed:
			return 0
	return 0


static func _fits(tile: int, at: int, options: Array, links: Array) -> bool:
	var ends := 0
	for way in 4:
		var on := tile >> way & 1
		var to: int = links[at][way]
		if to < 0:
			if on:
				return false
			continue
		var back := (way + 2) % 4
		var can := false
		for other in options[to]:
			if other >> back & 1 == on:
				can = true
				break
		if not can:
			return false
		# Joining only to dead ends would close the group too soon.
		if on and options[to][0] in [1, 2, 4, 8]:
			ends += 1
	var sides := (tile & 1) + (tile >> 1 & 1) + (tile >> 2 & 1) + (tile >> 3)
	return ends < sides or tile_count(links) == sides + 1


static func tile_count(links: Array) -> int:
	return links.size()
