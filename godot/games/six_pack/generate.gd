extends SceneTree
## Makes levels.txt. From godot/:
##   godot --headless --path . -s games/six_pack/generate.gd -- --seconds=80
## One board per line: 36 squares, 1-6 given and a-f hidden, then for some "|"
## and 36 letters that say which cage a square is in, "." for none.

const Logic := preload("res://games/six_pack/logic.gd")
const LEVELS := 90
const THREADS := 2
const FIRST_CAGES := 21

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
	Logic.peers(0)
	var group := WorkerThreadPool.add_group_task(_search, THREADS, THREADS)
	WorkerThreadPool.wait_for_group_task_completion(group)
	var text := ""
	for i in LEVELS:
		print(i + 1, "  ", _best[i][2])
		text += _best[i][1] + "\n"
	FileAccess.open("res://games/six_pack/levels.txt", FileAccess.WRITE).store_string(text)
	quit()


## Empty squares, share of the board in cages, hardest rule, and the wanted
## thought: a square that needs a sum counts 1, a pair 2, a last candidate 0.5.
static func plan(level: int) -> Array:
	if level <= 10:
		return [6 + level * 2 if level <= 5 else 11 + level, 0.0, Logic.PLACE, 0.0]
	if level < FIRST_CAGES:
		return [mini(level + 11, 27) if level % 5 else 18, 0.0, Logic.SQUARE, 0.0 if level % 5 == 0 else (level - 10) * 0.2]
	var t := float(level - FIRST_CAGES) / (LEVELS - FIRST_CAGES)
	if level % 5 == 0:
		t *= 0.4  # a breather
	if level % 6 == 0:
		return [int(lerpf(24, 28, t)), 0.0, Logic.SQUARE if t < 0.15 else Logic.HARD, 1.0 + t * 3.0]
	return [int(lerpf(20, 34, t)), lerpf(0.4, 0.95, t), Logic.SUM if t < 0.4 else Logic.HARD, 1.0 + t * 6.0]


static func thought(uses: Array) -> float:
	return uses[Logic.SQUARE] * 0.5 + uses[Logic.SUM] + uses[Logic.HARD] * 2.0


func _search(index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3000 + index
	var level := index * LEVELS / THREADS
	while Time.get_ticks_msec() < _until:
		level = (level + 1) % LEVELS
		# Spend the time on the levels that are furthest from the plan.
		if _best[level] != null and _best[level][0] < 0.7:
			continue
		var want := plan(level + 1)
		var full := _fill(rng)
		var marks := _cage(rng, full, want[1])
		var sums := Logic.cages(marks, full)
		var given := full.duplicate()
		var result := [0, 0, 0, 0, 0]
		for cell in _shuffled(rng, range(36)):
			if given.count(0) >= want[0]:
				break
			var value := given[cell]
			given[cell] = 0
			var tried := Logic.solve(given.duplicate(), sums, want[2])
			if tried.is_empty() or thought(tried) > want[3] + 1.0:
				given[cell] = value
			else:
				result = tried
		var price: float = absf(thought(result) - want[3]) + absf(given.count(0) - want[0]) * 0.6
		_lock.lock()
		if _best[level] == null or price < _best[level][0]:
			var text := ""
			for cell in 36:
				text += str(full[cell]) if given[cell] else "abcdef"[full[cell] - 1]
			if not sums.is_empty():
				text += "|" + marks
			_best[level] = [price, text, "empty %d (wanted %d)  cages %d  thought %.1f (wanted %.1f)  uses %s" % [given.count(0), want[0], sums.size(), thought(result), want[3], result]]
		_lock.unlock()


static func _shuffled(rng: RandomNumberGenerator, list: Array) -> Array:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var keep: Variant = list[i]
		list[i] = list[j]
		list[j] = keep
	return list


static func _fill(rng: RandomNumberGenerator) -> PackedByteArray:
	var board := PackedByteArray()
	board.resize(36)
	_fill_from(rng, board, 0)
	return board


static func _fill_from(rng: RandomNumberGenerator, board: PackedByteArray, cell: int) -> bool:
	if cell == 36:
		return true
	for number in _shuffled(rng, range(1, 7)):
		var fits := true
		for other in Logic.peers(cell):
			if board[other] == number:
				fits = false
				break
		if fits:
			board[cell] = number
			if _fill_from(rng, board, cell + 1):
				return true
	board[cell] = 0
	return false


## Cages of two or three squares without a repeated number.
static func _cage(rng: RandomNumberGenerator, full: PackedByteArray, share: float) -> String:
	var marks := ".".repeat(36).split("")
	var covered := 0
	var letter := 0
	for start in _shuffled(rng, range(36)):
		if covered >= share * 36.0 or letter >= 26:
			break
		if marks[start] != ".":
			continue
		var cage := [start]
		var long := 2 if rng.randf() < 0.5 else 3
		while cage.size() < long:
			var next := []
			for cell in cage:
				for step in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					var x: int = cell % 6 + step[0]
					var y: int = cell / 6 + step[1]
					var to := y * 6 + x
					if x < 0 or y < 0 or x > 5 or y > 5 or marks[to] != "." or to in cage:
						continue
					if cage.all(func(have: int) -> bool: return full[have] != full[to]):
						next.append(to)
			if next.is_empty():
				break
			cage.append(next[rng.randi_range(0, next.size() - 1)])
		if cage.size() < 2:
			continue
		for cell in cage:
			marks[cell] = String.chr(97 + letter)
		covered += cage.size()
		letter += 1
	return "".join(marks)
