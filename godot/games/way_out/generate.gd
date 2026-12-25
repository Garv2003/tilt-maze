extends SceneTree
## Makes levels.json and holds the search used by the checks. From godot/:
##   godot --headless --path . -s games/way_out/generate.gd -- --minutes=12
## Searches random yards on several threads, keeps the start that is furthest
## from any way out, and picks a smooth climb from what it found.

const OUT := "res://games/way_out/levels.json"
const SIDE := 6
const LEVELS := 90
const THREADS := 4
## Hand-made lessons: one block in the way, two, then one that needs another.
const FIRST := [
	[".............BB..........A.....A....", "B+2A-4"],
	[".........CCC........BB.....A.....A..", "C-3B+2A-4"],
	[".D.....D.CCC.........BB....A.....A..", "D+2C-3B+1A-4"],
]
const TOO_BIG := 9000  # states; bigger yards are skipped

var _pool := {}  # moves -> yards found
var _lock := Mutex.new()
var _until := 0
var _looked := 0
var _climbs := 0


func _init() -> void:
	var minutes := 12.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--minutes="):
			minutes = float(arg.trim_prefix("--minutes="))
	_until = Time.get_ticks_msec() + int(minutes * 60000)
	var group := WorkerThreadPool.add_group_task(_search, THREADS, THREADS)
	WorkerThreadPool.wait_for_group_task_completion(group)
	var have := {}
	for moves in _pool:
		have[moves] = _pool[moves].size()
	have.sort()
	print("looked at ", _looked, "  found by moves ", have)
	_pick()
	quit()


func _search(index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1700 + index
	while Time.get_ticks_msec() < _until:
		# Climb: change one block at a time and keep what makes it harder.
		var yard := _random(rng, rng.randi_range(4, 11), 1 if rng.randf() < 0.25 else 0)
		var best := hardest(yard)
		_lock.lock()
		_climbs += 1
		var family := _climbs
		_lock.unlock()
		var stuck := 0
		while stuck < 25 and Time.get_ticks_msec() < _until:
			var next := _change(rng, yard if best.is_empty() else best.yard)
			var found := hardest(next)
			_lock.lock()
			_looked += 1
			_lock.unlock()
			if not found.is_empty() and (best.is_empty() or found.moves >= best.moves):
				stuck = stuck + 1 if not best.is_empty() and found.moves == best.moves else 0
				best = found
				found.family = family
				_keep(found)
			else:
				stuck += 1
				if best.is_empty():
					yard = next


func _keep(found: Dictionary) -> void:
	_lock.lock()
	var list: Array = _pool.get_or_add(found.moves, [])
	# Two yards that differ by one block would feel like the same level.
	for other in list:
		if other.family == found.family:
			_lock.unlock()
			return
		var same := 0
		for i in SIDE * SIDE:
			same += int((other.yard[i] == ".") == (found.yard[i] == "."))
		if same > 30:
			_lock.unlock()
			return
	list.append(found)
	_lock.unlock()


func _pick() -> void:
	var all := []
	for moves in _pool:
		all.append_array(_pool[moves])
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.moves > b.moves)
	var top: float = all[12].moves
	var picked := []
	var used := {}
	var last := {}  # family -> level it was last used in
	for i in LEVELS:
		if i < FIRST.size():
			picked.append(FIRST[i])
			continue
		# A steady climb with an easier breath every sixth level.
		var want := lerpf(4.0, top, (i - 3.0) / (LEVELS - 4.0))
		if i > 10 and i % 6 == 0:
			want *= 0.75
		var best: Dictionary
		var price := INF
		for found in all:
			if used.has(found.yard) or i - last.get(found.family, -99) < 14:
				continue
			# Few blocks for the moves, and blocks that must move twice, make a
			# puzzle. A row of blocks that each move once is a chore.
			var cost: float = absf(found.moves - want) * 2.0 + found.blocks * 0.25
			cost -= (found.moves - found.used) * 0.6
			if cost < price:
				price = cost
				best = found
		used[best.yard] = true
		last[best.family] = i
		picked.append([best.yard, best.path])
		prints(i + 1, best.moves, best.blocks, best.used, best.family, best.yard, best.path)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(picked, "\t"))
	file.close()


## 36 letters, row by row: "." is free, "#" never moves, "A" is the way-out bar
## and every other letter is a block. The bar leaves at the top.
static func _random(rng: RandomNumberGenerator, blocks: int, walls: int) -> String:
	var tiles := ".".repeat(SIDE * SIDE).split("")
	var column := rng.randi_range(1, 4)
	tiles[4 * SIDE + column] = "A"
	tiles[5 * SIDE + column] = "A"
	for i in walls:
		var at := rng.randi_range(0, SIDE * SIDE - 1)
		if tiles[at] == "." and at % SIDE != column:
			tiles[at] = "#"
	for i in blocks:
		_add(rng, tiles)
	return "".join(tiles)


static func _add(rng: RandomNumberGenerator, tiles: PackedStringArray) -> void:
	var letter := ""
	for code in range(66, 82):
		if String.chr(code) not in tiles:
			letter = String.chr(code)
			break
	for attempt in 12:
		var long := 3 if rng.randf() < 0.35 else 2
		var down := rng.randf() < 0.45
		var x := rng.randi_range(0, SIDE - (1 if down else long))
		var y := rng.randi_range(0, SIDE - (long if down else 1))
		var spots := []
		for i in long:
			spots.append((y + i) * SIDE + x if down else y * SIDE + x + i)
		if spots.all(func(at: int) -> bool: return tiles[at] == "."):
			# A block standing in the bar's own column can never let it past.
			if down and tiles.slice(0, SIDE * SIDE).find("A") % SIDE == x:
				continue
			for at in spots:
				tiles[at] = letter
			return


