extends SceneTree
## Makes levels.json and holds the search used by the checks. From godot/:
##   godot --headless --path . -s games/shove/generate.gd -- --minutes=10
## Starts from finished rooms and pulls the boxes backwards through every state,
## so each level is solvable and its fewest pushes are known. Then keeps the
## rooms that make you change box and direction most for their size.

const OUT := "res://games/shove/levels.json"
const LEVELS := 90
const THREADS := 4
const TOO_BIG := 16000  # states
const WAYS := "UDLR"
## Hand-made lessons: push, push round a corner, then come at it from behind.
const FIRST := [
	["#####/#@..#/#.$.#/#.o.#/#####", "22D"],
	["######/#@...#/#.$..#/#..o.#/######", "22R32D"],
	["######/#...##/#.$..#/#.@o.#/#....#/######", "22R32D"],
]

## [boxes, lines] -> rooms. A line is a run of pushes on one box one way.
var _pool := {}
var _lock := Mutex.new()
var _until := 0
var _looked := 0


func _init() -> void:
	var minutes := 10.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--minutes="):
			minutes = float(arg.trim_prefix("--minutes="))
	_until = Time.get_ticks_msec() + int(minutes * 60000)
	var group := WorkerThreadPool.add_group_task(_search, THREADS, THREADS)
	WorkerThreadPool.wait_for_group_task_completion(group)
	print("looked at ", _looked)
	_pick()
	quit()


func _search(index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2000 + index
	while Time.get_ticks_msec() < _until:
		var boxes: int = [1, 2, 2, 3, 3, 3, 4, 4][rng.randi_range(0, 7)]
		var found := _room(rng, boxes)
		_lock.lock()
		_looked += 1
		for room in found:
			var list: Array = _pool.get_or_add([boxes, room.lines], [])
			list.append(room)
			if list.size() > 24:
				list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
				list.resize(12)
		_lock.unlock()


func _pick() -> void:
	var picked := []
	var used := {}
	for i in LEVELS:
		if i < FIRST.size():
			picked.append(FIRST[i])
			continue
		# [boxes, lines]: more boxes over time, and each new number of boxes
		# starts with an easy room.
		var boxes := 1 if i < 8 else 2 if i < 32 else 3 if i < 64 else 4
		var from: int = [0, 3, 8, 32, 64][boxes]
		var span: int = [0, 5, 24, 32, 26][boxes]
		var ends: Array = [[], [3, 6], [3, 12], [5, 16], [7, 18]][boxes]
		var want := lerpf(ends[0], ends[1], (i - from) / (span - 1.0))
		if i % 6 == 0 and i > 12:
			want *= 0.75
		var best: Dictionary
		var price := INF
		for key in _pool:
			if key[0] != boxes:
				continue
			for room in _pool[key]:
				var cost: float = absf(room.lines - want) * 2.0 - room.score
				if not used.has(room.floor) and not used.has(room.path) and cost < price:
					price = cost
					best = room
		used[best.floor] = true
		used[best.path] = true
		picked.append([best.text, best.path])
		prints(i + 1, "boxes", boxes, "want", want, "lines", best.lines, "swaps", best.swaps, "pushes", best.path.length() / 3, best.text, best.path)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(picked, "\t"))
	file.close()


## Tries one random room. Returns up to a few levels made from it.
static func _room(rng: RandomNumberGenerator, boxes: int) -> Array:
	var wide := rng.randi_range(3, 5 if boxes < 3 else 6) + 2
	var high := rng.randi_range(3, 5 if boxes < 3 else 7) + 2
	if wide * high > 63:
		return []
	var floor := 0
	var walls := rng.randf_range(0.1, 0.38)
	for y in range(1, high - 1):
		for x in range(1, wide - 1):
			if rng.randf() > walls:
				floor |= 1 << (y * wide + x)
	var cells := _cells(floor)
	if cells.size() < boxes + 6:
		return []
	floor = spread(1 << cells[rng.randi_range(0, cells.size() - 1)], floor, wide)
	cells = _cells(floor)
	if cells.size() < boxes * 2 + 5 or cells.size() > [0, 14, 20, 24, 24][boxes]:
		return []
	# Trim walls that are more than one thick.
	var left := wide
	var top := high
	var right := 0
	var bottom := 0
	for i in cells:
		left = mini(left, i % wide)
		right = maxi(right, i % wide)
		top = mini(top, i / wide)
		bottom = maxi(bottom, i / wide)
	var old := wide
	wide = right - left + 3
	high = bottom - top + 3
	floor = 0
	for i in cells:
		floor |= 1 << ((i / old - top + 1) * wide + i % old - left + 1)
	cells = _cells(floor)
	var marks := 0
	while _cells(marks).size() < boxes:
		var near := marks
		for step in [1, wide]:
			near |= marks << step | marks >> step
		near &= floor & ~marks
		var from := _cells(near) if near and rng.randf() < 0.65 else cells
		marks |= 1 << from[rng.randi_range(0, from.size() - 1)]
	return _pull(rng, floor, marks, wide, high, boxes)


static func _cells(mask: int) -> Array[int]:
	var found: Array[int] = []
	var i := 0
	while mask:
		if mask & 1:
			found.append(i)
		mask >>= 1
		i += 1
	return found


