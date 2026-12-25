extends RefCounted
## Solves a 6x6 number board the way a person does, so a finished board has
## exactly one answer. Candidates are bits: bit 0 is the number 1.

enum { NONE, PLACE, SQUARE, SUM, HARD }

const SIDE := 6
const CELLS := 36

static var _houses: Array = []
static var _peers: Array = []


## Rows 0-5, columns 6-11, then blocks 12-17 of three wide and two high.
static func houses() -> Array:
	if _houses.is_empty():
		var made := []
		for i in SIDE:
			made.append(range(i * SIDE, i * SIDE + SIDE))
		for i in SIDE:
			made.append(range(i, CELLS, SIDE))
		for i in SIDE:
			var corner := i / 2 * 2 * SIDE + i % 2 * 3
			made.append([corner, corner + 1, corner + 2, corner + 6, corner + 7, corner + 8])
		_houses = made
	return _houses


## The cells that may not hold the same number as this one.
static func peers(cell: int) -> Array:
	if _peers.is_empty():
		var made := []
		for i in CELLS:
			var near := {}
			for house in houses():
				if i in house:
					for other in house:
						near[other] = true
			near.erase(i)
			made.append(near.keys())
		_peers = made
	return _peers[cell]


## Turns "aab.." into cages: [[cells, sum], ...].
static func cages(marks: String, answer: PackedByteArray) -> Array:
	var found := {}
	for i in marks.length():
		if marks[i] != ".":
			if not found.has(marks[i]):
				found[marks[i]] = [[], 0]
			found[marks[i]][0].append(i)
			found[marks[i]][1] += answer[i]
	return found.values()


static func candidates(board: PackedByteArray) -> PackedInt32Array:
	var may := PackedInt32Array()
	may.resize(CELLS)
	for i in CELLS:
		if board[i] == 0:
			may[i] = 63
			for other in peers(i):
				if board[other] > 0:
					may[i] &= ~(1 << board[other] - 1)
	return may


## The next certain number: [cell, number, rule, house], or []. SUM means it
## took a cage's sum, HARD that it took pairs. `may` is changed along the way.
static func next(board: PackedByteArray, may: PackedInt32Array, sums: Array, hardest := HARD) -> Array:
	var used := NONE
	while true:
		var found := _single(may, hardest)
		if not found.is_empty():
			found[2] = maxi(found[2], used)
			return found
		if hardest >= SUM and _cages(board, may, sums):
			used = maxi(used, SUM)
		elif hardest >= HARD and _narrow(may):
			used = HARD
		else:
			break
	return []


static func _single(may: PackedInt32Array, hardest: int) -> Array:
	# Blocks are the easiest to see, so they go first.
	for index in [12, 13, 14, 15, 16, 17, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]:
		var house: Array = houses()[index]
		var once := 0
		var twice := 0
		for cell in house:
			twice |= once & may[cell]
			once |= may[cell]
		once &= ~twice
		if once:
			for cell in house:
				if may[cell] & once:
					return [cell, _number(may[cell] & once), PLACE, index]
	if hardest >= SQUARE:
		for cell in CELLS:
			if may[cell] and may[cell] & may[cell] - 1 == 0:
				return [cell, _number(may[cell]), SQUARE, -1]
	return []


static func _number(bits: int) -> int:
	for i in SIDE:
		if bits >> i & 1:
			return i + 1
	return 0


## Drops numbers that no way of reaching a sum allows. True if any went.
static func _cages(board: PackedByteArray, may: PackedInt32Array, sums: Array) -> bool:
	var any := false
	for cage in sums:
		var open: Array = []
		var used := 0
		var left: int = cage[1]
		for cell in cage[0]:
			if board[cell] > 0:
				used |= 1 << board[cell] - 1
				left -= board[cell]
			else:
				open.append(cell)
		if open.is_empty():
			continue
		var ok := PackedInt32Array()
		ok.resize(open.size())
		_reach(open, 0, used, left, may, ok, [])
		for i in open.size():
			if may[open[i]] & ~ok[i]:
				may[open[i]] &= ok[i]
				any = true
	return any


static func _reach(open: Array, index: int, used: int, left: int, may: PackedInt32Array, ok: PackedInt32Array, chosen: Array) -> bool:
	if index == open.size():
		return left == 0
	var any := false
	for i in SIDE:
		if may[open[index]] >> i & 1 and not used >> i & 1 and i < left:
			if _reach(open, index + 1, used | 1 << i, left - i - 1, may, ok, chosen):
				ok[index] |= 1 << i
				any = true
	return any


## Pairs, and numbers stuck to one line of a block. True if anything went.
static func _narrow(may: PackedInt32Array) -> bool:
	for house in houses():
		for a in house:
			for b in house:
				if a < b and may[a] == may[b] and may[a] and _ones(may[a]) == 2:
					var gone := false
					for cell in house:
						if cell != a and cell != b and may[cell] & may[a]:
							may[cell] &= ~may[a]
							gone = true
					if gone:
						return true
	for index in houses().size():
		var house: Array = houses()[index]
		for bit in SIDE:
			var places := []
			for cell in house:
				if may[cell] >> bit & 1:
					places.append(cell)
			if places.size() < 2:
				continue
			for other in houses():
				if other == house or not places.all(func(cell: int) -> bool: return cell in other):
					continue
				var gone := false
				for cell in other:
					if cell not in places and may[cell] >> bit & 1:
						may[cell] &= ~(1 << bit)
						gone = true
				if gone:
					return true
	return false


static func _ones(bits: int) -> int:
	var count := 0
	while bits:
		bits &= bits - 1
		count += 1
	return count


## Fills the board. Returns how many squares needed each rule, as listed in the
## enum above, or [] if logic does not finish it.
static func solve(board: PackedByteArray, sums: Array, hardest := HARD) -> Array:
	var may := candidates(board)
	var uses := [0, 0, 0, 0, 0]
	for left in board.count(0):
		var found := next(board, may, sums, hardest)
		if found.is_empty():
			return []
		uses[found[2]] += 1
		board[found[0]] = found[1]
		may[found[0]] = 0
		for other in peers(found[0]):
			may[other] &= ~(1 << found[1] - 1)
	return uses
