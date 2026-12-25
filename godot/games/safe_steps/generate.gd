extends SceneTree
## Makes boards.json and holds the solver used by the checks. From godot/:
##   godot --headless --path . -s games/safe_steps/generate.gd
## A board is kept only when the solver finishes it with no guess. Boards have at
## most 63 tiles, so a set of tiles fits in one int.

const OUT := "res://games/safe_steps/boards.json"
## columns, rows, traps, least and most two-number deductions, boards
const TIERS := [
	[4, 5, 2, 0, 0, 1], [5, 5, 3, 0, 0, 1], [5, 6, 5, 0, 0, 1],
	[5, 6, 5, 0, 1, 3], [5, 7, 6, 0, 1, 4], [6, 7, 8, 1, 2, 5],
	[6, 8, 9, 1, 3, 5], [6, 8, 10, 2, 4, 8], [7, 8, 12, 2, 5, 8],
	[7, 9, 13, 3, 6, 12], [7, 9, 14, 3, 7, 16], [7, 9, 15, 4, 9, 20],
	[7, 9, 16, 5, 12, 36],
]


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var boards: Array[String] = []
	for tier in TIERS:
		var found := []
		var tries := 0
		while found.size() < tier[5]:
			tries += 1
			var text := _random(rng, tier[0], tier[1], tier[2])
			var hard := rate(text)
			if hard >= tier[3] and hard <= tier[4]:
				found.append([hard, text])
		found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for entry in found:
			boards.append(entry[1])
		print(tier, " after ", tries, " tries")
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(boards, "\t"))
	file.close()
	print("saved ", boards.size())
	quit()


## Rows split by "/": "*" is a trap and "s" the tile that is opened for you.
static func _random(rng: RandomNumberGenerator, wide: int, high: int, traps: int) -> String:
	var tiles := []
	tiles.resize(wide * high)
	tiles.fill(".")
	var start := Vector2i(rng.randi_range(0, wide - 1), rng.randi_range(0, high - 1))
	tiles[start.y * wide + start.x] = "s"
	while traps > 0:
		var at := Vector2i(rng.randi_range(0, wide - 1), rng.randi_range(0, high - 1))
		var off := (at - start).abs()
		if maxi(off.x, off.y) > 1 and tiles[at.y * wide + at.x] == ".":
			tiles[at.y * wide + at.x] = "*"
			traps -= 1
	var rows := []
	for y in high:
		rows.append("".join(tiles.slice(y * wide, y * wide + wide)))
	return "/".join(rows)


## How many two-number deductions a board needs; -1 if it needs a guess or if
## the opening gives too much away.
static func rate(text: String) -> int:
	var wide := text.find("/")
	var tiles := text.replace("/", "")
	var near := neighbours(wide, tiles.length() / wide)
	var traps := 0
	for i in tiles.length():
		if tiles[i] == "*":
			traps |= 1 << i
	var count: Array[int] = []
	for i in tiles.length():
		count.append(bits(near[i] & traps))
	var open := flood(tiles.find("s"), 0, near, count)
	if bits(open) * 2 > tiles.length():
		return -1
	var known := 0
	var hard := 0
	while true:
		if open | traps == (1 << tiles.length()) - 1:
			return hard
		var found := deduce(tiles.length(), open, known, near, count, bits(traps))
		if found[0] == 0 and found[1] == 0:
			return -1
		known |= found[1]
		hard += found[2]
		for i in tiles.length():
			if found[0] >> i & 1:
				open = flood(i, open, near, count)
	return -1


static func neighbours(wide: int, high: int) -> Array[int]:
	var near: Array[int] = []
	for i in wide * high:
		var mask := 0
		for y in range(maxi(0, i / wide - 1), mini(high, i / wide + 2)):
			for x in range(maxi(0, i % wide - 1), mini(wide, i % wide + 2)):
				mask |= 1 << (y * wide + x)
		near.append(mask & ~(1 << i))
	return near


## Opens a tile, and everything round it while there are no traps near.
static func flood(at: int, open: int, near: Array[int], count: Array[int]) -> int:
	var todo := [at]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		if open >> i & 1:
			continue
		open |= 1 << i
		if count[i] == 0:
			for j in near.size():
				if near[i] & ~open & (1 << j):
					todo.append(j)
	return open


## What must follow from the numbers in sight: [safe tiles, traps, 1 if two
## numbers had to be compared].
static func deduce(size: int, open: int, known: int, near: Array[int], count: Array[int], traps: int) -> Array[int]:
	var hidden := ((1 << size) - 1) & ~open & ~known
	var safe := 0
	var sure := 0
	var masks: Array[int] = []
	var needs: Array[int] = []
	for i in size:
		var mask := near[i] & hidden
		if open >> i & 1 and mask:
			masks.append(mask)
			needs.append(count[i] - bits(near[i] & known))
	masks.append(hidden)
	needs.append(traps - bits(known))
	for a in masks.size():
		if needs[a] == 0:
			safe |= masks[a]
		elif needs[a] == bits(masks[a]):
			sure |= masks[a]
	if safe or sure:
		return [safe, sure, 0]
	for a in masks.size() - 1:
		for b in masks.size() - 1:
			if a == b or masks[a] & masks[b] == 0:
				continue
			var extra := masks[b] & ~masks[a]
			if needs[b] - needs[a] == bits(extra):
				sure |= extra
				safe |= masks[a] & ~masks[b]
				if safe or sure:
					return [safe, sure, 1]
	return [0, 0, 0]


static func bits(mask: int) -> int:
	var total := 0
	while mask:
		mask &= mask - 1
		total += 1
	return total