## Everything that can be walked to from `at` inside `free`.
static func spread(at: int, free: int, wide: int) -> int:
	while true:
		var more := (at | at << 1 | at >> 1 | at << wide | at >> wide) & free
		if more == at:
			return at
		at = more
	return at


## Breadth first from the finished room. A state is [boxes, walkable area].
static func _pull(rng: RandomNumberGenerator, floor: int, marks: int, wide: int, high: int, count: int) -> Array:
	var steps := [-wide, wide, -1, 1]
	var states := []
	var seen := {}
	var free := floor & ~marks
	while free:
		var area := spread(free & -free, floor & ~marks, wide)
		free &= ~area
		seen[[marks, area]] = states.size()
		states.append([marks, area, -1, 0, 0, 0, 0, 0])
	var at := 0
	while at < states.size():
		if states.size() > TOO_BIG:
			return []
		var state: Array = states[at]
		var boxes: int = state[0]
		var area: int = state[1]
		var open := floor & ~boxes
		for box in _cells(boxes):
			for way in 4:
				# Undo a push `way`: the player stands behind the box and backs off.
				var step: int = -steps[way]
				var stand := 1 << (box + step)
				if not area & stand:
					continue
				var back := 1 << (box + step * 2)
				if not open & back:
					continue
				var next_boxes := boxes & ~(1 << box) | stand
				var next_area := spread(back, floor & ~next_boxes, wide)
				var key := [next_boxes, next_area]
				var before := box + step
				# state: boxes, area, parent, box place before the push, way,
				# lines, swaps, pushes. Of routes with equal pushes the one with
				# fewest lines is kept, so lines are never padded by taking turns.
				var same: bool = state[2] >= 0 and state[3] == box
				var line: int = state[5] + (0 if same and state[4] == way else 1)
				var swap: int = state[6] + (0 if same else 1)
				var old: int = seen.get(key, -1)
				if old < 0:
					seen[key] = states.size()
					states.append([next_boxes, next_area, at, before, way, line, swap, state[7] + 1])
				elif states[old][7] == state[7] + 1 and line < states[old][5]:
					states[old] = [next_boxes, next_area, at, before, way, line, swap, state[7] + 1]
		at += 1
	# The best start for each number of lines, then a spread of those.
	var best := {}
	for i in states.size():
		var state: Array = states[i]
		if state[5] < 2 or state[0] & marks and count < 3:
			continue
		var score: float = state[5] * 0.4 + state[6] * 0.8 - _bits(state[0] & marks) * 1.5
		if not best.has(state[5]) or score > best[state[5]][0]:
			best[state[5]] = [score, i]
	if best.is_empty():
		return []
	var lines := best.keys()
	lines.sort()
	var found := []
	for pick in [lines[-1], lines[lines.size() / 2]]:
		var i: int = best[pick][1]
		var path := ""
		var state: Array = states[i]
		var stand := _cells(state[1])
		var player: int = stand[rng.randi_range(0, stand.size() - 1)]
		var text := _write(floor, marks, state[0], player, wide, high)
		while state[2] >= 0:
			path += "%d%d%s" % [state[3] % wide, state[3] / wide, WAYS[state[4]]]
			state = states[state[2]]
		var size := _bits(floor)
		found.append({
			"text": text, "path": path, "lines": pick, "swaps": states[i][6],
			"floor": [floor, wide], "score": best[pick][0] - size * 0.12,
		})
	return found


static func _bits(mask: int) -> int:
	return _cells(mask).size()


## "#" wall, "." floor, "$" box, "o" mark, "*" box on a mark, "@" player and
## "+" player on a mark.
static func _write(floor: int, marks: int, boxes: int, player: int, wide: int, high: int) -> String:
	var rows := []
	for y in high:
		var row := ""
		for x in wide:
			var at := y * wide + x
			var mark := marks >> at & 1
			if not floor >> at & 1:
				row += "#"
			elif boxes >> at & 1:
				row += "*" if mark else "$"
			elif at == player:
				row += "+" if mark else "@"
			else:
				row += "o" if mark else "."
		rows.append(row)
	return "/".join(rows)


## Fewest pushes from a level as written, or -1; -2 if there are over `limit`
## states. Used by the checks.
static func fewest(text: String, limit := 1000000) -> int:
	var wide := text.find("/")
	var tiles := text.replace("/", "")
	var floor := 0
	var marks := 0
	var boxes := 0
	var player := 0
	for i in tiles.length():
		if tiles[i] != "#":
			floor |= 1 << i
		if tiles[i] in "o*+":
			marks |= 1 << i
		if tiles[i] in "$*":
			boxes |= 1 << i
		if tiles[i] in "@+":
			player = 1 << i
	var queue := [[boxes, spread(player, floor & ~boxes, wide), 0]]
	var seen := {[boxes, queue[0][1]]: true}
	var at := 0
	while at < queue.size():
		if queue.size() > limit:
			return -2
		var state: Array = queue[at]
		at += 1
		for box in _cells(state[0]):
			for step in [-wide, wide, -1, 1]:
				if not state[1] >> (box - step) & 1 or not (floor & ~state[0]) >> (box + step) & 1:
					continue
				var next: int = state[0] & ~(1 << box) | 1 << (box + step)
				if next == marks:
					return state[2] + 1
				var area := spread(1 << box, floor & ~next, wide)
				if not seen.has([next, area]):
					seen[[next, area]] = true
					queue.append([next, area, state[2] + 1])
	return -1
