extends SceneTree
## Makes levels.txt. From godot/:
##   godot --headless --path . -s games/even_odds/generate.gd -- --seconds=80
## One board per line, row by row. D and R are given, d and r are the answer.

const Logic := preload("res://games/even_odds/logic.gd")
const LEVELS := 90
const THREADS := 4

var _until := 0
var _best: Array = []
var _lock := Mutex.new()


func _init() -> void:
	var seconds := 80.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			seconds = float(arg.trim_prefix("--seconds="))
	_until = Time.get_ticks_msec() + int(seconds * 1000)
	_best.resize(LEVELS)
	for size in [4, 6, 8, 10]:
		Logic.lines(size)
	var group := WorkerThreadPool.add_group_task(_search, THREADS, THREADS)
	WorkerThreadPool.wait_for_group_task_completion(group)
	var text := ""
	for i in LEVELS:
		print(i + 1, "  ", _best[i][2])
		text += _best[i][1] + "\n"
	FileAccess.open("res://games/even_odds/levels.txt", FileAccess.WRITE).store_string(text)
	quit()


## Size, share of empty squares, hardest rule, and wanted uses of it.
static func plan(level: int) -> Array:
	if level == 1:
		return [4, 0.38, Logic.RUN, 0]
	if level <= 5:
		return [4, 0.4 + level * 0.05, Logic.COUNT, 0]
	var size := 6 if level <= 22 else 8 if level <= 50 else 10
	var start: int = {6: 6, 8: 23, 10: 51}[size]
	var end: int = {6: 22, 8: 50, 10: 90}[size]
	var t := float(level - start) / (end - start)
	if level % 5 == 0:
		t *= 0.4  # a breather
	var steps := int(t * {6: 4, 8: 9, 10: 16}[size])
	return [size, lerpf(0.55, 0.78, t), Logic.COUNT if steps == 0 else Logic.WHOLE, steps]


func _search(index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2900 + index
	var level := index * LEVELS / THREADS
	while Time.get_ticks_msec() < _until:
		level = (level + 1) % LEVELS
		var want := plan(level + 1)
		var size: int = want[0]
		var full := _fill(rng, size)
		if full.is_empty():
			continue
		var given := full.duplicate()
		var order := range(size * size)
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var keep: int = order[i]
			order[i] = order[j]
			order[j] = keep
		var empty := int(want[1] * size * size)
		var hard := 0
		for cell in order:
			if given.count(0) >= empty:
				break
			var value := given[cell]
			given[cell] = 0
			var tried := Logic.solve(given.duplicate(), size, want[2])
			if tried < 0 or tried > want[3] + 2:
				given[cell] = value
			else:
				hard = tried
		var price: float = absf(hard - want[3]) + absf(given.count(0) - empty) * 0.4
		_lock.lock()
		if _best[level] == null or price < _best[level][0]:
			var text := ""
			for cell in given.size():
				text += ("D" if full[cell] == 1 else "R") if given[cell] else ("d" if full[cell] == 1 else "r")
			_best[level] = [price, text, "size %d  empty %d (wanted %d)  hard steps %d (wanted %d)" % [size, given.count(0), empty, hard, want[3]]]
		_lock.unlock()


## A random full board, row by row.
static func _fill(rng: RandomNumberGenerator, size: int) -> PackedByteArray:
	var all := Logic.lines(size)
	for attempt in 40:
		var rows: Array[int] = []
		var discs: Array[int] = []
		discs.resize(size)
		var rings: Array[int] = discs.duplicate()
		while rows.size() < size:
			var placed := false
			for go in 40:
				var row := all[rng.randi_range(0, all.size() - 1)]
				var fits := true
				for x in size:
					var bit := 1 << rows.size()
					var d := discs[x] | (bit if row >> x & 1 else 0)
					var r := rings[x] | (0 if row >> x & 1 else bit)
					if not Logic.legal(d, r, size):
						fits = false
						break
				if fits:
					for x in size:
						if row >> x & 1:
							discs[x] |= 1 << rows.size()
						else:
							rings[x] |= 1 << rows.size()
					rows.append(row)
					placed = true
					break
			if not placed:
				break
		if rows.size() == size:
			var board := PackedByteArray()
			for row in rows:
				for x in size:
					board.append(1 if row >> x & 1 else 2)
			return board
	return PackedByteArray()
