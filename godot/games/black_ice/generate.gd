extends SceneTree
## Makes levels.json and holds the search used by the checks. From godot/:
##   godot --headless --path . -s games/black_ice/generate.gd -- --minutes=5

const OUT := "res://games/black_ice/levels.json"
const LEVELS := 90
const WAYS := "UDLR"
const STEPS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]


func _init() -> void:
	var minutes := 5.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--minutes="):
			minutes = float(arg.trim_prefix("--minutes="))
	var rng := RandomNumberGenerator.new()
	rng.seed = 18
	var picked := []
	var began := Time.get_ticks_msec()
	for i in LEVELS:
		# Every level gets an equal share of the time and keeps its best rink.
		var until := began + int(minutes * 60000.0 * (i + 1) / LEVELS)
		var want := _want(i)
		var best := {}
		var price := INF
		while Time.get_ticks_msec() < until or best.is_empty():
			var text := _random(rng, i)
			var found := solve(text)
			if found.moves < 1:
				continue
			var cost := _price(found, want, i)
			if cost < price and not (i >= 30 and i % 3 != 0 and not _thin_matters(text, found)):
				price = cost
				best = found
				best.text = text
			if Time.get_ticks_msec() > until and not best.is_empty():
				break
		picked.append([best.text, best.path])
		prints(i + 1, "want", want, "got", best.moves, "ways", best.ways, "stops", best.stops, best.text, best.path)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(picked, "\t"))
	file.close()
	quit()


static func _want(i: int) -> int:
	if i < 3:
		return [2, 3, 3][i]
	if i < 30:
		return 4 + (i - 3) / 6  # 4 to 8
	if i < 34:
		return 4 + (i - 30)  # thin ice is new, so start easy again
	var want := 7 + (i - 34) / 7  # 7 to 14
	return want - 2 if i % 6 == 0 else want


static func _price(found: Dictionary, want: int, i: int) -> float:
	var cost := absf(found.moves - want) * 3.0
	if i < 3:
		# A lesson has a few wrong turns, but not a maze of them.
		return cost + absf(found.stops - found.moves - [1, 2, 4][i]) + found.ways
	# One shortest route, many places to go wrong, and a first move that does
	# not point at the ring.
	cost += minf(found.ways - 1, 6) * 0.5
	cost -= minf(found.stops / float(found.moves), 5.0) * 0.3
	if found.toward:
		cost += 1.0
	return cost


## Rows split by "/": "#" rock, "x" thin ice, "S" start, "O" ring, "." ice.
static func _random(rng: RandomNumberGenerator, i: int) -> String:
	var sizes := [Vector2i(5, 6), Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 9), Vector2i(8, 10)]
	var size: Vector2i = sizes[0 if i < 3 else 1 if i < 10 else 2 if i < 20 or (i >= 30 and i < 36) else 3 if i < 60 else 4]
	var tiles := ".".repeat(size.x * size.y).split("")
	var rocks := int(tiles.size() * rng.randf_range(0.08, 0.22))
	while rocks > 0:
		tiles[rng.randi_range(0, tiles.size() - 1)] = "#"
		rocks -= 1
	if i >= 30 and i % 3 != 0:
		for n in rng.randi_range(2, 3 if i < 40 else 6):
			tiles[rng.randi_range(0, tiles.size() - 1)] = "x"
	var spots := []
	for at in tiles.size():
		if tiles[at] == ".":
			spots.append(at)
	var start: int = spots[rng.randi_range(0, spots.size() - 1)]
	tiles[start] = "S"
	# The ring goes on the stop that takes the most swipes to reach.
	var rows := _rows(tiles, size.x)
	var want := _want(i)
	var far := stops(rows)
	var choices := []
	for at in far:
		if far[at] == want and tiles[at] == ".":
			choices.append(at)
	if choices.is_empty():
		return rows
	tiles[choices[rng.randi_range(0, choices.size() - 1)]] = "O"
	return _rows(tiles, size.x)