static func _change(rng: RandomNumberGenerator, yard: String) -> String:
	var tiles := yard.split("")
	var letters := []
	for tile in tiles:
		if tile not in [".", "A", "#"] and tile not in letters:
			letters.append(tile)
	var how := rng.randf()
	if (how < 0.6 or letters.size() > 11) and letters.size() > 3:
		var gone: String = letters[rng.randi_range(0, letters.size() - 1)]
		for i in tiles.size():
			if tiles[i] == gone:
				tiles[i] = "."
	if how > 0.15:
		_add(rng, tiles)
	return "".join(tiles)


## Splits a yard into blocks: [letters, start, masks[block][place], walls].
static func read(yard: String) -> Array:
	var letters: Array[String] = []
	var start: Array[int] = []
	var masks := []
	var walls := 0
	for i in yard.length():
		var letter := yard[i]
		if letter == "#":
			walls |= 1 << i
		if letter in [".", "#"] or letter in letters:
			continue
		var long := yard.count(letter)
		var down := yard.rfind(letter) - i >= SIDE
		var places: Array[int] = []
		for place in SIDE - long + 1:
			var mask := 0
			for part in long:
				mask |= 1 << ((place + part) * SIDE + i % SIDE if down else i / SIDE * SIDE + place + part)
			places.append(mask)
		letters.append(letter)
		start.append(i / SIDE if down else i % SIDE)
		masks.append(places)
	return [letters, start, masks, walls]


static func pack(places: Array) -> int:
	var state := 0
	for i in places.size():
		state |= places[i] << (i * 3)
	return state


## Every state one move away. A slide of any length is one move.
static func moves(state: int, masks: Array, walls: int) -> Array[int]:
	var full := walls
	for i in masks.size():
		full |= masks[i][state >> (i * 3) & 7]
	var found: Array[int] = []
	for i in masks.size():
		var places: Array[int] = masks[i]
		var place := state >> (i * 3) & 7
		var rest := full & ~places[place]
		var to := place + 1
		while to < places.size() and places[to] & rest == 0:
			found.append(state + ((to - place) << (i * 3)))
			to += 1
		to = place - 1
		while to >= 0 and places[to] & rest == 0:
			found.append(state - ((place - to) << (i * 3)))
			to -= 1
	return found


## Walks every state the yard can reach and returns the one furthest from a way
## out, or {} if there is none.
static func hardest(yard: String) -> Dictionary:
	var parts := read(yard)
	var letters: Array[String] = parts[0]
	var bar := letters.find("A") * 3
	var index := {pack(parts[1]): 0}
	var states: Array[int] = [pack(parts[1])]
	var next := []
	var at := 0
	while at < states.size():
		if states.size() > TOO_BIG:
			return {}
		var links: Array[int] = []
		for state in moves(states[at], parts[2], parts[3]):
			var id: int = index.get(state, -1)
			if id < 0:
				id = states.size()
				index[state] = id
				states.append(state)
			links.append(id)
		next.append(links)
		at += 1
	var far: Array[int] = []
	far.resize(states.size())
	far.fill(-1)
	var queue: Array[int] = []
	for i in states.size():
		if states[i] >> bar & 7 == 0:
			far[i] = 0
			queue.append(i)
	if queue.is_empty():
		return {}
	at = 0
	while at < queue.size():
		for id in next[queue[at]]:
			if far[id] < 0:
				far[id] = far[queue[at]] + 1
				queue.append(id)
		at += 1
	var spot := queue[-1]
	if far[spot] < 2:
		return {}
	var result := {"yard": write(yard, parts, states[spot]), "moves": far[spot], "blocks": letters.size()}
	var path := ""
	var used := {}
	while far[spot] > 0:
		for id in next[spot]:
			if far[id] == far[spot] - 1:
				for i in letters.size():
					var step := (states[id] >> (i * 3) & 7) - (states[spot] >> (i * 3) & 7)
					if step != 0:
						path += letters[i] + ("%+d" % step)
						used[i] = true
				spot = id
				break
	result.path = path
	result.used = used.size()
	return result


static func write(yard: String, parts: Array, state: int) -> String:
	var tiles := ".".repeat(SIDE * SIDE).split("")
	for i in tiles.size():
		if yard[i] == "#":
			tiles[i] = "#"
		for block in parts[0].size():
			if parts[2][block][state >> (block * 3) & 7] >> i & 1:
				tiles[i] = parts[0][block]
	return "".join(tiles)


## Fewest moves from the yard as it stands, or -1. Used by the checks.
static func fewest(yard: String) -> int:
	var parts := read(yard)
	var bar: int = parts[0].find("A") * 3
	var far := {pack(parts[1]): 0}
	var queue: Array[int] = [pack(parts[1])]
	var at := 0
	while at < queue.size():
		var state := queue[at]
		at += 1
		for to in moves(state, parts[2], parts[3]):
			if not far.has(to):
				far[to] = far[state] + 1
				if to >> bar & 7 == 0:
					return far[to]
				queue.append(to)
	return -1
