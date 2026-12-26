extends RefCounted
## Makes boards of bent arrows. The last arrow to leave is laid first. Every
## new one must have a clear way out past those already there, so taking them
## off the other way round always works. Taking one off never blocks another,
## so no board can be spoilt.

const WAYS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


static func size_for(level: int) -> Vector2i:
	var wide := mini(4 + (level + 1) / 4, 8)
	return Vector2i(wide, mini(wide + 1 + level / 6, 11))


## A board as {size, arrows}, each arrow its squares from tail to head.
static func make(level: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = level * 7919
	# The share of arrows that are free at the start falls slowly.
	var goal := lerpf(0.75, 0.2, clampf((level - 1) / 40.0, 0.0, 1.0))
	var best := {}
	var off := INF
	for attempt in 3 if level > 12 else 6:
		var board := _lay(size_for(level), level, rng)
		var free := 0
		for i in board.arrows.size():
			free += int(ahead(board, i) < 0)
		var gap := absf(float(free) / board.arrows.size() - goal)
		if gap < off:
			off = gap
			best = board
	return best


static func _lay(size: Vector2i, level: int, rng: RandomNumberGenerator) -> Dictionary:
	var arrows: Array = []
	var taken := PackedInt32Array()
	taken.resize(size.x * size.y)
	taken.fill(-1)
	# The newest arrow whose way out crosses each square.
	var crossed := taken.duplicate()
	var longest := mini(3 + level / 4, 9)
	var most := 3 + level if level < 10 else 99
	for attempt in size.x * size.y * 4:
		if arrows.size() >= most:
			break
		var head := Vector2i(rng.randi_range(0, size.x - 1), rng.randi_range(0, size.y - 1))
		if taken[head.y * size.x + head.x] >= 0:
			continue
		var way: Vector2i = WAYS[rng.randi_range(0, 3)]
		# The first arrows start deep inside, so there is much to lie in their way.
		if attempt < size.x * 2 and Vector2(head * 2 + Vector2i.ONE - size).dot(way) > 0.0:
			way = -way
		var ray := {}
		var at := head + way
		while inside(at, size) and taken[at.y * size.x + at.x] < 0:
			ray[at] = true
			at += way
		if inside(at, size):
			continue
		var body: Array[Vector2i] = [head]
		var last := -way
		var long := rng.randi_range(2, longest)
		while body.size() < long:
			var choices: Array[Vector2i] = []
			for step: Vector2i in WAYS:
				var to := body[-1] + step
				# Straight behind the head, so it is plain where it points.
				if body.size() == 1 and step != -way:
					continue
				if inside(to, size) and taken[to.y * size.x + to.x] < 0 and not ray.has(to) and not to in body:
					choices.append(step)
			if choices.is_empty():
				break
			if not last in choices or rng.randf() < 0.45:
				last = choices[rng.randi_range(0, choices.size() - 1)]
			body.append(body[-1] + last)
		if body.size() < 2:
			continue
		for cell in body:
			taken[cell.y * size.x + cell.x] = arrows.size()
		for cell: Vector2i in ray:
			crossed[cell.y * size.x + cell.x] = arrows.size()
		body.reverse()
		arrows.append(body)
	# Tails grow into the squares left over, where no arrow that leaves earlier
	# needs to pass.
	for turn in 3 if level >= 10 else 0:
		for i in arrows.size():
			if arrows[i].size() > longest + 2:
				continue
			for step: Vector2i in WAYS:
				var to: Vector2i = arrows[i][0] + step
				if inside(to, size) and taken[to.y * size.x + to.x] < 0 and crossed[to.y * size.x + to.x] < i:
					taken[to.y * size.x + to.x] = i
					arrows[i].insert(0, to)
					break
	return {"size": size, "arrows": arrows}


static func inside(at: Vector2i, size: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y


static func way_of(arrow: Array) -> Vector2i:
	return arrow[-1] - arrow[-2]


## The arrow in front of this one, or -1 when its way is free. Empty arrows
## have left.
static func ahead(board: Dictionary, which: int) -> int:
	var way := way_of(board.arrows[which])
	var at: Vector2i = board.arrows[which][-1] + way
	while inside(at, board.size):
		for i in board.arrows.size():
			if at in board.arrows[i]:
				return i
		at += way
	return -1