static func _rows(tiles: PackedStringArray, wide: int) -> String:
	var rows := []
	for y in tiles.size() / wide:
		rows.append("".join(tiles.slice(y * wide, y * wide + wide)))
	return "/".join(rows)


## The same rink with plain ice must have a different answer.
static func _thin_matters(text: String, found: Dictionary) -> bool:
	return solve(text.replace("x", ".")).get("path", "") != found.path


## Slides on from `at`. `raised` has a bit per thin tile that is now rock.
## Returns [place, raised].
static func slide(tiles: String, wide: int, thin: Array[int], at: int, raised: int, way: int) -> Array[int]:
	var high := tiles.length() / wide
	var step: Vector2i = STEPS[way]
	var x := at % wide
	var y := at / wide
	while true:
		var to := Vector2i(x, y) + step
		if to.x < 0 or to.y < 0 or to.x >= wide or to.y >= high:
			break
		var next := to.y * wide + to.x
		if tiles[next] == "#" or (tiles[next] == "x" and raised >> thin.find(next) & 1):
			break
		if tiles[y * wide + x] == "x":
			raised |= 1 << thin.find(y * wide + x)
		x = to.x
		y = to.y
	return [y * wide + x, raised]


static func _thin(tiles: String) -> Array[int]:
	var thin: Array[int] = []
	for i in tiles.length():
		if tiles[i] == "x":
			thin.append(i)
	return thin


## Fewest swipes to every tile you can stop on.
static func stops(text: String) -> Dictionary:
	var wide := text.find("/")
	var tiles := text.replace("/", "")
	var thin := _thin(tiles)
	var seen := {tiles.find("S"): 0}
	var far := {}
	var queue: Array[int] = [tiles.find("S")]
	var at := 0
	while at < queue.size() and at < 3000:
		var state := queue[at]
		at += 1
		if not far.has(state & 127):
			far[state & 127] = seen[state]
		for way in 4:
			var to := slide(tiles, wide, thin, state & 127, state >> 7, way)
			var next := to[0] | to[1] << 7
			if not seen.has(next):
				seen[next] = seen[state] + 1
				queue.append(next)
	return far


## Shortest route: {moves (-1 if none), path, ways, stops, toward}.
static func solve(text: String) -> Dictionary:
	var wide := text.find("/")
	var tiles := text.replace("/", "")
	var goal := tiles.find("O")
	var start := tiles.find("S")
	if goal < 0:
		return {"moves": -1}
	var thin := _thin(tiles)
	var far := {start: 0}
	var ways := {start: 1}
	var came := {}
	var queue: Array[int] = [start]
	var places := {}
	var at := 0
	var end := -1
	var routes := 0
	while at < queue.size():
		var state := queue[at]
		at += 1
		if end >= 0 and far[state] >= far[end]:
			break
		places[state & 127] = true
		for way in 4:
			var to := slide(tiles, wide, thin, state & 127, state >> 7, way)
			if to[0] == state & 127:
				continue
			var next := to[0] | to[1] << 7
			if not far.has(next):
				far[next] = far[state] + 1
				ways[next] = 0
				came[next] = [state, way]
				queue.append(next)
				if to[0] == goal and end < 0:
					end = next
			if far[next] == far[state] + 1:
				ways[next] += ways[state]
				if to[0] == goal and far[next] == far[end]:
					routes += ways[state]
	if end < 0:
		return {"moves": -1}
	var path := ""
	var moves: int = far[end]
	while came.has(end):
		path = WAYS[came[end][1]] + path
		end = came[end][0]
	var off := Vector2i(goal % wide - start % wide, goal / wide - start / wide)
	var first: Vector2i = STEPS[WAYS.find(path[0])]
	return {
		"moves": moves, "path": path, "ways": routes, "stops": places.size(),
		"toward": first.x * off.x + first.y * off.y > 0,
	}
