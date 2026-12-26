extends RefCounted
## Pour Over: glasses hold four layers each. The top layers of one kind go onto
## the same kind or into an empty glass, as many as there is room for.
## A table is a list of glasses, each a list of kinds from the bottom up.

const DEEP := 4
const KINDS := 9
const NODES := 2500  # positions looked at before a shuffle is given up


static func run_length(glass: Array) -> int:
	var count := 0
	for i in range(glass.size() - 1, -1, -1):
		if glass[i] != glass[-1]:
			break
		count += 1
	return count


static func is_pure(glass: Array) -> bool:
	return glass.size() == DEEP and run_length(glass) == DEEP


## How many layers would go over, 0 when it is not allowed.
static func amount(glasses: Array, from: int, to: int) -> int:
	if from == to or glasses[from].is_empty() or glasses[to].size() == DEEP:
		return 0
	if not glasses[to].is_empty() and glasses[to][-1] != glasses[from][-1]:
		return 0
	return mini(run_length(glasses[from]), DEEP - glasses[to].size())


## The table after pouring; the old one is left alone.
static func pour(glasses: Array, from: int, to: int) -> Array:
	var next := glasses.duplicate(true)
	for i in amount(glasses, from, to):
		next[to].append(next[from].pop_back())
	return next


static func is_done(glasses: Array) -> bool:
	for glass in glasses:
		if not glass.is_empty() and not is_pure(glass):
			return false
	return true


## Pours that can help. A pure or half pure glass is not moved to an empty one.
static func useful(glasses: Array) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var other: Array[Vector2i] = []
	for from in glasses.size():
		var glass: Array = glasses[from]
		if glass.is_empty() or is_pure(glass):
			continue
		var whole := run_length(glass)
		var empty := false
		for to in glasses.size():
			var count := amount(glasses, from, to)
			if count == 0:
				continue
			if glasses[to].is_empty():
				if empty or whole == glass.size():
					continue
				empty = true
				other.append(Vector2i(from, to))
			elif count == whole:
				found.append(Vector2i(from, to))
			else:
				other.append(Vector2i(from, to))
	found.append_array(other)
	return found


## Pours that sort the table, or nothing if none were found within NODES tries.
static func solve(glasses: Array, nodes := NODES) -> Array[Vector2i]:
	var seen := {}
	var path: Array[Vector2i] = []
	var tables := [glasses]
	var tries := [useful(glasses)]
	while not tables.is_empty():
		if is_done(tables[-1]):
			return path
		if tries[-1].is_empty() or nodes <= 0:
			if nodes <= 0:
				break
			tables.pop_back()
			tries.pop_back()
			path.pop_back()
			continue
		var move: Vector2i = tries[-1].pop_front()
		var next := pour(tables[-1], move.x, move.y)
		var names := []
		for glass in next:
			names.append(str(glass))
		names.sort()
		var key := "".join(names)
		if seen.has(key):
			continue
		seen[key] = true
		nodes -= 1
		path.append(move)
		tables.append(next)
		tries.append(useful(next))
	return [] as Array[Vector2i]


## [kinds, empty glasses] of a level.
static func size_of(level: int) -> Vector2i:
	var kinds: int = [2, 3, 3, 4, 4, 4, 5, 5, 5, 5, 6, 6, 6, 6][level - 1] if level <= 14 else mini(6 + (level - 5) / 10, KINDS)
	if level > 14 and level % 5 == 0:
		kinds -= 2  # a breather
	return Vector2i(kinds, 1 if kinds < 4 or kinds == 4 and level % 2 == 1 else 2)


## Shuffled until the solver finds a way without the spare glass. Returns the
## glasses and that way.
static func deal(level: int) -> Dictionary:
	var size := size_of(level)
	var rng := RandomNumberGenerator.new()
	rng.seed = level * 104729
	while true:
		var layers := []
		for i in size.x * DEEP:
			layers.append(i / DEEP)
		for i in range(layers.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var kept: int = layers[i]
			layers[i] = layers[j]
			layers[j] = kept
		# Which patterns are used changes from level to level.
		var names := range(KINDS)
		for i in range(KINDS - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var kept: int = names[i]
			names[i] = names[j]
			names[j] = kept
		var glasses := []
		var easy := false
		for i in size.x:
			var glass := layers.slice(i * DEEP, i * DEEP + DEEP).map(func(kind: int) -> int: return names[kind])
			easy = easy or run_length(glass) > 2
			glasses.append(glass)
		for i in size.y:
			glasses.append([])
		if easy:
			continue
		var way := solve(glasses)
		if not way.is_empty():
			return {"glasses": glasses, "way": way}
	return {}
