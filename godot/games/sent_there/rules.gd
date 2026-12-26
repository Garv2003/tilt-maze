extends RefCounted
## Sent There: nine small boards of three in a row make one big one. The square
## you take tells the rival which small board to play in; if that one is
## finished, any will do. Three small boards in a row win. If nobody gets that,
## the most small boards win.
## A move is board * 9 + square.
## Position: [marks of the nine small boards, those of side 1 nine bits higher,
## then boards won by side 0, by side 1, boards finished, board to play in or -1,
## turn, winner: -1 none, 0, 1, 2 draw, moves made]

const LEVELS := [
	{"depth": 1, "nodes": 500, "slip": 0.25, "spread": 10},
	{"depth": 2, "nodes": 2500, "slip": 0.12, "spread": 8},
	{"depth": 14, "nodes": 9000, "slip": 0.0, "spread": 1},
]
const LINES := [7, 56, 448, 73, 146, 292, 273, 84]
const WEIGHT := [3, 2, 3, 2, 4, 2, 3, 2, 3]
const WON_0 := 9
const WON_1 := 10
const DONE := 11
const GOAL := 12
const TURN := 13
const WINNER := 14
const MADE := 15
const FULL := 511

static var _wins := PackedByteArray()  # does this set of nine squares hold a line
static var _worth := PackedInt32Array()  # both sides' marks -> value, FULL * 999 if unknown


func _init() -> void:
	if not _wins.is_empty():
		return
	_wins.resize(512)
	for bits in 512:
		for line in LINES:
			if bits & line == line:
				_wins[bits] = 1
	_worth.resize(512 * 512)
	_worth.fill(99999)


func start(_kind: int, starter: int) -> PackedInt64Array:
	var pos := PackedInt64Array()
	pos.resize(16)
	pos[GOAL] = -1
	pos[TURN] = starter
	pos[WINNER] = -1
	return pos


func turn(pos: PackedInt64Array) -> int:
	return pos[TURN] if pos[WINNER] < 0 else -1


func result(pos: PackedInt64Array) -> int:
	return pos[WINNER]


static func count(bits: int) -> int:
	var total := 0
	while bits != 0:
		bits &= bits - 1
		total += 1
	return total


static func wins(bits: int) -> bool:
	return _wins[bits] == 1


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	for board in 9:
		if pos[GOAL] >= 0 and board != pos[GOAL] or pos[DONE] >> board & 1:
			continue
		var taken := (pos[board] | pos[board] >> 9) & FULL
		for square in 9:
			if not taken >> square & 1:
				found.append(board * 9 + square)
	return found


## Moves that win a small board first, and those that give a free choice last.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var good := PackedInt32Array()
	var plain := PackedInt32Array()
	var last := PackedInt32Array()
	var shift := 9 * pos[TURN]
	for move in moves(pos):
		var board := move / 9
		var square := move % 9
		if _wins[pos[board] >> shift & FULL | 1 << square] == 1:
			good.append(move)
		elif pos[DONE] >> square & 1:
			last.append(move)
		else:
			plain.append(move)
	good.append_array(plain)
	good.append_array(last)
	return good


func play(pos: PackedInt64Array, move: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var side := pos[TURN]
	var board := move / 9
	var square := move % 9
	next[board] |= 1 << (square + 9 * side)
	next[MADE] += 1
	next[TURN] = 1 - side
	if _wins[next[board] >> (9 * side) & FULL] == 1:
		next[WON_0 + side] |= 1 << board
		next[DONE] |= 1 << board
		if _wins[next[WON_0 + side]] == 1:
			next[WINNER] = side
	elif (next[board] | next[board] >> 9) & FULL == FULL:
		next[DONE] |= 1 << board
	next[GOAL] = -1 if next[DONE] >> square & 1 else square
	if next[WINNER] < 0 and next[DONE] == FULL:
		var ahead := count(next[WON_0]) - count(next[WON_1])
		next[WINNER] = 2 if ahead == 0 else 0 if ahead > 0 else 1
	return next


## How a board of nine looks for side 0. `closed` squares belong to nobody.
static func _look(mine: int, theirs: int, closed: int) -> int:
	var total := 0
	for line in LINES:
		var a: int = mine & line
		var b: int = theirs & line
		if closed & line or a != 0 and b != 0 or a == b:
			continue
		var bits := a | b
		var two := bits & (bits - 1) != 0
		total += (9 if two else 2) * (1 if a != 0 else -1)
	return total


func value(pos: PackedInt64Array) -> int:
	if pos[WINNER] == 2:
		return 0
	if pos[WINNER] >= 0:
		return (600000 - pos[MADE]) * (1 if pos[WINNER] == 0 else -1)
	var drawn := pos[DONE] & ~(pos[WON_0] | pos[WON_1])
	var total := _look(pos[WON_0], pos[WON_1], drawn) * 14
	for board in 9:
		if pos[DONE] >> board & 1:
			if pos[WON_0] >> board & 1:
				total += 24 + WEIGHT[board] * 4
			elif pos[WON_1] >> board & 1:
				total -= 24 + WEIGHT[board] * 4
			continue
		var marks := pos[board]
		var worth := _worth[marks]
		if worth == 99999:
			worth = _look(marks & FULL, marks >> 9, 0)
			_worth[marks] = worth
		total += worth * WEIGHT[board] / 2
	if pos[GOAL] < 0:
		total += 12 if pos[TURN] == 0 else -12
	return total


func loud(_pos: PackedInt64Array) -> bool:
	return false
