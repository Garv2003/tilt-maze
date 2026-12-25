extends SceneTree
## Makes levels.txt. From godot/:
##   godot --headless --path . -s games/island_hop/generate.gd -- --seconds=80
## One map per line: "xyn xyn ..." islands with their numbers, then "|" and the
## bridges on each link in the order logic.gd lists them.

const Logic := preload("res://games/island_hop/logic.gd")
const LEVELS := 90
const THREADS := 4
## Hand-made lessons: single bridges, then a double one.
const FIRST := ["001 202 221|11", "002 203 221|21"]

var _until := 0
var _best: Array = []  # level -> [price, text, note]
var _lock := Mutex.new()


func _init() -> void:
	var seconds := 80.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			seconds = float(arg.trim_prefix("--seconds="))
	_until = Time.get_ticks_msec() + int(seconds * 1000)
	_best.resize(LEVELS)
	var group := WorkerThreadPool.add_group_task(_search, THREADS, THREADS)
	WorkerThreadPool.wait_for_group_task_completion(group)
	var text := ""
	for i in LEVELS:
		if i < FIRST.size():
			text += FIRST[i] + "\n"
			continue
		if _best[i] == null:
			print("NOTHING for level ", i + 1)
			continue
		print(i + 1, "  ", _best[i][2])
		text += _best[i][1] + "\n"
	FileAccess.open("res://games/island_hop/levels.txt", FileAccess.WRITE).store_string(text)
	quit()


## Islands, board size and wanted "what if" steps for a level.
static func plan(level: int) -> Array:
	var t := (level - 1.0) / (LEVELS - 1.0)
	var islands := int(roundf(4.0 + 17.0 * pow(t, 0.72)))
	if level > 8 and level % 5 == 0:
		islands -= 3  # a breather
	var size := Vector2i(4, 5) if level <= 8 else Vector2i(5, 7) if level <= 22 else Vector2i(6, 8) if level <= 40 else Vector2i(7, 9)
	var steps := 0 if level <= 12 else int((level - 8) / 7.0)
	if level % 5 == 0:
		steps /= 2
	return [islands, size, steps]


func _search(index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2800 + index
	var level := index
	while Time.get_ticks_msec() < _until:
		level = (level + 1) % LEVELS
		var want := plan(level + 1)
		for attempt in 6:
			var made := grow(rng, want[0], want[1])
			if made.is_empty():
				continue
			var logic: Logic = made[0]
			var easy := logic.solve(false)
			var plain := true
			for link in logic.ends.size():
				plain = plain and easy[0][link] == easy[1][link]
			if want[2] == 0 and not plain:
				continue
			var found := logic.solve()
			if found.is_empty() or found[0] != found[1]:
				continue
			var tangles := 0
			var empty := 0
			var tight := 0  # islands side by side, whose bridge is hard to see
			for link in logic.ends.size():
				tangles += logic.crosses[link].size()
				empty += int(found[0][link] == 0)
				tight += int(logic.spots[logic.ends[link].x].distance_squared_to(logic.spots[logic.ends[link].y]) == 1)
			# Links that stay empty are what there is to think about.
			var price: float = absf(logic.guesses - want[2]) * 1.5 - mini(empty, want[0] / 2) * 0.6 - mini(tangles / 2, 8) * 0.25 + tight * 0.7
			if level < 3:
				price = empty * 3.0 + tight * 3.0
			_lock.lock()
			if _best[level] == null or price < _best[level][0]:
				var text := ""
				for i in logic.spots.size():
					text += "%d%d%d " % [logic.spots[i].x, logic.spots[i].y, logic.needs[i]]
				text = text.strip_edges() + "|"
				for count in found[0]:
					text += str(count)
				_best[level] = [price, text, "islands %d  what-ifs %d (wanted %d)  empty links %d  crossings %d  tight %d" % [logic.spots.size(), logic.guesses, want[2], empty, tangles / 2, tight]]
			_lock.unlock()


## Grows a map from one island by building bridges, so an answer exists.
static func grow(rng: RandomNumberGenerator, islands: int, size: Vector2i) -> Array:
	var spots: Array[Vector2i] = [Vector2i(rng.randi_range(0, size.x - 1), rng.randi_range(0, size.y - 1))]
	var used := {spots[0]: true}  # cells with an island or a bridge
	var needs: Array[int] = [0]
	for attempt in islands * 30:
		if spots.size() == islands:
			break
		var from := rng.randi_range(0, spots.size() - 1)
		var way: Vector2i = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT][rng.randi_range(0, 3)]
		var far := rng.randi_range(2, 4) if rng.randf() < 0.96 else 1
		var fits := true
		for i in range(1, far + 1):
			var cell := spots[from] + way * i
			if used.has(cell) or not Rect2i(Vector2i.ZERO, size).has_point(cell):
				fits = false
				break
		if not fits:
			continue
		for i in range(1, far + 1):
			used[spots[from] + way * i] = true
		var bridges := 1 if rng.randf() < 0.55 else 2
		needs[from] += bridges
		spots.append(spots[from] + way * far)
		needs.append(bridges)
	if spots.size() < islands:
		return []
	var logic := Logic.new()
	logic.setup(spots, needs)
	# Loops: join neighbours that nothing stands between.
	for link in logic.ends.size():
		if rng.randf() < 0.45:
			var a := spots[logic.ends[link].x]
			var b := spots[logic.ends[link].y]
			var way := (b - a).sign()
			var free := true
			var at := a + way
			var path: Array[Vector2i] = []
			while at != b:
				free = free and not used.has(at)
				path.append(at)
				at += way
			if free and not path.is_empty():
				var bridges := 1 if rng.randf() < 0.6 else 2
				needs[logic.ends[link].x] += bridges
				needs[logic.ends[link].y] += bridges
				for cell in path:
					used[cell] = true
	# Trim empty edges and read from the top, so the text is tidy.
	var low := spots[0]
	for spot in spots:
		low = low.min(spot)
	var order := range(spots.size())
	order.sort_custom(func(a: int, b: int) -> bool: return spots[a].y * 10 + spots[a].x < spots[b].y * 10 + spots[b].x)
	var tidy: Array[Vector2i] = []
	var numbers: Array[int] = []
	for i in order:
		tidy.append(spots[i] - low)
		numbers.append(needs[i])
	logic.setup(tidy, numbers)
	return [logic]
