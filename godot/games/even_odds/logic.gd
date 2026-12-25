extends RefCounted
## Disc and ring logic. A line is two bit fields: where the discs are and where
## the rings are. A solved board has exactly one answer, since only certain
## steps are taken.

enum { NONE, RUN, COUNT, WHOLE }

static var _lines := {}


## Every legal full line of a size, as disc bits.
static func lines(size: int) -> PackedInt32Array:
	if not _lines.has(size):
		var found := PackedInt32Array()
		for line in 1 << size:
			if legal(line, ~line & (1 << size) - 1, size):
				found.append(line)
		_lines[size] = found
	return _lines[size]


## No three alike side by side, and no more than half of either kind.
static func legal(discs: int, rings: int, size: int) -> bool:
	for kind in [discs, rings]:
		if kind & kind >> 1 & kind >> 2:
			return false
		if _ones(kind) > size / 2:
			return false
	return true


static func _ones(bits: int) -> int:
	var count := 0
	while bits:
		bits &= bits - 1
		count += 1
	return count


## The first certain square in a line: [place, 1 for a disc or 2 for a ring],
## or []. `rule` is how hard to look: RUN, COUNT or WHOLE.
static func certain(discs: int, rings: int, size: int, rule: int) -> Array:
	var all := (1 << size) - 1
	var free := all & ~(discs | rings)
	if free == 0:
		return []
	if rule == WHOLE:
		var on := all
		var off := all
		for line in lines(size):
			if line & discs == discs and line & rings == 0:
				on &= line
				off &= ~line
		on &= free
		off &= free
		if on and off and on & off:
			return []
		if on:
			return [_lowest(on), 1]
		return [_lowest(off), 2] if off else []
	for kind in [1, 2]:
		var bits := discs if kind == 1 else rings
		var hit := 0
		if rule == RUN:
			var pair := bits & bits >> 1
			hit = pair << 2 | pair >> 1 | (bits & bits >> 2) << 1
		elif _ones(bits) == size / 2:
			hit = all
		hit &= free
		if hit:
			return [_lowest(hit), 3 - kind]
	return []


static func _lowest(bits: int) -> int:
	var at := 0
	while not bits >> at & 1:
		at += 1
	return at


## The next certain square on a board of 0, 1 and 2: [cell, value, rule, way,
## line], or []. Easy rules first.
static func next(board: PackedByteArray, size: int, hardest := WHOLE) -> Array:
	for rule in range(RUN, hardest + 1):
		for way in 2:
			for line in size:
				var discs := 0
				var rings := 0
				for i in size:
					var value := board[line * size + i if way == 0 else i * size + line]
					if value == 1:
						discs |= 1 << i
					elif value == 2:
						rings |= 1 << i
				var found := certain(discs, rings, size, rule)
				if not found.is_empty():
					var cell: int = line * size + found[0] if way == 0 else found[0] * size + line
					return [cell, found[1], rule, way, line]
	return []


## Fills in the board. Returns how often the hardest rule was needed, or -1 if
## logic does not finish it.
static func solve(board: PackedByteArray, size: int, hardest := WHOLE) -> int:
	var hard := 0
	var left := board.count(0)
	while left > 0:
		var found := next(board, size, hardest)
		if found.is_empty():
			return -1
		board[found[0]] = found[1]
		hard += int(found[2] == WHOLE)
		left -= 1
	return hard
