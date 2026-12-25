extends RefCounted
## Line logic for picture puzzles. Rows are ints: bit x is column x.

static var _fits := {}


## The run lengths in a line, such as [2, 1]. An empty line gives [].
static func clue(line: int, size: int) -> Array[int]:
	var runs: Array[int] = []
	var run := 0
	for i in size + 1:
		if i < size and line >> i & 1:
			run += 1
		elif run > 0:
			runs.append(run)
			run = 0
	return runs


## Every way to place a clue in an empty line.
static func fits(runs: Array[int], size: int) -> PackedInt32Array:
	var key := str(size, runs)
	if not _fits.has(key):
		var found := PackedInt32Array()
		_place(runs, 0, 0, 0, size, found)
		_fits[key] = found
	return _fits[key]


static func _place(runs: Array[int], index: int, at: int, line: int, size: int, found: PackedInt32Array) -> void:
	if index == runs.size():
		found.append(line)
		return
	var need := -1
	for i in range(index, runs.size()):
		need += runs[i] + 1
	for start in range(at, size - need + 1):
		_place(runs, index + 1, start + runs[index] + 1, line | ((1 << runs[index]) - 1) << start, size, found)


## What must be true of a line: [filled bits, empty bits], or [] if impossible.
static func settle(runs: Array[int], size: int, filled: int, empty: int) -> Array:
	var all := (1 << size) - 1
	var on := all
	var off := all
	for line in fits(runs, size):
		if line & filled == filled and line & empty == 0:
			on &= line
			off &= ~line
	return [] if on & off else [on, off]


## Solves by lines alone. Returns the number of passes over the board, or 0 if
## that is not enough. A solved board has exactly one answer.
static func passes(rows: Array[int], size: int) -> int:
	var row_clues := []
	var column_clues := []
	for i in size:
		row_clues.append(clue(rows[i], size))
		column_clues.append(clue(column(rows, i), size))
	var filled: Array[int] = []
	var empty: Array[int] = []
	filled.resize(size)
	empty.resize(size)
	var all := (1 << size) - 1
	var count := 0
	while true:
		count += 1
		var grew := false
		for across in [true, false]:
			for i in size:
				var on := filled[i] if across else column(filled, i)
				var off := empty[i] if across else column(empty, i)
				if on | off == all:
					continue
				var now := settle(row_clues[i] if across else column_clues[i], size, on, off)
				if now.is_empty():
					return 0
				if now[0] == on and now[1] == off:
					continue
				grew = true
				if across:
					filled[i] = now[0]
					empty[i] = now[1]
				else:
					for y in size:
						filled[y] |= (now[0] >> y & 1) << i
						empty[y] |= (now[1] >> y & 1) << i
		var done := true
		for i in size:
			done = done and filled[i] | empty[i] == all
		if done:
			return count if filled == rows else 0
		if not grew:
			return 0
	return 0


static func column(rows: Array[int], x: int) -> int:
	var line := 0
	for y in rows.size():
		line |= (rows[y] >> x & 1) << y
	return line


## "Name", then rows of # and dots, then an empty line.
static func read(text: String) -> Array:
	var found := []
	for part in text.replace("\r", "").strip_edges().split("\n\n"):
		var lines := part.split("\n")
		var rows: Array[int] = []
		for y in range(1, lines.size()):
			var row := 0
			for x in lines[y].length():
				if lines[y][x] == "#":
					row |= 1 << x
			rows.append(row)
		found.append([lines[0], rows])
	return found
